#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the Rust core for Android and generates its Kotlin bindings:
#   app/src/main/jniLibs/<abi>/libinkstead_ffi.so   (cargo-ndk)
#   app/uniffi/kotlin/                               (uniffi-bindgen, library mode)
#   app/src/main/jniLibs/<abi>/libpdfium.so         (PDFium, core/scripts/fetch-pdfium.sh)
#
# Usage: scripts/build-core.sh [debug|release]   (default: release)
# Needs: rustup targets aarch64-linux-android and x86_64-linux-android, cargo-ndk, an NDK
# (ANDROID_NDK_HOME, or ANDROID_HOME with an ndk/<version> folder), and git and cmake for
# llama.cpp and whisper.cpp, which are built from source into the core on one ggml
# (core/scripts/build-llama.sh, build-whisper.sh): llama.cpp for the local model and search
# by meaning, whisper.cpp for transcription. INKSTEAD_LLAMA=0 or INKSTEAD_WHISPER=0 leaves one out.

set -euo pipefail

profile="${1:-release}"
android_dir="$(cd "$(dirname "$0")/.." && pwd)"
core_dir="$(cd "$android_dir/../core" && pwd)"
jni_dir="$android_dir/app/src/main/jniLibs"
bindings_dir="$android_dir/app/uniffi/kotlin"

if [[ -z "${ANDROID_NDK_HOME:-}" && -n "${ANDROID_HOME:-}" && -d "$ANDROID_HOME/ndk" ]]; then
  ANDROID_NDK_HOME="$ANDROID_HOME/ndk/$(ls "$ANDROID_HOME/ndk" | sort -V | tail -n 1)"
  export ANDROID_NDK_HOME
fi

cd "$core_dir"

cargo_profile=(--release)
[[ "$profile" == "debug" ]] && cargo_profile=()

features=()
abis=(aarch64-linux-android x86_64-linux-android)
# A failed llama.cpp or whisper.cpp build stops here instead of later in build.rs.
if [[ "${INKSTEAD_LLAMA:-1}" == 1 ]]; then
  llama_env="$(scripts/build-llama.sh "${abis[@]}")"
  eval "$(grep '^export ' <<<"$llama_env")"
  features=(--features llama)
fi
if [[ "${INKSTEAD_WHISPER:-1}" == 1 ]]; then
  # On llama.cpp's ggml when both are on: a core links one ggml.
  whisper_ggml=$([[ "${INKSTEAD_LLAMA:-1}" == 1 ]] && echo llama || true)
  whisper_env="$(WHISPER_GGML="$whisper_ggml" scripts/build-whisper.sh "${abis[@]}")"
  eval "$(grep '^export ' <<<"$whisper_env")"
  features+=(--features whisper)
fi

# arm64-v8a for devices, x86_64 for the emulator on Intel Macs. The emulator on Apple
# silicon is arm64-v8a.
cargo ndk --platform 29 -t arm64-v8a -t x86_64 -o "$jni_dir" \
  build ${cargo_profile[@]+"${cargo_profile[@]}"} -p inkstead-ffi ${features[@]+"${features[@]}"}

# PDFium, loaded by the core at run time, goes next to libinkstead_ffi.so. cargo-ndk also
# copies the cdylibs of pdfium-render and onenote_parser, which nothing loads (the core links
# both statically); left there they would add megabytes to the app.
scripts/fetch-pdfium.sh android-arm64 android-x64
for pair in arm64-v8a:android-arm64 x86_64:android-x64; do
  abi=${pair%%:*}
  rm -f "$jni_dir/$abi"/libpdfium_render-*.so "$jni_dir/$abi"/libonenote_parser-*.so
  cp "target/pdfium/${pair#*:}/lib/libpdfium.so" "$jni_dir/$abi/"
done

# Bindings come from a host build of the same crate; its metadata is identical.
cargo build -p inkstead-ffi
case "$(uname -s)" in
  Darwin) host_lib="${CARGO_TARGET_DIR:-target}/debug/libinkstead_ffi.dylib" ;;
  *) host_lib="${CARGO_TARGET_DIR:-target}/debug/libinkstead_ffi.so" ;;
esac
rm -rf "$bindings_dir"
cargo run -q -p uniffi-bindgen -- generate --library "$host_lib" \
  --language kotlin --out-dir "$bindings_dir" --no-format

echo "Native libraries: $jni_dir"
echo "Kotlin bindings:  $bindings_dir"
