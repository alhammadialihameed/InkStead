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

# INKSTEAD_WHISPER=1 builds whisper.cpp into the core (M5, AUD-08).
features=()
if [ "${INKSTEAD_WHISPER:-0}" = 1 ]; then
  eval "$(scripts/build-whisper.sh aarch64-linux-android x86_64-linux-android \
    armv7-linux-androideabi | grep '^export ')"
  features=(--features whisper)
fi
# INKSTEAD_LLAMA=1 builds llama.cpp into the core (AUD-15, AUD-17). Not together with
# INKSTEAD_WHISPER yet: each brings its own ggml.
if [ "${INKSTEAD_LLAMA:-0}" = 1 ]; then
  eval "$(scripts/build-llama.sh aarch64-linux-android x86_64-linux-android \
    armv7-linux-androideabi | grep '^export ')"
  features+=(--features llama)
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
