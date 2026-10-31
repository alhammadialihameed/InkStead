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
export INKSTEAD_GOOGLE_CLIENT_ID INKSTEAD_GOOGLE_REDIRECT_URI INKSTEAD_DROPBOX_APP_KEY INKSTEAD_DROPBOX_REDIRECT_URI
export INKSTEAD_ONEDRIVE_CLIENT_ID INKSTEAD_ONEDRIVE_REDIRECT_URI
if [ -d Frameworks/PDFium.xcframework ]; then
  INKSTEAD_PDFIUM=YES
  echo "PDFium found, embedding it"
else
  INKSTEAD_PDFIUM=NO
  echo "PDFium not found (scripts/fetch-pdfium.sh); the core can't render PDFs, PDFKit still shows them"
fi
export INKSTEAD_PDFIUM

xcodegen generate --spec project.yml
