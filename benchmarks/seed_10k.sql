-- Seed determinístico de 10.150 nós (pastas + arquivos) e 200 notas para benchmark realista
-- Pasta 100 itens:  11111111-1111-4111-8111-111111111100
-- Pasta 10k itens:  22222222-2222-4222-8222-222222222200

INSERT INTO nodes (id, parent_id, kind, name, processing_state)
VALUES
  ('11111111-1111-4111-8111-111111111100', NULL, 'folder', 'Bench_Pasta_100', 'ready'),
  ('22222222-2222-4222-8222-222222222200', NULL, 'folder', 'Bench_Pasta_10K', 'ready')
ON CONFLICT (id) DO NOTHING;

-- 10 subpastas + 90 arquivos na pasta de 100 itens
INSERT INTO nodes (id, parent_id, kind, name, mime_type, size_bytes, processing_state, custom_props)
SELECT
  gen_random_uuid(),
  '11111111-1111-4111-8111-111111111100',
  CASE WHEN g <= 10 THEN 'folder' ELSE 'file' END,
  CASE
    WHEN g <= 10 THEN 'Subpasta_' || lpad(g::text, 2, '0')
    WHEN g % 10 = 0 THEN 'Relatório_TCC_' || g || '.pdf'
    WHEN g % 5 = 0 THEN 'Análise_Física_Módulo_' || g || '.jpg'
    ELSE 'Documento_Projeto_' || lpad(g::text, 3, '0') || '.pdf'
  END,
  CASE WHEN g <= 10 THEN NULL ELSE 'application/pdf' END,
  CASE WHEN g <= 10 THEN 0 ELSE (g * 4096)::bigint END,
  'ready',
  CASE WHEN g % 3 = 0 THEN '{"plataforma":"mobile","categoria":"referencia"}'::jsonb ELSE '{"plataforma":"desktop"}'::jsonb END
FROM generate_series(1, 100) AS g;

-- 10.000 arquivos + 20 subpastas na pasta de 10k itens
INSERT INTO nodes (id, parent_id, kind, name, mime_type, size_bytes, processing_state, custom_props)
SELECT
  gen_random_uuid(),
  '22222222-2222-4222-8222-222222222200',
  CASE WHEN g <= 20 THEN 'folder' ELSE 'file' END,
  CASE
    WHEN g <= 20 THEN 'Coleção_Viagem_' || lpad(g::text, 2, '0')
    WHEN g % 500 = 0 THEN 'Relatório_Final_TCC_' || g || '.pdf'
    WHEN g % 333 = 0 THEN 'Análise_Física_Experimento_' || g || '.jpg'
    WHEN g % 250 = 0 THEN 'Viagem_Japão_Tóquio_' || g || '.jpg'
    WHEN g % 100 = 0 THEN 'Música_Trilha_Sonora_' || g || '.mp3'
    ELSE 'Arquivo_Acervo_' || lpad(g::text, 5, '0') || '.jpg'
  END,
  CASE
    WHEN g <= 20 THEN NULL
    WHEN g % 500 = 0 THEN 'application/pdf'
    WHEN g % 100 = 0 THEN 'audio/mpeg'
    ELSE 'image/jpeg'
  END,
  CASE WHEN g <= 20 THEN 0 ELSE (g * 1024)::bigint END,
  'ready',
  CASE
    WHEN g % 4 = 0 THEN '{"plataforma":"mobile","local":"Tóquio"}'::jsonb
    ELSE '{"plataforma":"desktop"}'::jsonb
  END
FROM generate_series(1, 10020) AS g;

-- 200 notas de teste com acentuação PT-BR
INSERT INTO notes (id, kind, title, plain_text)
SELECT
  gen_random_uuid(),
  'notion',
  CASE WHEN g % 10 = 0 THEN 'Relatório de Estudo Física ' || g ELSE 'Anotação de Arquitetura ' || g END,
  'Resumo técnico sobre sincronização offline-first, relatório do TCC, viagem ao Japão e análise de desempenho número ' || g
FROM generate_series(1, 200) AS g;

ANALYZE nodes;
ANALYZE notes;
ANALYZE search_documents;
