#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Downloads the pinned prebuilt PDFium for iOS (bblanchon/pdfium-binaries,
# chromium/7881, the version the core's pdfium-render feature expects),
# checks the SHA-256 of each archive, and wraps the dylibs as
# Frameworks/PDFium.xcframework. Run it on the Mac, then scripts/generate.sh.
# Needs curl, shasum, lipo, install_name_tool, codesign and xcodebuild.
set -eu

cd "$(dirname "$0")/.."

RELEASE="chromium%2F7881"
BASE="https://github.com/bblanchon/pdfium-binaries/releases/download/$RELEASE"
WORK="build/pdfium"
OUT="Frameworks/PDFium.xcframework"

sum_for() {
  case "$1" in
    ios-device-arm64) echo 0f73152a94bbfb467dadedce745691e55b09792ed38cc9a6b0d11f2a9dc95ea7 ;;
    ios-simulator-arm64) echo fcccdae4c81b39234398c102645490705da150d77bec43f75ed60738c2f50cd9 ;;
    ios-simulator-x64) echo 7186c9ac94d4b25421b9cffd7716ac02e4153c8f27f955c831a98aab2ec107cd ;;
  esac
}

rm -rf "$WORK" "$OUT"
mkdir -p "$WORK" Frameworks

for target in ios-device-arm64 ios-simulator-arm64 ios-simulator-x64; do
  archive="$WORK/$target.tgz"
  curl -fsSL -o "$archive" "$BASE/pdfium-$target.tgz"
  actual=$(shasum -a 256 "$archive" | cut -d ' ' -f 1)
  if [ "$actual" != "$(sum_for "$target")" ]; then
    echo "checksum mismatch for $target: $actual" >&2
    exit 1
  fi
  mkdir -p "$WORK/$target"
  tar -xzf "$archive" -C "$WORK/$target"
done

# One framework per platform; the simulator gets both architectures.
make_framework() {
  name="$1"
  dir="$WORK/$name/PDFium.framework"
  mkdir -p "$dir"
  shift
  if [ "$#" -gt 1 ]; then
    lipo -create "$@" -output "$dir/PDFium"
  else
    cp "$1" "$dir/PDFium"
  fi
  install_name_tool -id @rpath/PDFium.framework/PDFium "$dir/PDFium"
  # The prebuilt dylibs say iOS 26.0 as their minimum (the SDK they were built with); App Store
  # Connect refuses a framework whose minimum is above the app's. PDFium only links Foundation,
  # CoreFoundation and CoreGraphics, so it is stamped with the app's minimum, 18.0.
  case "$name" in
    device) platform=ios ;;
    *) platform=iossim ;;
  esac
  vtool -set-build-version "$platform" 18.0 26.0 -replace -output "$dir/PDFium" "$dir/PDFium"
  cat > "$dir/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>PDFium</string>
  <key>CFBundleIdentifier</key><string>org.inkstead.pdfium</string>
  <key>CFBundleName</key><string>PDFium</string>
  <key>CFBundlePackageType</key><string>FMWK</string>
  <key>CFBundleShortVersionString</key><string>7881</string>
  <key>CFBundleVersion</key><string>7881</string>
  <key>MinimumOSVersion</key><string>18.0</string>
</dict>
</plist>
PLIST
  echo "$dir"
}

device=$(make_framework device "$WORK/ios-device-arm64/lib/libpdfium.dylib")
simulator=$(make_framework simulator \
  "$WORK/ios-simulator-arm64/lib/libpdfium.dylib" \
  "$WORK/ios-simulator-x64/lib/libpdfium.dylib")

xcodebuild -create-xcframework \
  -framework "$device" \
  -framework "$simulator" \
  -output "$OUT"

# The licenses of PDFium and its parts, for the app's acknowledgements.
rm -rf Frameworks/PDFium-licenses
cp -R "$WORK/ios-device-arm64/licenses" Frameworks/PDFium-licenses
echo "wrote $OUT; run scripts/generate.sh"
