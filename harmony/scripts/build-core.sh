#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the N-API module of the Rust core (core/crates/inkstead-ohos) for HarmonyOS and
# copies it to entry/libs/<abi>/libinkstead_ohos.so, where hvigor packages it.
#
# Usage: scripts/build-core.sh [debug|release]   (default: release)
# Needs: rustup target aarch64-unknown-linux-ohos (and x86_64-unknown-linux-ohos for the
# x86_64 emulator), the OpenHarmony SDK that ships with DevEco Studio, and git and cmake for
# llama.cpp and whisper.cpp, which are built from source into the core on one ggml
# (core/scripts/build-llama.sh, build-whisper.sh): llama.cpp for the local model and search
# by meaning, whisper.cpp for transcription. INKSTEAD_LLAMA=0 or INKSTEAD_WHISPER=0 leaves one
# out. Set OHOS_SDK_HOME if DevEco Studio is not in /Applications.

set -euo pipefail

profile="${1:-release}"
harmony_dir="$(cd "$(dirname "$0")/.." && pwd)"
core_dir="$(cd "$harmony_dir/../core" && pwd)"
sdk="${OHOS_SDK_HOME:-/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony}"
llvm="$sdk/native/llvm/bin"
sysroot="$sdk/native/sysroot"
# napi-build-ohos looks for the SDK here.
export OHOS_NDK_HOME="$sdk"

if [[ ! -x "$llvm/clang" ]]; then
  echo "No clang at $llvm. Set OHOS_SDK_HOME to the SDK's openharmony folder." >&2
  exit 1
fi

# Small wrappers so cargo and cc-rs can call the SDK's clang for each target.
wrappers="$(mktemp -d)"
trap 'rm -rf "$wrappers"' EXIT
for clang_target in aarch64-linux-ohos x86_64-linux-ohos; do
  cat > "$wrappers/$clang_target-clang" <<WRAPPER
#!/bin/sh
exec "$llvm/clang" --target=$clang_target --sysroot="$sysroot" -D__MUSL__ "\$@"
WRAPPER
  chmod +x "$wrappers/$clang_target-clang"
done

export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_OHOS_LINKER="$wrappers/aarch64-linux-ohos-clang"
export CC_aarch64_unknown_linux_ohos="$wrappers/aarch64-linux-ohos-clang"
export AR_aarch64_unknown_linux_ohos="$llvm/llvm-ar"
export CARGO_TARGET_X86_64_UNKNOWN_LINUX_OHOS_LINKER="$wrappers/x86_64-linux-ohos-clang"
export CC_x86_64_unknown_linux_ohos="$wrappers/x86_64-linux-ohos-clang"
export AR_x86_64_unknown_linux_ohos="$llvm/llvm-ar"

cargo_profile=(--release)
out_profile=release
if [[ "$profile" == "debug" ]]; then
  cargo_profile=()
  out_profile=debug
fi

cd "$core_dir"
build() {
  local rust_target="$1" abi="$2"
  local features=() llama_env whisper_env whisper_ggml
  # build-llama.sh and build-whisper.sh want the native folder, napi-build-ohos the one above
  # it. A failed llama.cpp or whisper.cpp build stops here instead of later in build.rs.
  if [[ "${INKSTEAD_LLAMA:-1}" == 1 ]]; then
    llama_env="$(OHOS_NDK_HOME="$sdk/native" scripts/build-llama.sh "$rust_target")"
    eval "$(grep '^export ' <<<"$llama_env")"
    features=(--features llama)
  fi
  if [[ "${INKSTEAD_WHISPER:-1}" == 1 ]]; then
    # On llama.cpp's ggml when both are on: a core links one ggml.
    whisper_ggml=$([[ "${INKSTEAD_LLAMA:-1}" == 1 ]] && echo llama || true)
    whisper_env="$(OHOS_NDK_HOME="$sdk/native" WHISPER_GGML="$whisper_ggml" \
      scripts/build-whisper.sh "$rust_target")"
    eval "$(grep '^export ' <<<"$whisper_env")"
    features+=(--features whisper)
  fi
  cargo build ${cargo_profile[@]+"${cargo_profile[@]}"} -p inkstead-ohos --target "$rust_target" \
    ${features[@]+"${features[@]}"}
  mkdir -p "$harmony_dir/entry/libs/$abi"
  # A shared CARGO_TARGET_DIR (one target folder for every core build) is honoured.
  cp "${CARGO_TARGET_DIR:-target}/$rust_target/$out_profile/libinkstead_ohos.so" "$harmony_dir/entry/libs/$abi/"
  echo "Copied entry/libs/$abi/libinkstead_ohos.so"
}

build aarch64-unknown-linux-ohos arm64-v8a
if rustup target list --installed | grep -q '^x86_64-unknown-linux-ohos$'; then
  build x86_64-unknown-linux-ohos x86_64
fi
