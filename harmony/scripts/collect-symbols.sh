#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Keeps what is needed to read the crash reports of one HarmonyOS release (PLT-14), and uploads
# it to the crash server when one is set (tools/symbols/upload.sh).
#
# Usage: scripts/collect-symbols.sh
# Run it right after the release build (hvigorw assembleHap -p buildMode=release).
#
# Into ${INKSTEAD_SYMBOLS_DIR:-~/Inkstead-symbols}/harmony/<versionName>-<versionCode>/:
#   sourcemaps/<id>.map         hvigor's sourceMaps.map (one map per ArkTS file), under the
#                               debug id the reports give it (debug_id.py sourcemap <version>+<code>)
#   debug-files/<abi>/*.so      the core (libinkstead_ohos.so) before hvigor strips it
#   debug-ids.txt               the source maps' id and each library's debug id
#   manifest.txt, release.txt
# The folder is private: keep it outside the repository, for as long as that version is in use.
#
# The core's frames get file and line only when it was built with line tables:
#   CARGO_PROFILE_RELEASE_DEBUG=line-tables-only scripts/build-core.sh release
# Locally, DevEco's command line tools turn a HarmonyOS crash stack back with both (hstack).

set -euo pipefail

harmony_dir="$(cd "$(dirname "$0")/.." && pwd)"
app_json="$harmony_dir/AppScope/app.json5"
version="$(sed -n 's/.*"versionName": *"\([^"]*\)".*/\1/p' "$app_json" | head -n 1)"
code="$(sed -n 's/.*"versionCode": *\([0-9]*\).*/\1/p' "$app_json" | head -n 1)"
[[ -n "$version" && -n "$code" ]] || { echo "No versionName or versionCode in $app_json" >&2; exit 1; }

maps="$harmony_dir/entry/build/default/outputs/default/mapping/sourceMaps.map"
[[ -f "$maps" ]] || { echo "No $maps. Build the HAP first (hvigorw assembleHap)." >&2; exit 1; }

dest="${INKSTEAD_SYMBOLS_DIR:-$HOME/Inkstead-symbols}/harmony/$version-$code"
rm -rf "$dest"
mkdir -p "$dest/sourcemaps" "$dest/debug-files"
# As the app names its release in a report (the bundle's versionName).
echo "inkstead@$version" > "$dest/release.txt"
ids="$harmony_dir/../tools/symbols/debug_id.py"
# The reports name the source maps by release (CrashModel.ets, sourcemapImage), so they are
# kept under that id.
python3 -I "$ids" sourcemap "$version+$code" > "$dest/debug-ids.txt"
map_id="$(sed 's/.*debug_id=\([^ ]*\).*/\1/' "$dest/debug-ids.txt")"
cp "$maps" "$dest/sourcemaps/$map_id.map"
echo "sourcemaps/$map_id.map  $(shasum -a 256 "$maps" | cut -d ' ' -f 1)" > "$dest/manifest.txt"

# entry/libs holds the libraries as scripts/build-core.sh left them, before hvigor strips them.
libs=0
while IFS= read -r -d '' so; do
  abi="$(basename "$(dirname "$so")")"
  mkdir -p "$dest/debug-files/$abi"
  cp "$so" "$dest/debug-files/$abi/"
  echo "debug-files/$abi/$(basename "$so")  $(file -b "$so")" >> "$dest/manifest.txt"
  # Only the core's own library is ours to build with line tables.
  if [[ "$(basename "$so")" == libinkstead_* ]] && ! file -b "$so" | grep -q 'with debug_info'; then
    echo "note: $abi/$(basename "$so") has no debug info, only its symbol table." >&2
  fi
  python3 -I "$ids" elf "$so" | sed "s/$/ abi=$abi/" >> "$dest/debug-ids.txt" || true
  libs=$((libs + 1))
done < <(find "$harmony_dir/entry/libs" -name '*.so' -print0 2>/dev/null | sort -z)

echo "Kept the source maps and $libs native librar$([[ $libs == 1 ]] && echo y || echo ies) for $version ($code) in $dest."

"$harmony_dir/../tools/symbols/upload.sh" "$dest"
