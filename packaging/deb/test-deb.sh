#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo "Usage: $0 /path/to/concerto_*.deb" >&2
  exit 2
fi

DEB_PATH="$(realpath "$1")"
if [ ! -f "$DEB_PATH" ]; then
  echo "ERROR: Package file not found: ${DEB_PATH}" >&2
  exit 1
fi

MODERN_UA="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36"
SERVER_PID=""
SERVER_LOG="/tmp/concerto-test-server.log"

cleanup() {
  if [ -n "$SERVER_PID" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
    kill "$SERVER_PID" 2>/dev/null || true
    wait "$SERVER_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT

echo "=== 1. Clean install ==="
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "$DEB_PATH" curl

echo "=== 2. User, config, and secret permissions ==="
id concerto
secret_meta="$(stat -c '%a %U:%G' /etc/concerto/secret.env)"
env_meta="$(stat -c '%a %U:%G' /etc/concerto/concerto.env)"
test "$secret_meta" = "640 root:concerto"
test "$env_meta" = "640 root:concerto"
grep -qE '^SECRET_KEY_BASE=[0-9a-f]{128}$' /etc/concerto/secret.env

echo "=== 3. Database preparation as unprivileged user ==="
# shellcheck disable=SC2016
runuser -u concerto -- bash -euo pipefail -c '
  set -a
  source /etc/concerto/secret.env
  source /etc/concerto/concerto.env
  set +a
  export RAILS_ENV=production
  export BUNDLE_DEPLOYMENT=1
  export BUNDLE_PATH=/opt/concerto/bundle
  export BUNDLE_WITHOUT=development:test
  export PATH="/opt/concerto/ruby/bin:${PATH}"
  /opt/concerto/bin/concerto-prepare
'

for db in production.sqlite3 production_cache.sqlite3 production_queue.sqlite3 production_cable.sqlite3; do
  test -f "/var/lib/concerto/storage/${db}"
  echo "Verified DB: ${db}"
done

echo "=== 4. Native libvips check via concerto-rails wrapper ==="
/usr/bin/concerto-rails runner \
  'require "vips"; img = Vips::Image.black(16, 16).resize(0.5); raise "bad size: #{img.width}" unless img.width == 8; puts "vips ok"'

echo "=== 5. Seed minimal smoke-test screen (offline) ==="
screen_id="$(/usr/bin/concerto-rails runner '
  g = Group.find_or_create_by!(name: "Smoke Test Group")
  t = Template.find_or_create_by!(name: "Smoke Test Template", author: "CI")
  s = Screen.find_or_create_by!(name: "Smoke Test Screen", template: t, group: g)
  puts s.id
' | tail -n1)"
test -n "$screen_id"
echo "Smoke-test screen id: ${screen_id}"

echo "=== 6. Boot server as concerto and probe HTTP endpoints + assets ==="
# shellcheck disable=SC2016
runuser -u concerto -- bash -euo pipefail -c '
  set -a
  source /etc/concerto/secret.env
  source /etc/concerto/concerto.env
  set +a
  export RAILS_ENV=production
  export BUNDLE_DEPLOYMENT=1
  export BUNDLE_PATH=/opt/concerto/bundle
  export BUNDLE_WITHOUT=development:test
  export PATH="/opt/concerto/ruby/bin:${PATH}"
  exec /opt/concerto/bin/concerto-server
' >"$SERVER_LOG" 2>&1 &
SERVER_PID=$!

healthy=0
for _ in $(seq 1 30); do
  if ! kill -0 "$SERVER_PID" 2>/dev/null; then
    echo "ERROR: Server process exited early:" >&2
    cat "$SERVER_LOG" >&2
    exit 1
  fi
  if curl -sf http://127.0.0.1:3000/up >/dev/null; then
    healthy=1
    break
  fi
  sleep 1
done

if [ "$healthy" -ne 1 ]; then
  echo "ERROR: Server did not become healthy on /up within 30s:" >&2
  cat "$SERVER_LOG" >&2
  exit 1
fi
echo "/up -> 200 OK"

root_html="$(curl -fsSL -A "$MODERN_UA" http://127.0.0.1:3000/)"
asset_path="$(grep -oE '/assets/[^"'\'' )>]+\.(css|js)' <<< "$root_html" | head -n1 || true)"
if [ -z "$asset_path" ]; then
  echo "ERROR: Could not find a /assets/ reference in GET / response" >&2
  exit 1
fi
curl -fsS -A "$MODERN_UA" "http://127.0.0.1:3000${asset_path}" >/dev/null
echo "GET / and ${asset_path} -> 200 OK"

player_html="$(curl -fsSL -A "$MODERN_UA" "http://127.0.0.1:3000/frontend/${screen_id}")"
vite_path="$(grep -oE '/vite/[^"'\'' )>]+\.(js|css)' <<< "$player_html" | head -n1 || true)"
if [ -z "$vite_path" ]; then
  echo "ERROR: Could not find a /vite/ reference in GET /frontend/${screen_id} response" >&2
  exit 1
fi
curl -fsS -A "$MODERN_UA" "http://127.0.0.1:3000${vite_path}" >/dev/null
echo "GET /frontend/${screen_id} and ${vite_path} -> 200 OK"

cleanup
SERVER_PID=""

echo "=== 7. Upgrade preservation check ==="
# TODO: Once the first .deb release is published on GitHub Releases, also test
# upgrading from the previous release's .deb to this newly built package.
orig_secret="$(cat /etc/concerto/secret.env)"
echo "# concerto-upgrade-test-marker" >> /etc/concerto/concerto.env
touch /var/lib/concerto/storage/.upgrade-test

DEBIAN_FRONTEND=noninteractive apt-get install -y --reinstall --no-install-recommends "$DEB_PATH"

test "$(cat /etc/concerto/secret.env)" = "$orig_secret"
grep -qx "# concerto-upgrade-test-marker" /etc/concerto/concerto.env
test -f /var/lib/concerto/storage/.upgrade-test

# shellcheck disable=SC2016
runuser -u concerto -- bash -euo pipefail -c '
  set -a
  source /etc/concerto/secret.env
  source /etc/concerto/concerto.env
  set +a
  export RAILS_ENV=production
  export BUNDLE_DEPLOYMENT=1
  export BUNDLE_PATH=/opt/concerto/bundle
  export BUNDLE_WITHOUT=development:test
  export PATH="/opt/concerto/ruby/bin:${PATH}"
  /opt/concerto/bin/concerto-prepare
'
echo "Upgrade preservation check passed"

echo "=== 8. Remove and purge safety checks ==="
DEBIAN_FRONTEND=noninteractive apt-get remove -y concerto
test -f /var/lib/concerto/storage/.upgrade-test
test -f /etc/concerto/concerto.env
echo "Remove preserved user data and config"

DEBIAN_FRONTEND=noninteractive apt-get purge -y concerto
test ! -e /etc/concerto/secret.env
test ! -e /var/cache/concerto
echo "Purge cleaned secret and cache directories"

echo "ALL CHECKS PASSED"
