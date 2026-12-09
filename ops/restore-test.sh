#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

RESTORE_DB=""
CREATED=0
TABLE_COUNT=0

cleanup() {
  local original_status=$?
  trap - EXIT
  if [[ "$CREATED" -eq 1 ]]; then
    if ! docker compose exec -T postgres dropdb --if-exists --username "$POSTGRES_USER" "$RESTORE_DB" >/dev/null; then
      echo "ERROR: failed to drop temporary restore database: $RESTORE_DB" >&2
      original_status=1
    fi
  fi

  if [[ "$original_status" -eq 0 ]]; then
    if ! bash "$ROOT_DIR/ops/write-backup-metrics.sh" restore success "$(date +%s)" "$TABLE_COUNT"; then
      echo "WARNING: restore verification passed, but its Prometheus status metric could not be written." >&2
    fi
  else
    if ! bash "$ROOT_DIR/ops/write-backup-metrics.sh" restore failure "$(date +%s)" 0; then
      echo "WARNING: restore verification failed and its Prometheus status metric could not be written." >&2
    fi
  fi
  exit "$original_status"
}
trap cleanup EXIT

if [[ ! -f .env ]]; then
  echo "ERROR: .env is missing." >&2
  exit 1
fi
set -a
# shellcheck disable=SC1091
source .env
set +a
: "${POSTGRES_USER:?POSTGRES_USER is required in .env}"
: "${POSTGRES_DB:?POSTGRES_DB is required in .env}"

BACKUP_DIR="${BACKUP_DIR:-$ROOT_DIR/backups}"
if [[ -n "${1:-}" ]]; then
  BACKUP_FILE="$1"
else
  BACKUP_FILE="$(find "$BACKUP_DIR" -maxdepth 1 -type f -name "${POSTGRES_DB}_*.dump" -printf '%T@ %p\n' | sort -nr | sed -n '1s/^[^ ]* //p')"
fi
if [[ -z "${BACKUP_FILE:-}" || ! -f "$BACKUP_FILE" ]]; then
  echo "ERROR: no backup file found. Run ops/backup-postgres.sh first." >&2
  exit 1
fi

if [[ ! -f "$BACKUP_FILE.sha256" ]]; then
  echo "ERROR: checksum sidecar is missing: $BACKUP_FILE.sha256" >&2
  exit 1
fi
(cd "$(dirname "$BACKUP_FILE")" && sha256sum --check "$(basename "$BACKUP_FILE").sha256")

docker compose exec -T postgres pg_restore --list < "$BACKUP_FILE" >/dev/null
RESTORE_DB="ops_restore_verify_$(date -u +%Y%m%d%H%M%S)_$$"
docker compose exec -T postgres createdb --username "$POSTGRES_USER" "$RESTORE_DB"
CREATED=1

docker compose exec -T postgres pg_restore \
  --username "$POSTGRES_USER" \
  --dbname "$RESTORE_DB" \
  --no-owner --no-acl --exit-on-error < "$BACKUP_FILE"

TABLE_COUNT="$(docker compose exec -T postgres psql -At --username "$POSTGRES_USER" --dbname "$RESTORE_DB" -c "SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE';" | tr -d '\r')"
if [[ ! "$TABLE_COUNT" =~ ^[0-9]+$ ]]; then
  echo "ERROR: restore verification returned an invalid public table count: ${TABLE_COUNT:-<empty>}" >&2
  exit 1
fi
if [[ "$TABLE_COUNT" -eq 0 ]]; then
  echo "ERROR: restore completed but contains no public base tables; refusing to mark this backup as verified." >&2
  exit 1
fi

printf 'Restore verification passed. Temporary database: %s; public tables restored: %s\n' "$RESTORE_DB" "$TABLE_COUNT"
printf 'The temporary verification database will now be dropped. The source database was not modified.\n'
