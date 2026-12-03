#!/usr/bin/env bash
set -Eeuo pipefail
BASE_URL="${1:-http://127.0.0.1:${WEB_PORT:-8080}}"
check() {
  local path="$1"
  local url="${BASE_URL%/}/$path"
  if curl --fail --silent --show-error --max-time 8 "$url" >/dev/null; then
    printf 'PASS %s\n' "$url"
  else
    printf 'FAIL %s\n' "$url" >&2
    return 1
  fi
}
check health
check company/health
check shop/health
check admin/health
check company/
check shop/
check admin/
check api/health
