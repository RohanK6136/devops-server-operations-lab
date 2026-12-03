#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT="${1:-$ROOT_DIR/evidence/benchmark-$STAMP.txt}"
mkdir -p "$(dirname "$OUT")"

{
  echo "DevOps Lab benchmark snapshot"
  echo "Captured (UTC): $(date -u --iso-8601=seconds)"
  echo
  echo "== Host =="
  hostnamectl 2>/dev/null || hostname
  uptime
  echo
  echo "== CPU =="
  lscpu | sed -n '1,18p' || true
  echo
  echo "== Memory =="
  free -h
  echo
  echo "== Filesystems =="
  df -hT
  echo
  echo "== VM samples (5 seconds) =="
  vmstat 1 5 || true
  echo
  echo "== Compose services =="
  docker compose ps
  echo
  echo "== Container resource snapshot =="
  docker stats --no-stream --format 'table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}\t{{.NetIO}}\t{{.BlockIO}}'
  echo
  echo "== Docker disk usage =="
  docker system df
  echo
  echo "== Local HTTP health =="
  "$ROOT_DIR/ops/verify-stack.sh" || true
} | tee "$OUT"

echo "Benchmark snapshot saved to: $OUT"
