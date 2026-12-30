#!/usr/bin/env bash
# Runs inside debian:10 as root, called by uos20/ci-build.sh.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

# Debian 10 (buster) is archived; its glibc 2.28 matches UOS 20.
cat > /etc/apt/sources.list <<'SOURCES'
deb http://archive.debian.org/debian buster main
deb http://archive.debian.org/debian-security buster/updates main
SOURCES
apt-get -o Acquire::Check-Valid-Until=false update
apt-get install -y --no-install-recommends \
    binutils ca-certificates cmake curl file g++ gcc git gzip libfontconfig1-dev \
    libfreetype6-dev libwayland-dev libx11-dev libx11-xcb-dev libxcb1-dev \
    libxkbcommon-dev libxkbcommon-x11-dev libzstd-dev make patch pkg-config \
    tar xz-utils zstd

# Rust 1.99.1 as rust-toolchain.toml names. Minimal avoids the cross targets and dev
# components; RUSTUP_TOOLCHAIN keeps cargo from reading rust-toolchain.toml and pulling them.
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs |
    sh -s -- -y --profile minimal --default-toolchain none
export PATH="/root/.cargo/bin:$PATH"
rustup toolchain install 1.99.1 --profile minimal
export RUSTUP_TOOLCHAIN=1.99.1

# UOS 20's glibc 2.28 has no gettid (glibc 2.30+); Rust 1.99's std references it.
gcc -c -O2 -fPIC /work/uos20/gettid.c -o /work/uos20/gettid.o
export RUSTFLAGS="-C link-arg=/work/uos20/gettid.o"

version="${TAG#v}+${UOS_REV:-uos20.2}"
cd /work
git clone --depth 1 --branch "$TAG" https://github.com/anomalyco/darkline.git src
cd src

# UOS 20's scale lives in the environment, not KWin's Wayland scale: read it for the UI zoom.
git apply /work/uos20/darkline-uos20.patch

# Stamp the UOS revision into the app and CLI versions (the deb version and --version).
# The source change is never committed.
for manifest in apps/desktop/Cargo.toml apps/cli/Cargo.toml; do
    current=$(sed -n 's/^version = "\(.*\)"/\1/p' "$manifest" | head -n 1)
    [ "$current" = "${TAG#v}" ] || {
        echo "$manifest is version $current, not ${TAG#v}" >&2
        exit 1
    }
    sed -i "0,/^version = \"${TAG#v}\"\$/s//version = \"${version}\"/" "$manifest"
done
# Cargo.lock carries both workspace packages' versions: keep --locked satisfied.
awk -v old="${TAG#v}" -v new="$version" '
  /^name = "reader-(desktop|cli)"$/ { hit = 1 }
  hit && /^version = "/ { sub(old, new); hit = 0 }
  { print }
' Cargo.lock > Cargo.lock.next
mv Cargo.lock.next Cargo.lock

# UOS 20 package dependencies: glibc 2.28 and the Debian 10 libgcc package name.
sed -i \
    -e 's/- libc6 (>= 2\.34)/- libc6 (>= 2.28)/' \
    -e 's/- libgcc-s1$/- "libgcc-s1 | libgcc1"/' \
    scripts/package-linux.sh
grep -q 'libc6 (>= 2.28)' scripts/package-linux.sh
grep -q '"libgcc-s1 | libgcc1"' scripts/package-linux.sh

export CARGO_TARGET_DIR=/work/target
export CARGO_INCREMENTAL=0
cargo fetch --locked
cargo build --locked --release -p reader-desktop -p reader-cli

# The newest glibc symbol the binaries need must be no newer than UOS 20's 2.28, and they may
# link only glibc and libgcc_s: Rune loads Wayland, X11, xkbcommon, Vulkan and fontconfig at
# run time (scripts/release-linux.sh).
for bin in /work/target/release/reader-desktop /work/target/release/darkline; do
    need=$(objdump -T "$bin" | grep -o 'GLIBC_[0-9][0-9.]*' | sort -uV | tail -n 1)
    echo "$(basename "$bin") needs $need"
    if [ "$(printf '%s\nGLIBC_2.28\n' "$need" | sort -V | tail -n 1)" != GLIBC_2.28 ]; then
        echo "GLIBC baseline is newer than 2.28: $need" >&2
        exit 1
    fi
    for lib in $(readelf -dW "$bin" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p'); do
        case "$lib" in
            ld-linux-aarch64.so.1 | libc.so.6 | libm.so.6 | libdl.so.2 | libpthread.so.0 | librt.so.1 | libutil.so.1 | libgcc_s.so.1) ;;
            *) echo "$bin needs $lib, beyond glibc and libgcc_s." >&2; exit 1 ;;
        esac
    done
done

BIN_DIR=/work/target/release OUT=/work/out sh scripts/package-linux.sh deb

# The package must install and run on Debian 10 (the same glibc/libgcc generation as UOS 20).
dpkg -i "/work/out/darkline-${version}-linux-arm64.deb"
darkline --version
chmod -R a+rX /work/out

# The checkout and target are root-owned (created here); remove them here so the runner user
# can clean up or upload the workspace afterwards.
cd /work
rm -rf /work/src /work/target
