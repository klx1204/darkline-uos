# darkline-uos — UOS 20 builds of Darkline

This repository is a fork of [Darkline](https://github.com/anomalyco/darkline) for building an
aarch64 `.deb` that runs on UOS 20 (glibc 2.28, Mali libmali GLES/EGL).

It is a **modified version of Darkline**, based on Darkline, and is not official. The build
adaptations are in this directory and are applied at build time to an upstream tag; `dev` tracks
upstream `dev` plus the workflow and these files.

## Build

The workflow `.github/workflows/uos20-deb.yml` runs on `workflow_dispatch` and once a day. It:

1. Picks the newest stable upstream `v*` tag (or the tag given in the dispatch input).
2. Clones `anomalyco/darkline` at that tag inside a `debian:10` container on `ubuntu-24.04-arm`,
   so the binaries need glibc ≤ 2.28 and link the same xkbcommon generation as UOS 20.
3. Links `uos20/gettid.c`: Rust 1.99's std (and rune-host) reference `gettid`, which glibc only
   added in 2.30, so glibc 2.28 needs the syscall wrapper. Stamps the version as
   `${TAG#v}+${UOS_REV}` (e.g. `1.9.11+uos20.1`), changes the deb dependencies to
   `libc6 (>= 2.28)` and `libgcc-s1 | libgcc1`, builds with the `release` profile and packages
   the deb with the upstream `scripts/package-linux.sh` (nFPM).
4. Checks both binaries need no glibc symbol newer than 2.28 and link only glibc/libgcc_s, then
   installs the deb in Debian 10 and runs `darkline --version`.
5. Uploads the `.deb` and `SHA256SUMS` as an Actions artifact
   (`darkline-uos20-<tag>-<UOS_REV>`, kept 90 days). No GitHub release is created.

Trigger and download from this machine:

```sh
gh workflow run uos20-deb.yml -R klx1204/darkline-uos -f tag=v1.9.11
gh run list -R klx1204/darkline-uos --workflow uos20-deb.yml
gh run download -R klx1204/darkline-uos -n darkline-uos20-v1.9.11-uos20.1 -D out
```

Or manually: `TAG=v1.9.11 bash uos20/ci-build.sh` (needs Docker).

## Installing on UOS 20

```sh
sudo dpkg -i darkline-1.9.11+uos20.1-linux-arm64.deb
```

The package keeps upstream's names (`darkline`, `darkline-desktop`) and app id, so it upgrades
an installed Darkline in place.

## UOS 20 graphics notes

Rune's wgpu on Linux defaults to Vulkan only. Mali has no usable Vulkan driver, so run the app
with `RUNE_GPU_BACKEND=gl` (and `READER_GPU=0` if the optional GPU page compositor is not wanted)
to use GL/EGL. Building this deb does not patch wgpu-hal for libmali's EGL 1.4; see the
comparable `arke-uos` patches if window creation or textures fail on the device.
