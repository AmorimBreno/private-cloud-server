-- =============================================================================
-- Migration 0003: Suporte completo às telas v2 do App (Drive, Galeria, EXIF/GPS,
--                 Estante de Livros/Mangás, Assistir/Calendário/Recomendações,
--                 Widget de Armazenamento, Sidebar Unificada e Menções @)
-- =============================================================================

-- 1. Drive: tamanho da versão reduzida, EXIF/GPS, local legível e origem do dispositivo
ALTER TABLE nodes
    ADD COLUMN IF NOT EXISTS preview_size_bytes BIGINT,
    ADD COLUMN IF NOT EXISTS thumb_size_bytes BIGINT,
    ADD COLUMN IF NOT EXISTS taken_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS gps_lat DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS gps_lng DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS location_name TEXT,
    ADD COLUMN IF NOT EXISTS created_by_device_id UUID REFERENCES devices(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS created_by_device_name TEXT;

CREATE INDEX IF NOT EXISTS idx_nodes_parent_gallery
    ON nodes (parent_id, COALESCE(taken_at, created_at) DESC, id ASC)
    WHERE deleted_at IS NULL AND is_attachment = FALSE AND kind = 'file'
      AND (mime_type LIKE 'image/%' OR mime_type LIKE 'video/%');

CREATE INDEX IF NOT EXISTS idx_nodes_recent_files_home
    ON nodes (updated_at DESC)
    WHERE deleted_at IS NULL AND is_attachment = FALSE AND kind = 'file';

-- 2. Anotações: índices para Fixados e Recentes na sidebar unificada
CREATE INDEX IF NOT EXISTS idx_notes_pinned
    ON notes (pinned_order, updated_at DESC)
    WHERE is_pinned = TRUE AND deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_notes_recent
    ON notes (last_opened_at DESC)
    WHERE last_opened_at IS NOT NULL AND deleted_at IS NULL;

-- 3. Entretenimento: Livros (Open Library / Google Books), Volume+Página,
--    Lombadas 3D, Backdrop, Nota Externa, Onde Assistir, Elenco, Parecidos e Calendário
ALTER TABLE media_entries DROP CONSTRAINT IF EXISTS media_entries_provider_check;
ALTER TABLE media_entries
    ADD CONSTRAINT media_entries_provider_check
    CHECK (provider IN ('mal', 'tmdb', 'anilist', 'openlibrary', 'google_books', 'manual'));

ALTER TABLE media_entries
    ADD COLUMN IF NOT EXISTS release_year INT,
    ADD COLUMN IF NOT EXISTS external_rating REAL,
    ADD COLUMN IF NOT EXISTS genres TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
    ADD COLUMN IF NOT EXISTS authors TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
    ADD COLUMN IF NOT EXISTS studio TEXT,
    ADD COLUMN IF NOT EXISTS publisher TEXT,
    ADD COLUMN IF NOT EXISTS isbn TEXT,
    ADD COLUMN IF NOT EXISTS total_pages INT,
    ADD COLUMN IF NOT EXISTS current_volume INT NOT NULL DEFAULT 1,
    ADD COLUMN IF NOT EXISTS current_page INT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS episode_runtime_min INT,
    ADD COLUMN IF NOT EXISTS backdrop_rel_path TEXT,
    ADD COLUMN IF NOT EXISTS backdrop_thumbhash TEXT,
    ADD COLUMN IF NOT EXISTS spine_style JSONB NOT NULL DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS watch_providers JSONB NOT NULL DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS cast_members JSONB NOT NULL DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS similar_items JSONB NOT NULL DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS notify_releases BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS next_release_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS next_release_label TEXT,
    ADD COLUMN IF NOT EXISTS shelf_order INT;

CREATE INDEX IF NOT EXISTS idx_media_entries_upcoming
    ON media_entries (next_release_at ASC)
    WHERE deleted_at IS NULL AND next_release_at IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_media_entries_pinned
    ON media_entries (pinned_order, updated_at DESC)
    WHERE is_pinned = TRUE AND deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_media_entries_recent
    ON media_entries (last_opened_at DESC)
    WHERE last_opened_at IS NOT NULL AND deleted_at IS NULL;

-- Duração por episódio para cálculo exato de tempo restante (ex.: "faltam 2 · 48 min")
ALTER TABLE media_episodes
    ADD COLUMN IF NOT EXISTS runtime_min INT;

CREATE INDEX IF NOT EXISTS idx_media_episodes_aired
    ON media_episodes (entry_id, aired_at ASC)
    WHERE aired_at IS NOT NULL;

-- 4. Enfeites decorativos da Estante (relógio, gatinho, planta — sincronizáveis entre dispositivos)
CREATE TABLE IF NOT EXISTS shelf_decorations (
    id UUID PRIMARY KEY,
    shelf_group TEXT NOT NULL DEFAULT 'reading',
    decoration_key TEXT NOT NULL,
    position_index INT NOT NULL DEFAULT 0,
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    version BIGINT NOT NULL DEFAULT 1,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_shelf_decorations_group
    ON shelf_decorations (shelf_group, position_index ASC)
    WHERE deleted_at IS NULL;

-- 5. Recomendações dispensadas ("X" na seção "Para você" — sincronizado entre dispositivos)
CREATE TABLE IF NOT EXISTS dismissed_recommendations (
    id UUID PRIMARY KEY,
    provider TEXT NOT NULL,
    kind TEXT NOT NULL,
    external_id TEXT NOT NULL,
    dismissed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (provider, kind, external_id)
);

-- 6. Busca global & Menções @ em Anotações: metadados visuais leves em `search_documents`
--    (evita N+1 no autocomplete de `@` para imagens, documentos, notas e obras)
ALTER TABLE search_documents
    ADD COLUMN IF NOT EXISTS thumbhash TEXT,
    ADD COLUMN IF NOT EXISTS preview_meta JSONB NOT NULL DEFAULT '{}'::jsonb;

CREATE OR REPLACE FUNCTION public.trg_sync_search_node()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    t_norm text;
    g_norm text;
    b_norm text;
    p_meta jsonb;
BEGIN
    IF TG_OP = 'DELETE' OR NEW.deleted_at IS NOT NULL OR NEW.is_attachment = TRUE THEN
        DELETE FROM search_documents WHERE entity_type = 'node' AND entity_id = COALESCE(NEW.id, OLD.id);
        RETURN COALESCE(NEW, OLD);
    END IF;

    t_norm := public.normalize_search_text(NEW.name);
    g_norm := public.normalize_search_text(
        coalesce(NEW.mime_type, '') || ' ' || coalesce(NEW.location_name, '') || ' ' || public.extract_custom_props_text(NEW.custom_props)
    );
    b_norm := public.normalize_search_text(
        coalesce(NEW.extracted_metadata->>'camera', '') || ' ' || coalesce(NEW.extracted_metadata->>'location', '')
    );
    p_meta := jsonb_strip_nulls(jsonb_build_object(
        'mime_type', NEW.mime_type,
        'blake3_hash', NEW.blake3_hash,
        'has_preview', NEW.has_preview,
        'size_bytes', NEW.size_bytes,
        'location_name', NEW.location_name
    ));

    INSERT INTO search_documents (
        entity_type, entity_id, subtype, parent_id, is_pinned,
        title_raw, title_norm, tags_norm, body_norm, tsv,
        thumbhash, preview_meta, updated_at
    )
    VALUES (
        'node', NEW.id, NEW.kind, NEW.parent_id, NEW.is_pinned,
        NEW.name, t_norm, g_norm, b_norm,
        public.build_search_tsv(t_norm, g_norm, b_norm),
        NEW.thumbhash, p_meta, NEW.updated_at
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
        thumbhash = EXCLUDED.thumbhash,
        preview_meta = EXCLUDED.preview_meta,
        updated_at = EXCLUDED.updated_at;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_nodes_search_sync ON nodes;
CREATE TRIGGER trg_nodes_search_sync
    AFTER INSERT OR UPDATE OF name, parent_id, kind, mime_type, blake3_hash, thumbhash, has_preview, size_bytes, location_name, is_pinned, is_attachment, custom_props, extracted_metadata, deleted_at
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
    p_meta jsonb;
BEGIN
    IF TG_OP = 'DELETE' OR NEW.deleted_at IS NOT NULL THEN
        DELETE FROM search_documents WHERE entity_type = 'note' AND entity_id = COALESCE(NEW.id, OLD.id);
        RETURN COALESCE(NEW, OLD);
    END IF;

    t_norm := public.normalize_search_text(NEW.title);
    g_norm := public.normalize_search_text(public.extract_custom_props_text(NEW.custom_props));
    b_norm := public.normalize_search_text(left(NEW.plain_text, 20000));
    p_meta := jsonb_strip_nulls(jsonb_build_object(
        'icon', NEW.icon,
        'cover_node_id', NEW.cover_node_id
    ));

    INSERT INTO search_documents (
        entity_type, entity_id, subtype, parent_id, is_pinned,
        title_raw, title_norm, tags_norm, body_norm, tsv,
        thumbhash, preview_meta, updated_at
    )
    VALUES (
        'note', NEW.id, NEW.kind, NEW.parent_note_id, NEW.is_pinned,
        NEW.title, t_norm, g_norm, b_norm,
        public.build_search_tsv(t_norm, g_norm, b_norm),
        NULL, p_meta, NEW.updated_at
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
        preview_meta = EXCLUDED.preview_meta,
        updated_at = EXCLUDED.updated_at;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notes_search_sync ON notes;
CREATE TRIGGER trg_notes_search_sync
    AFTER INSERT OR UPDATE OF title, plain_text, parent_note_id, kind, icon, cover_node_id, is_pinned, custom_props, deleted_at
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
    p_meta jsonb;
BEGIN
    IF TG_OP = 'DELETE' OR NEW.deleted_at IS NOT NULL THEN
        DELETE FROM search_documents WHERE entity_type = 'media_entry' AND entity_id = COALESCE(NEW.id, OLD.id);
        RETURN COALESCE(NEW, OLD);
    END IF;

    t_norm := public.normalize_search_text(NEW.title);
    g_norm := public.normalize_search_text(
        coalesce(NEW.original_title, '') || ' '
        || NEW.kind || ' '
        || NEW.user_status || ' '
        || array_to_string(NEW.authors, ' ') || ' '
        || coalesce(NEW.studio, '') || ' '
        || array_to_string(NEW.genres, ' ') || ' '
        || public.extract_custom_props_text(NEW.custom_props)
    );
    b_norm := public.normalize_search_text(left(NEW.synopsis, 8000));
    p_meta := jsonb_strip_nulls(jsonb_build_object(
        'user_status', NEW.user_status,
        'release_year', NEW.release_year,
        'cover_rel_path', NEW.cover_rel_path,
        'current_season', NEW.current_season,
        'current_progress', NEW.current_progress,
        'current_volume', NEW.current_volume,
        'current_page', NEW.current_page,
        'progress_unit', NEW.progress_unit
    ));

    INSERT INTO search_documents (
        entity_type, entity_id, subtype, parent_id, is_pinned,
        title_raw, title_norm, tags_norm, body_norm, tsv,
        thumbhash, preview_meta, updated_at
    )
    VALUES (
        'media_entry', NEW.id, NEW.kind, NULL, NEW.is_pinned,
        NEW.title, t_norm, g_norm, b_norm,
        public.build_search_tsv(t_norm, g_norm, b_norm),
        NEW.cover_thumbhash, p_meta, NEW.updated_at
    )
    ON CONFLICT (entity_type, entity_id) DO UPDATE SET
        subtype = EXCLUDED.subtype,
        is_pinned = EXCLUDED.is_pinned,
        title_raw = EXCLUDED.title_raw,
        title_norm = EXCLUDED.title_norm,
        tags_norm = EXCLUDED.tags_norm,
        body_norm = EXCLUDED.body_norm,
        tsv = EXCLUDED.tsv,
        thumbhash = EXCLUDED.thumbhash,
        preview_meta = EXCLUDED.preview_meta,
        updated_at = EXCLUDED.updated_at;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_media_entries_search_sync ON media_entries;
CREATE TRIGGER trg_media_entries_search_sync
    AFTER INSERT OR UPDATE OF title, original_title, synopsis, kind, user_status, authors, studio, genres, release_year, cover_rel_path, cover_thumbhash, current_season, current_progress, current_volume, current_page, progress_unit, is_pinned, custom_props, deleted_at
    OR DELETE ON media_entries
    FOR EACH ROW EXECUTE FUNCTION public.trg_sync_search_media_entry();
