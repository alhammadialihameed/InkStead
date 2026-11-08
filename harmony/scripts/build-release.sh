#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the signed release app for AppGallery (build/outputs/default/*.app). Settings come from a
# release env file outside the repository (INKSTEAD_RELEASE_ENV, default ../../release.env next
# to the checkout): the OAuth client ids, written into BuildConfig.ets for this build only and
# put back afterwards, and INKSTEAD_HARMONY_SIGNING, the signing config hvigorfile.ts reads.
# See README.md, "Release".
#
#   scripts/build-release.sh <versionCode>
#
# Build the core first: scripts/build-core.sh release
set -eu

cd "$(dirname "$0")/.."
version_code="${1:?usage: scripts/build-release.sh <versionCode>}"

env_file="${INKSTEAD_RELEASE_ENV:-$(cd ../.. && pwd)/release.env}"
[ -f "$env_file" ] || { echo "no release env file at $env_file" >&2; exit 1; }
set -a
. "$env_file"
set +a
: "${INKSTEAD_HARMONY_SIGNING:?set in $env_file}"
[ -f "$INKSTEAD_HARMONY_SIGNING" ] || { echo "no signing config at $INKSTEAD_HARMONY_SIGNING" >&2; exit 1; }
export INKSTEAD_HARMONY_SIGNING
INKSTEAD_HARMONY_VERSION_CODE="$version_code"
export INKSTEAD_HARMONY_VERSION_CODE

config=entry/src/main/ets/common/BuildConfig.ets
cp "$config" "$config.orig"
trap 'mv "$config.orig" "$config"' EXIT INT TERM
set_id() {
  # set_id NAME value: fills `static readonly NAME: string = '';` in BuildConfig.ets.
  sed -i '' "s|static readonly $1: string = '';|static readonly $1: string = '$2';|" "$config"
}
set_id GOOGLE_DRIVE_CLIENT_ID "${INKSTEAD_HARMONY_GOOGLE_CLIENT_ID:-}"
set_id DROPBOX_CLIENT_ID "${INKSTEAD_DROPBOX_APP_KEY:-}"
set_id ONEDRIVE_CLIENT_ID "${INKSTEAD_ONEDRIVE_CLIENT_ID:-}"
set_id ONENOTE_CLIENT_ID "${INKSTEAD_ONENOTE_CLIENT_ID:-}"

hvigorw --mode project -p product=default -p buildMode=release assembleApp --no-daemon

ls build/outputs/default/*.app
