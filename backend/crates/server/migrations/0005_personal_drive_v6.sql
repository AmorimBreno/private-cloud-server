-- =============================================================================
-- Migration 0005: PersonalDrive v0.6 — Anotações v2 (Cadernos, Fichários,
--                 Divisórias, Notas Rápidas, Lousas, PDFs, Bases estilo Notion),
--                 Calendário Unificado (Recorrência, Feriados, Viagens, Relações
--                 bidirecionais com Entretenimento) e Estante/Entretenimento v2
-- =============================================================================

-- 1. Pastas de Anotações (Cadernos, Fichários, Espirais e Divisórias)
CREATE TABLE IF NOT EXISTS note_folders (
    id UUID PRIMARY KEY,
    parent_id UUID REFERENCES note_folders(id) ON DELETE SET NULL,
    name TEXT NOT NULL,
    style TEXT NOT NULL DEFAULT 'caderno'
        CHECK (style IN ('caderno', 'fichario', 'espiral', 'divisoria')),
    color TEXT NOT NULL DEFAULT 'azul',
    cover_node_id UUID REFERENCES nodes(id) ON DELETE SET NULL,
    cover_url TEXT,
    show_label BOOLEAN NOT NULL DEFAULT TRUE,
    sort_order INT NOT NULL DEFAULT 0,
    version BIGINT NOT NULL DEFAULT 1,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT chk_note_folders_no_self_parent CHECK (parent_id IS NULL OR parent_id <> id)
);

CREATE INDEX IF NOT EXISTS idx_note_folders_active
    ON note_folders (parent_id, sort_order ASC, name ASC)
    WHERE deleted_at IS NULL;

-- 2. Bases de Dados / Tabelas estilo Notion (embutidas em Notas e projetadas no Calendário)
CREATE TABLE IF NOT EXISTS note_databases (
    id UUID PRIMARY KEY,
    owner_note_id UUID REFERENCES notes(id) ON DELETE SET NULL,
    name TEXT NOT NULL DEFAULT '',
    color TEXT NOT NULL DEFAULT 'azul',
    default_view TEXT NOT NULL DEFAULT 'tabela'
        CHECK (default_view IN ('tabela', 'galeria', 'quadro')),
    group_by_col TEXT,
    calendar_date_col TEXT,
    calendar_visible BOOLEAN NOT NULL DEFAULT TRUE,
    has_date_column BOOLEAN NOT NULL DEFAULT FALSE,
    columns JSONB NOT NULL DEFAULT '[]'::jsonb,
    filters JSONB NOT NULL DEFAULT '[]'::jsonb,
    sort_config JSONB,
    calculations JSONB NOT NULL DEFAULT '{}'::jsonb,
    row_order UUID[] NOT NULL DEFAULT ARRAY[]::UUID[],
    version BIGINT NOT NULL DEFAULT 1,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_note_databases_calendar
    ON note_databases (calendar_visible, name ASC)
    WHERE deleted_at IS NULL AND has_date_column = TRUE;

CREATE INDEX IF NOT EXISTS idx_note_databases_owner
    ON note_databases (owner_note_id)
    WHERE deleted_at IS NULL AND owner_note_id IS NOT NULL;

-- 3. Expansão de `notes`: Notas Rápidas, Cadernos/Divisórias, Linhas de Tabela,
--    Documento TipTap completo (`doc_json`) e Campos/Recorrência de Calendário
ALTER TABLE notes DROP CONSTRAINT IF EXISTS notes_kind_check;
ALTER TABLE notes
    ADD CONSTRAINT notes_kind_check
    CHECK (kind IN ('notion', 'quick', 'handwritten'));

ALTER TABLE notes
    ADD COLUMN IF NOT EXISTS folder_id UUID REFERENCES note_folders(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS database_id UUID REFERENCES note_databases(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS row_position INT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS color TEXT,
    ADD COLUMN IF NOT EXISTS doc_json JSONB,
    ADD COLUMN IF NOT EXISTS event_type TEXT,
    ADD COLUMN IF NOT EXISTS event_date_raw TEXT,
    ADD COLUMN IF NOT EXISTS event_start_date DATE,
    ADD COLUMN IF NOT EXISTS event_end_date DATE,
    ADD COLUMN IF NOT EXISTS event_start_min SMALLINT,
    ADD COLUMN IF NOT EXISTS event_end_min SMALLINT,
    ADD COLUMN IF NOT EXISTS event_fields JSONB NOT NULL DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS linked_media_entry_id UUID REFERENCES media_entries(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS recurrence JSONB,
    ADD COLUMN IF NOT EXISTS is_completed BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS completed_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS prev_media_status TEXT;

-- Índices cirúrgicos para listagens de Anotações e consultas O(log N) do Calendário
CREATE INDEX IF NOT EXISTS idx_notes_folder_active
    ON notes (folder_id, updated_at DESC)
    WHERE deleted_at IS NULL AND database_id IS NULL;

CREATE INDEX IF NOT EXISTS idx_notes_quick_active
    ON notes (updated_at DESC)
    WHERE deleted_at IS NULL AND kind = 'quick';

CREATE INDEX IF NOT EXISTS idx_notes_database_rows
    ON notes (database_id, row_position ASC, created_at ASC)
    WHERE deleted_at IS NULL AND database_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_notes_calendar_range
    ON notes (database_id, event_start_date, COALESCE(event_end_date, event_start_date))
    WHERE deleted_at IS NULL AND database_id IS NOT NULL AND event_start_date IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_notes_calendar_recurring
    ON notes (database_id, event_start_date)
    WHERE deleted_at IS NULL AND database_id IS NOT NULL AND (recurrence IS NOT NULL OR event_type = 'aniversario');

CREATE INDEX IF NOT EXISTS idx_notes_calendar_pending
    ON notes (event_start_date DESC)
    WHERE deleted_at IS NULL
      AND database_id IS NOT NULL
      AND is_completed = FALSE
      AND event_type IN ('conta', 'lembrete', 'prazo', 'compras', 'encomenda');

CREATE INDEX IF NOT EXISTS idx_notes_linked_media
    ON notes (linked_media_entry_id)
    WHERE deleted_at IS NULL AND linked_media_entry_id IS NOT NULL;

-- 4. Preferências sincronizadas dos calendários virtuais ("Entretenimento" e "Feriados")
CREATE TABLE IF NOT EXISTS calendar_settings (
    calendar_key TEXT PRIMARY KEY,
    enabled BOOLEAN NOT NULL DEFAULT TRUE,
    color TEXT NOT NULL DEFAULT 'coral',
    version BIGINT NOT NULL DEFAULT 1,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO calendar_settings (calendar_key, enabled, color)
VALUES
    ('ent', TRUE, 'coral'),
    ('fer', TRUE, 'grafite')
ON CONFLICT (calendar_key) DO NOTHING;

-- 5. Expansão de `media_entries` (Entretenimento v2: sugestões/descobrir, data de término,
--    marcadores por volume, proporções 3D da lombada e camadas de parallax do Hero)
ALTER TABLE media_entries DROP CONSTRAINT IF EXISTS media_entries_user_status_check;
ALTER TABLE media_entries
    ADD CONSTRAINT media_entries_user_status_check
    CHECK (user_status IN ('watching', 'completed', 'plan_to_watch', 'on_hold', 'dropped', 'suggestion'));

ALTER TABLE media_entries
    ADD COLUMN IF NOT EXISTS finished_at DATE,
    ADD COLUMN IF NOT EXISTS volume_bookmarks JSONB NOT NULL DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS spine_height_ratio REAL,
    ADD COLUMN IF NOT EXISTS spine_thickness JSONB,
    ADD COLUMN IF NOT EXISTS volume_colors TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
    ADD COLUMN IF NOT EXISTS backdrop_layers JSONB NOT NULL DEFAULT '{}'::jsonb;

CREATE INDEX IF NOT EXISTS idx_media_entries_calendar_releases
    ON media_entries (next_release_at ASC)
    WHERE deleted_at IS NULL AND next_release_at IS NOT NULL AND user_status <> 'dropped';

-- 6. Busca Global PT-BR expandida: Notas + Eventos do Calendário + Pastas de Notas + Bases Notion
ALTER TABLE search_documents DROP CONSTRAINT IF EXISTS search_documents_entity_type_check;
ALTER TABLE search_documents
    ADD CONSTRAINT search_documents_entity_type_check
    CHECK (entity_type IN ('node', 'note', 'media_entry', 'person', 'note_folder', 'note_database'));

CREATE OR REPLACE FUNCTION public.extract_event_fields_text(ev jsonb)
RETURNS text
LANGUAGE sql
IMMUTABLE PARALLEL SAFE STRICT
AS $$
    SELECT coalesce(
        string_agg(
            CASE
                WHEN jsonb_typeof(val) = 'string' THEN val #>> '{}'
                WHEN jsonb_typeof(val) = 'array' THEN (
                    SELECT coalesce(string_agg(elem, ' '), '')
                    FROM jsonb_array_elements_text(val) AS elem
                )
                ELSE ''
            END,
            ' '
        ),
        ''
    )
    FROM jsonb_each(ev) AS kv(key, val)
$$;

CREATE OR REPLACE FUNCTION public.trg_sync_search_note()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    t_norm text;
    g_norm text;
    b_norm text;
    p_meta jsonb;
    eff_title text;
BEGIN
    IF TG_OP = 'DELETE' OR NEW.deleted_at IS NOT NULL THEN
        DELETE FROM search_documents WHERE entity_type = 'note' AND entity_id = COALESCE(NEW.id, OLD.id);
        RETURN COALESCE(NEW, OLD);
    END IF;

    eff_title := CASE
        WHEN length(trim(coalesce(NEW.title, ''))) > 0 THEN NEW.title
        ELSE left(trim(coalesce(NEW.plain_text, '')), 64)
    END;

    t_norm := public.normalize_search_text(eff_title);
    g_norm := public.normalize_search_text(
        coalesce(NEW.event_type, '') || ' '
        || public.extract_custom_props_text(NEW.custom_props) || ' '
        || public.extract_event_fields_text(NEW.event_fields)
    );
    b_norm := public.normalize_search_text(left(NEW.plain_text, 20000));
    p_meta := jsonb_strip_nulls(jsonb_build_object(
        'icon', NEW.icon,
        'cover_node_id', NEW.cover_node_id,
        'folder_id', NEW.folder_id,
        'database_id', NEW.database_id,
        'color', NEW.color,
        'event_type', NEW.event_type,
        'event_date_raw', NEW.event_date_raw,
        'is_completed', CASE WHEN NEW.database_id IS NOT NULL THEN NEW.is_completed ELSE NULL END
    ));

    INSERT INTO search_documents (
        entity_type, entity_id, subtype, parent_id, is_pinned,
        title_raw, title_norm, tags_norm, body_norm, tsv,
        thumbhash, preview_meta, updated_at
    )
    VALUES (
        'note', NEW.id, COALESCE(NEW.event_type, NEW.kind), COALESCE(NEW.folder_id, NEW.parent_note_id), NEW.is_pinned,
        eff_title, t_norm, g_norm, b_norm,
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
    AFTER INSERT OR UPDATE OF title, plain_text, parent_note_id, folder_id, database_id, kind, color, icon, cover_node_id, is_pinned, custom_props, event_type, event_date_raw, event_fields, is_completed, deleted_at
    OR DELETE ON notes
    FOR EACH ROW EXECUTE FUNCTION public.trg_sync_search_note();

CREATE OR REPLACE FUNCTION public.trg_sync_search_note_folder()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    t_norm text;
BEGIN
    IF TG_OP = 'DELETE' OR NEW.deleted_at IS NOT NULL THEN
        DELETE FROM search_documents WHERE entity_type = 'note_folder' AND entity_id = COALESCE(NEW.id, OLD.id);
        RETURN COALESCE(NEW, OLD);
    END IF;

    t_norm := public.normalize_search_text(NEW.name);
    INSERT INTO search_documents (
        entity_type, entity_id, subtype, parent_id, is_pinned,
        title_raw, title_norm, tags_norm, body_norm, tsv,
        thumbhash, preview_meta, updated_at
    )
    VALUES (
        'note_folder', NEW.id, NEW.style, NEW.parent_id, FALSE,
        NEW.name, t_norm, public.normalize_search_text(NEW.style || ' ' || NEW.color), '',
        public.build_search_tsv(t_norm, NEW.style, ''),
        NULL,
        jsonb_strip_nulls(jsonb_build_object('style', NEW.style, 'color', NEW.color, 'cover_node_id', NEW.cover_node_id)),
        NEW.updated_at
    )
    ON CONFLICT (entity_type, entity_id) DO UPDATE SET
        subtype = EXCLUDED.subtype,
        parent_id = EXCLUDED.parent_id,
        title_raw = EXCLUDED.title_raw,
        title_norm = EXCLUDED.title_norm,
        tags_norm = EXCLUDED.tags_norm,
        tsv = EXCLUDED.tsv,
        preview_meta = EXCLUDED.preview_meta,
        updated_at = EXCLUDED.updated_at;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_note_folders_search_sync ON note_folders;
CREATE TRIGGER trg_note_folders_search_sync
    AFTER INSERT OR UPDATE OF name, style, color, parent_id, cover_node_id, deleted_at
    OR DELETE ON note_folders
    FOR EACH ROW EXECUTE FUNCTION public.trg_sync_search_note_folder();

CREATE OR REPLACE FUNCTION public.trg_sync_search_note_database()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    t_norm text;
BEGIN
    IF TG_OP = 'DELETE' OR NEW.deleted_at IS NOT NULL THEN
        DELETE FROM search_documents WHERE entity_type = 'note_database' AND entity_id = COALESCE(NEW.id, OLD.id);
        RETURN COALESCE(NEW, OLD);
    END IF;

    t_norm := public.normalize_search_text(NEW.name);
    INSERT INTO search_documents (
        entity_type, entity_id, subtype, parent_id, is_pinned,
        title_raw, title_norm, tags_norm, body_norm, tsv,
        thumbhash, preview_meta, updated_at
    )
    VALUES (
        'note_database', NEW.id, NEW.default_view, NEW.owner_note_id, FALSE,
        NEW.name, t_norm, CASE WHEN NEW.has_date_column THEN 'tabela calendario' ELSE 'tabela' END, '',
        public.build_search_tsv(t_norm, CASE WHEN NEW.has_date_column THEN 'tabela calendario' ELSE 'tabela' END, ''),
        NULL,
        jsonb_strip_nulls(jsonb_build_object('color', NEW.color, 'has_date_column', NEW.has_date_column, 'default_view', NEW.default_view)),
        NEW.updated_at
    )
    ON CONFLICT (entity_type, entity_id) DO UPDATE SET
        subtype = EXCLUDED.subtype,
        parent_id = EXCLUDED.parent_id,
        title_raw = EXCLUDED.title_raw,
        title_norm = EXCLUDED.title_norm,
        tags_norm = EXCLUDED.tags_norm,
        tsv = EXCLUDED.tsv,
        preview_meta = EXCLUDED.preview_meta,
        updated_at = EXCLUDED.updated_at;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_note_databases_search_sync ON note_databases;
CREATE TRIGGER trg_note_databases_search_sync
    AFTER INSERT OR UPDATE OF name, default_view, color, has_date_column, owner_note_id, deleted_at
    OR DELETE ON note_databases
    FOR EACH ROW EXECUTE FUNCTION public.trg_sync_search_note_database();

-- 7. Tuning de autovacuum para novas tabelas quentes
ALTER TABLE note_folders SET (autovacuum_vacuum_scale_factor = 0.05);
ALTER TABLE note_databases SET (autovacuum_vacuum_scale_factor = 0.05);
