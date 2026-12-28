#!/usr/bin/env bash
# ==============================================================================
# Backup seguro e validado do PostgreSQL para /mnt/storage/backups/postgres
# Uso manual:   bash infra/scripts/backup-postgres.sh
# Sem MergerFS: bash infra/scripts/backup-postgres.sh --allow-unmounted
# Agendamento recomendado: infra/systemd/cloud-storage-backup.timer
# ==============================================================================
set -euo pipefail
umask 077

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INFRA_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
ENV_FILE="${INFRA_DIR}/.env"
ALLOW_UNMOUNTED="${1:-}"
RETENTION_DAYS="${RETENTION_DAYS:-14}"
LOCK_FILE="${INFRA_DIR}/.backup.lock"

# Parser seguro de arquivo .env (não executa comandos nem expande $ na senha)
read_env_var() {
  local key="$1"
  local default_val="${2:-}"
  local line val
  line="$(grep -E "^[[:space:]]*${key}=" "${ENV_FILE}" | tail -n 1 || true)"
  if [[ -z "${line}" ]]; then
    printf '%s' "${default_val}"
    return
  fi
  val="${line#*=}"
  val="${val%$'\r'}"
  if [[ "${val}" == \"*\" && "${val}" == *\" ]]; then
    val="${val:1:${#val}-2}"
  elif [[ "${val}" == \'*\' && "${val}" == *\' ]]; then
    val="${val:1:${#val}-2}"
  fi
  printf '%s' "${val}"
}

if [[ ! -f "${ENV_FILE}" ]]; then
  echo "[$(date -Is)] Erro: arquivo ${ENV_FILE} não encontrado." >&2
  exit 1
fi

# Impede sobreposição entre timer diário e backup pré-deploy do CI/CD (lock por projeto, não /tmp)
exec 200>"${LOCK_FILE}"
if ! flock -n 200; then
  echo "[$(date -Is)] Outro backup já está em andamento. Encerrando." >&2
  exit 1
fi

STORAGE_ROOT="$(read_env_var "STORAGE_ROOT" "/mnt/storage")"
POSTGRES_DB="$(read_env_var "POSTGRES_DB" "cloud_storage")"
POSTGRES_USER="$(read_env_var "POSTGRES_USER" "cloud_admin")"
BACKUP_DIR="${STORAGE_ROOT}/backups/postgres"

# Em produção exige AMBOS: ponto de montagem ativo E arquivo sentinela (evita gravar no SSD raiz)
if [[ "${ALLOW_UNMOUNTED}" != "--allow-unmounted" ]]; then
  if ! mountpoint -q "${STORAGE_ROOT}" || [[ ! -f "${STORAGE_ROOT}/.storage-ready" ]]; then
    echo "[$(date -Is)] Abortando: ${STORAGE_ROOT} deve estar montado E conter .storage-ready." >&2
    echo "Use --allow-unmounted se estiver testando sem HDs externos." >&2
    exit 1
  fi
fi

mkdir -p "${BACKUP_DIR}"

TIMESTAMP="$(date +%Y-%m-%d_%H%M%S)"
TMP_FILE="${BACKUP_DIR}/postgres_${TIMESTAMP}.dump.tmp"
FINAL_FILE="${BACKUP_DIR}/postgres_${TIMESTAMP}.dump"

cleanup() {
  if [[ -n "${TMP_FILE:-}" && -f "${TMP_FILE}" ]]; then
    rm -f "${TMP_FILE}"
  fi
}
trap cleanup EXIT

COMPOSE_CMD=(docker compose --project-directory "${INFRA_DIR}" --env-file "${ENV_FILE}" -f "${INFRA_DIR}/docker-compose.yml")

echo "[$(date -Is)] Iniciando dump comprimido (zstd) do banco '${POSTGRES_DB}'..."
"${COMPOSE_CMD[@]}" exec -T postgres \
  pg_dump -U "${POSTGRES_USER}" -d "${POSTGRES_DB}" -Fc --compress=zstd:3 > "${TMP_FILE}"

if [[ ! -s "${TMP_FILE}" ]]; then
  echo "[$(date -Is)] Erro: arquivo de backup ficou vazio." >&2
  exit 1
fi

echo "[$(date -Is)] Validando integridade do dump (pg_restore --list)..."
"${COMPOSE_CMD[@]}" exec -T postgres \
  pg_restore --list < "${TMP_FILE}" >/dev/null

mv "${TMP_FILE}" "${FINAL_FILE}"
TMP_FILE=""
echo "[$(date -Is)] Backup validado e salvo em: ${FINAL_FILE} ($(du -h "${FINAL_FILE}" | cut -f1))"

find "${BACKUP_DIR}" -type f -name "postgres_*.dump" -mtime "+${RETENTION_DAYS}" -delete
echo "[$(date -Is)] Limpeza concluída (retenção: ${RETENTION_DAYS} dias)."
