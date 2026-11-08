#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the Play release bundle (app/build/outputs/bundle/release/app-release.aab), signed with
# the upload key. Settings come from a release env file outside the repository
# (INKSTEAD_RELEASE_ENV, default ../../release.env next to the checkout); see README.md, "Release".
# The keystore password is read from 1Password (`op read`, which asks for Touch ID) into the
# environment of this build only; it is never written to a file or printed.
#
#   scripts/bundle-release.sh <versionCode>
#
# Build the core first: scripts/build-core.sh release
set -eu

cd "$(dirname "$0")/.."
version_code="${1:?usage: scripts/bundle-release.sh <versionCode>}"

env_file="${INKSTEAD_RELEASE_ENV:-$(cd ../.. && pwd)/release.env}"
[ -f "$env_file" ] || { echo "no release env file at $env_file" >&2; exit 1; }
set -a
. "$env_file"
set +a

: "${INKSTEAD_UPLOAD_STORE_FILE:?set in $env_file}"
: "${INKSTEAD_UPLOAD_PASSWORD_REF:?set in $env_file (an op:// reference)}"

INKSTEAD_UPLOAD_STORE_PASSWORD="$(op read "$INKSTEAD_UPLOAD_PASSWORD_REF")"
[ -n "$INKSTEAD_UPLOAD_STORE_PASSWORD" ] || { echo "the upload key password in 1Password is empty" >&2; exit 1; }
export INKSTEAD_UPLOAD_STORE_PASSWORD

# The NDK the core was built with (as scripts/build-core.sh picks it), so Gradle strips with it.
ndk_home="${ANDROID_NDK_HOME:-}"
if [ -z "$ndk_home" ] && [ -n "${ANDROID_HOME:-}" ] && [ -d "$ANDROID_HOME/ndk" ]; then
  ndk_home="$ANDROID_HOME/ndk/$(ls "$ANDROID_HOME/ndk" | sort -V | tail -n 1)"
fi
[ -n "$ndk_home" ] || { echo "no NDK found (ANDROID_NDK_HOME or ANDROID_HOME/ndk)" >&2; exit 1; }

./gradlew --max-workers="${INKSTEAD_GRADLE_WORKERS:-2}" :app:bundleRelease \
  -Pinkstead.ndkVersion="$(basename "$ndk_home")" \
  -Pinkstead.versionCode="$version_code" \
  -Pinkstead.uploadStoreFile="$INKSTEAD_UPLOAD_STORE_FILE" \
  -Pinkstead.uploadKeyAlias="${INKSTEAD_UPLOAD_KEY_ALIAS:-inkstead-upload}" \
  -Pinkstead.googleDriveClientId="${INKSTEAD_ANDROID_GOOGLE_CLIENT_ID:-}" \
  -Pinkstead.dropboxClientId="${INKSTEAD_DROPBOX_APP_KEY:-}" \
  -Pinkstead.onedriveClientId="${INKSTEAD_ONEDRIVE_CLIENT_ID:-}" \
  -Pinkstead.onenoteClientId="${INKSTEAD_ONENOTE_CLIENT_ID:-}"

aab=app/build/outputs/bundle/release/app-release.aab
# An unstripped core is hundreds of megabytes; Play would refuse it or users would download it.
core_size=$(unzip -l "$aab" base/lib/arm64-v8a/libinkstead_ffi.so | awk 'NR==4 {print $1}')
if [ "${core_size:-0}" -gt 150000000 ]; then
  echo "libinkstead_ffi.so is $core_size bytes: the native libraries were not stripped" >&2
  exit 1
fi
echo "signed with: $(keytool -printcert -jarfile "$aab" | grep -m1 'SHA1:')"
echo "$aab"
