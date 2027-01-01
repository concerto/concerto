#!/usr/bin/env bash
set -euo pipefail

case "${1:-}" in
  remove|purge)
    if [ -d /run/systemd/system ] && command -v systemctl >/dev/null 2>&1; then
      systemctl stop concerto.service || true
      systemctl disable concerto.service || true
    fi
    ;;
esac
