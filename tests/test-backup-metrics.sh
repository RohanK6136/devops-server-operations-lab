#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
METRICS_DIR="$TMP_DIR/textfile"
WRITER="$ROOT_DIR/ops/write-backup-metrics.sh"

write_metric() {
  BACKUP_METRICS_DIR="$METRICS_DIR" bash "$WRITER" "$@"
}

write_metric backup success 1700000000 4096 >/dev/null
METRICS_FILE="$METRICS_DIR/postgres_backup.prom"
[[ -f "$METRICS_FILE" ]]
[[ "$(stat -c '%a' "$METRICS_FILE")" == "644" ]]
grep -q '^server_operations_postgres_backup_last_status 1$' "$METRICS_FILE"
grep -q '^server_operations_postgres_backup_last_success_timestamp_seconds 1700000000$' "$METRICS_FILE"
grep -q '^server_operations_postgres_backup_last_size_bytes 4096$' "$METRICS_FILE"
printf 'PASS successful backup publishes timestamp, status and size with readable file permissions\n'

write_metric backup failure 1700000300 0 >/dev/null
grep -q '^server_operations_postgres_backup_last_run_timestamp_seconds 1700000300$' "$METRICS_FILE"
grep -q '^server_operations_postgres_backup_last_status 0$' "$METRICS_FILE"
grep -q '^server_operations_postgres_backup_last_success_timestamp_seconds 1700000000$' "$METRICS_FILE"
grep -q '^server_operations_postgres_backup_last_size_bytes 4096$' "$METRICS_FILE"
printf 'PASS failed backup updates attempt status but preserves last known good backup metadata\n'

write_metric restore success 1700000400 7 >/dev/null
grep -q '^server_operations_postgres_restore_test_last_status 1$' "$METRICS_FILE"
grep -q '^server_operations_postgres_restore_test_last_success_timestamp_seconds 1700000400$' "$METRICS_FILE"
grep -q '^server_operations_postgres_restore_test_last_table_count 7$' "$METRICS_FILE"
printf 'PASS successful restore test publishes timestamp and restored table count\n'

write_metric restore failure 1700000500 0 >/dev/null
grep -q '^server_operations_postgres_restore_test_last_run_timestamp_seconds 1700000500$' "$METRICS_FILE"
grep -q '^server_operations_postgres_restore_test_last_status 0$' "$METRICS_FILE"
grep -q '^server_operations_postgres_restore_test_last_success_timestamp_seconds 1700000400$' "$METRICS_FILE"
grep -q '^server_operations_postgres_restore_test_last_table_count 7$' "$METRICS_FILE"
printf 'PASS failed restore test preserves last successful restore metadata\n'

if write_metric invalid success nope 10 >/dev/null 2>&1; then
  echo 'FAIL invalid timestamps must be rejected' >&2
  exit 1
fi
printf 'PASS invalid metric input is rejected\n'
printf '\nAll PostgreSQL backup metrics tests passed.\n'
