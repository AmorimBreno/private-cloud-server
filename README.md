# Private Cloud Server (Local-First)

Ecossistema pessoal self-hosted rodando em um notebook **Debian** com expansão via HDs externos (**MergerFS**), acesso criptografado via **Tailscale**, backend em **Rust** (`Axum` + `SQLx` + `PostgreSQL 16`) e aplicativo multiplataforma (**Flutter** para Android, Windows e futuro iOS) com sincronização offline-first.

## Módulos

1. **Arquivos (Drive):** árvore ultra-leve por ponteiros (`UUID` + `BLAKE3`), pastas customizáveis (cores + figurinhas + previews espiando), pirâmide de 4 níveis com QuickLook (`Espaço`), uploads resumíveis (`tus`) e colunas de metadados customizados por pasta.
2. **Anotações:** editor em blocos estilo Notion integrado ao Drive + cadernos à mão separados (vetoriais com preview WebP/PDF e QuickLook).
3. **Entretenimento:** catálogo pessoal de animes, mangás (**MyAnimeList / Jikan v4**), filmes e séries (**TMDB v3**) com controle de temporadas/episódios e cache local offline.

## Estrutura do Repositório

```text
private-cloud-server/
├── docs/                # Documentação organizada por etapas do plano
│   ├── 00-arquitetura/  # Arquitetura completa e marcos (v1.0 -> v1.2)
│   ├── 01-infra-debian/ # Guia passo a passo do servidor Debian
│   ├── 02-backend-rust/ # Guia e contratos da API Rust + Postgres
│   ├── 03-app-flutter/  # Plano do app Flutter (Android + Windows)
│   └── 04-cicd-releases/# CI/CD, deploy seguro e auto-update
├── infra/               # Docker Compose, Caddy, systemd timers e scripts Debian
├── backend/             # Cargo Workspace Rust (crates/core + crates/server)
└── .github/workflows/   # Pipelines de CI e Release/Deploy
```

## Comece Aqui

* Continuar o app em outra sessão: [HANDOFF.md](HANDOFF.md)
* Índice completo do plano: [docs/README.md](docs/README.md)
* Arquitetura consolidada: [docs/00-arquitetura/ARCHITECTURE.md](docs/00-arquitetura/ARCHITECTURE.md)
* Guia de setup do servidor Debian: [docs/01-infra-debian/DEBIAN_SETUP.md](docs/01-infra-debian/DEBIAN_SETUP.md)
* Guia do backend Rust: [docs/02-backend-rust/BACKEND_GUIDE.md](docs/02-backend-rust/BACKEND_GUIDE.md)
