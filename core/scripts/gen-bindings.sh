#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Generates the Swift and Kotlin sources for inkstead-ffi from a host build.
# Usage: scripts/gen-bindings.sh [out-dir]   (default: target/bindings)
# Output: <out>/swift/{InksteadCore.swift,InksteadFFI.h,InksteadFFI.modulemap}
#         <out>/kotlin/org/inkstead/core/inkstead_ffi.kt
set -euo pipefail
cd "$(dirname "$0")/.."
# Cargo's output: a shared CARGO_TARGET_DIR when one is set.
cargo_out="${CARGO_TARGET_DIR:-target}"
out="${1:-target/bindings}"

cargo build -p inkstead-ffi
case "$(uname -s)" in
  Darwin) lib="$cargo_out/debug/libinkstead_ffi.dylib" ;;
  *) lib="$cargo_out/debug/libinkstead_ffi.so" ;;
esac

rm -rf "$out/swift" "$out/kotlin"
for lang in swift kotlin; do
  cargo run -q -p uniffi-bindgen -- generate --library "$lib" \
    --language "$lang" --no-format --out-dir "$out/$lang"
done
echo "Bindings written to $out"
