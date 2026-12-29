-- =============================================================================
-- Migration 0004: Lombadas reais/IA (media_entries.spine_rel_path), Volumes
--                 individuais (media_volumes para coleções e mangás) e Índices
--                 de Paginação Bidirecional por Ponteiros na Estante Infinita
-- =============================================================================

-- 1. Suporte a lombadas cacheadas + origem da lombada + metadados físicos (BrasilAPI/Google Books)
ALTER TABLE media_entries
    ADD COLUMN IF NOT EXISTS spine_rel_path TEXT,
    ADD COLUMN IF NOT EXISTS spine_thumbhash TEXT,
    ADD COLUMN IF NOT EXISTS spine_source TEXT NOT NULL DEFAULT 'procedural'
        CHECK (spine_source IN ('procedural', 'web_reconstructed', 'cover_generated', 'manual')),
    ADD COLUMN IF NOT EXISTS anilist_id BIGINT,
    ADD COLUMN IF NOT EXISTS mangadex_id TEXT,
    ADD COLUMN IF NOT EXISTS physical_dimensions JSONB NOT NULL DEFAULT '{}'::jsonb;

-- 2. Volumes individuais para coleções de livros (Sherlock Holmes 1..5) e mangás (Berserk 1..42)
CREATE TABLE IF NOT EXISTS media_volumes (
    id UUID PRIMARY KEY,
    entry_id UUID NOT NULL REFERENCES media_entries(id) ON DELETE CASCADE,
    volume_number INT NOT NULL,
    title TEXT,
    isbn TEXT,
    total_pages INT,
    cover_rel_path TEXT,
    cover_thumbhash TEXT,
    spine_rel_path TEXT,
    spine_thumbhash TEXT,
    spine_source TEXT NOT NULL DEFAULT 'procedural'
        CHECK (spine_source IN ('procedural', 'web_reconstructed', 'cover_generated', 'manual')),
    is_owned BOOLEAN NOT NULL DEFAULT FALSE,
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    version BIGINT NOT NULL DEFAULT 1,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (entry_id, volume_number)
);

CREATE INDEX IF NOT EXISTS idx_media_volumes_entry
    ON media_volumes (entry_id, volume_number ASC);

-- 3. Índices de paginação bidirecional por ponteiros (Keyset Cursor) para Estantes Infinitas
--    Evita `OFFSET` lento e duplicação/salto de livros quando um item muda de status.
CREATE INDEX IF NOT EXISTS idx_media_entries_shelf_keyset
    ON media_entries (
        (CASE user_status
            WHEN 'watching' THEN 1
            WHEN 'plan_to_watch' THEN 2
            WHEN 'on_hold' THEN 3
            WHEN 'completed' THEN 4
            ELSE 5
        END),
        COALESCE(shelf_order, 2147483647) ASC,
        updated_at DESC,
        id ASC
    )
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_media_entries_kind_status_keyset
    ON media_entries (kind, user_status, COALESCE(shelf_order, 2147483647) ASC, updated_at DESC, id ASC)
    WHERE deleted_at IS NULL;
