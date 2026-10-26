#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the core for iPadOS and iOS (device and simulator) on a Mac.
# Needs Xcode and: rustup target add aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios
#
# Output (the apple app expects exactly these paths):
#   target/apple/InksteadFFI.xcframework   static library + headers + modulemap,
#                                          Clang module "InksteadFFI"
#   target/apple/swift/InksteadCore.swift  generated Swift API (does `import InksteadFFI`)
set -euo pipefail
cd "$(dirname "$0")/.."

export IPHONEOS_DEPLOYMENT_TARGET=18.0
profile="${PROFILE:-release}"
flag=$([ "$profile" = release ] && echo --release || true)
out=target/apple

for target in aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios; do
  cargo build -p inkstead-ffi --lib $flag --target "$target"
done

rm -rf "$out"
mkdir -p "$out/sim" "$out/headers" "$out/swift"

# One fat simulator library (Apple silicon and Intel Macs).
lipo -create \
  "target/aarch64-apple-ios-sim/$profile/libinkstead_ffi.a" \
  "target/x86_64-apple-ios/$profile/libinkstead_ffi.a" \
  -output "$out/sim/libinkstead_ffi.a"

# Bindings from a host build; the API is the same on every target.
scripts/gen-bindings.sh target/bindings
cp target/bindings/swift/*.swift "$out/swift/"
cp target/bindings/swift/InksteadFFI.h "$out/headers/"
cp target/bindings/swift/InksteadFFI.modulemap "$out/headers/module.modulemap"

xcodebuild -create-xcframework \
  -library "target/aarch64-apple-ios/$profile/libinkstead_ffi.a" -headers "$out/headers" \
  -library "$out/sim/libinkstead_ffi.a" -headers "$out/headers" \
  -output "$out/InksteadFFI.xcframework"

rm -rf "$out/sim" "$out/headers"
echo "Wrote $out/InksteadFFI.xcframework and $out/swift/"
