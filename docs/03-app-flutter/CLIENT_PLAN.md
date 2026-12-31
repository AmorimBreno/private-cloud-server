# Etapa 03 — Plano do Aplicativo Flutter (Android + Windows)

> Plano anterior ao design. Onde diferir, valem [`REQUISITOS.md`](REQUISITOS.md) e [`HANDOFF.md`](../../HANDOFF.md).

Uma única base de código **Flutter (Dart)** compilando nativamente para **Android** e **Windows Desktop** (e pronta para iOS no futuro), focada exclusivamente no seu Drive, Anotações e Entretenimento.

---

## 1. Motor Local-First (SQLite + Sync)

* **Banco local:** `drift` (SQLite com `WAL` e `FTS5`) espelhando `nodes`, `property_definitions`, `notes`, `note_blocks`, `handwritten_pages`, `media_entries`, `media_seasons`, `media_episodes` e `entity_links`.
* **Fila offline (`outbox_ops`):**
  * Cada alteração grava imediatamente no SQLite local e enfileira uma operação semântica com `op_id` (UUIDv7), `schema_version`, `base_version` e `payload`.
  * Ao reconectar: **Push Outbox → Pull Delta (`GET /api/v1/sync/pull?since=N`)**.
  * Atualizações do app **nunca** limpam `outbox_ops`; migrations locais preservam operações pendentes.
* **Uploads resumíveis offline:** cliente `tus` gravando fila local no SQLite + `WorkManager` no Android para retomar chunks em segundo plano quando o sinal voltar.

---

## 2. Pirâmide de Mídia, QuickLook e Memória

* **3 Tiers de Cache em Disco (separados fisicamente):**
  1. `pinned/` — arquivos marcados como *"Disponível offline"* (sem eviction automática).
  2. `preview_lru/` — miniaturas WebP Nível 2 (320p) e Nível 3 (1080p), com teto configurável em MB.
  3. `hydration_temp_lru/` — arquivos originais (Nível 4), Drag&Drop e hidratação temporária, com TTL curto e eviction agressiva.
* **Orçamento de RAM para 4K no QuickLook (`Espaço`):**
  * Decodificação sempre com `ResizeImage` ajustada ao viewport; ao trocar de imagem com `←` / `→`, evicta o bitmap Nível 4 anterior para evitar OOM.
  * Transição Nível 3 → Nível 4 via botão **Qualidade Total**: aplica blur suave + progresso sobre o Nível 3 e faz *crossfade* ao concluir o download.
* **PDFs e Vídeos:**
  * Grade usa apenas WebP da página 1 gerada no servidor; QuickLook abre PDFs paginados sob demanda com `pdfrx` (PDFium).
  * Vídeos usam `media_kit` com `HTTP Range (206)` e renovação transparente de token de mídia.

---

## 3. Anotações Estilo Notion + Cadernos à Mão

* **Editor Notion (`v1.1`):** baseado em **`appflowy_editor`** com adaptador debounced (500–800 ms) para `outbox_ops`, *jittered fractional indexing* com tie-breaker `(sort_key, block_id)`, conflitos por `base_version` (*conflict copy*) e bloco polimórfico `file_embed(node_id)` (abre no QuickLook ou no Drive em nova aba).
* **Cadernos à Mão (`v1.2`):**
  * Traços desenhados com camada *offscreen baked* para manter 60/120 FPS com stylus.
  * Persistência por página como **blob binário compactado** (`Int16` delta-encoded + `zstd`) enviado via `tusd` (mantendo o SQLite leve).
  * O **próprio Flutter** exporta o WebP 1080p / PDF ao salvar a página (1 único motor gráfico, fidelidade 100% no QuickLook e ao embutir dentro de notas Notion).

---

## 4. Integrações Nativas com o SO (`<input type="file">`)

* **Android:**
  * `v1.0`: **Share Sheet (`ACTION_SEND` / `ACTION_SEND_MULTIPLE`)** enfileirando uploads via `WorkManager`.
  * `v1.2`: **`DocumentsProvider` (SAF)** isolado em `android:process=":provider"` usando a **mesma engine SQLite** (evita corrupção POSIX por dupla `libsqlite3.so`), começando somente leitura com `openProxyFileDescriptor` + `CancellationSignal`.
* **Windows:**
  * `v1.0`: **Drag & Drop nativo** e `Ctrl+C`/`Ctrl+V` de arquivos do app para qualquer navegador/programa.
  * `v1.2`: **Daemon local unificado em Rust (`CfApi` via `cloud-filter` + `windows-rs`)** — único dono do SQLite/sync/cache na máquina Windows (Flutter conversa via IPC local), empacotado com **MSIX Sparse Package** assinado pelo certificado pessoal + `IStorageProviderThumbnailProvider` + detecção de *atomic save* (Word/VS Code).
