#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
read_env_value() {
  local key="$1"
  if [[ -f "$ROOT_DIR/.env" ]]; then
    sed -n "s/^$key=//p" "$ROOT_DIR/.env" | tail -n 1
  fi
}
CONFIG_BIND_IP="${WEB_BIND_IP:-$(read_env_value WEB_BIND_IP)}"
CONFIG_PORT="${WEB_PORT:-$(read_env_value WEB_PORT)}"
case "$CONFIG_BIND_IP" in
  ""|127.0.0.1|localhost|0.0.0.0) DEFAULT_HOST=127.0.0.1 ;;
  *) DEFAULT_HOST="$CONFIG_BIND_IP" ;;
esac
BASE_URL="${1:-http://$DEFAULT_HOST:${CONFIG_PORT:-8088}}"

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
