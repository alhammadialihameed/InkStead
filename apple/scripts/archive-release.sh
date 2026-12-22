#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Archives the release build and exports it for App Store Connect, or uploads it to
# TestFlight with --upload. Settings (team, iCloud container, OAuth client ids) come from a
# release env file outside the repository (INKSTEAD_RELEASE_ENV, default ../../release.env next
# to the checkout); see README.md, "Release". Signing is automatic through the Apple account
# signed in to Xcode (-allowProvisioningUpdates).
#
#   scripts/archive-release.sh <build number> [--upload]
#
# Build and link the core first: ../core/scripts/build-apple.sh && scripts/link-core.sh
# Fetch PDFium too: scripts/fetch-pdfium.sh
set -eu

cd "$(dirname "$0")/.."
build="${1:?usage: scripts/archive-release.sh <build number> [--upload]}"
destination=export
[ "${2:-}" = --upload ] && destination=upload

env_file="${INKSTEAD_RELEASE_ENV:-$(cd ../.. && pwd)/release.env}"
[ -f "$env_file" ] || { echo "no release env file at $env_file" >&2; exit 1; }
set -a
. "$env_file"
set +a
team="${INKSTEAD_DEVELOPMENT_TEAM:?set in $env_file}"

[ -d Frameworks/InksteadFFI.xcframework ] || { echo "core not linked (scripts/link-core.sh)" >&2; exit 1; }
# generate.sh only warns when PDFium is missing; in a release no PDF would open.
[ -d Frameworks/PDFium.xcframework ] || { echo "PDFium missing (scripts/fetch-pdfium.sh)" >&2; exit 1; }
scripts/generate.sh

out=build/release
rm -rf "$out"
mkdir -p "$out"

xcodebuild -project Inkstead.xcodeproj -scheme Inkstead -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$out/Inkstead.xcarchive" \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$team" CURRENT_PROJECT_VERSION="$build" \
  archive

cat > "$out/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>$destination</string>
  <key>teamID</key><string>$team</string>
  <key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>uploadSymbols</key><true/>
</dict>
</plist>
EOF

xcodebuild -exportArchive -archivePath "$out/Inkstead.xcarchive" \
  -exportOptionsPlist "$out/ExportOptions.plist" -exportPath "$out/export" \
  -allowProvisioningUpdates

scripts/collect-symbols.sh "$out/Inkstead.xcarchive" || echo "symbols not collected" >&2
echo "done: $destination ($out)"
