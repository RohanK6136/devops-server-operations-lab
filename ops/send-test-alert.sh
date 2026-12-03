#!/usr/bin/env bash
set -Eeuo pipefail

# Submit a short-lived synthetic alert to the local Alertmanager API.
# The alert is routed to the Mailpit test inbox, never to an external mailbox.

ALERTMANAGER_URL="${ALERTMANAGER_URL:-http://127.0.0.1:${ALERTMANAGER_PORT:-9094}}"
ALERTMANAGER_URL="${ALERTMANAGER_URL%/}"

for dependency in curl python3; do
  if ! command -v "$dependency" >/dev/null 2>&1; then
    echo "ERROR: required command not found: $dependency" >&2
    exit 2
  fi
done

if ! curl --silent --show-error --fail --max-time 8 \
  "$ALERTMANAGER_URL/-/ready" >/dev/null; then
  echo "ERROR: Alertmanager is not ready at $ALERTMANAGER_URL" >&2
  exit 1
fi

python3 - <<'PY' | curl --silent --show-error --fail --max-time 10 \
  --request POST \
  --header 'Content-Type: application/json' \
  --data-binary @- \
  "$ALERTMANAGER_URL/api/v2/alerts"
import json
from datetime import datetime, timedelta, timezone

starts_at = datetime.now(timezone.utc)
ends_at = starts_at + timedelta(minutes=2)
alert = {
    "labels": {
        "alertname": "DevOpsLabNotificationTest",
        "severity": "info",
        "environment": "local",
    },
    "annotations": {
        "summary": "DevOps Lab Alertmanager notification test",
        "description": "Synthetic test alert. It is configured to resolve automatically after two minutes.",
    },
    "startsAt": starts_at.isoformat(),
    "endsAt": ends_at.isoformat(),
}
print(json.dumps([alert]))
PY

printf '\nSubmitted DevOpsLabNotificationTest to %s.\n' "$ALERTMANAGER_URL"
printf 'Open Mailpit at http://127.0.0.1:%s and look for the firing notification.\n' "${MAILPIT_PORT:-8026}"
printf 'The alert should resolve automatically after approximately two minutes; check for the resolved notification as well.\n'
