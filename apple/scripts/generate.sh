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

xcodegen generate --spec project.yml
