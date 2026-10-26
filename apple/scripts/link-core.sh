#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Copies the core's Apple build output into apple/Frameworks, where
# project.core.yml expects it. Run it after building the XCFramework
# (see core/README.md).
#
# Source folder, override with INKSTEAD_CORE_OUT:
#   $INKSTEAD_CORE_OUT/InksteadFFI.xcframework
#   $INKSTEAD_CORE_OUT/swift/*.swift      (UniFFI Swift bindings)
set -eu

here="$(cd "$(dirname "$0")/.." && pwd)"
src="${INKSTEAD_CORE_OUT:-$here/../core/target/apple}"
dest="$here/Frameworks"

if [ ! -d "$src/InksteadFFI.xcframework" ]; then
  echo "error: $src/InksteadFFI.xcframework not found. Build the core first (core/README.md)." >&2
  exit 1
fi
if ! ls "$src"/swift/*.swift >/dev/null 2>&1; then
  echo "error: no Swift bindings in $src/swift. Build the core first (core/README.md)." >&2
  exit 1
fi

rm -rf "$dest/InksteadFFI.xcframework" "$dest/InksteadCore"
mkdir -p "$dest/InksteadCore"
cp -R "$src/InksteadFFI.xcframework" "$dest/"
cp "$src"/swift/*.swift "$dest/InksteadCore/"
echo "linked core from $src"
