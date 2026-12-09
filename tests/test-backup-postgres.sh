#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
PROJECT_DIR="$TMP_DIR/project"
FAKE_BIN="$TMP_DIR/bin"
BACKUP_DIR="$PROJECT_DIR/backups with spaces"
mkdir -p "$PROJECT_DIR/ops" "$FAKE_BIN" "$BACKUP_DIR"
cp "$ROOT_DIR/ops/backup-postgres.sh" "$PROJECT_DIR/ops/backup-postgres.sh"
cp "$ROOT_DIR/ops/write-backup-metrics.sh" "$PROJECT_DIR/ops/write-backup-metrics.sh"
cat > "$PROJECT_DIR/.env" <<'ENV'
POSTGRES_DB=backup_test_db
POSTGRES_USER=backup_test_user
ENV

cat > "$FAKE_BIN/docker" <<'DOCKER'
#!/usr/bin/env bash
set -Eeuo pipefail
printf '%s\n' "$*" >> "$FAKE_DOCKER_LOG"
case "$*" in
  *" pg_dump "*) printf 'mock PostgreSQL custom archive data\n' ;;
  *" pg_restore --list"*)
    cat >/dev/null
    if [[ "$FAKE_RESTORE_LIST_FAIL" == "1" ]]; then exit 1; fi
    ;;
  *) echo "Unexpected mocked docker command: $*" >&2; exit 99 ;;
esac
DOCKER
chmod +x "$FAKE_BIN/docker" "$PROJECT_DIR/ops/backup-postgres.sh"

run_backup() {
  local expected_status="$1"
  local retention="$2"
  local restore_list_fail="$3"
  local output status=0
  : > "$TMP_DIR/docker.log"
  if output="$(PATH="$FAKE_BIN:$PATH" \
      FAKE_DOCKER_LOG="$TMP_DIR/docker.log" \
      BACKUP_DIR="$BACKUP_DIR" \
      BACKUP_RETENTION_DAYS="$retention" \
      FAKE_RESTORE_LIST_FAIL="$restore_list_fail" \
      "$PROJECT_DIR/ops/backup-postgres.sh" 2>&1)"; then
    status=0
  else
    status=$?
  fi
  if [[ "$status" -ne "$expected_status" ]]; then
    printf 'FAIL expected exit %s, received %s\n%s\n' "$expected_status" "$status" "$output" >&2
    exit 1
  fi
  printf '%s\n' "$output"
}

METRICS_FILE="$PROJECT_DIR/monitoring/node-exporter/textfile/postgres_backup.prom"
run_backup 0 14 0 >/dev/null
first_dump="$(find "$BACKUP_DIR" -maxdepth 1 -type f -name 'backup_test_db_*.dump' -print -quit)"
[[ -n "$first_dump" && -f "$first_dump.sha256" ]]
[[ "$(stat -c '%a' "$first_dump")" == "600" ]]
[[ "$(stat -c '%a' "$first_dump.sha256")" == "600" ]]
(cd "$BACKUP_DIR" && sha256sum --check "$(basename "$first_dump").sha256") >/dev/null
grep -q '^server_operations_postgres_backup_last_status 1$' "$METRICS_FILE"
first_success="$(awk '$1 == "server_operations_postgres_backup_last_success_timestamp_seconds" {print $2}' "$METRICS_FILE")"
grep -q "^server_operations_postgres_backup_last_size_bytes $(stat -c '%s' "$first_dump")$" "$METRICS_FILE"
printf 'PASS backup/checksum permissions, checksum validation and successful metrics\n'

run_backup 0 14 0 >/dev/null
DUMP_COUNT="$(find "$BACKUP_DIR" -maxdepth 1 -type f -name 'backup_test_db_*.dump' | wc -l | tr -d ' ')"
[[ "$DUMP_COUNT" == "2" ]]
printf 'PASS repeated backups use distinct filenames\n'

invalid_output="$(run_backup 1 0 0)"
grep -q 'BACKUP_RETENTION_DAYS must be a positive whole number' <<< "$invalid_output"
printf 'PASS invalid retention value is rejected\n'

before_count="$(find "$BACKUP_DIR" -maxdepth 1 -type f -name 'backup_test_db_*.dump' | wc -l | tr -d ' ')"
failed_output="$(run_backup 1 14 1)"
after_count="$(find "$BACKUP_DIR" -maxdepth 1 -type f -name 'backup_test_db_*.dump' | wc -l | tr -d ' ')"
[[ "$before_count" == "$after_count" ]]
if find "$BACKUP_DIR" -maxdepth 1 -type f -name '*.tmp' | grep -q .; then
  echo 'FAIL temporary backup files were left behind after archive validation failure' >&2
  exit 1
fi
grep -q '^server_operations_postgres_backup_last_status 0$' "$METRICS_FILE"
current_success="$(awk '$1 == "server_operations_postgres_backup_last_success_timestamp_seconds" {print $2}' "$METRICS_FILE")"
[[ "$current_success" == "$first_success" ]]
printf 'PASS failed backup is recorded without erasing last successful backup metadata\n'

printf '\nAll PostgreSQL backup guard tests passed.\n'
