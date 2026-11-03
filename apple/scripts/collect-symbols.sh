#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Keeps the debug symbols of one iPad release, so its crash reports can be read later
# (PLT-14), and uploads them to the crash server when one is set (tools/symbols/upload.sh).
#
# Usage: scripts/collect-symbols.sh <Inkstead.xcarchive | Build/Products/<config>-iphoneos folder>
#
# Copies every .dSYM (the app, the widget extension, PDFium when it brings one) into
#   ${INKSTEAD_SYMBOLS_DIR:-~/Inkstead-symbols}/ipad/<version>-<build>/debug-files/
# with manifest.txt (the UUID of each architecture), debug-ids.txt (the same UUIDs as the
# reports' debug_meta names them; tools/symbols/debug_id.py) and release.txt. The folder is private:
# keep it outside the repository, for as long as that version is in use.
#
# The core is a static library linked into the app, so its Rust symbols end up in the app's
# dSYM, with file and line only when the core was built with line tables:
#   CARGO_PROFILE_RELEASE_DEBUG=line-tables-only core/scripts/build-apple.sh

set -euo pipefail

input="${1:?usage: collect-symbols.sh <xcarchive or products folder>}"
here="$(cd "$(dirname "$0")" && pwd)"
[[ -d "$input" ]] || { echo "No folder $input" >&2; exit 1; }

if [[ -d "$input/dSYMs" ]]; then
  # An archive: the version is in its Info.plist.
  plist="$input/Info.plist"
  version="$(/usr/libexec/PlistBuddy -c 'Print :ApplicationProperties:CFBundleShortVersionString' "$plist")"
  build="$(/usr/libexec/PlistBuddy -c 'Print :ApplicationProperties:CFBundleVersion' "$plist")"
  search="$input/dSYMs"
else
  app="$(find "$input" -maxdepth 1 -name 'Inkstead.app' | head -n 1)"
  [[ -n "$app" ]] || { echo "No Inkstead.app in $input" >&2; exit 1; }
  version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Info.plist")"
  build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Info.plist")"
  search="$input"
fi

dest="${INKSTEAD_SYMBOLS_DIR:-$HOME/Inkstead-symbols}/ipad/$version-$build"
rm -rf "$dest"
mkdir -p "$dest/debug-files"
# As the app names its release in a report (AppInfo.version).
echo "inkstead@$version ($build)" > "$dest/release.txt"

count=0
while IFS= read -r -d '' dsym; do
  cp -R "$dsym" "$dest/debug-files/"
  {
    echo "$(basename "$dsym")"
    dwarfdump --uuid "$dsym" | sed 's/^/  /'
  } >> "$dest/manifest.txt"
  # The ids as the reports name the images (Mach-O UUIDs).
  python3 -I "$here/../../tools/symbols/debug_id.py" macho "$dsym" >> "$dest/debug-ids.txt"
  count=$((count + 1))
done < <(find "$search" -maxdepth 2 -name '*.dSYM' -print0 | sort -z)

if (( count == 0 )); then
  echo "No .dSYM in $input. Release builds write them with DEBUG_INFORMATION_FORMAT=dwarf-with-dsym (the default)." >&2
  exit 1
fi
echo "Kept $count dSYM(s) for $version ($build) in $dest."

"$here/../../tools/symbols/upload.sh" "$dest"
