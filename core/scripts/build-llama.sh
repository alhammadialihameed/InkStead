#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds llama.cpp (MIT) as static libraries for the core's `llama`
# feature (AUD-15, AUD-17). Needs git, cmake and, per target, Xcode, the
# Android NDK (ANDROID_NDK_HOME) or the OpenHarmony NDK (OHOS_NDK_HOME).
#
# Usage: scripts/build-llama.sh <rust target>...   (or "host")
#   e.g. scripts/build-llama.sh aarch64-apple-ios aarch64-apple-ios-sim
# Output: ${CARGO_TARGET_DIR:-target}/llama/<target>/{include,lib} and, for each target, the
# line that tells build.rs where it is:
#   export LLAMA_DIR_<target with _>=<CARGO_TARGET_DIR or core/target>/llama/<target>
#
# Backends as in build-whisper.sh: Metal on iPad and iPhone (the shaders
# are built into the library), NEON on Android and HarmonyOS, the host CPU
# otherwise. The iOS simulator gets the CPU only. OpenMP and libcurl are off: the core downloads the models
# itself, so llama.cpp never opens a connection.
set -euo pipefail
cd "$(dirname "$0")/.."
# One target folder for every core build: a shared CARGO_TARGET_DIR holds these builds too.
base="${CARGO_TARGET_DIR:-$PWD/target}"
case "$base" in /*) ;; *) base="$PWD/$base" ;; esac

version="${LLAMA_VERSION:-b12000}"
src="$base/llama/src-$version"
if [ ! -d "$src" ]; then
  mkdir -p "$base/llama"
  git clone --depth 1 --branch "$version" https://github.com/ggml-org/llama.cpp "$src"
fi

common=(
  -DCMAKE_BUILD_TYPE=Release
  -DBUILD_SHARED_LIBS=OFF
  -DLLAMA_BUILD_TESTS=OFF
  -DLLAMA_BUILD_EXAMPLES=OFF
  -DLLAMA_BUILD_TOOLS=OFF
  -DLLAMA_BUILD_SERVER=OFF
  -DLLAMA_BUILD_COMMON=OFF
  -DLLAMA_BUILD_APP=OFF
  -DLLAMA_CURL=OFF
  -DLLAMA_OPENSSL=OFF
  -DLLAMA_TESTS_INSTALL=OFF
  -DGGML_OPENMP=OFF
  -DGGML_NATIVE=OFF
)

[ $# -gt 0 ] || set -- host
for target in "$@"; do
  out="$base/llama/$target"
  build="$base/llama/build-$target"
  extra=()
  case "$target" in
    host)
      extra=(-DGGML_NATIVE=ON)
      ;;
    aarch64-apple-ios)
      extra=(-DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphoneos -DCMAKE_OSX_ARCHITECTURES=arm64
        -DCMAKE_OSX_DEPLOYMENT_TARGET=18.0 -DGGML_METAL=ON -DGGML_METAL_EMBED_LIBRARY=ON -DGGML_BLAS=OFF)
      ;;
    aarch64-apple-ios-sim | x86_64-apple-ios)
      arch=$([ "$target" = x86_64-apple-ios ] && echo x86_64 || echo arm64)
      # CPU only: the simulator's Metal stops the app when ggml reads results back.
      extra=(-DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphonesimulator -DCMAKE_OSX_ARCHITECTURES="$arch"
        -DCMAKE_OSX_DEPLOYMENT_TARGET=18.0 -DGGML_METAL=OFF -DGGML_BLAS=OFF)
      ;;
    aarch64-linux-android | x86_64-linux-android | armv7-linux-androideabi)
      : "${ANDROID_NDK_HOME:?set ANDROID_NDK_HOME to the Android NDK}"
      case "$target" in
        aarch64-*) abi=arm64-v8a ;;
        x86_64-*) abi=x86_64 ;;
        *) abi=armeabi-v7a ;;
      esac
      extra=(-DCMAKE_TOOLCHAIN_FILE="$ANDROID_NDK_HOME/build/cmake/android.toolchain.cmake"
        -DANDROID_ABI="$abi" -DANDROID_PLATFORM=android-29 -DANDROID_STL=c++_static)
      ;;
    aarch64-unknown-linux-ohos | x86_64-unknown-linux-ohos)
      : "${OHOS_NDK_HOME:?set OHOS_NDK_HOME to the OpenHarmony native SDK folder}"
      arch=$([ "$target" = x86_64-unknown-linux-ohos ] && echo x86_64 || echo arm64-v8a)
      # musl declares cpu_set_t only with _GNU_SOURCE, which ggml sets for Linux and
      # Android but not for OHOS, and has no pthread_setaffinity_np (ohos-compat.h).
      extra=(-DCMAKE_TOOLCHAIN_FILE="$OHOS_NDK_HOME/build/cmake/ohos.toolchain.cmake"
        -DOHOS_ARCH="$arch" -DOHOS_STL=c++_static
        "-DCMAKE_C_FLAGS=-D_GNU_SOURCE -include $PWD/scripts/ohos-compat.h" -DCMAKE_CXX_FLAGS=-D_GNU_SOURCE)
      ;;
    *)
      echo "unknown target $target" >&2
      exit 1
      ;;
  esac
  cmake -S "$src" -B "$build" "${common[@]}" "${extra[@]}" -DCMAKE_INSTALL_PREFIX="$out"
  cmake --build "$build" --config Release -j "${LLAMA_JOBS:-4}"
  cmake --install "$build" --config Release
  if [ "$target" = host ]; then
    echo "export LLAMA_DIR=$out"
  else
    echo "export LLAMA_DIR_${target//-/_}=$out"
  fi
done
