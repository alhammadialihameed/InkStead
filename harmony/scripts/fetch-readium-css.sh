#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Fetches readium-css (BSD-3-Clause), the stylesheets the EPUB reader paginates and themes with,
# into entry/src/main/resources/rawfile/readium-css/. The version and checksum are pinned; the
# files are not committed. Without them the reader falls back to reader/reader-fallback.css.
#
# Usage: scripts/fetch-readium-css.sh

set -euo pipefail

version="2.0.5"
url="https://registry.npmjs.org/@readium/css/-/css-${version}.tgz"
sha256="4982be50dc3b015ef6f98fd48d3a77192f218abd69c702246fb2ca3896bef44b"

harmony_dir="$(cd "$(dirname "$0")/.." && pwd)"
dest="$harmony_dir/entry/src/main/resources/rawfile/readium-css"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

curl -fsSL "$url" -o "$work/css.tgz"
actual="$( (command -v sha256sum >/dev/null && sha256sum "$work/css.tgz" || shasum -a 256 "$work/css.tgz") | cut -d' ' -f1)"
if [[ "$actual" != "$sha256" ]]; then
  echo "Checksum mismatch for $url: got $actual" >&2
  exit 1
fi

tar -xzf "$work/css.tgz" -C "$work"
rm -rf "$dest"
mkdir -p "$dest/rtl"
for name in ReadiumCSS-before.css ReadiumCSS-default.css ReadiumCSS-after.css; do
  cp "$work/package/css/dist/$name" "$dest/$name"
  cp "$work/package/css/dist/rtl/$name" "$dest/rtl/$name"
done
cp "$work/package/LICENSE" "$dest/LICENSE"
echo "readium-css $version is in $dest"
