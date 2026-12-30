#!/usr/bin/env bash
set -euo pipefail

if [ -d /run/systemd/system ] && command -v systemctl >/dev/null 2>&1; then
  systemctl daemon-reload || true
fi

if [ "${1:-}" = "purge" ]; then
  rm -f /etc/concerto/secret.env
  rm -rf /var/cache/concerto
  rmdir /etc/concerto 2>/dev/null || true

  # TODO: Confirm whether `apt purge concerto` should delete user data in
  # /var/lib/concerto (SQLite DBs and uploaded media) or leave it intact.
  # Keeping it by default for safety until decided.
fi
