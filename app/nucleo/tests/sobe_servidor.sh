#!/usr/bin/env bash
# Sobe uma cópia do servidor para os testes de tests/servidor.rs.
# BACKEND=<pasta com target/debug/cloud-server> TUSD=<binário> CADDY=<binário>
# CADDYFILE=<infra/caddy/Caddyfile> PG=<bin do Postgres 16> ./sobe_servidor.sh <pasta de trabalho>
# Fica no ar até receber um sinal. O teste fala com http://127.0.0.1:18080.
set -euo pipefail
T=$1
rm -rf "$T"; mkdir -p "$T/pg" "$T/dados/uploads"
export TUS_HOOK_SECRET=segredo-de-teste-dos-ganchos-0001
# O Postgres se recusa a rodar como root: aqui ele só acha que não é.
como() { if [ "$(id -u)" = 0 ]; then unshare --user --map-user=1000 --map-group=1000 "$@"; else "$@"; fi; }
como "$PG/initdb" -D "$T/pg/d" -U teste -A trust >/dev/null
como "$PG/postgres" -D "$T/pg/d" -p 15432 -k "$T/pg" -c fsync=off >"$T/pg.log" 2>&1 &
trap 'kill $(jobs -p) 2>/dev/null; wait' EXIT
until "$PG/pg_isready" -q -h 127.0.0.1 -p 15432; do sleep .2; done
"$PG/createdb" -h 127.0.0.1 -p 15432 -U teste teste
PGHOST=127.0.0.1 PGPORT=15432 PGUSER=teste PGPASSWORD=teste PGDATABASE=teste \
  JWT_SECRET=segredo-de-teste-com-mais-de-trinta-e-dois STORAGE_ROOT="$T/dados" \
  REQUIRE_STORAGE_SENTINEL=false BIND_ADDR=127.0.0.1:13000 \
  "$BACKEND/target/debug/cloud-server" >"$T/api.log" 2>&1 &
"$TUSD" -host=127.0.0.1 -port=11080 -upload-dir="$T/dados/uploads" -base-path=/uploads/ -behind-proxy=true \
  -hooks-http=http://127.0.0.1:13000/internal/tus-hooks -hooks-enabled-events=pre-create,post-finish \
  -hooks-http-forward-headers=Authorization,X-Device-Id,X-Tus-Hook-Secret >"$T/tusd.log" 2>&1 &
sed 's/api:3000/127.0.0.1:13000/; s/tusd:1080/127.0.0.1:11080/; s/^:8080/:18080/; s/^    auto_https off/    auto_https off\n    admin off/' "$CADDYFILE" >"$T/Caddyfile"
"$CADDY" run --config "$T/Caddyfile" --adapter caddyfile >"$T/caddy.log" 2>&1 &
wait
