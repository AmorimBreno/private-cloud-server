# Etapa 02 — Backend Rust (`Axum` + `SQLx` + `PostgreSQL`)

O backend vive em `backend/` estruturado como um **Cargo Workspace** preparado para reutilização de tipos e protocolos pelo futuro agente Windows (`CfApi`):

```text
backend/
├── Cargo.toml                  # Workspace: crates/core + crates/server ([profile.release] thin LTO)
├── Cargo.lock                  # Dependências travadas para cache rápido do cargo-chef
├── Dockerfile                  # Multi-stage cargo-chef + Debian Bookworm Slim (+ ffmpeg, poppler-utils, webp)
└── crates/
    ├── core/                   # DTOs compartilhados, PatchField<T>, envelopes de Sync, versões de schema
    └── server/                 # API Axum, migrations SQLx (0001–0003), hooks tusd e workers media/catalog
```

---

## 1. Migrations PostgreSQL (`0001` → `0004`)

* **`0001_initial_schema.sql`** — Schema fundacional: `users` (`Argon2id`), `devices` (`refresh_token_hash` SHA-256), `nodes`, `property_definitions`, `people`, `node_people`, `notes`, `note_blocks`, `handwritten_pages`, `media_entries`, `media_seasons`, `media_episodes`, `catalog_cache`, `entity_links`, `activity_events`, `sync_events`, `applied_ops`, `sync_quarantine`, `media_jobs`, `app_releases`.
* **`0002_tree_search_and_perf.sql`** — Integridade da árvore (`CHECK` + `ON DELETE RESTRICT` + `deleted_by_ancestor_id`), índices Index-Only Scan (`idx_nodes_parent_sort_visible`, `idx_nodes_parent_previews_inc`), `jsonb_ops`, Busca Global PT-BR (`search_documents` com `pt_unaccent` + `pg_trgm` + `text_pattern_ops`) e tuning de `autovacuum` para PG 16 em 512 MB / SSD.
* **`0003_ui_v2_features.sql`** — Suporte completo ao design v2:
  * **Drive & Galeria:** `preview_size_bytes`, `thumb_size_bytes`, `taken_at`, `gps_lat`/`gps_lng`, `location_name`, `created_by_device_id`/`created_by_device_name` e índice parcial `idx_nodes_parent_gallery`.
  * **Estante (Livros & Mangás):** provedores `openlibrary` / `google_books`, `authors[]`, `release_year`, `total_pages`, `isbn`, `publisher`, `current_volume`, `current_page`, `spine_style JSONB`, `shelf_order` e tabela `shelf_decorations` (enfeites da estante sincronizáveis).
  * **Assistir (Filmes, Séries & Animes):** `external_rating`, `genres[]`, `studio`, `episode_runtime_min`, `backdrop_rel_path`/`backdrop_thumbhash`, `watch_providers JSONB`, `cast_members JSONB`, `similar_items JSONB`, `notify_releases`, `next_release_at`/`next_release_label`, `media_episodes.runtime_min` e `dismissed_recommendations`.
  * **Menções `@` em Anotações:** `thumbhash` e `preview_meta JSONB` diretamente em `search_documents` (autocomplete rico sem queries N+1).
* **`0004_catalog_v2_spines_and_volumes.sql`** — Lombadas reais/IA (`spine_rel_path`, `spine_thumbhash`, `spine_source`, `anilist_id`, `mangadex_id`, `physical_dimensions`), tabela `media_volumes` (capas e lombadas por volume) e índices keyset bidirecionais (`idx_media_entries_shelf_keyset`) para Estantes Infinitas por ponteiros.

---

## 2. Contrato de Endpoints (v1)

| Grupo | Rota | Função |
| :--- | :--- | :--- |
| **Saúde** | `GET /api/v1/health` | Verifica `SELECT 1` no Postgres e sentinela em `STORAGE_ROOT` (async, timeout 3s). |
| **Sistema & Home** | `GET /api/v1/system/storage` | Uso real do disco (`statvfs`) + breakdown por módulo (**Arquivos**, **Anotações**, **Entretenimento** por tipo). |
| **Sistema & Home** | `GET /api/v1/home/overview` & `POST /api/v1/home/opened` | Sidebar unificada (**Fixados** e **Recentes** cross-module) + feed **Hoje / Ontem** + registro de abertura (`last_opened_at`). |
| **Busca & Menções `@`** | `GET /api/v1/search?q=...&types=...` | Busca global PT-BR em 2 fases (`< 10 ms`) com `thumbhash` e `preview_meta` para autocomplete `@` nas notas. |
| **Auth** | `POST /api/v1/auth/{setup,login,refresh,logout}` & `GET/DELETE /api/v1/devices` | Sessão por dispositivo com cache em memória (TTL 120s + invalidação imediata) e `Argon2id` em `spawn_blocking`. |
| **Arquivos & Galeria** | `GET /api/v1/nodes` (`?parent_id&limit&cursor&sort_by&sort_dir&media_only&kind&mime_prefix`) | Listagem paginada keyset (Index-Only Scan) + Modo Galeria masonry (`media_only=true`) e filtros/ordenação. |
| **Arquivos** | `POST /api/v1/nodes/folders` · `GET/PATCH/DELETE /api/v1/nodes/{id}` · `POST /nodes/{id}/{restore,copy}` | CRUD completo, proteção anti-ciclo `WITH RECURSIVE`, cópia instantânea reaproveitando `blake3_hash`, lixeira reversível. |
| **Arquivos** | `GET /api/v1/nodes/{id}/{activity,breadcrumbs,stats}` | Trilha de **Atividade** por dispositivo, breadcrumbs e estatísticas recursivas. |
| **Streaming & Previews** | `GET/HEAD /api/v1/nodes/{id}/content` · `GET /api/v1/thumbnails/{hash}/{thumb\|preview}` | Streaming 256 KiB com `HTTP Range (206)` + `ETag` (`304`); thumbnails com LRU zero-copy em RAM e `304 Not Modified`. |
| **Metadados** | `GET/POST /api/v1/properties` | Colunas customizadas por pasta com herança recursiva (`inherit_to_subfolders`). |
| **Anotações & Grafo** | `GET/POST /api/v1/notes` · `PATCH/DELETE /api/v1/notes/{id}` · `GET/POST /notes/{id}/blocks` · `GET/POST/DELETE /links` | Páginas Notion, blocos com `plain_text` indexado e grafo bidirecional `entity_links` (`@` menções / backlinks). |
| **Entretenimento (Catálogo)** | `GET /api/v1/catalog/search?kind=anime\|manga\|movie\|series\|book&q=...` | Busca ao vivo em **Jikan v4 (MAL)**, **TMDB v3 (pt-BR)** e cascata **BrasilAPI ISBN → Google Books PT-BR → Open Library** com enriquecimento **AniList** + **MangaDex**. |
| **Entretenimento (Mídia)** | `GET /api/v1/catalog/{covers,backdrops,spines}/{id}` · `/catalog/volumes/{id}/{vol}/{cover\|spine}` | Capas, backdrops widescreen, lombadas e assets por volume em WebP cacheados localmente com `ETag` (`304`). |
| **Estante Infinita (Paginação)** | `GET /api/v1/entertainment/shelf/pointers` · `GET /api/v1/entertainment/shelf/window` | Manifesto ultraleve de ponteiros (~40 B/obra) + janela bidirecional `O(1)` (`shelf_start..shelf_end`, `start_id..end_id`, `after`/`before`, `around_id`). |
| **Volumes & Lombadas Reais** | `GET/POST /entertainment/{id}/volumes` · `GET /spine/search-references` · `POST /spine/generate` · `PUT /spine` | Volumes de coleções/mangás + busca de fotos reais na web (Serper/Brave) + reconstrução ortogonal IA (Gemini) + upload manual de lombada. |
| **Entretenimento (CRUD)** | `GET/POST /api/v1/entertainment` · `GET/PATCH/DELETE /api/v1/entertainment/{id}` | Estante (`?group=shelf`), Assistir (`?group=watch`), detalhes completos com tempo restante (`faltam X · Y min`), elenco e onde assistir. |
| **Entretenimento (Progresso)** | `POST /api/v1/entertainment/{id}/advance` · `GET/PATCH /entertainment/{id}/episodes/{ep_id}` | Botão 1-clique `✓ Vi o ep. X` / `+ página` / `✓ Terminei` e marcação individual de episódios. |
| **Entretenimento (Feed)** | `GET /api/v1/entertainment/{upcoming,recommendations}` · `POST /recommendations/dismiss` | Agenda **Em breve** (com sino 🔔 + atualização diária automática), recomendações **Para você** e dispensa `X` sincronizada. |
| **Estante (Enfeites)** | `GET/POST /api/v1/entertainment/shelf/decorations` · `DELETE /shelf/decorations/{id}` | Enfeites decorativos da estante (relógio, gatinho, planta) sincronizados entre dispositivos. |
| **Sync** | `POST /api/v1/sync/push` & `GET /api/v1/sync/pull?since=N&limit=500` | Chunks de 100 ops com `SAVEPOINT`, idempotência atômica (`applied_ops`), quarentena zero-perda e pull comprimido `zstd`/`gzip`. |
| **Releases** | `POST /api/v1/app/releases` · `GET /api/v1/app/releases/latest` · `GET /releases/{id}/download` | Manifesto de auto-update com trava `op_schema_version` e download `Range 206`. |
| **Interno (`tusd`)** | `POST /internal/tus-hooks` | Webhook na rede Docker validado por `X-Tus-Hook-Secret` (injetado pelo Caddy), com extração EXIF/GPS + reverse geocoding assíncrono. |

---

## 3. Como Rodar e Testar Localmente (Docker)

```bash
cd infra
cp .env.example .env
# Edite POSTGRES_PASSWORD, JWT_SECRET e TUS_HOOK_SECRET no .env
docker compose up -d --build
curl http://127.0.0.1:8080/api/v1/health
```
