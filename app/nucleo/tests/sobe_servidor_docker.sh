#!/usr/bin/env bash
# O mesmo que sobe_servidor.sh, com contêineres descartáveis (serve no Windows).
# IMAGEM=<imagem da api> CADDYFILE=<infra/caddy/Caddyfile> ./sobe_servidor_docker.sh sobe|tira
# O teste fala com http://127.0.0.1:18080. Só mexe no que começa com md-teste-.
set -euo pipefail
export MSYS_NO_PATHCONV=1
tira() {
  docker rm -f md-teste-caddy md-teste-tusd md-teste-api md-teste-pg >/dev/null 2>&1 || true
  docker volume rm md-teste-dados >/dev/null 2>&1 || true
  docker network rm md-teste-rede >/dev/null 2>&1 || true
}
[ "${1:-}" = tira ] && { tira; exit; }
tira
segredo=segredo-de-teste-dos-ganchos-0001
docker network create md-teste-rede >/dev/null
docker volume create md-teste-dados >/dev/null
docker run -d --name md-teste-pg --network md-teste-rede --memory 512m --tmpfs /var/lib/postgresql/data \
  -e POSTGRES_USER=teste -e POSTGRES_PASSWORD=teste -e POSTGRES_DB=teste \
  postgres:16.6-bookworm postgres -c fsync=off >/dev/null
# A versão de mentira que o teste de atualizações publica: 60 MB da letra x.
docker run --rm --entrypoint sh -v md-teste-dados:/dados "$IMAGEM" -c \
  'mkdir -p /dados/uploads /dados/releases && chmod 777 /dados/uploads && head -c 60000000 /dev/zero | tr "\0" x > /dados/releases/teste.exe'
until docker exec md-teste-pg pg_isready -q -h 127.0.0.1 -U teste; do sleep .5; done
docker run -d --name md-teste-api --network md-teste-rede --network-alias api --memory 1g -v md-teste-dados:/dados \
  -e BIND_ADDR=0.0.0.0:3000 -e PGHOST=md-teste-pg -e PGPORT=5432 -e PGUSER=teste -e PGPASSWORD=teste -e PGDATABASE=teste \
  -e JWT_SECRET=segredo-de-teste-com-mais-de-trinta-e-dois -e TUS_HOOK_SECRET=$segredo -e STORAGE_ROOT=/dados \
  -e REQUIRE_STORAGE_SENTINEL=false -e SERVER_NAME="Servidor de teste" "$IMAGEM" >/dev/null
docker run -d --name md-teste-tusd --network md-teste-rede --network-alias tusd --memory 256m --user 1000:1000 -v md-teste-dados:/dados \
  tusproject/tusd:v2.8.0 -upload-dir=/dados/uploads -base-path=/uploads/ -behind-proxy=true -host=0.0.0.0 -port=1080 \
  -hooks-http=http://api:3000/internal/tus-hooks -hooks-enabled-events=pre-create,post-create,post-finish,post-terminate \
  -hooks-http-forward-headers=Authorization,X-Device-Id,X-Tus-Hook-Secret >/dev/null
docker create --name md-teste-caddy --network md-teste-rede --memory 128m -p 127.0.0.1:18080:8080 -e TUS_HOOK_SECRET=$segredo \
  caddy:2.8.4-alpine >/dev/null
MSYS_NO_PATHCONV=0 docker cp "$CADDYFILE" md-teste-caddy:/etc/caddy/Caddyfile >/dev/null
docker start md-teste-caddy >/dev/null
until curl -fsS http://127.0.0.1:18080/api/v1/health >/dev/null 2>&1; do sleep .5; done
