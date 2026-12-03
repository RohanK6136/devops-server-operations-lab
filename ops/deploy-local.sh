#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if [[ ! -f .env ]]; then
  echo "ERROR: .env is missing. Copy .env.example to .env and set unique credentials first." >&2
  exit 1
fi
if ! command -v docker >/dev/null 2>&1; then
  echo "ERROR: Docker CLI is not installed or not on PATH." >&2
  exit 1
fi
docker compose version >/dev/null

if [[ -d .git ]]; then
  git pull --ff-only
else
  echo "ERROR: run this script from a Git clone so the source can be updated safely." >&2
  exit 1
fi

if [[ -f .env.public ]]; then
  docker compose --env-file .env --env-file .env.public -f docker-compose.yml -f docker-compose.public.yml --profile public config --quiet
  docker compose --env-file .env --env-file .env.public -f docker-compose.yml -f docker-compose.public.yml --profile public up -d --build
else
  docker compose --env-file .env -f docker-compose.yml config --quiet
  docker compose --env-file .env -f docker-compose.yml up -d --build
fi

docker compose ps
"$ROOT_DIR/ops/verify-stack.sh"
