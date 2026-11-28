#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds libinkstead_ohos.so for HarmonyOS NEXT (arm64).
# Needs the OpenHarmony NDK from the HarmonyOS SDK (DevEco Studio):
#   export OHOS_NDK_HOME=<sdk>/default/openharmony/native
#   rustup target add aarch64-unknown-linux-ohos
#
# Usage: scripts/build-ohos.sh [libs-dir]   (default: target/ohos/libs)
# Output: <libs>/arm64-v8a/libinkstead_ohos.so
set -euo pipefail
cd "$(dirname "$0")/.."
# Cargo's output: a shared CARGO_TARGET_DIR when one is set.
cargo_out="${CARGO_TARGET_DIR:-target}"
: "${OHOS_NDK_HOME:?set OHOS_NDK_HOME to the OpenHarmony native SDK folder}"
libs="${1:-target/ohos/libs}"
profile="${PROFILE:-release}"
flag=$([ "$profile" = release ] && echo --release || true)
target=aarch64-unknown-linux-ohos

llvm="$OHOS_NDK_HOME/llvm/bin"
sysroot="$OHOS_NDK_HOME/sysroot"
export CC_aarch64_unknown_linux_ohos="$llvm/clang"
export CFLAGS_aarch64_unknown_linux_ohos="--target=$target --sysroot=$sysroot"
export AR_aarch64_unknown_linux_ohos="$llvm/llvm-ar"
export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_OHOS_LINKER="$llvm/clang"
export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_OHOS_RUSTFLAGS="-Clink-arg=--target=$target -Clink-arg=--sysroot=$sysroot"

# llama.cpp (AUD-15, AUD-17) and whisper.cpp (M5, AUD-08) are built into the core, on one
# ggml, unless INKSTEAD_LLAMA=0 or INKSTEAD_WHISPER=0.
# A failed llama.cpp or whisper.cpp build stops here instead of later in build.rs.
features=()
if [ "${INKSTEAD_LLAMA:-1}" = 1 ]; then
  llama_env="$(scripts/build-llama.sh "$target")"
  eval "$(grep '^export ' <<<"$llama_env")"
  features=(--features llama)
fi
if [ "${INKSTEAD_WHISPER:-1}" = 1 ]; then
  whisper_ggml=$([ "${INKSTEAD_LLAMA:-1}" = 1 ] && echo llama || true)
  whisper_env="$(WHISPER_GGML="$whisper_ggml" scripts/build-whisper.sh "$target")"
  eval "$(grep '^export ' <<<"$whisper_env")"
  features+=(--features whisper)
fi

cargo build -p inkstead-ohos $flag --target "$target" ${features[@]+"${features[@]}"}
mkdir -p "$libs/arm64-v8a"
cp "$cargo_out/$target/$profile/libinkstead_ohos.so" "$libs/arm64-v8a/"
echo "Wrote $libs/arm64-v8a/libinkstead_ohos.so"
