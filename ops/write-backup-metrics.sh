#!/usr/bin/env bash
set -Eeuo pipefail

# Publish only operational metadata. Database dump files stay outside the
# node-exporter textfile directory and are never mounted into the exporter.
if [[ "$#" -lt 3 || "$#" -gt 4 ]]; then
  echo "Usage: $0 <backup|restore> <success|failure> <unix-timestamp> [size-bytes|table-count]" >&2
  exit 2
fi

TASK="$1"
RESULT="$2"
RUN_TIMESTAMP="$3"
VALUE="${4:-0}"

if [[ "$TASK" != "backup" && "$TASK" != "restore" ]]; then
  echo "ERROR: task must be backup or restore." >&2
  exit 2
fi
if [[ "$RESULT" != "success" && "$RESULT" != "failure" ]]; then
  echo "ERROR: result must be success or failure." >&2
  exit 2
fi
if [[ ! "$RUN_TIMESTAMP" =~ ^[0-9]+$ || ! "$VALUE" =~ ^[0-9]+$ ]]; then
  echo "ERROR: timestamp and value must be non-negative whole numbers." >&2
  exit 2
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
METRICS_DIR="${BACKUP_METRICS_DIR:-$ROOT_DIR/monitoring/node-exporter/textfile}"
METRICS_FILE="$METRICS_DIR/postgres_backup.prom"

# This directory contains metrics only, never database dumps or credentials.
umask 022
mkdir -p "$METRICS_DIR"
chmod 0755 "$METRICS_DIR"

read_metric() {
  local metric="$1"
  local fallback="$2"
  local value=""
  if [[ -f "$METRICS_FILE" ]]; then
    value="$(awk -v metric="$metric" '$1 == metric { print $2; exit }' "$METRICS_FILE")"
  fi
  printf '%s' "${value:-$fallback}"
}

backup_last_run="$(read_metric server_operations_postgres_backup_last_run_timestamp_seconds 0)"
backup_last_status="$(read_metric server_operations_postgres_backup_last_status 0)"
backup_last_success="$(read_metric server_operations_postgres_backup_last_success_timestamp_seconds 0)"
backup_last_size="$(read_metric server_operations_postgres_backup_last_size_bytes 0)"
restore_last_run="$(read_metric server_operations_postgres_restore_test_last_run_timestamp_seconds 0)"
restore_last_status="$(read_metric server_operations_postgres_restore_test_last_status 0)"
restore_last_success="$(read_metric server_operations_postgres_restore_test_last_success_timestamp_seconds 0)"
restore_last_tables="$(read_metric server_operations_postgres_restore_test_last_table_count 0)"

case "$TASK" in
  backup)
    backup_last_run="$RUN_TIMESTAMP"
    if [[ "$RESULT" == "success" ]]; then
      backup_last_status=1
      backup_last_success="$RUN_TIMESTAMP"
      backup_last_size="$VALUE"
    else
      backup_last_status=0
    fi
    ;;
  restore)
    restore_last_run="$RUN_TIMESTAMP"
    if [[ "$RESULT" == "success" ]]; then
      restore_last_status=1
      restore_last_success="$RUN_TIMESTAMP"
      restore_last_tables="$VALUE"
    else
      restore_last_status=0
    fi
    ;;
esac

tmp_file="$(mktemp "$METRICS_DIR/.postgres_backup.prom.tmp.XXXXXX")"
cleanup() { rm -f "$tmp_file"; }
trap cleanup EXIT

cat > "$tmp_file" <<METRICS
# HELP server_operations_postgres_backup_last_run_timestamp_seconds Unix timestamp of the most recent PostgreSQL backup attempt.
# TYPE server_operations_postgres_backup_last_run_timestamp_seconds gauge
server_operations_postgres_backup_last_run_timestamp_seconds $backup_last_run
# HELP server_operations_postgres_backup_last_status Whether the most recent PostgreSQL backup attempt succeeded (1) or failed (0).
# TYPE server_operations_postgres_backup_last_status gauge
server_operations_postgres_backup_last_status $backup_last_status
# HELP server_operations_postgres_backup_last_success_timestamp_seconds Unix timestamp of the most recent successful PostgreSQL backup.
# TYPE server_operations_postgres_backup_last_success_timestamp_seconds gauge
server_operations_postgres_backup_last_success_timestamp_seconds $backup_last_success
# HELP server_operations_postgres_backup_last_size_bytes Size in bytes of the most recent successful PostgreSQL backup.
# TYPE server_operations_postgres_backup_last_size_bytes gauge
server_operations_postgres_backup_last_size_bytes $backup_last_size
# HELP server_operations_postgres_restore_test_last_run_timestamp_seconds Unix timestamp of the most recent isolated PostgreSQL restore-test attempt.
# TYPE server_operations_postgres_restore_test_last_run_timestamp_seconds gauge
server_operations_postgres_restore_test_last_run_timestamp_seconds $restore_last_run
# HELP server_operations_postgres_restore_test_last_status Whether the most recent isolated PostgreSQL restore test succeeded (1) or failed (0).
# TYPE server_operations_postgres_restore_test_last_status gauge
server_operations_postgres_restore_test_last_status $restore_last_status
# HELP server_operations_postgres_restore_test_last_success_timestamp_seconds Unix timestamp of the most recent successful isolated PostgreSQL restore test.
# TYPE server_operations_postgres_restore_test_last_success_timestamp_seconds gauge
server_operations_postgres_restore_test_last_success_timestamp_seconds $restore_last_success
# HELP server_operations_postgres_restore_test_last_table_count Number of public base tables restored by the most recent successful restore test.
# TYPE server_operations_postgres_restore_test_last_table_count gauge
server_operations_postgres_restore_test_last_table_count $restore_last_tables
METRICS

chmod 0644 "$tmp_file"
mv -f "$tmp_file" "$METRICS_FILE"
trap - EXIT
printf 'Updated PostgreSQL backup metrics: %s\n' "$METRICS_FILE"
