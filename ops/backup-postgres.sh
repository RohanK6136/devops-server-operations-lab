#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

# Database dumps contain application data; restrict newly created files by default.
umask 077

cleanup() {
  local exit_status=$?
  trap - EXIT
  rm -f "${TMP_FILE:-}" "${CHECKSUM_TMP:-}"
  if [[ "$exit_status" -ne 0 ]]; then
    if ! bash "$ROOT_DIR/ops/write-backup-metrics.sh" backup failure "$(date +%s)" 0; then
      echo "WARNING: backup failed and its Prometheus status metric could not be written." >&2
    fi
  fi
  exit "$exit_status"
}
trap cleanup EXIT

if [[ ! -f .env ]]; then
  echo "ERROR: .env is missing. Copy .env.example to .env and set database credentials." >&2
  exit 1
fi
set -a
# shellcheck disable=SC1091
source .env
set +a

: "${POSTGRES_USER:?POSTGRES_USER is required in .env}"
: "${POSTGRES_DB:?POSTGRES_DB is required in .env}"
BACKUP_DIR="${BACKUP_DIR:-$ROOT_DIR/backups}"
RETENTION_DAYS="${BACKUP_RETENTION_DAYS:-14}"
if [[ ! "$RETENTION_DAYS" =~ ^[1-9][0-9]*$ ]]; then
  echo "ERROR: BACKUP_RETENTION_DAYS must be a positive whole number; received: $RETENTION_DAYS" >&2
  exit 1
fi

mkdir -p "$BACKUP_DIR"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)_$$"
BACKUP_FILE="$BACKUP_DIR/${POSTGRES_DB}_${STAMP}.dump"
TMP_FILE="$BACKUP_FILE.tmp"
CHECKSUM_TMP="$BACKUP_FILE.sha256.tmp"

# A custom-format dump is compressed by pg_dump and can be selectively restored.
docker compose exec -T postgres pg_dump \
  --username "$POSTGRES_USER" \
  --dbname "$POSTGRES_DB" \
  --format=custom \
  --no-owner \
  --no-acl > "$TMP_FILE"

if [[ ! -s "$TMP_FILE" ]]; then
  echo "ERROR: dump is empty; refusing to mark it as successful." >&2
  exit 1
fi

docker compose exec -T postgres pg_restore --list < "$TMP_FILE" >/dev/null
mv "$TMP_FILE" "$BACKUP_FILE"
# Generate the checksum relative to the backup directory so paths containing
# spaces and relative BACKUP_DIR values can be verified from that directory.
(
  cd "$(dirname "$BACKUP_FILE")"
  sha256sum "$(basename "$BACKUP_FILE")" > "$(basename "$CHECKSUM_TMP")"
)
mv "$CHECKSUM_TMP" "$BACKUP_FILE.sha256"

find "$BACKUP_DIR" -type f -name "${POSTGRES_DB}_*.dump" -mtime "+$RETENTION_DAYS" -print -delete
find "$BACKUP_DIR" -type f -name "${POSTGRES_DB}_*.dump.sha256" -mtime "+$RETENTION_DAYS" -print -delete

printf 'Backup created and archive-list check passed: %s\n' "$BACKUP_FILE"
printf 'Size: %s\n' "$(du -h "$BACKUP_FILE" | awk '{print $1}')"
printf 'Retention: %s days\n' "$RETENTION_DAYS"

BACKUP_SIZE_BYTES="$(stat -c '%s' "$BACKUP_FILE")"
if ! bash "$ROOT_DIR/ops/write-backup-metrics.sh" backup success "$(date +%s)" "$BACKUP_SIZE_BYTES"; then
  echo "WARNING: backup completed, but its Prometheus status metric could not be written." >&2
fi
