# ==============================================================================
# Multi-stage Dockerfile com cargo-chef (rebuilds rápidos com cache de crates)
# Runtime: Debian Bookworm Slim + ffmpeg + poppler-utils (PDF) + webp (cwebp)
# ==============================================================================
FROM lukemathwalker/cargo-chef:latest-rust-1-bookworm AS chef
WORKDIR /app

FROM chef AS planner
COPY backend/Cargo.toml backend/Cargo.lock ./
COPY backend/crates ./crates
RUN cargo chef prepare --recipe-path recipe.json

FROM chef AS builder
COPY --from=planner /app/recipe.json recipe.json
RUN cargo chef cook --release --recipe-path recipe.json

COPY backend/Cargo.toml backend/Cargo.lock ./
COPY backend/crates ./crates
RUN cargo build --release --bin cloud-server

FROM debian:bookworm-slim AS runtime
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    ffmpeg \
    poppler-utils \
    webp \
    && rm -rf /var/lib/apt/lists/*

COPY --from=builder /app/target/release/cloud-server /usr/local/bin/cloud-server

EXPOSE 3000
ENTRYPOINT ["/usr/local/bin/cloud-server"]
