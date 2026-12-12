#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# With the test APK installed and the lane open, pass the bound device command as separate arguments.
# Usage: voice-shots.sh phone|tablet OUTPUT_DIR COMMAND [SESSION_ARGS...]
set -euo pipefail
: "${ANDROID_SERIAL:?Select the test device first}"
[[ $# -ge 3 && ( $1 == phone || $1 == tablet ) ]] || exit 2
device=$1
out=$2
shift 2
mkdir -p "$out"
suite=org.inkstead.app.lumen.voice.LumenVoiceScreenTest
runner=org.inkstead.app.test/androidx.test.runner.AndroidJUnitRunner
log=$(mktemp)
trap 'rm -f "$log"' EXIT
for theme in light-en dark-en light-ar; do
    for scene in conversations recording playback; do
        shot="$out/$device-$theme-$scene.png"
        echo "$shot"
        : > "$log"
        timeout 90 adb shell am instrument -w -r -e voiceReview true -e voiceTheme "${theme%-*}" \
            -e voiceLanguage "${theme#*-}" -e class "$suite#$scene" "$runner" > "$log" 2>&1 &
        pid=$!
        while kill -0 "$pid" 2>/dev/null && ! grep -q 'voice=ready' "$log"; do sleep 0.3; done
        if ! grep -q 'voice=ready' "$log"; then cat "$log"; exit 1; fi
        sleep 0.6
        "$@" screenshot "$shot" || { wait "$pid" || true; exit 1; }
        wait "$pid" || { cat "$log"; exit 1; }
        if ! grep -q 'OK (1 test)' "$log"; then cat "$log"; exit 1; fi
    done
done
