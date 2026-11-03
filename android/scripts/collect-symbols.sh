#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Keeps what is needed to read the crash reports of one Android release (PLT-14), and uploads
# it to the crash server when one is set (tools/symbols/upload.sh).
#
# Usage: scripts/collect-symbols.sh [play|fdroid]   (default: play)
# Run it right after the release build of that channel, since both write the same build folder:
#   ./gradlew assembleRelease                          then  scripts/collect-symbols.sh play
#   ./gradlew assembleRelease -Pinkstead.fdroid=true   then  scripts/collect-symbols.sh fdroid
#
# Into ${INKSTEAD_SYMBOLS_DIR:-~/Inkstead-symbols}/android-<channel>/<versionName>-<versionCode>/:
#   proguard/mapping.txt     R8's mapping, to turn obfuscated Kotlin frames back (retrace)
#   debug-files/<abi>/*.so   the native libraries before stripping: the core, PDFium, llama
#   debug-files/native-debug-symbols.zip   the same symbols as Play Console wants them
#   debug-ids.txt            the mapping's UUID and each library's debug id, as the reports name them
#   manifest.txt, release.txt
# The folder is private: keep it outside the repository, for as long as that version is in use.
#
# The core's frames get file and line only when it was built with line tables:
#   CARGO_PROFILE_RELEASE_DEBUG=line-tables-only scripts/build-core.sh release

set -euo pipefail

channel="${1:-play}"
[[ "$channel" == play || "$channel" == fdroid ]] || { echo "Channel is play or fdroid" >&2; exit 1; }
android_dir="$(cd "$(dirname "$0")/.." && pwd)"
build="$android_dir/app/build"
gradle_file="$android_dir/app/build.gradle.kts"

version="$(sed -n 's/^ *versionName = "\(.*\)"/\1/p' "$gradle_file" | head -n 1)"
code="$(sed -n 's/^ *versionCode = \([0-9]*\)/\1/p' "$gradle_file" | head -n 1)"
[[ -n "$version" && -n "$code" ]] || { echo "No versionName or versionCode in $gradle_file" >&2; exit 1; }

mapping="$build/outputs/mapping/release/mapping.txt"
[[ -f "$mapping" ]] || { echo "No $mapping. Build the release first (./gradlew assembleRelease)." >&2; exit 1; }

dest="${INKSTEAD_SYMBOLS_DIR:-$HOME/Inkstead-symbols}/android-$channel/$version-$code"
rm -rf "$dest"
mkdir -p "$dest/proguard" "$dest/debug-files"
# As the app names its release in a report (BuildConfig.VERSION_NAME).
echo "inkstead@$version" > "$dest/release.txt"
cp "$mapping" "$dest/proguard/mapping.txt"
echo "proguard/mapping.txt  $(shasum -a 256 "$mapping" | cut -d ' ' -f 1)" > "$dest/manifest.txt"
ids="$android_dir/../tools/symbols/debug_id.py"
python3 -I "$ids" proguard "$mapping" > "$dest/debug-ids.txt"
# The build put the same UUID into the APK (proguardUuid in app/build.gradle.kts), so the
# reports name this mapping; a different one means the mapping is not this APK's.
baked="$(find "$build/generated" -path '*inksteadProguardUuidRelease*' -name proguard-uuid.txt 2>/dev/null | head -n 1)"
if [[ -z "$baked" ]]; then
  echo "warning: no inksteadProguardUuidRelease output; the release reports won't name a mapping." >&2
elif ! grep -q "uuid=$(cat "$baked")$" "$dest/debug-ids.txt"; then
  echo "warning: the APK names R8 mapping $(cat "$baked"), this mapping is $(cat "$dest/debug-ids.txt")." >&2
fi

zip_file="$build/outputs/native-debug-symbols/release/native-debug-symbols.zip"
[[ -f "$zip_file" ]] && cp "$zip_file" "$dest/debug-files/"

# The merged libraries before the strip step; AGP keeps them in its intermediates.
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
  # The GNU build id as the reports name the library (stripping keeps it).
  python3 -I "$ids" elf "$so" | sed "s/$/ abi=$abi/" >> "$dest/debug-ids.txt" || true
  libs=$((libs + 1))
done < <(find "$build/intermediates/merged_native_libs/release" -path '*/lib/*' -name '*.so' -print0 2>/dev/null | sort -z)

echo "Kept the mapping and $libs native librar$([[ $libs == 1 ]] && echo y || echo ies) for $version ($code, $channel) in $dest."

"$android_dir/../tools/symbols/upload.sh" "$dest"
