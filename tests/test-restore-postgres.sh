#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

PROJECT_DIR="$TMP_DIR/project"
FAKE_BIN="$TMP_DIR/bin"
mkdir -p "$PROJECT_DIR/ops" "$PROJECT_DIR/backups" "$FAKE_BIN"
cp "$ROOT_DIR/ops/restore-test.sh" "$PROJECT_DIR/ops/restore-test.sh"
cp "$ROOT_DIR/ops/write-backup-metrics.sh" "$PROJECT_DIR/ops/write-backup-metrics.sh"
cat > "$PROJECT_DIR/.env" <<'ENV'
POSTGRES_DB=restore_test_db
POSTGRES_USER=restore_test_user
ENV

cat > "$PROJECT_DIR/backups/restore_test_db_fixture.dump" <<'DUMP'
fixture database archive used by the mocked restore test
DUMP
sha256sum "$PROJECT_DIR/backups/restore_test_db_fixture.dump" > "$PROJECT_DIR/backups/restore_test_db_fixture.dump.sha256"

cat > "$FAKE_BIN/docker" <<'DOCKER'
#!/usr/bin/env bash
set -Eeuo pipefail
printf '%s\n' "$*" >> "$FAKE_DOCKER_LOG"
case "$*" in
  *"pg_restore --list"*) exit 0 ;;
  *" createdb "*) exit 0 ;;
  *" pg_restore "*) cat >/dev/null; exit 0 ;;
  *" psql "*) printf '%s\n' "${FAKE_TABLE_COUNT:-2}"; exit 0 ;;
  *" dropdb "*)
    if [[ "${FAKE_DROP_FAIL:-0}" == "1" ]]; then exit 9; fi
    exit 0
    ;;
  *) echo "Unexpected mocked docker command: $*" >&2; exit 99 ;;
esac
DOCKER
chmod +x "$FAKE_BIN/docker" "$PROJECT_DIR/ops/restore-test.sh" "$PROJECT_DIR/ops/write-backup-metrics.sh"

run_restore() {
  local expected_status="$1"
  local table_count="$2"
  local drop_fail="${3:-0}"
  local use_default_backup="${4:-false}"
  local output status=0
  : > "$TMP_DIR/docker.log"
  if [[ "$use_default_backup" == "true" ]]; then
    if output="$(PATH="$FAKE_BIN:$PATH" \
        FAKE_DOCKER_LOG="$TMP_DIR/docker.log" \
        FAKE_TABLE_COUNT="$table_count" \
        FAKE_DROP_FAIL="$drop_fail" \
        BACKUP_DIR="$PROJECT_DIR/backups" \
        "$PROJECT_DIR/ops/restore-test.sh" 2>&1)"; then
      status=0
    else
      status=$?
    fi
  else
    if output="$(PATH="$FAKE_BIN:$PATH" \
        FAKE_DOCKER_LOG="$TMP_DIR/docker.log" \
        FAKE_TABLE_COUNT="$table_count" \
        FAKE_DROP_FAIL="$drop_fail" \
        "$PROJECT_DIR/ops/restore-test.sh" "$PROJECT_DIR/backups/restore_test_db_fixture.dump" 2>&1)"; then
      status=0
    else
      status=$?
    fi
  fi
  if [[ "$status" -ne "$expected_status" ]]; then
    printf 'FAIL expected exit %s, received %s\n%s\n' "$expected_status" "$status" "$output" >&2
    exit 1
  fi
  printf '%s\n' "$output"
}

success_output="$(run_restore 0 2)"
grep -q 'public tables restored: 2' <<< "$success_output"
grep -q 'dropdb' "$TMP_DIR/docker.log"
METRICS_FILE="$PROJECT_DIR/monitoring/node-exporter/textfile/postgres_backup.prom"
grep -q '^server_operations_postgres_restore_test_last_status 1
default_output="$(run_restore 0 2 0 true)"
grep -q 'public tables restored: 2' <<< "$default_output"
printf 'PASS latest backup is discovered when no file argument is supplied\n'

zero_output="$(run_restore 1 0)"
grep -q 'contains no public base tables' <<< "$zero_output"
grep -q 'dropdb' "$TMP_DIR/docker.log"
printf 'PASS zero-table restore is rejected and temporary database is dropped\n'
grep -q '^server_operations_postgres_restore_test_last_status 0
invalid_output="$(run_restore 1 invalid)"
grep -q 'invalid public table count' <<< "$invalid_output"
grep -q 'dropdb' "$TMP_DIR/docker.log"
printf 'PASS invalid table-count output is rejected and temporary database is dropped\n'

drop_output="$(run_restore 1 2 1)"
grep -q 'failed to drop temporary restore database' <<< "$drop_output"
printf 'PASS cleanup failure is reported as a failed restore verification\n'

printf '\nAll PostgreSQL restore guard tests passed.\n'
 "$METRICS_FILE"
grep -q '^server_operations_postgres_restore_test_last_table_count 2
default_output="$(run_restore 0 2 0 true)"
grep -q 'public tables restored: 2' <<< "$default_output"
printf 'PASS latest backup is discovered when no file argument is supplied\n'

zero_output="$(run_restore 1 0)"
grep -q 'contains no public base tables' <<< "$zero_output"
grep -q 'dropdb' "$TMP_DIR/docker.log"
printf 'PASS zero-table restore is rejected and temporary database is dropped\n'

invalid_output="$(run_restore 1 invalid)"
grep -q 'invalid public table count' <<< "$invalid_output"
grep -q 'dropdb' "$TMP_DIR/docker.log"
printf 'PASS invalid table-count output is rejected and temporary database is dropped\n'

drop_output="$(run_restore 1 2 1)"
grep -q 'failed to drop temporary restore database' <<< "$drop_output"
printf 'PASS cleanup failure is reported as a failed restore verification\n'

printf '\nAll PostgreSQL restore guard tests passed.\n'
 "$METRICS_FILE"
printf 'PASS restore with public tables succeeds, is recorded in metrics and temporary database is dropped\n'

default_output="$(run_restore 0 2 0 true)"
grep -q 'public tables restored: 2' <<< "$default_output"
printf 'PASS latest backup is discovered when no file argument is supplied\n'

zero_output="$(run_restore 1 0)"
grep -q 'contains no public base tables' <<< "$zero_output"
grep -q 'dropdb' "$TMP_DIR/docker.log"
printf 'PASS zero-table restore is rejected and temporary database is dropped\n'

invalid_output="$(run_restore 1 invalid)"
grep -q 'invalid public table count' <<< "$invalid_output"
grep -q 'dropdb' "$TMP_DIR/docker.log"
printf 'PASS invalid table-count output is rejected and temporary database is dropped\n'

drop_output="$(run_restore 1 2 1)"
grep -q 'failed to drop temporary restore database' <<< "$drop_output"
printf 'PASS cleanup failure is reported as a failed restore verification\n'

printf '\nAll PostgreSQL restore guard tests passed.\n'
 "$METRICS_FILE"
grep -q '^server_operations_postgres_restore_test_last_table_count 2
invalid_output="$(run_restore 1 invalid)"
grep -q 'invalid public table count' <<< "$invalid_output"
grep -q 'dropdb' "$TMP_DIR/docker.log"
printf 'PASS invalid table-count output is rejected and temporary database is dropped\n'

drop_output="$(run_restore 1 2 1)"
grep -q 'failed to drop temporary restore database' <<< "$drop_output"
printf 'PASS cleanup failure is reported as a failed restore verification\n'

printf '\nAll PostgreSQL restore guard tests passed.\n'
 "$METRICS_FILE"
grep -q '^server_operations_postgres_restore_test_last_table_count 2
default_output="$(run_restore 0 2 0 true)"
grep -q 'public tables restored: 2' <<< "$default_output"
printf 'PASS latest backup is discovered when no file argument is supplied\n'

zero_output="$(run_restore 1 0)"
grep -q 'contains no public base tables' <<< "$zero_output"
grep -q 'dropdb' "$TMP_DIR/docker.log"
printf 'PASS zero-table restore is rejected and temporary database is dropped\n'

invalid_output="$(run_restore 1 invalid)"
grep -q 'invalid public table count' <<< "$invalid_output"
grep -q 'dropdb' "$TMP_DIR/docker.log"
printf 'PASS invalid table-count output is rejected and temporary database is dropped\n'

drop_output="$(run_restore 1 2 1)"
grep -q 'failed to drop temporary restore database' <<< "$drop_output"
printf 'PASS cleanup failure is reported as a failed restore verification\n'

printf '\nAll PostgreSQL restore guard tests passed.\n'
 "$METRICS_FILE"
printf 'PASS restore with public tables succeeds, is recorded in metrics and temporary database is dropped\n'

default_output="$(run_restore 0 2 0 true)"
grep -q 'public tables restored: 2' <<< "$default_output"
printf 'PASS latest backup is discovered when no file argument is supplied\n'

zero_output="$(run_restore 1 0)"
grep -q 'contains no public base tables' <<< "$zero_output"
grep -q 'dropdb' "$TMP_DIR/docker.log"
printf 'PASS zero-table restore is rejected and temporary database is dropped\n'

invalid_output="$(run_restore 1 invalid)"
grep -q 'invalid public table count' <<< "$invalid_output"
grep -q 'dropdb' "$TMP_DIR/docker.log"
printf 'PASS invalid table-count output is rejected and temporary database is dropped\n'

drop_output="$(run_restore 1 2 1)"
grep -q 'failed to drop temporary restore database' <<< "$drop_output"
printf 'PASS cleanup failure is reported as a failed restore verification\n'

printf '\nAll PostgreSQL restore guard tests passed.\n'
 "$METRICS_FILE"
printf 'PASS failed restore attempt preserves the last successful restore metadata\n'

invalid_output="$(run_restore 1 invalid)"
grep -q 'invalid public table count' <<< "$invalid_output"
grep -q 'dropdb' "$TMP_DIR/docker.log"
printf 'PASS invalid table-count output is rejected and temporary database is dropped\n'

drop_output="$(run_restore 1 2 1)"
grep -q 'failed to drop temporary restore database' <<< "$drop_output"
printf 'PASS cleanup failure is reported as a failed restore verification\n'

printf '\nAll PostgreSQL restore guard tests passed.\n'
 "$METRICS_FILE"
grep -q '^server_operations_postgres_restore_test_last_table_count 2
default_output="$(run_restore 0 2 0 true)"
grep -q 'public tables restored: 2' <<< "$default_output"
printf 'PASS latest backup is discovered when no file argument is supplied\n'

zero_output="$(run_restore 1 0)"
grep -q 'contains no public base tables' <<< "$zero_output"
grep -q 'dropdb' "$TMP_DIR/docker.log"
printf 'PASS zero-table restore is rejected and temporary database is dropped\n'

invalid_output="$(run_restore 1 invalid)"
grep -q 'invalid public table count' <<< "$invalid_output"
grep -q 'dropdb' "$TMP_DIR/docker.log"
printf 'PASS invalid table-count output is rejected and temporary database is dropped\n'

drop_output="$(run_restore 1 2 1)"
grep -q 'failed to drop temporary restore database' <<< "$drop_output"
printf 'PASS cleanup failure is reported as a failed restore verification\n'

printf '\nAll PostgreSQL restore guard tests passed.\n'
 "$METRICS_FILE"
printf 'PASS restore with public tables succeeds, is recorded in metrics and temporary database is dropped\n'

default_output="$(run_restore 0 2 0 true)"
grep -q 'public tables restored: 2' <<< "$default_output"
printf 'PASS latest backup is discovered when no file argument is supplied\n'

zero_output="$(run_restore 1 0)"
grep -q 'contains no public base tables' <<< "$zero_output"
grep -q 'dropdb' "$TMP_DIR/docker.log"
printf 'PASS zero-table restore is rejected and temporary database is dropped\n'

invalid_output="$(run_restore 1 invalid)"
grep -q 'invalid public table count' <<< "$invalid_output"
grep -q 'dropdb' "$TMP_DIR/docker.log"
printf 'PASS invalid table-count output is rejected and temporary database is dropped\n'

drop_output="$(run_restore 1 2 1)"
grep -q 'failed to drop temporary restore database' <<< "$drop_output"
printf 'PASS cleanup failure is reported as a failed restore verification\n'

printf '\nAll PostgreSQL restore guard tests passed.\n'
