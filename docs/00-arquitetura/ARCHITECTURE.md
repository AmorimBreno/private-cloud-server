# Arquitetura — Private Cloud Server (Local-First)

Documento de referência com todas as decisões arquiteturais consolidadas e auditadas para o servidor doméstico (**Debian**), backend (**Rust**) e aplicativo multiplataforma (**Flutter** — Android, Windows e futuro iOS).

---

## 1. Visão Geral (Ponta a Ponta)

```text
┌─────────────────────────────────────────────────────────────────────────┐
│  CLIENTES — Flutter (1 base de código: Android + Windows + futuro iOS)  │
│  • 3 Abas: Arquivos | Anotações (Notion + Cadernos à mão) | Entretenim. │
│  • SQLite local (espelho de ponteiros, notas, grafo, FTS5)              │
│  • Fila offline (Outbox versionado + Fila de uploads resumíveis tus)    │
│  • 3 Tiers de cache local: pinned | preview_lru | hydration_temp_lru    │
└───────────────────────────────────┬─────────────────────────────────────┘
                                    │ HTTPS (*.ts.net) via Tailscale VPN
                                    ▼
┌─────────────────── NOTEBOOK DEBIAN 24/7 (Docker Compose) ───────────────┐
│  [127.0.0.1:8080] Caddy (Reverse Proxy + trusted_proxies Tailscale)     │
│        ├──► Backend Rust (Axum + Tokio + SQLx)  [Cargo Workspace]       │
│        │       ├── API REST (Auth, Sync Events, Files, Notes, Media)    │
│        │       ├── Catálogo Externo (Jikan/MAL + TMDB via fila/cache)   │
│        │       ├── Hooks tusd (pre-create JWT -> post-finish rápido)    │
│        │       └── Worker Tokio (lease `media_jobs` + Semaphore 1-2)    │
│        ├──► tusd (Uploads resumíveis em chunks /uploads/* + -max-size)  │
│        └──► PostgreSQL 16 (Bookworm, banco único: Dados + Grafo + Jobs) │
│                                                                         │
│  DISCOS:                                                                │
│  • SSD Interno (/var/lib/cloud-storage) ──► PostgreSQL + estado Caddy   │
│  • HDs Externos USB via MergerFS (/mnt/storage, chattr +i nos mounts)   │
│      ├── /files        (storage_key imutável e legível em ext4)         │
│      ├── /uploads      (staging resumível do tusd)                      │
│      ├── /thumbnails   (previews WebP por hash BLAKE3 + /catalog)       │
│      ├── /releases     (instaladores Windows/APK cacheados p/ update)   │
│      └── /backups      (dumps diários do Postgres via systemd timer)    │
└─────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Infraestrutura, Rede e Armazenamento (`docs/01-infra-debian/`)

* **Rede privada sem abrir portas:** **Tailscale** + `tailscale serve` (HTTPS automático `*.ts.net`, fura CGNAT, custo zero). Firewall `ufw` libera apenas SSH (`22/tcp`) e `tailscale0`; `/etc/docker/daemon.json` fixa `{"ip": "127.0.0.1"}` para que o Docker nunca fure o `ufw` acidentalmente.
* **Discos no Debian (protegidos contra falhas USB):**
  * **SSD interno (`/var/lib/cloud-storage`):** `PostgreSQL 16 (Bookworm)` (evitando `musl`/Alpine e já compatível com futuro `pgvector`) com `shm_size: 256m` e `mem_limit`, além do estado do `Caddy`.
  * **HDs externos (`MergerFS` em `/mnt/storage`):** `cache.files=partial,dropcacheonclose=true,func.getattr=newest,category.create=mfs,minfreespace=20G,moveonenospc=true,nofail`.
  * **Blindagem contra gravação acidental no SSD:** `chattr +i` aplicado nas pastas desmontadas `/mnt/disks/hd*` e `/mnt/storage`, ordenação `systemd` (`docker.service` aguardando `/mnt/storage`) e verificação do arquivo sentinela `.storage-ready` no `/api/v1/health`.
  * **Estabilidade USB 24/7:** `USB_AUTOSUSPEND=0` configurado no `TLP` (`/etc/tlp.d/99-cloud-storage.conf`) e `smartd` habilitado para monitoramento S.M.A.R.T.
* **Backups 3-2-1:** `systemd timer` diário (logs no `journalctl`, sem permissão quebrada em `/var/log/`) rodando `backup-postgres.sh` com `flock`, `trap` de limpeza de `.tmp`, validação `pg_restore --list` e retenção de 14 dias — pronto para replicação externa via `restic` (Backblaze B2 / Cloudflare R2 / HD offline).

---

## 3. Decisões Críticas de Engenharia (Backend, Dados e Mídia)

### Autenticação por Dispositivo
* **Senha master com `Argon2id`** + **Access Token JWT curto** (ex.: 15 min) + **Refresh Token opaco** (armazenado como hash `SHA-256` na tabela `devices`). Permite revogar instantaneamente um celular perdido sem desconectar os demais dispositivos.
* Para streaming de vídeo longo (`HTTP Range 206`), um token curto de mídia escopado ao `node_id` (ou renovação transparente via proxy local no app) evita quebra de playback quando o JWT expira.

### Layout Físico Imutável + Fluxo Assíncrono do `tusd`
* **Desacoplamento total entre árvore virtual e disco:** arquivos gravados no MergerFS usam uma **`storage_key` imutável e legível** (ex.: `/mnt/storage/files/2026/12/<node_uuid>_<slug>.<ext>`). Mover, renomear ou enviar para a lixeira é `O(1)` no PostgreSQL sem `rename` arriscado no MergerFS, mantendo todos os arquivos legíveis fora do app se o HD for espetado em outro PC.
* **Hooks do `tusd` sem timeout:**
  * `pre-create`: valida JWT/segredo de hook, pasta de destino e cota.
  * `post-finish`: apenas move rapidamente o upload para o `storage_key` (com fallback `copy + fsync + rename + unlink` caso o MergerFS retorne `EXDEV`), remove o `<id>.info` residual do `tusd`, grava o nó com `processing_state = 'pending'` e enfileira um job em `media_jobs`.
  * **Nunca** calcula `BLAKE3` de vídeos de vários GB de forma síncrona dentro do hook HTTP.

### Fila `media_jobs` (Lease Pattern) + Pirâmide de 4 Níveis
* **Worker sem segurar transação no Postgres:** transação curta (< 5 ms) usa `FOR UPDATE SKIP LOCKED` para marcar `status = 'running', locked_until = now() + interval '5 minutes', attempts = attempts + 1` e faz **`COMMIT` imediato**. O processamento pesado roda fora da transação (em `spawn_blocking` com `Semaphore` limitado a 1–2 workers para não fritar o notebook), evitando travar o `VACUUM`. Um *sweeper* periódico recupera leases expirados após crash/OOM e envia falhas recorrentes para dead-letter.
* **Pirâmide de 4 Níveis + QuickLook (`Espaço`):**
  1. **Nível 1 (`ThumbHash`):** ~25 bytes no banco → borrão colorido instantâneo.
  2. **Nível 2 (`thumb` 320px WebP, ~15 KB):** grade de arquivos e os 3 previews "espiando" nas pastas (calculados dinamicamente via `LATERAL JOIN` / query SQLite local, sem contadores desnormalizados sujeitos a lock).
  3. **Nível 3 (`preview` 1080p WebP ~200 KB / poster de vídeo / capa pág. 1 de PDF):** abre instantaneamente no **QuickLook (`Espaço`)**; páginas seguintes de PDFs são renderizadas sob demanda no cliente (`pdfrx`) para não entupir o worker do notebook.
  4. **Nível 4 (`original`):** carregado sob demanda pelo botão **Qualidade Total** (efeito *blur* suave sobre Nível 3 + progresso enquanto baixa) ou *"Baixar / Abrir com"*, com `ETag` (`BLAKE3`) e `HTTP Range (206)`.
* **Formatos reais:** rotação EXIF automática no worker, suporte a `ffmpeg`/`ffprobe` (vídeos), `poppler-utils`/`pdftoppm` (capa de PDF) e suporte futuro/opcional a `HEIC/HEIF` via `libheif`/`ffmpeg`.

### Sincronização Offline-First Sem Perda de Eventos
* **Tabela append-only `sync_events` + `pg_advisory_xact_lock`:** resolve o bug clássico de visibilidade concorrente do `BIGSERIAL` no PostgreSQL — o lock transacional adquirido apenas no final do commit (< 1 ms) garante `ordem de commit == ordem de sync_seq`, além de registrar *tombstones* explícitos de deleção e paginação (`limit`, `has_more`).
* **Outbox Versionado + Conflitos + Quarentena:**
  * Mutações offline ficam na tabela `outbox_ops` com `op_id` (idempotência via `applied_ops`), `entity_type`, `action`, `schema_version`, `base_version` e `payload` JSON.
  * Ordem obrigatória ao reconectar: **Push Outbox → Pull Delta**.
  * Conflitos detectados por **`base_version`** (nunca LWW cego pelo relógio do cliente): notas em conflito geram *conflict copy* preservando os dois textos; metadados simples usam timestamp do servidor.
  * Mutações que falhem validação/upcast nunca são descartadas — vão para **`sync_quarantine`** para inspeção e reprocessamento.
  * Infraestrutura de `schema_version` nasce na v1.0; funções de *upcast* (`v1 → v2`) são adicionadas sob demanda apenas quando uma tabela core realmente mudar.

### Módulos de Dados (Arquivos, Anotações, Cadernos, Entretenimento)
* **Arquivos + Metadados Customizados:** pastas com 8 cores + até 3 figurinhas posicionadas (`folder_style JSONB`); `extracted_metadata JSONB` (EXIF/GPS/ffprobe) + `property_definitions` + `custom_props JSONB` (chaveado por UUID + índice `GIN`) + tabela `people` pronta para IA futura.
* **Anotações estilo Notion:** `appflowy_editor` no Flutter com debounce (500–800 ms) para `outbox_ops`, *jittered fractional indexing* com tie-breaker `(sort_key, block_id)` e bloco polimórfico `file_embed(node_id)` (abre no QuickLook ou no Drive em outra aba).
* **Cadernos à Mão (na v1 como documento separado):** traços salvos em **blobs binários compactados por página** (`Int16` delta + `zstd`, trafegados via `tusd`, nunca JSON gigante no SQLite) com **renderização WebP/PDF no próprio Flutter** (1 único motor gráfico, 100% de fidelidade visual e zero carga extra no notebook).
* **Entretenimento (Jikan/MAL + TMDB):** busca ao vivo com cache curto no backend; importação completa de temporadas/episódios sempre assíncrona via `media_jobs` com **rate limiter global por provedor** (1 req/s no Jikan para evitar 429/504) e capas salvas em `/mnt/storage/thumbnails/catalog/`.
* **Grafo Global (`entity_links`):** arestas polimórficas bidirecionais no PostgreSQL (`WITH RECURSIVE`), mais `Fixados`, `Recentes` e `activity_events` por dispositivo.

---

## 4. Integração Nativa com o SO (Regra do Dono Único do SQLite)

O aplicativo foca **exclusivamente no seu Drive** (sem substituir o Explorador padrão do Windows/Android), integrando-se nativamente aos seletores `<input type="file">`:

* **Android:**
  * **Share Sheet (`ACTION_SEND` / `ACTION_SEND_MULTIPLE`) + `WorkManager`:** compartilha qualquer arquivo/foto direto para a fila `tus` (mesmo offline).
  * **`DocumentsProvider` (SAF):** roda em processo isolado (`android:process=":provider"`) usando a **mesma engine SQLite** (evitando corrupção POSIX por duas `libsqlite3.so` no mesmo processo!), inicialmente somente leitura com hidratação cancelável (`openProxyFileDescriptor` + `CancellationSignal`) e credencial de leitura que não compete com rotação de refresh token.
* **Windows:**
  * **Drag & Drop nativo + Clipboard** direto no app Flutter.
  * **Cloud Files API (`CfApi` em Rust):** para evitar corrupção por dupla escrita no SQLite e *echo loops*, quando o `CfApi` for ativado, um **único daemon local em Rust** passa a ser dono do SQLite/sync/cache na máquina Windows e o app Flutter fala com ele via IPC local. Inclui **MSIX Sparse Package (`ExternalLocation`)** assinado por certificado pessoal (Package Identity real no Windows 11), `IStorageProviderThumbnailProvider` (evita hidratação em massa pelo Explorer/Defender) e heurística contra *atomic save* de Word/VS Code.

---

## 5. CI/CD e Auto-Update (`docs/04-cicd-releases/`)

* **GitHub Actions:** build da imagem Rust (`linux/amd64`, multi-stage `cargo-chef`) para o GHCR + instalador Windows (**Inno Setup per-user** `PrivilegesRequired=lowest` em `%LOCALAPPDATA%`, zero UAC) + APK Android assinado (keystore com backup offline seguro).
* **Certificado Pessoal Autoassinado (CA pessoal — custo zero):** instalado 1 vez em `Trusted Root` no Windows; elimina alertas do **SmartScreen** no auto-update e viabiliza o futuro **MSIX Sparse Package** do `CfApi`.
* **Deploy seguro no Debian:** tag imutável (`API_IMAGE_TAG=vX.Y.Z`), backup pré-migration automático, deploy via Tailscale com ACL restrita (`tag:ci`) e **rollback automático** se `/api/v1/health` falhar.
* **Trava de compatibilidade no auto-update:** `/api/v1/app/releases/latest` serve/cacheia binários a partir de `/mnt/storage/releases/` (funciona mesmo em repo privado) e **nunca anuncia** um app cujo `op_schema_version` exceda o suportado pelo backend em execução (bloqueando o cenário `App v2 → Servidor v1`).

---

## 6. Marcos de Entrega (Fatiamento da v1)

| Marco | Escopo Entregável |
| :--- | :--- |
| **v1.0 — Core Diário** | Infra Debian blindada + Backend Rust (`Auth`, `Nodes`/Ponteiros, `tusd` assíncrono, 4 níveis/QuickLook, `sync_events` sem perda, `Outbox`, `/api/v1/app/releases/latest`) + App Flutter (Drive completo, 3 tiers de cache + `ResizeImage`, Share Sheet Android, Drag&Drop Windows, Auto-update). |
| **v1.1 — Conhecimento & Metadados** | Anotações estilo Notion (`appflowy_editor` + `file_embed` abrindo no Drive), Colunas Customizadas por pasta (`property_definitions` + `custom_props` + EXIF), Grafo (`entity_links`), Fixados/Recentes unificados e Atividade por dispositivo. |
| **v1.2 — Cadernos, Entretenimento & OS Deep Integration** | Cadernos à mão (blobs binários + render cliente WebP/PDF), Aba Entretenimento (Jikan/MAL + TMDB com rate limiter), `DocumentsProvider` Android isolado e `CfApi` Windows (daemon Rust unificado + Sparse Package). |
| **Evoluções Futuras (v2+)** | Camada de caneta por cima das notas Notion (*block-anchored ink overlay*), CRDT caractere-a-caractere (`Loro`/`yrs`), IA local agendada (`pgvector` para rostos/busca semântica), VPS pública sem VPN e build iOS. |
