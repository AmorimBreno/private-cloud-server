# Arquitetura de Paginação por Ponteiros — Estantes Infinitas (Livros, Mangás & Assistir)

Pesquisa técnica e especificação do contrato implementado no servidor (`Migration 0004` + `0005` + [shelf.rs](file:///c:/Users/breno/Projects/cloud_storage/backend/crates/server/src/routes/shelf.rs)) para suportar **estantes com início fixo (`Estante 1`) e crescimento infinito (`Estante final`)** (tanto na **Vista Prateleiras vertical** quanto na **Estante 3D horizontal de lombadas com mini-mapa inferior** `Terminados | Lendo | Na fila`).

---

## 1. Por que `LIMIT / OFFSET` tradicional falha em estantes infinitas

| Critério | `LIMIT / OFFSET` | Keyset Unidirecional (`after`) | **Nossa Arquitetura: Manifesto de Ponteiros + Janela Bidirecional** |
| :--- | :---: | :---: | :---: |
| **Custo no PostgreSQL na prateleira 500** | ❌ `O(N)` (lê e descarta todas as linhas anteriores) | ✅ `O(1)` no B-Tree | ✅ **`O(1)` no B-Tree (`idx_media_entries_shelf_keyset`)** |
| **Estabilidade quando um livro muda de status** (`Lendo → Terminados`) | ❌ Pula ou duplica livros na borda da página | ✅ Zero duplicação | ✅ **Zero duplicação (tupla imutável de ordenação)** |
| **Scroll infinito para frente E para trás** | ⚠️ Frágil sob mutação | ❌ Só vai para frente | ✅ **`after` (frente) + `before` (trás)** |
| **Pedir "prateleira X até prateleira Y" via ponteiros** | ⚠️ Depende de offset frágil | ❌ Impossível pular | ✅ **`shelf_start..shelf_end` e `start_id..end_id`** |
| **Salto instantâneo no Mini-Mapa (`Terminados \| Lendo \| Na fila`)** | ❌ Precisa baixar tudo até lá | ❌ Impossível | ✅ **`around_id=<uuid>` (janela centrada em `O(1)`)** |
| **Memória RAM no celular (5.000 livros)** | ❌ Carrega payloads completos | ⚠️ Cresce sem poda | ✅ **Virtualização por janela deslizante + descarte de texturas** |

---

## 2. Como Funciona a Estratégia em 2 Camadas (Ponteiros → Janela Hidratada)

```mermaid
flowchart LR
    A["1. GET /shelf/pointers (~40 B/livro)"] --> B["Mini-Mapa Inferior + Mapa de Prateleiras 1..Estante final"]
    B --> C{"Ação do Usuário"}
    C -->|"Abrir prateleiras 1..3"| D["GET /shelf/window?shelf_start=1&shelf_end=3&per_shelf=6"]
    C -->|"Pedir livro A até livro B"| E["GET /shelf/window?start_id=A&end_id=B"]
    C -->|"Scroll infinito para frente"| F["GET /shelf/window?after=end_cursor&limit=24"]
    C -->|"Voltar após salto no meio"| G["GET /shelf/window?before=start_cursor&limit=24"]
    C -->|"Clique no Mini-Mapa (livro X)"| H["GET /shelf/window?around_id=X&limit=24"]
    D & E & F & G & H --> I["Retorna: items + volumes_by_entry + decorations + start_cursor/end_cursor + first_shelf=1"]
    I --> J["Flutter hidrata apenas WebPs visíveis (+/- 2 prateleiras de overscan)"]
```

### Camada 1 — Manifesto Ultraleve de Ponteiros (`GET /api/v1/entertainment/shelf/pointers`)
- Em vez de baixar metadados completos (sinopses, elenco, parecidos, volumes) de toda a biblioteca, o cliente busca **1 único manifesto ultraleve** (~40 bytes por obra; **1.000 livros = ~12 KB em gzip**):
  ```json
  {
    "total_items": 420,
    "per_shelf": 6,
    "total_shelves": 70,
    "first_shelf": 1,
    "last_shelf": 70,
    "status_counts": { "watching": 12, "plan_to_watch": 88, "on_hold": 5, "completed": 315, "dropped": 0 },
    "pointers": [
      {
        "id": "0195...",
        "kind": "book",
        "user_status": "watching",
        "spine_color": "#6E1818",
        "total_pages": 432,
        "has_spine_image": true,
        "position_index": 0,
        "shelf_index": 1,
        "cursor": "eyJzdGF0dXNfcmFuayI6MSwi..."
      }
    ]
  }
  ```
- **O que isso destrava instantaneamente:**
  1. Desenha o **mini-mapa inferior da Estante 3D** (`Terminados | Lendo | Na fila`) com a cor real de cada lombada sem baixar imagens nem textos.
  2. Trata a estante como **unidirecionalmente infinita com começo fixo** (`first_shelf = 1` até `last_shelf = total_shelves`): na **Estante 1**, `has_prev` é sempre `false`, e valores `<= 0` sofrem clamp defensivo para `1`.

### Camada 2 — Hidratação de Janela por Ponteiros (`GET /api/v1/entertainment/shelf/window`)
Todos os modos compartilham a **mesma ordenação determinística** respaldada pelo índice B-Tree composto `idx_media_entries_shelf_keyset` `(status_rank ASC, COALESCE(shelf_order, INT_MAX) ASC, updated_at DESC, id ASC)`:

1. **Intervalo exato de prateleiras (1-based: Estante 1 → Estante final):**
   ```http
   GET /api/v1/entertainment/shelf/window?group=shelf&shelf_start=1&shelf_end=3&per_shelf=6
   ```
   Resolve o ponteiro âncora da prateleira `1` via Index-Only Scan e carrega em bloco até a prateleira `3` (trava de segurança de máx. 20 prateleiras por requisição).
2. **Intervalo explícito entre dois ponteiros (`start_id` até `end_id`):**
   ```http
   GET /api/v1/entertainment/shelf/window?group=shelf&start_id=<uuid_inicio>&end_id=<uuid_fim>
   ```
   Carrega exatamente todos os livros e volumes entre os dois ponteiros selecionados no manifesto.
3. **Scroll infinito para frente (e retorno após salto no meio):**
   - Para frente (crescimento infinito): `GET /api/v1/entertainment/shelf/window?group=shelf&after=<end_cursor>&limit=24`
   - Retorno em direção à **Estante 1** (quando o usuário saltou para a Estante 20 via mini-mapa): `GET /api/v1/entertainment/shelf/window?group=shelf&before=<start_cursor>&limit=24` *(inverte o índice B-Tree no SQL e para exatamente na Estante 1 com `has_prev: false`!)*.
4. **Salto direto (`around_id` — clique no mini-mapa ou `@` menção de uma nota):**
   ```http
   GET /api/v1/entertainment/shelf/window?group=shelf&around_id=<uuid_alvo>&limit=24
   ```
   Retorna itens antes (limitados ao início na Estante 1) + o livro alvo centralizado + itens depois, já entregando `start_cursor`, `end_cursor`, `first_shelf`, `last_shelf`, `has_prev` e `has_next`.

---

## 3. Contrato de Resposta & Virtualização no Flutter (Offline-First)

Cada resposta de `/shelf/window` já devolve em **1 único roundtrip**:
- `items`: os `MediaEntryDto` da janela (com `cover_thumbhash`, `spine_thumbhash`, `spine_style`, progresso);
- `volumes_by_entry`: mapa `{ entry_id: [MediaVolumeDto...] }` hidratado em 1 query `WHERE entry_id = ANY($1)` (zero N+1 para exibir `Berserk 1..6` ou `Sherlock Holmes 1..5`!);
- `decorations`: enfeites posicionados na estante (relógio, gatinho, planta);
- `paging`: `{ start_cursor, end_cursor, has_prev, has_next, total_count, shelf_start, shelf_end }`.

### Regras de ouro no cliente Flutter (Android & Windows)
1. **Janela deslizante de texturas:** manter decodificadas em RAM apenas as capas/lombadas da janela visível **± 2 prateleiras de overscan** (`PaintingBinding.instance.imageCache` com teto controlado). Itens fora da janela exibem instantaneamente seu **`ThumbHash` (~30 bytes)** ou a **lombada procedural (Camada 1)** durante scroll ultra-rápido.
2. **Prepend sem pulo visual (`before`):** ao carregar prateleiras anteriores (para cima/esquerda), usar `CustomScrollView` com `center` key (suporte nativo do Flutter para scroll bidirecional sem recalcular offset manualmente!).
3. **Paridade 100% offline:** quando sem internet, o SQLite local no Flutter possui o mesmo índice `(status_rank, shelf_order, updated_at, id)` e responde à mesma interface de janela deslizante sem tocar na rede.
