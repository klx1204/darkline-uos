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
   `${TAG#v}+${UOS_REV}` (e.g. `1.9.11+uos20.3`), changes the deb dependencies to
   `libc6 (>= 2.28)` and `libgcc-s1 | libgcc1`, builds with the `release` profile and packages
   the deb with the upstream `scripts/package-linux.sh` (nFPM).
4. Applies `darkline-uos20.patch`: on a 1x display (UOS's KWin reports 1x to Wayland clients) read the scale from `DARKLINE_UI_SCALE`, `QT_SCREEN_SCALE_FACTORS`, `DEEPIN_WINE_SCALE` or `QT_WAYLAND_FORCE_DPI` and apply it as Rune's UI zoom; the opening window and minimum size grow by the same factor. `RUNE_TEXT_SCALE` disables the automatic factor, `DARKLINE_UI_SCALE` overrides it.
5. Checks both binaries need no glibc symbol newer than 2.28 and link only glibc/libgcc_s, then
   installs the deb in Debian 10 and runs `darkline --version`.
6. Uploads the `.deb` and `SHA256SUMS` as an Actions artifact
   (`darkline-uos20-<tag>-<UOS_REV>`, kept 90 days). No GitHub release is created.

Trigger and download from this machine:

```sh
gh workflow run uos20-deb.yml -R klx1204/darkline-uos -f tag=v1.9.11
gh run list -R klx1204/darkline-uos --workflow uos20-deb.yml
gh run download -R klx1204/darkline-uos -n darkline-uos20-v1.9.11-uos20.3 -D out
```

Or manually: `TAG=v1.9.11 bash uos20/ci-build.sh` (needs Docker).

## Installing on UOS 20

```sh
sudo dpkg -i darkline-1.9.11+uos20.3-linux-arm64.deb
```

The package keeps upstream's names (`darkline`, `darkline-desktop`) and app id, so it upgrades
an installed Darkline in place.

## UOS 20 scaling

UOS 20 sets the desktop scale (1.75x here) in Qt's environment variables and Xft.dpi while
KWin's Wayland `wl_output.scale` and `preferred_scale` stay at 1.0. `darkline-uos20.patch`
reads `QT_SCREEN_SCALE_FACTORS` / `DEEPIN_WINE_SCALE` / `QT_WAYLAND_FORCE_DPI` when the display
reports 1x and applies it as Rune's UI zoom, growing the opening window and minimum size too.
Override it with `DARKLINE_UI_SCALE=1.5` or set Rune's own `RUNE_TEXT_SCALE` (which disables
the automatic factor).

## UOS 20 graphics notes

Rune's wgpu on Linux defaults to Vulkan only. Mali has no usable Vulkan driver, so run the app
with `RUNE_GPU_BACKEND=gl` (and `READER_GPU=0` if the optional GPU page compositor is not wanted)
to use GL/EGL. Building this deb does not patch wgpu-hal for libmali's EGL 1.4; see the
comparable `arke-uos` patches if window creation or textures fail on the device.
