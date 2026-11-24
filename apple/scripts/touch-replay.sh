#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Plays every recorded touch (core/crates/inkstead-core/tests/fixtures/touch/replayed/) through the
# iPad and iPhone touch models on this Mac, without a simulator: the stub (StubPageTouchModel) and
# the app's adapter on the core (CorePageTouchModel in CoreAdapter+Touch.swift, on the core built
# for this Mac). Fails when either gives something the core doesn't. InksteadTests/TouchReplayTests
# runs the same in the simulator.
# Usage: apple/scripts/touch-replay.sh   (CARGO_TARGET_DIR is honoured)
set -euo pipefail
apple="$(cd "$(dirname "$0")/.." && pwd)"
core="$apple/../core"
target="${CARGO_TARGET_DIR:-$core/target}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

(cd "$core" && cargo build -q -p inkstead-ffi)
lib="$target/debug/libinkstead_ffi.dylib"
(cd "$core" && cargo run -q -p uniffi-bindgen -- generate --library "$lib" --language swift \
  --out-dir "$work/bind" --no-format)
mkdir -p "$work/mod"
cp "$work/bind/InksteadFFI.h" "$work/mod/"
cp "$work/bind/InksteadFFI.modulemap" "$work/mod/module.modulemap"
xcrun swiftc -emit-module -emit-library -parse-as-library -module-name InksteadCore \
  -I "$work/mod" "$work/bind/InksteadCore.swift" -L "$target/debug" -linkstead_ffi \
  -emit-module-path "$work/mod/InksteadCore.swiftmodule" -o "$work/libInksteadCore.dylib"
xcrun swiftc -D TOUCH_REPLAY_ON_MAC -I "$work/mod" -L "$work" -lInksteadCore -L "$target/debug" -linkstead_ffi \
  -Xlinker -rpath -Xlinker "$work" -Xlinker -rpath -Xlinker "$target/debug" \
  "$apple/Inkstead/Core/TouchModelTypes.swift" "$apple/Inkstead/Core/CoreAdapter+Touch.swift" \
  "$apple/InksteadTests/TouchReplay.swift" "$apple/scripts/touch-replay/Shims.swift" \
  "$apple/scripts/touch-replay/main.swift" -o "$work/touch-replay"
"$work/touch-replay" "$apple/InksteadTests/TouchReplay.swift"
