#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds libinkstead_ffi.so for Android and the Kotlin bindings.
# Needs the Android NDK (ANDROID_NDK_HOME), cargo-ndk (cargo install cargo-ndk) and:
#   rustup target add aarch64-linux-android x86_64-linux-android armv7-linux-androideabi
#
# Usage: scripts/build-android.sh [jniLibs-dir]   (default: target/android/jniLibs)
# Output: <jniLibs>/{arm64-v8a,x86_64,armeabi-v7a}/libinkstead_ffi.so
#         target/android/kotlin/org/inkstead/core/inkstead_ffi.kt
# The Kotlin code needs JNA on Android: net.java.dev.jna:jna:5.18.1@aar.
# PDFium (libpdfium.so, loaded by the core at runtime) is copied next to
# libinkstead_ffi.so for each ABI.
set -euo pipefail
cd "$(dirname "$0")/.."
jni="${1:-target/android/jniLibs}"
flag=$([ "${PROFILE:-release}" = release ] && echo --release || true)

# llama.cpp is built into the core (AUD-15, AUD-17) unless INKSTEAD_LLAMA=0, and
# INKSTEAD_WHISPER=1 adds whisper.cpp (M5, AUD-08), on the same ggml when both are on.
features=()
if [ "${INKSTEAD_LLAMA:-1}" = 1 ]; then
  llama_env="$(scripts/build-llama.sh aarch64-linux-android x86_64-linux-android armv7-linux-androideabi)"
  eval "$(grep '^export ' <<<"$llama_env")"
  features=(--features llama)
fi
if [ "${INKSTEAD_WHISPER:-0}" = 1 ]; then
  whisper_ggml=$([ "${INKSTEAD_LLAMA:-1}" = 1 ] && echo llama || true)
  whisper_env="$(WHISPER_GGML="$whisper_ggml" scripts/build-whisper.sh aarch64-linux-android \
    x86_64-linux-android armv7-linux-androideabi)"
  eval "$(grep '^export ' <<<"$whisper_env")"
  features+=(--features whisper)
fi

cargo ndk -t arm64-v8a -t x86_64 -t armeabi-v7a --platform 29 -o "$jni" \
  build -p inkstead-ffi --lib $flag ${features[@]+"${features[@]}"}

scripts/fetch-pdfium.sh android-arm64 android-x64 android-arm
for pair in arm64-v8a:android-arm64 x86_64:android-x64 armeabi-v7a:android-arm; do
  abi=${pair%%:*}
  cp "target/pdfium/${pair#*:}/lib/libpdfium.so" "$jni/$abi/"
done

scripts/gen-bindings.sh target/bindings
rm -rf target/android/kotlin
mkdir -p target/android
cp -R target/bindings/kotlin target/android/kotlin
echo "Wrote $jni and target/android/kotlin"
