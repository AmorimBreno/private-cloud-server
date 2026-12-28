-- =============================================================================
-- Migration 0001: Schema inicial completo do Private Cloud Server (PostgreSQL 16)
-- Cobre: Auth/Dispositivos, Drive (Ponteiros + Metadados Customizados + Pessoas),
--        Anotações (Notion + Cadernos à Mão), Entretenimento (MAL/Jikan + TMDB),
--        Grafo Global, Atividade, Sync Sem Perda + Quarentena, Worker e Releases.
-- =============================================================================

-- 1. Usuários e Dispositivos (Argon2id + Refresh Token opaco por dispositivo)
CREATE TABLE users (
    id UUID PRIMARY KEY,
    username TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE devices (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    platform TEXT NOT NULL CHECK (platform IN ('windows', 'android', 'ios', 'linux', 'web')),
    app_version TEXT NOT NULL DEFAULT '0.1.0',
    refresh_token_hash TEXT NOT NULL UNIQUE,
    revoked_at TIMESTAMPTZ,
    last_seen_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_devices_user_active ON devices (user_id) WHERE revoked_at IS NULL;

-- 2. Árvore de Arquivos e Pastas (Ponteiros + Estilo + Metadados Customizados)
CREATE TABLE nodes (
    id UUID PRIMARY KEY,
    parent_id UUID REFERENCES nodes(id) ON DELETE SET NULL,
    kind TEXT NOT NULL CHECK (kind IN ('folder', 'file')),
    name TEXT NOT NULL,
    mime_type TEXT,
    size_bytes BIGINT NOT NULL DEFAULT 0,
    -- Caminho físico imutável relativo a STORAGE_ROOT (ex.: files/2026/12/<uuid>_<slug>.ext)
    storage_key TEXT,
    blake3_hash TEXT,
    processing_state TEXT NOT NULL DEFAULT 'ready'
        CHECK (processing_state IN ('pending', 'processing', 'ready', 'failed')),
    -- Pirâmide de 4 níveis (N1 ThumbHash -> N2 thumb 320p -> N3 preview 1080p -> N4 original)
    thumbhash TEXT,
    width INT,
    height INT,
    duration_ms BIGINT,
    page_count INT,
    has_preview BOOLEAN NOT NULL DEFAULT FALSE,
    has_higher_quality BOOLEAN NOT NULL DEFAULT FALSE,
    is_attachment BOOLEAN NOT NULL DEFAULT FALSE,
    is_pinned BOOLEAN NOT NULL DEFAULT FALSE,
    pinned_order INT,
    -- Estilo visual da pasta: cor + até 3 figurinhas normalizadas
    folder_style JSONB NOT NULL DEFAULT '{}'::jsonb,
    -- Metadados técnicos extraídos automaticamente (EXIF, GPS, ffprobe, PDF)
    extracted_metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    -- Colunas customizadas da pasta chaveadas pelo UUID da property_definition
    custom_props JSONB NOT NULL DEFAULT '{}'::jsonb,
    version BIGINT NOT NULL DEFAULT 1,
    last_opened_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_nodes_parent_active
    ON nodes (parent_id, kind, name)
    WHERE deleted_at IS NULL;

CREATE INDEX idx_nodes_parent_previews
    ON nodes (parent_id, updated_at DESC)
    WHERE deleted_at IS NULL AND kind = 'file' AND blake3_hash IS NOT NULL AND has_preview = TRUE;

CREATE INDEX idx_nodes_blake3
    ON nodes (blake3_hash)
    WHERE blake3_hash IS NOT NULL;

CREATE INDEX idx_nodes_custom_props_gin
    ON nodes USING GIN (custom_props jsonb_path_ops);

CREATE INDEX idx_nodes_pinned
    ON nodes (pinned_order, updated_at DESC)
    WHERE is_pinned = TRUE AND deleted_at IS NULL;

CREATE INDEX idx_nodes_recent
    ON nodes (last_opened_at DESC)
    WHERE last_opened_at IS NOT NULL AND deleted_at IS NULL;

-- 3. Definições de Colunas/Propriedades Customizadas por Pasta (estilo Notion/SharePoint)
CREATE TABLE property_definitions (
    id UUID PRIMARY KEY,
    scope_node_id UUID REFERENCES nodes(id) ON DELETE CASCADE,
    inherit_to_subfolders BOOLEAN NOT NULL DEFAULT TRUE,
    name TEXT NOT NULL,
    prop_type TEXT NOT NULL CHECK (
        prop_type IN (
            'text', 'number', 'select', 'multi_select', 'checkbox',
            'date', 'url', 'rating', 'location', 'person', 'relation'
        )
    ),
    config JSONB NOT NULL DEFAULT '{}'::jsonb,
    sort_order INT NOT NULL DEFAULT 0,
    version BIGINT NOT NULL DEFAULT 1,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_prop_defs_scope ON property_definitions (scope_node_id, sort_order)
    WHERE deleted_at IS NULL;

-- 4. Pessoas em Fotos (manual na v1, pronto para reconhecimento facial/pgvector futuro)
CREATE TABLE people (
    id UUID PRIMARY KEY,
    name TEXT NOT NULL,
    avatar_node_id UUID REFERENCES nodes(id) ON DELETE SET NULL,
    face_box JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ
);

CREATE TABLE node_people (
    node_id UUID NOT NULL REFERENCES nodes(id) ON DELETE CASCADE,
    person_id UUID NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    source TEXT NOT NULL DEFAULT 'manual' CHECK (source IN ('manual', 'ai_suggested', 'ai_confirmed')),
    confidence REAL,
    bounding_box JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (node_id, person_id)
);

-- 5. Anotações (Notion em blocos + Cadernos à mão separados)
CREATE TABLE notes (
    id UUID PRIMARY KEY,
    parent_note_id UUID REFERENCES notes(id) ON DELETE SET NULL,
    kind TEXT NOT NULL DEFAULT 'notion' CHECK (kind IN ('notion', 'handwritten')),
    title TEXT NOT NULL DEFAULT '',
    icon TEXT,
    cover_node_id UUID REFERENCES nodes(id) ON DELETE SET NULL,
    plain_text TEXT NOT NULL DEFAULT '',
    search_tsv TSVECTOR GENERATED ALWAYS AS (
        to_tsvector('portuguese', coalesce(title, '') || ' ' || coalesce(plain_text, ''))
    ) STORED,
    is_pinned BOOLEAN NOT NULL DEFAULT FALSE,
    pinned_order INT,
    custom_props JSONB NOT NULL DEFAULT '{}'::jsonb,
    -- Reservado para evolução futura com CRDT (Loro/yrs)
    crdt_state BYTEA,
    version BIGINT NOT NULL DEFAULT 1,
    last_opened_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_notes_parent_active ON notes (parent_note_id, updated_at DESC) WHERE deleted_at IS NULL;
CREATE INDEX idx_notes_search_tsv ON notes USING GIN (search_tsv);

CREATE TABLE note_blocks (
    id UUID PRIMARY KEY,
    note_id UUID NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
    parent_block_id UUID REFERENCES note_blocks(id) ON DELETE CASCADE,
    -- Fractional indexing com jitter; tie-breaker determinístico pelo `id`
    sort_key TEXT NOT NULL,
    block_type TEXT NOT NULL,
    content JSONB NOT NULL DEFAULT '{}'::jsonb,
    version BIGINT NOT NULL DEFAULT 1,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_note_blocks_order ON note_blocks (note_id, sort_key, id) WHERE deleted_at IS NULL;

-- Páginas de cadernos à mão: traços salvos como blob binário compactado (stroke_node_id)
-- e preview WebP/PDF gerado pelo cliente (preview_node_id)
CREATE TABLE handwritten_pages (
    id UUID PRIMARY KEY,
    note_id UUID NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
    page_number INT NOT NULL,
    template TEXT NOT NULL DEFAULT 'blank' CHECK (template IN ('blank', 'ruled', 'dotted', 'grid')),
    stroke_node_id UUID REFERENCES nodes(id) ON DELETE SET NULL,
    preview_node_id UUID REFERENCES nodes(id) ON DELETE SET NULL,
    version BIGINT NOT NULL DEFAULT 1,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ,
    UNIQUE (note_id, page_number)
);

-- 6. Entretenimento (Animes/Mangás via Jikan/MAL + Filmes/Séries via TMDB)
CREATE TABLE media_entries (
    id UUID PRIMARY KEY,
    kind TEXT NOT NULL CHECK (kind IN ('anime', 'manga', 'movie', 'series', 'book', 'game')),
    provider TEXT NOT NULL DEFAULT 'manual' CHECK (provider IN ('mal', 'tmdb', 'anilist', 'manual')),
    external_id TEXT,
    title TEXT NOT NULL,
    original_title TEXT,
    synopsis TEXT NOT NULL DEFAULT '',
    release_status TEXT NOT NULL DEFAULT 'unknown',
    user_status TEXT NOT NULL DEFAULT 'plan_to_watch'
        CHECK (user_status IN ('watching', 'completed', 'plan_to_watch', 'on_hold', 'dropped')),
    rating REAL,
    total_seasons INT,
    total_episodes INT,
    total_chapters INT,
    total_volumes INT,
    current_season INT NOT NULL DEFAULT 1,
    current_progress INT NOT NULL DEFAULT 0,
    progress_unit TEXT NOT NULL DEFAULT 'ep' CHECK (progress_unit IN ('ep', 'cap', 'pag', 'min')),
    cover_rel_path TEXT,
    cover_thumbhash TEXT,
    is_pinned BOOLEAN NOT NULL DEFAULT FALSE,
    pinned_order INT,
    custom_props JSONB NOT NULL DEFAULT '{}'::jsonb,
    version BIGINT NOT NULL DEFAULT 1,
    last_opened_at TIMESTAMPTZ,
    last_synced_external_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ
);

CREATE UNIQUE INDEX idx_media_entries_external
    ON media_entries (kind, provider, external_id)
    WHERE external_id IS NOT NULL AND deleted_at IS NULL;

CREATE TABLE media_seasons (
    id UUID PRIMARY KEY,
    entry_id UUID NOT NULL REFERENCES media_entries(id) ON DELETE CASCADE,
    season_number INT NOT NULL,
    name TEXT NOT NULL,
    episode_count INT,
    external_id TEXT,
    UNIQUE (entry_id, season_number)
);

CREATE TABLE media_episodes (
    id UUID PRIMARY KEY,
    entry_id UUID NOT NULL REFERENCES media_entries(id) ON DELETE CASCADE,
    season_number INT NOT NULL DEFAULT 1,
    episode_number INT NOT NULL,
    title TEXT NOT NULL DEFAULT '',
    synopsis TEXT,
    aired_at DATE,
    is_filler BOOLEAN NOT NULL DEFAULT FALSE,
    is_recap BOOLEAN NOT NULL DEFAULT FALSE,
    watched BOOLEAN NOT NULL DEFAULT FALSE,
    watched_at TIMESTAMPTZ,
    version BIGINT NOT NULL DEFAULT 1,
    UNIQUE (entry_id, season_number, episode_number)
);

CREATE TABLE catalog_cache (
    cache_key TEXT PRIMARY KEY,
    provider TEXT NOT NULL,
    payload JSONB NOT NULL,
    expires_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 7. Grafo Global de Relações (Nota <-> Nota, Nota <-> Arquivo, Obra <-> Nota/Pasta)
CREATE TABLE entity_links (
    id UUID PRIMARY KEY,
    source_type TEXT NOT NULL,
    source_id UUID NOT NULL,
    target_type TEXT NOT NULL,
    target_id UUID NOT NULL,
    relation_type TEXT NOT NULL DEFAULT 'references',
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_entity_links_source ON entity_links (source_type, source_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_entity_links_target ON entity_links (target_type, target_id) WHERE deleted_at IS NULL;

-- 8. Histórico de Atividade por Dispositivo (Painel de Propriedades)
CREATE TABLE activity_events (
    id UUID PRIMARY KEY,
    entity_type TEXT NOT NULL,
    entity_id UUID NOT NULL,
    device_id UUID REFERENCES devices(id) ON DELETE SET NULL,
    device_name TEXT NOT NULL,
    action TEXT NOT NULL,
    details JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_activity_entity ON activity_events (entity_type, entity_id, created_at DESC);

-- 9. Motor de Sincronização Sem Perda de Eventos + Idempotência + Quarentena
-- Gravado sempre sob pg_advisory_xact_lock(hashtext('global_sync_seq')) no final da transação
CREATE TABLE sync_events (
    seq BIGSERIAL PRIMARY KEY,
    entity_type TEXT NOT NULL,
    entity_id UUID NOT NULL,
    action TEXT NOT NULL,
    schema_version INT NOT NULL DEFAULT 1,
    payload JSONB NOT NULL DEFAULT '{}'::jsonb,
    device_id UUID REFERENCES devices(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE applied_ops (
    op_id UUID PRIMARY KEY,
    device_id UUID REFERENCES devices(id) ON DELETE SET NULL,
    server_seq BIGINT REFERENCES sync_events(seq) ON DELETE SET NULL,
    status TEXT NOT NULL,
    applied_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE sync_quarantine (
    id UUID PRIMARY KEY,
    op_id UUID NOT NULL,
    device_id UUID REFERENCES devices(id) ON DELETE SET NULL,
    entity_type TEXT NOT NULL,
    entity_id UUID NOT NULL,
    schema_version INT NOT NULL,
    raw_op JSONB NOT NULL,
    error_reason TEXT NOT NULL,
    resolved_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 10. Fila de Jobs Assíncronos (Lease Pattern — sem segurar transação durante ffmpeg/IO)
CREATE TABLE media_jobs (
    id UUID PRIMARY KEY,
    job_type TEXT NOT NULL,
    payload JSONB NOT NULL DEFAULT '{}'::jsonb,
    status TEXT NOT NULL DEFAULT 'queued'
        CHECK (status IN ('queued', 'running', 'done', 'dead_letter')),
    priority INT NOT NULL DEFAULT 100,
    attempts INT NOT NULL DEFAULT 0,
    max_attempts INT NOT NULL DEFAULT 5,
    locked_until TIMESTAMPTZ,
    run_after TIMESTAMPTZ NOT NULL DEFAULT now(),
    last_error TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_media_jobs_ready
    ON media_jobs (priority ASC, run_after ASC, created_at ASC)
    WHERE status = 'queued';

CREATE INDEX idx_media_jobs_leases
    ON media_jobs (locked_until ASC)
    WHERE status = 'running';

-- 11. Releases dos Apps (Auto-Update com trava de op_schema_version)
CREATE TABLE app_releases (
    id UUID PRIMARY KEY,
    platform TEXT NOT NULL CHECK (platform IN ('windows', 'android', 'ios')),
    version TEXT NOT NULL,
    build_number INT NOT NULL,
    op_schema_version INT NOT NULL DEFAULT 1,
    min_compatible_version TEXT NOT NULL DEFAULT '0.1.0',
    changelog TEXT NOT NULL DEFAULT '',
    file_rel_path TEXT NOT NULL,
    sha256 TEXT NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (platform, version)
);
