#!/usr/bin/env bash
# Builds a UOS 20 (aarch64, glibc 2.28) .deb from an upstream Darkline tag.
# The build runs in debian:10 inside Docker so the binary asks for no newer glibc.
#
#   TAG=v1.9.11 bash uos20/ci-build.sh
#
# Writes src/, target/, out/ at the repository root (removed after the build except out/).
set -euo pipefail

: "${TAG:?set TAG to an upstream tag, for example v1.9.11}"

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)

rm -rf "$root/src" "$root/target" "$root/out"
mkdir -p "$root/out"

docker run --rm \
    -e TAG="$TAG" \
    -e UOS_REV="${UOS_REV:-uos20.1}" \
    -v "$root:/work" \
    -w /work \
    debian:10 \
    bash /work/uos20/build-in-container.sh

rm -rf "$root/src" "$root/target"

(cd "$root/out" && sha256sum -- *.deb > SHA256SUMS)
cat "$root/out/SHA256SUMS"
