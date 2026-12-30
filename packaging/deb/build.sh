#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$REPO_ROOT"

raw_version="${VERSION:-$(tr -d '[:space:]' < VERSION)}"
VERSION="${raw_version#v}"
ARCH="${ARCH:-$(dpkg --print-architecture)}"
RUBY_VERSION="${RUBY_VERSION:-$(tr -d '[:space:]' < .ruby-version)}"

STAGE_DIR="tmp/deb/stage"
OUT_DIR="tmp/deb"
DEB_FILE="${OUT_DIR}/concerto_${VERSION}_${ARCH}.deb"

echo "Building concerto ${VERSION} (${ARCH}) with Ruby ${RUBY_VERSION}"

rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR" "$OUT_DIR"

build_args=(
  -f packaging/deb/Dockerfile.build
  --platform "linux/${ARCH}"
  --build-arg "RUBY_VERSION=${RUBY_VERSION}"
  --target export
  --output "type=local,dest=${STAGE_DIR}"
)

if [ -n "${DOCKER_BUILDX_EXTRA_ARGS:-}" ]; then
  # shellcheck disable=SC2206
  extra_args=( ${DOCKER_BUILDX_EXTRA_ARGS} )
  build_args+=("${extra_args[@]}")
fi

docker buildx build "${build_args[@]}" .

rm -f "$DEB_FILE"
VERSION="${VERSION}" ARCH="${ARCH}" nfpm package \
  -f packaging/deb/nfpm.yaml \
  -p deb \
  -t "$DEB_FILE"

echo "Validating package metadata and contents..."

pkg_info="$(dpkg-deb -I "$DEB_FILE")"
echo "$pkg_info"
grep -qx " Package: concerto" <<< "$pkg_info"
grep -qx " Version: ${VERSION}" <<< "$pkg_info"
grep -qx " Architecture: ${ARCH}" <<< "$pkg_info"

conffiles="$(dpkg-deb --ctrl-tarfile "$DEB_FILE" | tar -xOf - ./conffiles)"
echo "Conffiles:"
echo "$conffiles"
grep -qx "/etc/concerto/concerto.env" <<< "$conffiles"

contents="$(dpkg-deb -c "$DEB_FILE")"
for forbidden in 'node_modules/' '/\.git/' 'storage/.*\.sqlite3' 'config/master\.key'; do
  if grep -qE "$forbidden" <<< "$contents"; then
    echo "ERROR: Forbidden path matching '${forbidden}' found in ${DEB_FILE}" >&2
    exit 1
  fi
done

echo "Built and validated ${DEB_FILE} ($(du -h "$DEB_FILE" | cut -f1))"
