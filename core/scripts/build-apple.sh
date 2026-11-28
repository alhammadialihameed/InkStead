#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the core for iPadOS and iOS (device and simulator) on a Mac.
# Needs Xcode and rustup. The iOS targets are added to the pinned toolchain
# (rust-toolchain.toml) if they are missing.
#
# Output (the apple app expects exactly these paths):
#   target/apple/InksteadFFI.xcframework   static library + headers + modulemap,
#                                          Clang module "InksteadFFI"
#   target/apple/swift/InksteadCore.swift  generated Swift API (does `import InksteadFFI`)
#   target/apple/PDFium.xcframework        dynamic PDFium.framework (embed and sign);
#                                          the core loads @rpath/PDFium.framework/PDFium
set -euo pipefail
cd "$(dirname "$0")/.."
# Cargo's output: a shared CARGO_TARGET_DIR when one is set.
cargo_out="${CARGO_TARGET_DIR:-target}"

export IPHONEOS_DEPLOYMENT_TARGET=18.0
profile="${PROFILE:-release}"
flag=$([ "$profile" = release ] && echo --release || true)
out=target/apple
targets=(aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios)

# Run from core/, so this adds the targets to the pinned toolchain, not to stable.
rustup target add "${targets[@]}"

# llama.cpp (AUD-15, AUD-17) and whisper.cpp (M5, AUD-08) are built into the core, on one
# ggml, unless INKSTEAD_LLAMA=0 or INKSTEAD_WHISPER=0.
# A failed llama.cpp or whisper.cpp build stops here instead of later in build.rs.
features=()
if [ "${INKSTEAD_LLAMA:-1}" = 1 ]; then
  llama_env="$(scripts/build-llama.sh "${targets[@]}")"
  eval "$(grep '^export ' <<<"$llama_env")"
  features=(--features llama)
fi
if [ "${INKSTEAD_WHISPER:-1}" = 1 ]; then
  whisper_ggml=$([ "${INKSTEAD_LLAMA:-1}" = 1 ] && echo llama || true)
  whisper_env="$(WHISPER_GGML="$whisper_ggml" scripts/build-whisper.sh "${targets[@]}")"
  eval "$(grep '^export ' <<<"$whisper_env")"
  features+=(--features whisper)
fi

for target in "${targets[@]}"; do
  cargo build -p inkstead-ffi --lib $flag --target "$target" ${features[@]+"${features[@]}"}
done

rm -rf "$out"
mkdir -p "$out/sim" "$out/headers" "$out/swift"

# One fat simulator library (Apple silicon and Intel Macs).
lipo -create \
  "$cargo_out/aarch64-apple-ios-sim/$profile/libinkstead_ffi.a" \
  "$cargo_out/x86_64-apple-ios/$profile/libinkstead_ffi.a" \
  -output "$out/sim/libinkstead_ffi.a"

# Bindings from a host build; the API is the same on every target.
scripts/gen-bindings.sh target/bindings
cp target/bindings/swift/*.swift "$out/swift/"
cp target/bindings/swift/InksteadFFI.h "$out/headers/"
cp target/bindings/swift/InksteadFFI.modulemap "$out/headers/module.modulemap"

xcodebuild -create-xcframework \
  -library "$cargo_out/aarch64-apple-ios/$profile/libinkstead_ffi.a" -headers "$out/headers" \
  -library "$out/sim/libinkstead_ffi.a" -headers "$out/headers" \
  -output "$out/InksteadFFI.xcframework"

rm -rf "$out/sim" "$out/headers"

# PDFium, prebuilt, wrapped as a dynamic framework per platform.
scripts/fetch-pdfium.sh ios-device-arm64 ios-simulator-arm64 ios-simulator-x64
make_framework() { # <dir> <dylib> <platform>
  local fw="$1/PDFium.framework"
  mkdir -p "$fw"
  cp "$2" "$fw/PDFium"
  install_name_tool -id @rpath/PDFium.framework/PDFium "$fw/PDFium"
  # The prebuilt dylibs say iOS 26.0 as their minimum (the SDK they were built with); App Store
  # Connect refuses a framework whose minimum is above the app's. PDFium only links Foundation,
  # CoreFoundation and CoreGraphics, so it is stamped with the deployment target.
  local vt_platform=ios
  [ "$3" = iPhoneSimulator ] && vt_platform=iossim
  vtool -set-build-version "$vt_platform" "$IPHONEOS_DEPLOYMENT_TARGET" 26.0 -replace \
    -output "$fw/PDFium" "$fw/PDFium"
  cat > "$fw/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>PDFium</string>
  <key>CFBundleIdentifier</key><string>org.inkstead.pdfium</string>
  <key>CFBundleName</key><string>PDFium</string>
  <key>CFBundlePackageType</key><string>FMWK</string>
  <key>CFBundleShortVersionString</key><string>151.0.7881</string>
  <key>CFBundleVersion</key><string>7881</string>
  <key>CFBundleSupportedPlatforms</key><array><string>$3</string></array>
  <key>MinimumOSVersion</key><string>$IPHONEOS_DEPLOYMENT_TARGET</string>
</dict></plist>
PLIST
}
rm -rf "$out/pdfium" "$out/PDFium.xcframework"
make_framework "$out/pdfium/device" target/pdfium/ios-device-arm64/lib/libpdfium.dylib iPhoneOS
mkdir -p "$out/pdfium/sim"
lipo -create target/pdfium/ios-simulator-arm64/lib/libpdfium.dylib \
  target/pdfium/ios-simulator-x64/lib/libpdfium.dylib -output "$out/pdfium/sim/libpdfium.dylib"
make_framework "$out/pdfium/sim" "$out/pdfium/sim/libpdfium.dylib" iPhoneSimulator
xcodebuild -create-xcframework \
  -framework "$out/pdfium/device/PDFium.framework" \
  -framework "$out/pdfium/sim/PDFium.framework" \
  -output "$out/PDFium.xcframework"
rm -rf "$out/pdfium"
echo "Wrote $out/InksteadFFI.xcframework, $out/PDFium.xcframework and $out/swift/"
