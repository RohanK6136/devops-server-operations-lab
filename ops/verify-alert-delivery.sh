#!/usr/bin/env bash
set -Eeuo pipefail

# End-to-end local test for the Alertmanager -> Mailpit notification path.
# This only submits a synthetic alert; it does not stop or modify app services.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ALERTMANAGER_URL="${ALERTMANAGER_URL:-http://127.0.0.1:${ALERTMANAGER_PORT:-9094}}"
MAILPIT_URL="${MAILPIT_URL:-http://127.0.0.1:${MAILPIT_PORT:-8026}}"

export ALERTMANAGER_URL MAILPIT_URL

for dependency in curl python3; do
  if ! command -v "$dependency" >/dev/null 2>&1; then
    echo "ERROR: required command not found: $dependency" >&2
    exit 2
  fi
done

python3 - "$ROOT_DIR/ops/send-test-alert.sh" <<'PY'
import json
import os
import subprocess
import sys
import time
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

alertmanager_url = os.environ["ALERTMANAGER_URL"].rstrip("/")
mailpit_url = os.environ["MAILPIT_URL"].rstrip("/")
test_alert_name = "DevOpsLabNotificationTest"
timeout_seconds = 260
poll_interval_seconds = 5

def get_json(url):
    request = Request(url, headers={"Accept": "application/json"})
    with urlopen(request, timeout=10) as response:
        return json.loads(response.read().decode("utf-8"))

def get_search_results():
    query = urlencode({
        "query": f'subject:"{test_alert_name}"',
        "start": 0,
        "limit": 100,
    })
    payload = get_json(f"{mailpit_url}/api/v1/search?{query}")
    messages = payload.get("messages")
    if not isinstance(messages, list):
        raise RuntimeError("Mailpit search response did not contain a messages array")
    return messages

try:
    get_json(f"{alertmanager_url}/api/v2/status")
    before = get_search_results()
except (HTTPError, URLError, TimeoutError, json.JSONDecodeError, RuntimeError) as exc:
    print(f"ERROR: could not read Alertmanager/Mailpit before the test: {exc}", file=sys.stderr)
    sys.exit(1)

baseline_ids = {
    str(message.get("ID", message.get("id", "")))
    for message in before
}
baseline_ids.discard("")

print("Submitting the synthetic alert to the local Alertmanager...")
result = subprocess.run(["bash", sys.argv[1]], check=False)
if result.returncode != 0:
    sys.exit(result.returncode)

deadline = time.monotonic() + timeout_seconds
observed = {"firing": None, "resolved": None}
last_error = None

while time.monotonic() < deadline:
    try:
        messages = get_search_results()
        for message in messages:
            message_id = str(message.get("ID", message.get("id", "")))
            if not message_id or message_id in baseline_ids:
                continue

            subject = str(message.get("Subject", message.get("subject", "")))
            snippet = str(message.get("Snippet", message.get("snippet", "")))
            body = ""
            try:
                request = Request(f"{mailpit_url}/view/{message_id}.txt")
                with urlopen(request, timeout=10) as response:
                    body = response.read().decode("utf-8", errors="replace")
            except (HTTPError, URLError, TimeoutError):
                pass

            searchable = f"{subject} {snippet} {body}".lower()
            if test_alert_name.lower() not in searchable:
                continue

            if "firing" in searchable and observed["firing"] is None:
                observed["firing"] = subject or snippet or message_id
            if "resolved" in searchable and observed["resolved"] is None:
                observed["resolved"] = subject or snippet or message_id

        if all(observed.values()):
            print("PASS: Mailpit received both the firing and resolved test notifications.")
            print(f"Firing message: {observed['firing']}")
            print(f"Resolved message: {observed['resolved']}")
            sys.exit(0)
    except (HTTPError, URLError, TimeoutError, json.JSONDecodeError, RuntimeError) as exc:
        last_error = exc

    time.sleep(poll_interval_seconds)

print("FAIL: did not observe both firing and resolved messages in Mailpit.", file=sys.stderr)
print(f"Observed: {observed}", file=sys.stderr)
if last_error:
    print(f"Last Mailpit API error: {last_error}", file=sys.stderr)
print("Check Alertmanager delivery logs and the Mailpit inbox.", file=sys.stderr)
sys.exit(1)
PY
