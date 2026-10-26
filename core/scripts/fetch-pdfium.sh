#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Downloads prebuilt PDFium (bblanchon/pdfium-binaries, release chromium/7881,
# the version pdfium-render 0.9.4 is built against) and checks the pinned
# SHA-256 of each archive.
#
# Usage: scripts/fetch-pdfium.sh <platform>...   (default: the host)
# Platforms: linux-x64 mac-arm64 mac-x64 android-arm64 android-x64 android-arm
#            ios-device-arm64 ios-simulator-arm64 ios-simulator-x64
# Output: target/pdfium/<platform>/lib/libpdfium.{so,dylib}
#
# Tests: INKSTEAD_PDFIUM=$PWD/target/pdfium/linux-x64/lib/libpdfium.so \
#        cargo test --features inkstead-core/pdfium
# HarmonyOS has no prebuilt PDFium; its build leaves the core's `pdfium`
# feature off and uses PDF Kit.
set -euo pipefail
cd "$(dirname "$0")/.."
release=7881
base="https://github.com/bblanchon/pdfium-binaries/releases/download/chromium%2F$release"

sha() {
  case "$1" in
    linux-x64) echo 1470e21b8b4a3b4ad7f85684e2da11d94f3b69a86d81dee11b9b6709d927ac1d ;;
    mac-arm64) echo 52e94ca5aa8847934330daf3f8150c190682c5ca93831468794f8b90d4392e40 ;;
    mac-x64) echo 6dedf83990e0e3d6b7c93c9e7589c5a126b0ae14b7464d76120cff7a26afb18b ;;
    android-arm64) echo 16d23bb86c4188d59326dc509938f59df3c417ecfdd3d2ca2f160dc5bd49a839 ;;
    android-x64) echo 58bd708d6083173008c63860dbffa93396a2fee00dd76747cbd782bcf4ff9bd4 ;;
    android-arm) echo 57f7f5c349a3268f39b1737f830e50e271aa3116417abed2c30d0c0840b1b58b ;;
    ios-device-arm64) echo 0f73152a94bbfb467dadedce745691e55b09792ed38cc9a6b0d11f2a9dc95ea7 ;;
    ios-simulator-arm64) echo fcccdae4c81b39234398c102645490705da150d77bec43f75ed60738c2f50cd9 ;;
    ios-simulator-x64) echo 7186c9ac94d4b25421b9cffd7716ac02e4153c8f27f955c831a98aab2ec107cd ;;
    *) echo "unknown platform $1" >&2; exit 2 ;;
  esac
}

host() {
  case "$(uname -s)-$(uname -m)" in
    Linux-x86_64) echo linux-x64 ;;
    Darwin-arm64) echo mac-arm64 ;;
    Darwin-x86_64) echo mac-x64 ;;
    *) echo "no prebuilt PDFium for this host" >&2; exit 2 ;;
  esac
}

platforms=("$@")
[ ${#platforms[@]} -eq 0 ] && platforms=("$(host)")

for p in "${platforms[@]}"; do
  want=$(sha "$p")
  dir="target/pdfium/$p"
  if [ -f "$dir/.sha256" ] && [ "$(cat "$dir/.sha256")" = "$want" ]; then
    continue
  fi
  tmp=$(mktemp -d)
  curl -fsSL -o "$tmp/pdfium.tgz" "$base/pdfium-$p.tgz"
  got=$( (sha256sum "$tmp/pdfium.tgz" 2>/dev/null || shasum -a 256 "$tmp/pdfium.tgz") | cut -d' ' -f1)
  if [ "$got" != "$want" ]; then
    echo "checksum mismatch for pdfium-$p.tgz: $got" >&2
    rm -rf "$tmp"
    exit 1
  fi
  rm -rf "$dir"
  mkdir -p "$dir"
  tar xzf "$tmp/pdfium.tgz" -C "$dir"
  echo "$want" > "$dir/.sha256"
  rm -rf "$tmp"
  echo "PDFium $release for $p in $dir"
done
