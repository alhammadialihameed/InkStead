#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Generates Inkstead.xcodeproj with XcodeGen. Links the Rust core when
# Frameworks/ holds it (see scripts/link-core.sh), and builds against the
# stub otherwise.
set -eu

cd "$(dirname "$0")/.."

if [ -d Frameworks/InksteadFFI.xcframework ] && ls Frameworks/InksteadCore/*.swift >/dev/null 2>&1; then
  INKSTEAD_CORE=YES
  echo "core found, linking InksteadCore"
else
  INKSTEAD_CORE=NO
  echo "core not found, building with the stub core version"
fi
export INKSTEAD_CORE

# OAuth clients for own cloud sync (README.md, "Own cloud sync"). Empty unless set.
INKSTEAD_GOOGLE_CLIENT_ID="${INKSTEAD_GOOGLE_CLIENT_ID:-}"
INKSTEAD_GOOGLE_REDIRECT_URI="${INKSTEAD_GOOGLE_REDIRECT_URI:-}"
INKSTEAD_DROPBOX_APP_KEY="${INKSTEAD_DROPBOX_APP_KEY:-}"
INKSTEAD_DROPBOX_REDIRECT_URI="${INKSTEAD_DROPBOX_REDIRECT_URI:-}"
INKSTEAD_ONEDRIVE_CLIENT_ID="${INKSTEAD_ONEDRIVE_CLIENT_ID:-}"
INKSTEAD_ONEDRIVE_REDIRECT_URI="${INKSTEAD_ONEDRIVE_REDIRECT_URI:-}"
# OneNote import through a Microsoft account (ORG-19); empty unless set.
INKSTEAD_ONENOTE_CLIENT_ID="${INKSTEAD_ONENOTE_CLIENT_ID:-}"
INKSTEAD_ONENOTE_REDIRECT_URI="${INKSTEAD_ONENOTE_REDIRECT_URI:-}"
export INKSTEAD_ONENOTE_CLIENT_ID INKSTEAD_ONENOTE_REDIRECT_URI
export INKSTEAD_GOOGLE_CLIENT_ID INKSTEAD_GOOGLE_REDIRECT_URI INKSTEAD_DROPBOX_APP_KEY INKSTEAD_DROPBOX_REDIRECT_URI
export INKSTEAD_ONEDRIVE_CLIENT_ID INKSTEAD_ONEDRIVE_REDIRECT_URI

# iCloud sync (M8) needs an iCloud container registered for the app id, for
# example INKSTEAD_ICLOUD_CONTAINER=iCloud.org.inkstead.app. Without it the app
# builds without the iCloud entitlements and shows iCloud as not configured.
INKSTEAD_ICLOUD_CONTAINER="${INKSTEAD_ICLOUD_CONTAINER:-}"
if [ -n "$INKSTEAD_ICLOUD_CONTAINER" ]; then
  INKSTEAD_ICLOUD=YES
  echo "iCloud container $INKSTEAD_ICLOUD_CONTAINER"
else
  INKSTEAD_ICLOUD=NO
fi
export INKSTEAD_ICLOUD_CONTAINER INKSTEAD_ICLOUD
if [ -d Frameworks/PDFium.xcframework ]; then
  INKSTEAD_PDFIUM=YES
  echo "PDFium found, embedding it"
else
  INKSTEAD_PDFIUM=NO
  echo "PDFium missing: in this build no PDF opens (\"This file can't be opened\")."
  echo "  Run scripts/fetch-pdfium.sh, then this script again."
fi
export INKSTEAD_PDFIUM

xcodegen generate --spec project.yml
