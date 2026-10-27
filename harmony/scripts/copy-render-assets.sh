#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Copies the render service (tools/render-service: render.html, its script) and the vendored KaTeX
# and Mermaid (fetched with pinned checksums by tools/fetch-render-assets.sh) into
# entry/src/main/resources/rawfile/render/. The app serves that folder to its render web view
# under https://render.inkstead.invalid/ (markdown/RenderHost.ets), so render.html's policy
# ('self') covers these files. The copies are not committed.
# Without them, formulas and diagrams show their source in the editor and reading view.
#
# Usage: scripts/copy-render-assets.sh   (run tools/fetch-render-assets.sh first)

set -euo pipefail

harmony_dir="$(cd "$(dirname "$0")/.." && pwd)"
repo_dir="$(cd "$harmony_dir/.." && pwd)"
service="$repo_dir/tools/render-service"
dest="$harmony_dir/entry/src/main/resources/rawfile/render"

if [[ ! -d "$service" ]]; then
  echo "No $service; nothing to copy." >&2
  exit 1
fi

mkdir -p "$dest"
find "$dest" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
for f in "$service"/*; do
  name="$(basename "$f")"
  case "$name" in
    vendor) cp -R "$f" "$dest/vendor" ;;
    *.html|*.js|*.css) cp "$f" "$dest/$name" ;;
  esac
done
# The fetch script may put the vendor folder elsewhere; look in the usual places.
if [[ ! -d "$dest/vendor" ]]; then
  for v in "$repo_dir/tools/render-service/vendor" "$repo_dir/tools/vendor/render" "$repo_dir/vendor/render"; do
    if [[ -d "$v" ]]; then
      cp -R "$v" "$dest/vendor"
      break
    fi
  done
fi
if [[ ! -f "$dest/vendor/katex/katex.min.js" || ! -f "$dest/vendor/mermaid/mermaid.min.js" ]]; then
  echo "KaTeX or Mermaid is missing under $dest/vendor; run tools/fetch-render-assets.sh." >&2
  exit 1
fi
echo "Render assets are in $dest"
