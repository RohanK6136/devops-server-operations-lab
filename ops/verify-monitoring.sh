#!/usr/bin/env bash
set -Eeuo pipefail

# Verify that the local monitoring endpoints respond and that Prometheus
# reports the expected scrape jobs and all five internal HTTP probes as UP.
# Override the URLs through environment variables when using non-default ports.

PROMETHEUS_URL="${PROMETHEUS_URL:-http://127.0.0.1:${PROMETHEUS_PORT:-9090}}"
GRAFANA_URL="${GRAFANA_URL:-http://127.0.0.1:${GRAFANA_PORT:-3000}}"
UPTIME_KUMA_URL="${UPTIME_KUMA_URL:-http://127.0.0.1:${UPTIME_KUMA_PORT:-3001}}"
ALERTMANAGER_URL="${ALERTMANAGER_URL:-http://127.0.0.1:${ALERTMANAGER_PORT:-9094}}"
MAILPIT_URL="${MAILPIT_URL:-http://127.0.0.1:${MAILPIT_PORT:-8026}}"

PROMETHEUS_URL="${PROMETHEUS_URL%/}"
GRAFANA_URL="${GRAFANA_URL%/}"
UPTIME_KUMA_URL="${UPTIME_KUMA_URL%/}"
ALERTMANAGER_URL="${ALERTMANAGER_URL%/}"
MAILPIT_URL="${MAILPIT_URL%/}"

for dependency in curl python3; do
  if ! command -v "$dependency" >/dev/null 2>&1; then
    echo "ERROR: required command not found: $dependency" >&2
    exit 2
  fi
done

failures=0

check_http() {
  local label="$1"
  local url="$2"
  local status

  status="$(curl --silent --show-error --location --max-time 8 \
    --output /dev/null --write-out '%{http_code}' "$url" 2>/dev/null || true)"

  if [[ "$status" =~ ^2[0-9][0-9]$ ]]; then
    printf 'PASS %-22s %s (HTTP %s)\n' "$label" "$url" "$status"
  else
    printf 'FAIL %-22s %s (HTTP %s)\n' "$label" "$url" "${status:-no-response}" >&2
    failures=$((failures + 1))
  fi
}

check_http "Prometheus readiness" "$PROMETHEUS_URL/-/ready"
check_http "Grafana health" "$GRAFANA_URL/api/health"
check_http "Uptime Kuma UI" "$UPTIME_KUMA_URL/"
check_http "Alertmanager readiness" "$ALERTMANAGER_URL/-/ready"
check_http "Mailpit inbox" "$MAILPIT_URL/"

if curl --silent --show-error --fail --max-time 8 \
  "$PROMETHEUS_URL/-/ready" >/dev/null 2>&1; then
  up_payload="$(curl --silent --show-error --fail --max-time 10 --get \
    --data-urlencode 'query=up' "$PROMETHEUS_URL/api/v1/query")"
  probe_payload="$(curl --silent --show-error --fail --max-time 10 --get \
    --data-urlencode 'query=probe_success{job="blackbox-web"}' \
    "$PROMETHEUS_URL/api/v1/query")"

  if python3 - "$up_payload" "$probe_payload" <<'PY'
import json
import sys

expected_jobs = {
    "prometheus",
    "api",
    "postgres",
    "host",
    "containers",
    "blackbox-web",
    "alertmanager",
}
expected_probes = {
    "http://web/health",
    "http://api:3000/health",
    "http://company/health",
    "http://shop/health",
    "http://admin/health",
}

def result_rows(payload_text, label):
    payload = json.loads(payload_text)
    if payload.get("status") != "success":
        raise ValueError(f"{label}: Prometheus API did not return success")
    return payload.get("data", {}).get("result", [])

try:
    up_rows = result_rows(sys.argv[1], "up")
    jobs_found = {row.get("metric", {}).get("job") for row in up_rows}
    missing_jobs = expected_jobs - jobs_found
    if missing_jobs:
        raise ValueError("Missing Prometheus scrape jobs: " + ", ".join(sorted(missing_jobs)))

    down_rows = []
    for row in up_rows:
        metric = row.get("metric", {})
        value = row.get("value", ["", ""])
        if metric.get("job") in expected_jobs and (len(value) < 2 or float(value[1]) != 1.0):
            down_rows.append(f'{metric.get("job", "unknown")} / {metric.get("instance", "unknown")}')
    if down_rows:
        raise ValueError("Scrape targets not UP: " + ", ".join(down_rows))
    print(f"PASS Prometheus scrape jobs: {len(expected_jobs)} expected jobs present; {len(up_rows)} targets UP")

    probe_rows = result_rows(sys.argv[2], "probe_success")
    probes_found = {row.get("metric", {}).get("instance") for row in probe_rows}
    missing_probes = expected_probes - probes_found
    if missing_probes:
        raise ValueError("Missing Blackbox probes: " + ", ".join(sorted(missing_probes)))

    failed_probes = []
    for row in probe_rows:
        metric = row.get("metric", {})
        value = row.get("value", ["", ""])
        if metric.get("instance") in expected_probes and (len(value) < 2 or float(value[1]) != 1.0):
            failed_probes.append(metric.get("instance", "unknown"))
    if failed_probes:
        raise ValueError("Blackbox probes failing: " + ", ".join(failed_probes))
    print(f"PASS Blackbox HTTP probes: all {len(expected_probes)} expected endpoints returned success")
except (ValueError, TypeError, KeyError, json.JSONDecodeError) as exc:
    print(f"FAIL Prometheus monitoring validation: {exc}", file=sys.stderr)
    sys.exit(1)
PY
  then
    :
  else
    failures=$((failures + 1))
  fi
else
  echo "SKIP Prometheus metric queries because the readiness endpoint is unavailable." >&2
fi

if (( failures > 0 )); then
  printf '\nMonitoring verification failed: %s check(s) need attention.\n' "$failures" >&2
  exit 1
fi

cat <<'EOF'

Monitoring endpoint checks passed.
Note: this script verifies Uptime Kuma's web UI is reachable. Confirm that
Company, Shop, Admin and API monitors are created in Uptime Kuma and that
DOWN/recovery notifications work; monitor configuration is not inferred
from the UI health response.
EOF
