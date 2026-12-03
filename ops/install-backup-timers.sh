#!/usr/bin/env bash
set -Eeuo pipefail
SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/systemd" && pwd)"
INSTALL_DIR="${1:-/opt/server-operations-lab}"

if [[ "$EUID" -ne 0 ]]; then
  echo "Run with sudo: sudo $0 [absolute-project-directory]" >&2
  exit 1
fi
if [[ "$INSTALL_DIR" != /* || ! -f "$INSTALL_DIR/.env" ]]; then
  echo "Project directory must be an absolute path containing the protected .env file." >&2
  exit 1
fi
for unit in server-operations-lab-backup.service server-operations-lab-backup.timer server-operations-lab-restore-test.service server-operations-lab-restore-test.timer; do
  sed "s|/opt/server-operations-lab|$INSTALL_DIR|g" "$SOURCE_DIR/$unit" > "/etc/systemd/system/$unit"
  chmod 0644 "/etc/systemd/system/$unit"
done
systemctl daemon-reload
systemctl enable --now server-operations-lab-backup.timer server-operations-lab-restore-test.timer
systemctl list-timers --all 'server-operations-lab-*'
