# Etapa 02 — Backend Rust (`Axum` + `SQLx` + `PostgreSQL`)

O backend vive em `backend/` estruturado como um **Cargo Workspace** preparado para reutilização de tipos e protocolos pelo futuro agente Windows (`CfApi`):

```text
backend/
├── Cargo.toml                  # Workspace: crates/core + crates/server
├── Dockerfile                  # Multi-stage cargo-chef + Debian Bookworm Slim (+ ffmpeg, poppler-utils)
└── crates/
    ├── core/                   # DTOs compartilhados, envelopes de Sync, versões de schema
    └── server/                 # API Axum, migrations SQLx, hooks tusd e worker media_jobs
```

---

## 1. Schema PostgreSQL (`0001_initial_schema.sql`)

Todas as tabelas da v1.0 → v1.2 já nascem consistentes numa única migration inicial:

* **Identidade e Dispositivos:** `users` (senha `Argon2id`), `devices` (`refresh_token_hash` SHA-256 + `app_version` + revogação individual), `activity_events`.
* **Drive & Metadados Customizados:** `nodes` (`storage_key` imutável, `folder_style JSONB`, `extracted_metadata JSONB`, `custom_props JSONB` com índice `GIN`, `blake3_hash`, `thumbhash`, dimensões e `processing_state`), `property_definitions`, `people`, `node_people`.
* **Anotações & Cadernos:** `notes` (`kind = 'notion' | 'handwritten'`), `note_blocks` (`parent_block_id`, `sort_key` com tie-breaker, `base_version`), `handwritten_pages` (apontando para blob binário + preview WebP via `node_id`).
* **Entretenimento:** `media_entries`, `media_seasons`, `media_episodes`, `catalog_cache`.
* **Grafo Global:** `entity_links` (arestas polimórficas bidirecionais com índices nas duas direções).
* **Sync Sem Perda de Eventos:** `sync_events` (append-only gravado sob `pg_advisory_xact_lock`, com tombstones e paginação), `applied_ops` (idempotência por `op_id`), `sync_quarantine` (quarentena zero-perda).
* **Worker Assíncrono:** `media_jobs` (padrão *lease* `locked_until` + backoff + dead-letter) e `app_releases` (manifesto de auto-update com trava `op_schema_version`).

---

## 2. Contrato de Endpoints (v1)

| Grupo | Rota | Função |
| :--- | :--- | :--- |
| **Saúde** | `GET /api/v1/health` | Verifica `SELECT 1` no Postgres e acesso/sentinela em `STORAGE_ROOT`. |
| **Auth** | `POST /api/v1/auth/setup` | Cria o usuário dono (funciona apenas 1 vez quando `users` está vazio). |
| **Auth** | `POST /api/v1/auth/login` | Valida `Argon2id`, registra/atualiza `device_id`, emite JWT + refresh token. |
| **Auth** | `POST /api/v1/auth/refresh` | Rotaciona refresh token opaco validando `device_id` não revogado. |
| **Auth** | `GET /api/v1/devices` / `DELETE /api/v1/devices/:id` | Lista e revoga sessões por dispositivo. |
| **Arquivos** | `GET /api/v1/nodes` / `POST /api/v1/nodes/folders` / `PATCH /api/v1/nodes/:id` / `DELETE /api/v1/nodes/:id` | Árvore de pastas/arquivos com `item_count` e até 3 `preview_hashes` calculados via `LATERAL JOIN`, estilo de pasta e `custom_props`. |
| **Arquivos** | `GET /api/v1/nodes/:id/content` | Download/streaming sob demanda com `ETag` (`BLAKE3`) e `HTTP Range (206)`. |
| **Previews** | `GET /api/v1/thumbnails/:hash/:variant` | Serve `thumb.webp` (Nível 2) ou `preview.webp` (Nível 3) com `Cache-Control: immutable`. |
| **Metadados** | `GET/POST/PATCH/DELETE /api/v1/properties` | Gerencia `property_definitions` por pasta. |
| **Anotações** | `GET/POST/PATCH/DELETE /api/v1/notes` & `/notes/:id/blocks` | Páginas Notion, blocos e vínculos no grafo `entity_links`. |
| **Entretenimento** | `GET /api/v1/catalog/search` | Busca no **Jikan v4 (MAL)** ou **TMDB v3** com cache local. |
| **Entretenimento** | `GET/POST/PATCH/DELETE /api/v1/entertainment` | Gerencia obras, progresso e enfileira importação assíncrona de temporadas/episódios. |
| **Sync** | `POST /api/v1/sync/push` | Recebe lote de `outbox_ops`, aplica idempotência (`applied_ops`), valida `base_version`, executa upcasters se necessário e joga erros inesperados em `sync_quarantine`. |
| **Sync** | `GET /api/v1/sync/pull?since=N&limit=500` | Retorna eventos ordenados de `sync_events` + `next_seq` + `has_more`. |
| **Releases** | `GET /api/v1/app/releases/latest?platform=windows\|android` | Retorna manifesto mais recente cujo `op_schema_version <= SERVER_OP_SCHEMA_VERSION`. |
| **Interno** | `POST /internal/tus-hooks` | Webhook exclusivo na rede Docker para `tusd` (`pre-create` valida JWT; `post-finish` move arquivo, limpa `.info`, registra nó e enfileira `media_jobs`). |

---

## 3. Como Rodar e Testar Localmente (Docker)

```bash
cd infra
cp .env.example .env
# Edite POSTGRES_PASSWORD, JWT_SECRET e TUS_HOOK_SECRET no .env
docker compose up -d --build
curl http://127.0.0.1:8080/api/v1/health
```
