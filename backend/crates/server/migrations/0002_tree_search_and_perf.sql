-- =============================================================================
-- Migration 0002: Integridade da Árvore, Índices Index-Only, Busca Global PT-BR,
--                 Tuning de Autovacuum (PG 16 / 512 MB SSD) e Idempotência
-- =============================================================================

-- 1. Integridade da Árvore e Lixeira Recursiva (Adjacency List)
ALTER TABLE nodes
    ADD CONSTRAINT chk_nodes_no_self_parent CHECK (parent_id IS NULL OR parent_id <> id);

ALTER TABLE nodes
    ADD COLUMN IF NOT EXISTS deleted_by_ancestor_id UUID REFERENCES nodes(id) ON DELETE RESTRICT;

ALTER TABLE nodes DROP CONSTRAINT IF EXISTS nodes_parent_id_fkey;
ALTER TABLE nodes
    ADD CONSTRAINT nodes_parent_id_fkey FOREIGN KEY (parent_id) REFERENCES nodes(id) ON DELETE RESTRICT;

CREATE INDEX IF NOT EXISTS idx_nodes_trash_roots
    ON nodes (deleted_at DESC)
    WHERE deleted_at IS NOT NULL AND deleted_by_ancestor_id IS NULL;

CREATE INDEX IF NOT EXISTS idx_nodes_deleted_by_ancestor
    ON nodes (deleted_by_ancestor_id)
    WHERE deleted_by_ancestor_id IS NOT NULL;

-- 2. Índices Index-Only para `list_nodes` (elimina Sort + 10k heap fetches no LATERAL JOIN)
DROP INDEX IF EXISTS idx_nodes_parent_active;

CREATE INDEX idx_nodes_parent_sort_visible
    ON nodes (parent_id, kind DESC, name ASC, id ASC)
    WHERE deleted_at IS NULL AND is_attachment = FALSE;

CREATE INDEX idx_nodes_parent_sort_all
    ON nodes (parent_id, kind DESC, name ASC, id ASC)
    WHERE deleted_at IS NULL;

CREATE INDEX idx_nodes_parent_visible_count
    ON nodes (parent_id)
    WHERE deleted_at IS NULL AND is_attachment = FALSE;

DROP INDEX IF EXISTS idx_nodes_parent_previews;

CREATE INDEX idx_nodes_parent_previews_inc
    ON nodes (parent_id, updated_at DESC)
    INCLUDE (blake3_hash)
    WHERE deleted_at IS NULL AND kind = 'file' AND blake3_hash IS NOT NULL AND has_preview = TRUE;

-- 3. `custom_props` com `jsonb_ops` (suporta `@>` e operador `?` para is_set/ranges)
DROP INDEX IF EXISTS idx_nodes_custom_props_gin;
CREATE INDEX idx_nodes_custom_props_gin ON nodes USING GIN (custom_props jsonb_ops);

-- 4. Integridade em `handwritten_pages` e `sync_quarantine`
ALTER TABLE handwritten_pages DROP CONSTRAINT IF EXISTS handwritten_pages_note_id_page_number_key;
CREATE UNIQUE INDEX IF NOT EXISTS idx_handwritten_pages_active_unique
    ON handwritten_pages (note_id, page_number)
    WHERE deleted_at IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_sync_quarantine_op_id
    ON sync_quarantine (op_id);

CREATE INDEX IF NOT EXISTS idx_catalog_cache_expires_at
    ON catalog_cache (expires_at);

-- 5. Busca Global PT-BR (acentuação + trigramas em títulos/tags + prefixo 1-2 chars)
CREATE EXTENSION IF NOT EXISTS unaccent;
CREATE EXTENSION IF NOT EXISTS pg_trgm;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_ts_config WHERE cfgname = 'pt_unaccent') THEN
        CREATE TEXT SEARCH CONFIGURATION public.pt_unaccent (COPY = pg_catalog.portuguese);
        ALTER TEXT SEARCH CONFIGURATION public.pt_unaccent
            ALTER MAPPING FOR hword, hword_part, word
            WITH unaccent, portuguese_stem;
    END IF;
END $$;

CREATE OR REPLACE FUNCTION public.immutable_unaccent(text)
RETURNS text
LANGUAGE sql
IMMUTABLE PARALLEL SAFE STRICT
AS $$ SELECT public.unaccent('public.unaccent', $1) $$;

CREATE OR REPLACE FUNCTION public.normalize_search_text(text)
RETURNS text
LANGUAGE sql
IMMUTABLE PARALLEL SAFE STRICT
AS $$
    SELECT trim(regexp_replace(
        lower(public.immutable_unaccent($1)),
        '[_\-\./\\]+', ' ', 'g'
    ))
$$;

CREATE OR REPLACE FUNCTION public.extract_custom_props_text(props jsonb)
RETURNS text
LANGUAGE sql
IMMUTABLE PARALLEL SAFE STRICT
AS $$
    SELECT coalesce(
        string_agg(
            CASE
                WHEN jsonb_typeof(val) = 'string' THEN val #>> '{}'
                WHEN jsonb_typeof(val) = 'object' THEN coalesce(val->>'label', '') || ' ' || coalesce(val->>'city', '')
                ELSE ''
            END,
            ' '
        ),
        ''
    )
    FROM jsonb_each(props) AS kv(key, val)
$$;

-- Projeção unificada local (não sincronizada em sync_events; reconstruível a qualquer momento)
CREATE TABLE IF NOT EXISTS search_documents (
    entity_type TEXT NOT NULL CHECK (entity_type IN ('node', 'note', 'media_entry', 'person')),
    entity_id UUID NOT NULL,
    subtype TEXT NOT NULL,
    parent_id UUID,
    is_pinned BOOLEAN NOT NULL DEFAULT FALSE,
    title_raw TEXT NOT NULL,
    title_norm TEXT NOT NULL,
    tags_norm TEXT NOT NULL DEFAULT '',
    body_norm TEXT NOT NULL DEFAULT '',
    tsv TSVECTOR NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (entity_type, entity_id)
);

CREATE INDEX IF NOT EXISTS idx_search_docs_tsv
    ON search_documents USING GIN (tsv);

CREATE INDEX IF NOT EXISTS idx_search_docs_title_trgm
    ON search_documents USING GIN (title_norm gin_trgm_ops);

CREATE INDEX IF NOT EXISTS idx_search_docs_tags_trgm
    ON search_documents USING GIN (tags_norm gin_trgm_ops);

CREATE INDEX IF NOT EXISTS idx_search_docs_title_prefix
    ON search_documents (title_norm text_pattern_ops);

-- Helpers de atualização automática de `search_documents` via triggers leves
CREATE OR REPLACE FUNCTION public.build_search_tsv(t_norm text, g_norm text, b_norm text)
RETURNS tsvector
LANGUAGE sql
IMMUTABLE PARALLEL SAFE STRICT
AS $$
    SELECT
        setweight(to_tsvector('simple', t_norm), 'A')
        || setweight(to_tsvector('public.pt_unaccent', t_norm), 'A')
        || setweight(to_tsvector('public.pt_unaccent', g_norm), 'B')
        || setweight(to_tsvector('public.pt_unaccent', b_norm), 'C')
$$;

CREATE OR REPLACE FUNCTION public.trg_sync_search_node()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    t_norm text;
    g_norm text;
    b_norm text;
BEGIN
    IF TG_OP = 'DELETE' OR NEW.deleted_at IS NOT NULL OR NEW.is_attachment = TRUE THEN
        DELETE FROM search_documents WHERE entity_type = 'node' AND entity_id = COALESCE(NEW.id, OLD.id);
        RETURN COALESCE(NEW, OLD);
    END IF;

    t_norm := public.normalize_search_text(NEW.name);
    g_norm := public.normalize_search_text(
        coalesce(NEW.mime_type, '') || ' ' || public.extract_custom_props_text(NEW.custom_props)
    );
    b_norm := public.normalize_search_text(
        coalesce(NEW.extracted_metadata->>'camera', '') || ' ' || coalesce(NEW.extracted_metadata->>'location', '')
    );

    INSERT INTO search_documents (
        entity_type, entity_id, subtype, parent_id, is_pinned,
        title_raw, title_norm, tags_norm, body_norm, tsv, updated_at
    )
    VALUES (
        'node', NEW.id, NEW.kind, NEW.parent_id, NEW.is_pinned,
        NEW.name, t_norm, g_norm, b_norm,
        public.build_search_tsv(t_norm, g_norm, b_norm),
        NEW.updated_at
    )
    ON CONFLICT (entity_type, entity_id) DO UPDATE SET
        subtype = EXCLUDED.subtype,
        parent_id = EXCLUDED.parent_id,
        is_pinned = EXCLUDED.is_pinned,
        title_raw = EXCLUDED.title_raw,
        title_norm = EXCLUDED.title_norm,
        tags_norm = EXCLUDED.tags_norm,
        body_norm = EXCLUDED.body_norm,
        tsv = EXCLUDED.tsv,
        updated_at = EXCLUDED.updated_at;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_nodes_search_sync ON nodes;
CREATE TRIGGER trg_nodes_search_sync
    AFTER INSERT OR UPDATE OF name, parent_id, kind, mime_type, is_pinned, is_attachment, custom_props, extracted_metadata, deleted_at
    OR DELETE ON nodes
    FOR EACH ROW EXECUTE FUNCTION public.trg_sync_search_node();

CREATE OR REPLACE FUNCTION public.trg_sync_search_note()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    t_norm text;
    g_norm text;
    b_norm text;
BEGIN
    IF TG_OP = 'DELETE' OR NEW.deleted_at IS NOT NULL THEN
        DELETE FROM search_documents WHERE entity_type = 'note' AND entity_id = COALESCE(NEW.id, OLD.id);
        RETURN COALESCE(NEW, OLD);
    END IF;

    t_norm := public.normalize_search_text(NEW.title);
    g_norm := public.normalize_search_text(public.extract_custom_props_text(NEW.custom_props));
    b_norm := public.normalize_search_text(left(NEW.plain_text, 20000));

    INSERT INTO search_documents (
        entity_type, entity_id, subtype, parent_id, is_pinned,
        title_raw, title_norm, tags_norm, body_norm, tsv, updated_at
    )
    VALUES (
        'note', NEW.id, NEW.kind, NEW.parent_note_id, NEW.is_pinned,
        NEW.title, t_norm, g_norm, b_norm,
        public.build_search_tsv(t_norm, g_norm, b_norm),
        NEW.updated_at
    )
    ON CONFLICT (entity_type, entity_id) DO UPDATE SET
        subtype = EXCLUDED.subtype,
        parent_id = EXCLUDED.parent_id,
        is_pinned = EXCLUDED.is_pinned,
        title_raw = EXCLUDED.title_raw,
        title_norm = EXCLUDED.title_norm,
        tags_norm = EXCLUDED.tags_norm,
        body_norm = EXCLUDED.body_norm,
        tsv = EXCLUDED.tsv,
        updated_at = EXCLUDED.updated_at;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notes_search_sync ON notes;
CREATE TRIGGER trg_notes_search_sync
    AFTER INSERT OR UPDATE OF title, plain_text, parent_note_id, kind, is_pinned, custom_props, deleted_at
    OR DELETE ON notes
    FOR EACH ROW EXECUTE FUNCTION public.trg_sync_search_note();

CREATE OR REPLACE FUNCTION public.trg_sync_search_media_entry()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    t_norm text;
    g_norm text;
    b_norm text;
BEGIN
    IF TG_OP = 'DELETE' OR NEW.deleted_at IS NOT NULL THEN
        DELETE FROM search_documents WHERE entity_type = 'media_entry' AND entity_id = COALESCE(NEW.id, OLD.id);
        RETURN COALESCE(NEW, OLD);
    END IF;

    t_norm := public.normalize_search_text(NEW.title);
    g_norm := public.normalize_search_text(
        coalesce(NEW.original_title, '') || ' ' || NEW.kind || ' ' || NEW.user_status || ' ' || public.extract_custom_props_text(NEW.custom_props)
    );
    b_norm := public.normalize_search_text(left(NEW.synopsis, 8000));

    INSERT INTO search_documents (
        entity_type, entity_id, subtype, parent_id, is_pinned,
        title_raw, title_norm, tags_norm, body_norm, tsv, updated_at
    )
    VALUES (
        'media_entry', NEW.id, NEW.kind, NULL, NEW.is_pinned,
        NEW.title, t_norm, g_norm, b_norm,
        public.build_search_tsv(t_norm, g_norm, b_norm),
        NEW.updated_at
    )
    ON CONFLICT (entity_type, entity_id) DO UPDATE SET
        subtype = EXCLUDED.subtype,
        is_pinned = EXCLUDED.is_pinned,
        title_raw = EXCLUDED.title_raw,
        title_norm = EXCLUDED.title_norm,
        tags_norm = EXCLUDED.tags_norm,
        body_norm = EXCLUDED.body_norm,
        tsv = EXCLUDED.tsv,
        updated_at = EXCLUDED.updated_at;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_media_entries_search_sync ON media_entries;
CREATE TRIGGER trg_media_entries_search_sync
    AFTER INSERT OR UPDATE OF title, original_title, synopsis, kind, user_status, is_pinned, custom_props, deleted_at
    OR DELETE ON media_entries
    FOR EACH ROW EXECUTE FUNCTION public.trg_sync_search_media_entry();

-- Backfill de dados existentes caso a migration rode em base já populada
INSERT INTO search_documents (
    entity_type, entity_id, subtype, parent_id, is_pinned,
    title_raw, title_norm, tags_norm, body_norm, tsv, updated_at
)
SELECT
    'node', n.id, n.kind, n.parent_id, n.is_pinned,
    n.name,
    public.normalize_search_text(n.name),
    public.normalize_search_text(coalesce(n.mime_type, '') || ' ' || public.extract_custom_props_text(n.custom_props)),
    '',
    public.build_search_tsv(
        public.normalize_search_text(n.name),
        public.normalize_search_text(coalesce(n.mime_type, '') || ' ' || public.extract_custom_props_text(n.custom_props)),
        ''
    ),
    n.updated_at
FROM nodes n
WHERE n.deleted_at IS NULL AND n.is_attachment = FALSE
ON CONFLICT (entity_type, entity_id) DO NOTHING;

INSERT INTO search_documents (
    entity_type, entity_id, subtype, parent_id, is_pinned,
    title_raw, title_norm, tags_norm, body_norm, tsv, updated_at
)
SELECT
    'note', nt.id, nt.kind, nt.parent_note_id, nt.is_pinned,
    nt.title,
    public.normalize_search_text(nt.title),
    public.normalize_search_text(public.extract_custom_props_text(nt.custom_props)),
    public.normalize_search_text(left(nt.plain_text, 20000)),
    public.build_search_tsv(
        public.normalize_search_text(nt.title),
        public.normalize_search_text(public.extract_custom_props_text(nt.custom_props)),
        public.normalize_search_text(left(nt.plain_text, 20000))
    ),
    nt.updated_at
FROM notes nt
WHERE nt.deleted_at IS NULL
ON CONFLICT (entity_type, entity_id) DO NOTHING;

-- 6. Tuning de Autovacuum por tabela (PG 16 / 512 MB / SSD interno)
ALTER TABLE media_jobs SET (
    fillfactor = 80,
    autovacuum_vacuum_scale_factor = 0.02,
    autovacuum_vacuum_threshold = 25,
    autovacuum_analyze_scale_factor = 0.02,
    autovacuum_analyze_threshold = 25,
    autovacuum_vacuum_cost_delay = 2
);

ALTER TABLE sync_events SET (
    autovacuum_vacuum_insert_scale_factor = 0.05,
    autovacuum_vacuum_insert_threshold = 500,
    autovacuum_analyze_scale_factor = 0.05,
    autovacuum_analyze_threshold = 250
);

ALTER TABLE nodes SET (autovacuum_vacuum_scale_factor = 0.05);
ALTER TABLE notes SET (autovacuum_vacuum_scale_factor = 0.05);
ALTER TABLE catalog_cache SET (fillfactor = 80, autovacuum_vacuum_scale_factor = 0.05);
