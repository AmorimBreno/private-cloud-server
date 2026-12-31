# Plano do Projeto — Documentação por Etapas (`docs/`)

Cada pasta abaixo corresponde a uma etapa do plano de construção do **Private Cloud Server**:

| Etapa | Pasta / Documento | Objetivo | Status |
| :--- | :--- | :--- | :--- |
| **00** | [00-arquitetura/ARCHITECTURE.md](00-arquitetura/ARCHITECTURE.md) | Visão ponta a ponta, decisões consolidadas, blindagens da revisão e marcos (`v1.0` → `v1.1` → `v1.2`). | Concluído |
| **01** | [01-infra-debian/DEBIAN_SETUP.md](01-infra-debian/DEBIAN_SETUP.md) | Preparação do notebook Debian 24/7, HDs externos (`MergerFS`), `Tailscale`, `Docker`, `Caddy`, `tusd` e backup via `systemd timer`. | Pronto para deploy |
| **02** | [02-backend-rust/BACKEND_GUIDE.md](02-backend-rust/BACKEND_GUIDE.md) | Cargo Workspace em Rust (`core` + `server`), schema PostgreSQL (`0001`–`0005`), Anotações v2 (Cadernos/Fichários/Bases Notion/Lousa/PDF), Calendário Unificado, Entretenimento v2 + Estante 1-based, Auth, Sync v2, hooks `tusd` e workers `media`/`catalog`. | Implementado (`backend/` v0.6) |
| **02.1** | [02-backend-rust/EXTERNAL_APIS_RESEARCH.md](02-backend-rust/EXTERNAL_APIS_RESEARCH.md) | Pesquisa extensiva de APIs externas (TMDB, AniList, MAL/Jikan, MangaDex, Google Books, BrasilAPI ISBN, Open Library, Serper/Brave + Gemini Lombadas, Nominatim/Mapas). | Implementado (v0.6) |
| **02.2** | [02-backend-rust/SHELF_PAGINATION_ARCHITECTURE.md](02-backend-rust/SHELF_PAGINATION_ARCHITECTURE.md) | Estratégia de paginação por ponteiros 1-based (`Estante 1 .. Estante final`: `pointers` + `window` via `shelf_start..shelf_end`, `start_id..end_id`, `after`/`before`, `around_id`). | Implementado (v0.6) |
| **03** | [03-app-flutter/CLIENT_PLAN.md](03-app-flutter/CLIENT_PLAN.md) | Plano técnico do app Flutter (Android + Windows): SQLite + Outbox, QuickLook 4 níveis, `appflowy_editor`, cadernos à mão binários e integrações nativas (`DocumentsProvider` / `CfApi`). | Planejado (próxima fase) |
| **04** | [04-cicd-releases/CICD_AND_UPDATES.md](04-cicd-releases/CICD_AND_UPDATES.md) | Pipelines GitHub Actions, deploy com rollback via Tailscale, certificado pessoal autoassinado (Windows) e auto-update com trava de `op_schema_version`. | Workflows criados (`.github/`) |
| **05** | [05-auditoria-benchmarks/AUDIT_AND_BENCHMARKS.md](05-auditoria-benchmarks/AUDIT_AND_BENCHMARKS.md) | Thresholds de qualidade (SLOs), auditoria multi-agente, decisões de coerência e resultados reais de benchmarks (receptor Debian + cliente 256 MB). | Concluído (100% SLOs aprovados) |
