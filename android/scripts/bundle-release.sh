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

./gradlew --max-workers="${INKSTEAD_GRADLE_WORKERS:-2}" :app:bundleRelease \
  -Pinkstead.versionCode="$version_code" \
  -Pinkstead.uploadStoreFile="$INKSTEAD_UPLOAD_STORE_FILE" \
  -Pinkstead.uploadKeyAlias="${INKSTEAD_UPLOAD_KEY_ALIAS:-inkstead-upload}" \
  -Pinkstead.googleDriveClientId="${INKSTEAD_ANDROID_GOOGLE_CLIENT_ID:-}" \
  -Pinkstead.dropboxClientId="${INKSTEAD_DROPBOX_APP_KEY:-}" \
  -Pinkstead.onedriveClientId="${INKSTEAD_ONEDRIVE_CLIENT_ID:-}" \
  -Pinkstead.onenoteClientId="${INKSTEAD_ONENOTE_CLIENT_ID:-}"

aab=app/build/outputs/bundle/release/app-release.aab
echo "signed with: $(keytool -printcert -jarfile "$aab" | grep -m1 'SHA1:')"
echo "$aab"
