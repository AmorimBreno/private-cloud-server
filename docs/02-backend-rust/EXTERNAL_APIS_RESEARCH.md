# Pesquisa Extensiva de APIs Externas — Livros, Mangás, Animes, Filmes, Séries e Mapas

Mapeamento técnico completo (verificado em 2026) de **todas as APIs gratuitas e freemium** necessárias para preencher 100% dos campos das telas do app (Estante, Assistir, Detalhes, Calendário "Em breve", Recomendações "Para você" e Mapa de Fotos), com análise de cobertura **PT-BR**, limites de taxa, autenticação, regras de cache/ToS e matriz campo a campo.

---

## 1. Resumo Executivo — A Stack de APIs Recomendada (Custo: \$0/mês)

| Domínio | API Principal | API Complementar (Enriquecimento) | Chaves necessárias | Custo mensal |
| :--- | :--- | :--- | :--- | :---: |
| **Filmes & Séries** | **TMDB API v3** (`pt-BR`, `BR`) | **TVMaze** (horário exato UTC, opcional) · **Watchmode** (datas futuras em streaming BR, opcional) | `TMDB_API_KEY` (gratuita) | **\$0** |
| **Animes** | **AniList GraphQL v2** + **Jikan v4 (MAL)** | **TMDB** (opcional, para sinopse `pt-BR` e watch providers `BR`) | **Nenhuma** (100% sem chave!) | **\$0** |
| **Mangás** | **AniList GraphQL v2** + **Jikan v4 (MAL)** | **MangaDex API** (capas individuais de **cada volume** `1, 2, 3...`!) | **Nenhuma** (100% sem chave!) | **\$0** |
| **Livros (PT-BR)** | **Google Books API v1** (`langRestrict=pt`) + **Open Library** | **BrasilAPI ISBN v1** (CBL + Mercado Editorial p/ ISBN BR `85`/`65`) · **Hardcover GraphQL** (séries/notas, opcional) | `GOOGLE_BOOKS_API_KEY` (gratuita no Google Cloud) | **\$0** |
| **Fotos (Local + Mapa)** | **OSM Nominatim** (reverse geocoding no worker) | **CartoDB Positron** / **OpenFreeMap** (tiles do mini-mapa no Flutter) | **Nenhuma** (apenas `User-Agent` próprio) | **\$0** |

> **Princípio de arquitetura:** Todas as chamadas externas acontecem **exclusivamente no servidor Rust** (worker `catalog_worker`), que baixa, converte capas/backdrops para WebP local em `/mnt/storage/thumbnails/catalog/` e salva tudo no PostgreSQL. Assim o app Flutter funciona **100% offline**, respeita todos os rate limits e cumpre regras anti-hotlink (ex.: MangaDex).

---

## 2. Filmes & Séries (`Assistir → Filmes | Séries`)

### 2.1 Comparativo de Provedores

| API | Autenticação | Rate Limit / Cota Gratuita | Cobertura PT-BR | O que entrega de melhor | Pontos de atenção / ToS |
| :--- | :--- | :--- | :---: | :--- | :--- |
| **TMDB API v3** *(Principal)* | API Key / Bearer Token (grátis p/ uso pessoal) | ~40–50 req/s (throttling dinâmico) | **Excelente** (`language=pt-BR`) | Tudo em **1 chamada** (`append_to_response`): título/sinopse PT-BR, poster, **backdrop widescreen (`w1280`)**, nota, gêneros, estúdio/rede, duração/ep, temporadas + episódios PT-BR, `next_episode_to_air`, **`watch/providers` BR (JustWatch)**, elenco (`credits`) e recomendações. | Uso gratuito exige **não-comercial** + atribuição visível ao TMDB e **JustWatch** na tela "Sobre". |
| **TVMaze API** *(Opcional)* | **Nenhuma** | ≥ 20 req / 10s por IP | Baixa (EN) | Horário exato (`airstamp` UTC) de lançamento de episódios + calendário global leve. | Licença CC BY-SA 4.0 (atribuição). Não tem filmes nem sinopse PT-BR. |
| **Watchmode API** *(Opcional)* | API Key (sem cartão) | **2.500 créditos/mês** (não-comercial) | Suporta região **`BR`** | Mapeia direto por `tmdb_id`, traz **deep-links** e histórico/agenda exata de entrada em Netflix/Prime Video/Disney+ no Brasil. | Requer atribuição. Só vale ativar se quiser datas antecipadas de entrada em streaming específico (`"Chega ao Prime Video"`). |
| **Trakt API** *(Opcional)* | Client ID / OAuth | Gratuito (padrão) | Baixa (EN) | Calendários de estreia e listas "trending/anticipated". | Redundante para uso individual offline-first já que nosso Postgres guarda o histórico. |
| **OMDb API** *(Opcional)* | API Key | 1.000 req/dia grátis | Baixa (EN) | Notas do **IMDb** e **Rotten Tomatoes** lado a lado. | Não tem episódios detalhados em PT-BR nem watch providers. |

### 2.2 Campos das Telas × Endpoints TMDB v3

Com **apenas 1 requisição** (`GET /3/tv/{id}?language=pt-BR&append_to_response=credits,watch/providers,recommendations` ou `/3/movie/{id}?language=pt-BR&append_to_response=credits,watch/providers,recommendations,release_dates`):

| Elemento na UI | Campo exato na API | Observação |
| :--- | :--- | :--- |
| Título + Sinopse PT-BR | `title` / `name`, `overview` | Com `language=pt-BR` (fallback automático para `en-US` se sinopse vier vazia). |
| Poster Vertical + Backdrop Hero | `poster_path` (`w500`) · `backdrop_path` (`w1280`) | Baixados e convertidos para WebP em `/thumbnails/catalog/`. |
| Nota comunitária (`★ 8,8`) | `vote_average` | Separada da avaliação pessoal de 1–5 estrelas. |
| Ano, Gêneros, Estúdio | `first_air_date` / `release_date`, `genres[].name`, `networks[0].name` / `production_companies[0].name` | Gêneros já vêm traduzidos em PT-BR (`Suspense`, `Mistério`, `Fantasia`). |
| Tempo restante (`faltam 2 · 48 min`) | `episodes[].runtime` (fallback `episode_run_time[0]` ou `runtime`) | Já implementado no cálculo de `GET /api/v1/entertainment/{id}`. |
| Grade de episódios (3 estados) | `GET /3/tv/{id}/season/{n}?language=pt-BR` → `air_date` | `watched=true` (visto) · `air_date <= hoje` (disponível) · `air_date > hoje` (hachurado). |
| **`Onde está` (Brasil)** | `watch/providers.results.BR.flatrate[].provider_name` | Traz `Netflix`, `Amazon Prime Video`, `Disney Plus`, `Max`, `Globoplay`, `Apple TV+`, `Crunchyroll`. |
| **`Em breve` (Séries)** | `next_episode_to_air` (`air_date`, `season_number`, `episode_number`) | Detecta `"final da temporada"` e `"2ª temporada"` automaticamente. |
| **`Em breve` (Filmes → Digital BR)** | `release_dates.results[iso_3166_1="BR"].release_dates[type=4]` | **`type = 4`** no TMDB significa **lançamento Digital/VOD no Brasil**! |
| **`Elenco`** | `credits.cast[0..8]` (`name`, `character`, `profile_path`) | Avatar com iniciais ou foto cacheada. |
| **`Parecidos` & `Para você`** | `recommendations.results` + `/discover` filtrado por `with_companies` | Permite justificativas reais: `"Porque você está vendo X"` e `"Do mesmo estúdio de Y"`. |

---

## 3. Animes & Mangás (`Assistir → Animes` & `Estante → Mangás`)

### 3.1 Por que usar **AniList + Jikan v4 + MangaDex** juntos (e todos sem API key!)

Nossa pesquisa revelou lacunas importantes se usarmos apenas Jikan/MAL sozinho — e como **AniList GraphQL** + **MangaDex** preenchem cada uma delas sem custo e sem chave:

| Recurso necessário nas telas | Jikan v4 (MAL) | AniList GraphQL v2 | MangaDex API | Melhor fonte |
| :--- | :---: | :---: | :---: | :--- |
| **Chave de API necessária?** | Não | Não | Não | **Zero chaves!** |
| **Rate limit gratuito** | 3 req/s · 60 req/min | **90 req/min** (burst protegido) | **5 req/s** | Combinados sobram com folga |
| **Cruzamento por `idMal`** | Nativo (`mal_id`) | **Nativo (`Media(idMal: $malId)`)!** | Nativo (`attributes.links.mal`) | **`mal_id` como chave universal!** |
| **Backdrop widescreen (Hero/Detalhes)** | ❌ Só thumb de trailer YouTube | ✅ **`bannerImage` oficial widescreen** | ❌ | **AniList** |
| **Cor da lombada 3D** | ❌ | ✅ **`coverImage.color` (`#RRGGBB`)** | ❌ | **AniList** (+ fallback Rust) |
| **Countdown exato (`em 3 dias`, `Episódio 11 saiu`)** | ⚠️ Só `aired` passado/aprox. | ✅ **`nextAiringEpisode { airingAt, timeUntilAiring, episode }` + `airingSchedule`** | ❌ | **AniList** |
| **Lista de episódios + flags `filler` / `recap`** | ✅ **`/anime/{id}/episodes`** | ⚠️ Só `streamingEpisodes` parciais | ❌ | **Jikan v4** |
| **Estúdio principal (`isMain`)** | ✅ `studios` | ✅ **`studios(isMain: true)`** | ❌ | **AniList / Jikan** |
| **Onde assistir (`Crunchyroll`, `Netflix`)** | ✅ `/anime/{id}/streaming` | ✅ `externalLinks` (com ícone e cor) | ❌ | **AniList + Jikan** (ou TMDB `BR`) |
| **Elenco (Personagem + Dublador JP)** | ✅ `/anime/{id}/characters` | ✅ `characters.edges.voiceActors` | ❌ | **AniList** (1 query) / **Jikan** |
| **Recomendações (`Parecidos`)** | ✅ `/recommendations` | ✅ `recommendations.nodes` (com score) | ❌ | **AniList** (1 query) / **Jikan** |
| **Capas individuais por VOLUME de Mangá** (`Berserk vol. 1, 2, 3, 4, 5, 6`) | ❌ Só capa principal + `/pictures` sem nº do volume | ❌ Só capa principal | ✅ **`GET /cover?manga[]={id}&order[volume]=asc`** (capa exata de cada volume!) | **MangaDex** (proxy/cache no servidor!) |
| **Sinopse em PT-BR** | ❌ Inglês | ❌ Inglês | ⚠️ Algumas obras têm `pt-br` | **TMDB** (opcional) ou EN |

### 3.2 Poder do AniList em 1 única requisição GraphQL (`POST https://graphql.anilist.co`)

Usando o `idMal` (ou busca direta por texto no AniList), **1 única chamada** já retorna:
- `id`, `idMal`, `title { romaji english native }`, `description`, `averageScore` (÷ 10 → `8.4`), `seasonYear`, `genres`, `episodes`, `chapters`, `volumes`, `duration` (min/ep), `status`;
- `bannerImage` (backdrop widescreen real!) e `coverImage { extraLarge color }`;
- `studios(isMain: true) { nodes { name } }`;
- `nextAiringEpisode { airingAt timeUntilAiring episode }` e `airingSchedule { nodes { episode airingAt } }`;
- `externalLinks { site url color icon type }` (`Crunchyroll`, `Netflix`, `Prime Video`);
- `characters(perPage: 8, sort: [ROLE, FAVOURITES_DESC])` + `voiceActors(language: JAPANESE)`;
- `recommendations(perPage: 8, sort: RATING_DESC)`!

### 3.3 Capas por Volume de Mangá via MangaDex (`Berserk vol. 1..6` na Estante)

- Fluxo:
  1. Buscar o mangá no MangaDex por título (`GET https://api.mangadex.org/manga?title=...&limit=5`) e validar `attributes.links.mal == mal_id` (match exato!).
  2. Chamar `GET https://api.mangadex.org/cover?manga[]={mangadex_id}&order[volume]=asc&limit=100` (enviar `User-Agent` próprio).
  3. Para cada volume (`attributes.volume`: `"1"`, `"2"`, `"3"`...), baixar `https://uploads.mangadex.org/covers/{mangadex_id}/{fileName}.512.jpg` **pelo servidor Rust** (obrigatório pela política do MangaDex — nunca fazer hotlink do cliente!) e salvar em `/mnt/storage/thumbnails/catalog/{entry_id}_vol_{n}.webp`!

---

## 4. Livros (`Estante → Livros`) — Foco Especial no Brasil (`PT-BR`)

Livros são historicamente a categoria mais fragmentada em APIs gratuitas (o Goodreads encerrou novas chaves há anos). A pesquisa mostrou que **nenhuma API isolada é perfeita para o Brasil**, mas a combinação de **3 fontes gratuitas em cascata** entrega cobertura quase total:

### 4.1 Comparativo de Provedores de Livros

| API | Autenticação | Rate Limit / Cota Gratuita | Cobertura Brasil (PT-BR) | O que entrega de melhor | Limitações |
| :--- | :--- | :--- | :---: | :--- | :--- |
| **Google Books API v1** *(Principal busca por texto)* | API Key (Google Cloud, gratuita) | **~1.000 req/dia** grátis (sobra p/ uso pessoal!) | **Excelente** (`langRestrict=pt`) | Melhor índice de **edições brasileiras** (`Dom Casmurro`, `Drácula` DarkSide/Penguin, etc.): `title`, `authors`, `publisher`, `publishedDate`, **`pageCount` real**, `description` em PT-BR, `categories`, `industryIdentifiers` (ISBN-10/13) e capas. | Exige API key (sem chave retorna `429`). Algumas capas têm resolução média (trocar `zoom=1` → `zoom=2` ou fallback p/ Open Library). |
| **BrasilAPI ISBN v1** *(Arma secreta p/ ISBN BR `85`/`65`)* | **Nenhuma** | Uso humano moderado (sem bulk scraping) | **Oficial Brasil (CBL + Mercado Editorial)** | Endpoint `GET https://brasilapi.com.br/api/isbn/v1/{isbn}` agrega **CBL (Câmara Brasileira do Livro)** + **Mercado Editorial** + Open Library + Google Books! Retorna `title`, `authors`, `publisher`, `year`, `page_count`, `synopsis`, `subjects`, **`dimensions` (largura/altura/espessura em cm para a lombada 3D!)** e `cover_url`. | Busca **somente por ISBN** (perfeito p/ escanear código de barras ou enriquecer um ISBN vindo do Google Books!). |
| **Open Library API** *(Fallback sem chave + Covers HD)* | **Nenhuma** (enviar `User-Agent` próprio) | **1–3 req/s** | **Moderada** | 100% open-source/grátis sem API key (já integrada no nosso backend!). **Covers API** dedicada por ISBN/OLID em alta resolução (`https://covers.openlibrary.org/b/isbn/{isbn}-L.jpg`). | Edições brasileiras novas às vezes não têm `number_of_pages_median` nem sinopse em PT-BR. |
| **Hardcover.app GraphQL** *(Opcional — séries e comunidade)* | Personal Access Token (grátis) | Cota diária/minuto no dashboard | **Crescente** | Banco moderno estilo Goodreads: **séries de livros com ordem de volumes** (*Duna 1–6*, *Robô Jardineiro 1–4*), notas da comunidade, edições e capas em alta resolução numa única query GraphQL. | Base ainda majoritariamente em inglês para títulos nacionais mais nichados. |

### 4.2 Estratégia de Cascata Ideal para Livros no Servidor Rust

1. **Usuário digita um nome** (ex.: `"Drácula"`, `"Vinte Mil Léguas Submarinas"`):
   - Se `GOOGLE_BOOKS_API_KEY` estiver configurada → consulta **Google Books (`langRestrict=pt`)** primeiro (melhores edições brasileiras + `pageCount` + sinopse PT-BR).
   - Se não houver chave (ou vier vazio) → fallback automático para **Open Library** (já ativo hoje!).
2. **Enriquecimento em background (`sync_catalog_details`):**
   - Se o livro tiver **ISBN brasileiro** (`97885...` ou `97865...`) → chama **BrasilAPI ISBN v1** para puxar `page_count` oficial da CBL, sinopse PT-BR, editora e **dimensões físicas** (espessura da lombada 3D!).
   - Se a capa do Google Books vier pequena ou ausente → tenta `https://covers.openlibrary.org/b/isbn/{isbn}-L.jpg` (retorna 404 com `?default=false` se não existir).
   - Extrai cor dominante da capa para `spine_style` automaticamente.
3. **Bônus futuro no celular (Android):** scanner de código de barras (câmera) lendo o ISBN na contracapa do livro físico → consulta direta na **BrasilAPI ISBN v1** → adiciona na Estante em 1 segundo!

---

## 5. Fotos: Localização & Mini-Mapa (`Parque Ibirapuera · São Paulo, SP`)

| Função | Provedor Recomendado | Custo / Chave | Política & Como Cumprimos |
| :--- | :--- | :---: | :--- |
| **EXIF (Data, GPS, Câmera)** | **`kamadak-exif`** (Rust local — já integrado!) | \$0 · 100% offline | Zero chamadas externas; roda em < 1 ms sobre os bytes já carregados em RAM. |
| **Reverse Geocoding (GPS → Nome do lugar)** | **OpenStreetMap Nominatim** (já integrado!) | \$0 · Sem chave | Política exige máx. **1 req/s**, `User-Agent` descritivo e cache local. Nosso worker aplica rate limit 1 req/s + **cache de 180 dias** por coordenada arredondada (~110 m). |
| **Mini-Mapa no App Flutter (`flutter_map`)** | **CartoDB Positron** (raster limpo igual ao mockup) ou **OpenFreeMap** (vetorial) | \$0 · Sem chave | Configurar `userAgentPackageName` próprio + cache local de tiles (≥ 7 dias) + atribuição `© OpenStreetMap contributors © CARTO`. |

---

## 6. Matriz Consolidada: Chaves de `.env` para Ativar Tudo

| Variável `.env` | Obrigatória? | O que desbloqueia | Onde criar (grátis) |
| :--- | :---: | :--- | :--- |
| `TMDB_API_KEY` | **Recomendada** | Filmes e Séries completos em `pt-BR`, backdrops HD, episódios, elenco, recomendações e `Onde está (BR)`. | `themoviedb.org/settings/api` |
| `GOOGLE_BOOKS_API_KEY` | **Recomendada** | Busca de Livros em `PT-BR` com edições brasileiras, `pageCount` exato e sinopses em português. | Google Cloud Console → ativar *Books API* (cota grátis ~1.000 req/dia) |
| `HARDCOVER_API_TOKEN` | Opcional | Séries literárias (volumes 1..N) e notas comunitárias de livros. | `hardcover.app/account/api` |
| `WATCHMODE_API_KEY` | Opcional | Datas futuras exatas de entrada em streamings BR + deep-links (2.500 créditos/mês grátis). | `api.watchmode.com` |
| *(AniList, Jikan, MangaDex, Open Library, BrasilAPI, Nominatim)* | **Nenhuma chave!** | Animes, Mangás, capas por volume, livros fallback/ISBN BR e reverse geocoding já funcionam out-of-the-box. | — |

---

## 7. Próximas Melhorias Recomendadas no Worker Rust (Com base nesta pesquisa)

Nosso servidor v0.4 já integra **Jikan v4**, **TMDB v3**, **Open Library** e **Nominatim**. Com base nos achados acima, os **4 upgrades de maior impacto** que valem implementar agora ou na próxima rodada são:

1. **Integrar AniList GraphQL v2** no `worker/media.rs` para Animes & Mangás (cruzando por `idMal`): traz **`bannerImage` widescreen real**, **`nextAiringEpisode`** (resolve 100% o calendário `"Em breve"` e `"Episódio 11 saiu"` de animes!), **`coverImage.color`** e elenco/recomendações em **1 única chamada** (muito mais rápido que 4 chamadas sequenciais na Jikan!).
2. **Integrar Google Books API v1 + BrasilAPI ISBN v1** na busca/enriquecimento de **Livros**: eleva drasticamente a qualidade de títulos brasileiros (`Dom Casmurro`, `Drácula`, editoras nacionais, `page_count` e sinopses em PT-BR).
3. **Integrar MangaDex `/cover`** no enriquecimento de **Mangás**: baixa as capas individuais de cada volume (`vol. 1, 2, 3, 4...`) para renderizar a estante de mangás idêntica à Tela 12 (`Berserk`, `Lâmina de Papel`).
4. **Incluir `release_dates` (`BR`, `type = 4`)** na chamada TMDB de filmes para popular automaticamente `"Chega ao streaming/digital"` na agenda **Em breve**.
