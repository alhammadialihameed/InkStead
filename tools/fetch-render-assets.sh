#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Downloads the render service's engines from the npm registry and checks
# the pinned SHA-256 of each tarball:
#   KaTeX 0.19.1   (MIT; fonts under the SIL Open Font License)
#   Mermaid 12.2.0 (MIT)
#
# Usage: tools/fetch-render-assets.sh [--offline <dir-with-tarballs>]
# Output: tools/render-service/vendor/{katex,mermaid}/ (gitignored). Each app
# build copies tools/render-service/ (render.html, render.js, vendor/) into
# its bundle; nothing in it is fetched at run time.
set -euo pipefail
cd "$(dirname "$0")/render-service"

katex_version=0.19.1
katex_sha=24da5a599eb2fcede2e270b99a6ff48bca816beecc95feeb84e8cccbd1bb34fd
mermaid_version=12.2.0
mermaid_sha=071914164d0f6d53e5c26a10a220230d4ae8d37ed0f2263fbf072266f0af3a0a

offline=""
if [ "${1:-}" = "--offline" ]; then
  offline="${2:?--offline needs a folder}"
fi

sha256() {
  (sha256sum "$1" 2>/dev/null || shasum -a 256 "$1") | cut -d' ' -f1
}

# fetch <name> <version> <sha> -> unpacks the tarball into $tmp/<name>
fetch() {
  local name=$1 version=$2 want=$3
  local file="$name-$version.tgz"
  if [ -n "$offline" ]; then
    cp "$offline/$file" "$tmp/$file"
  else
    curl -fsSL -o "$tmp/$file" "https://registry.npmjs.org/$name/-/$file"
  fi
  local got
  got=$(sha256 "$tmp/$file")
  if [ "$got" != "$want" ]; then
    echo "checksum mismatch for $file: $got" >&2
    exit 1
  fi
  mkdir -p "$tmp/$name"
  tar -xzf "$tmp/$file" -C "$tmp/$name" --strip-components=1
}

stamp="katex-$katex_version $katex_sha
mermaid-$mermaid_version $mermaid_sha"
if [ -f vendor/.stamp ] && [ "$(cat vendor/.stamp)" = "$stamp" ]; then
  echo "Render assets are up to date"
  exit 0
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fetch katex "$katex_version" "$katex_sha"
fetch mermaid "$mermaid_version" "$mermaid_sha"

rm -rf vendor
mkdir -p vendor/katex/fonts vendor/katex/contrib vendor/mermaid
cp "$tmp/katex/dist/katex.min.js" "$tmp/katex/dist/katex.min.css" vendor/katex/
cp "$tmp/katex/dist/contrib/mhchem.min.js" vendor/katex/contrib/
# WOFF2 is enough for every web view we use (WKWebView, Android WebView, ArkWeb).
cp "$tmp/katex/dist/fonts/"*.woff2 vendor/katex/fonts/
cp "$tmp/katex/LICENSE" vendor/katex/LICENSE
cp "$tmp/mermaid/dist/mermaid.min.js" vendor/mermaid/
cp "$tmp/mermaid/LICENSE" vendor/mermaid/LICENSE 2>/dev/null ||
  cp "$tmp/mermaid/README.md" vendor/mermaid/README.md
printf '%s\n' "$stamp" >vendor/.stamp
echo "Render assets written to tools/render-service/vendor"
