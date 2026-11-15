#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# The Android performance baseline (docs/perf/measuring.md): opens the performance notebook in
# a debug build on the connected emulator or device, scrolls it, writes with the stylus, goes
# Back and opens it again, and prints the frame statistics (dumpsys gfxinfo) and the app's own
# numbers (logcat tag InksteadPerf) for each step.
#
#   tools/perf/android-baseline.sh [serial]
#
# Install the debug build first (cd android && ./gradlew installDebug) and get past the first-run
# screens once. Strokes written here stay in the performance notebook; it is made for this.
set -euo pipefail

serial="${1:-${ANDROID_SERIAL:-}}"
adb=(adb ${serial:+-s "$serial"})
pkg=org.inkstead.app

size=$("${adb[@]}" shell wm size | awk '/Override/ {s=$3} /Physical/ && !s {s=$3} END {print s}')
w=${size%x*}
h=${size#*x}
echo "device: $("${adb[@]}" shell getprop ro.product.model | tr -d '\r'), ${w}x${h}"

# Opens the performance notebook through its inkstead:// link (Compose's text is not in
# uiautomator's dump), then waits for the editor to settle.
open_notebook() {
  "${adb[@]}" shell am start -W -a android.intent.action.VIEW \
    -d "'inkstead://open?path=Performance%20notebook.ink'" "$pkg" >/dev/null
  sleep "${1:-6}"
}

frames() {
  "${adb[@]}" shell dumpsys gfxinfo "$pkg" | awk -v step="$1" '
    /Total frames rendered/ {t=$4}
    /Janky frames:/ && !j {j=$3 " " $4}
    /50th percentile/ && !p50 {p50=$3}
    /90th percentile/ && !p90 {p90=$3}
    /95th percentile/ && !p95 {p95=$3}
    /99th percentile/ && !p99 {p99=$3}
    END {printf "%-14s frames %s, janky %s, frame time p50 %s p90 %s p95 %s p99 %s\n", step, t, j, p50, p90, p95, p99}'
}

perf_lines() {
  "${adb[@]}" logcat -d -s InksteadPerf:I | grep -v "^-" | sed "s/^.*InksteadPerf: /  app: /" || true
  "${adb[@]}" logcat -c
}

"${adb[@]}" shell am force-stop "$pkg"
"${adb[@]}" logcat -c
"${adb[@]}" shell am start -W -n "$pkg/.MainActivity" --ez demo.perf true --ez perf.frames true >/dev/null
# The first start makes the notebook (a few seconds); later starts find it.
sleep 10
open_notebook 8
perf_lines

cx=$((w / 2))
"${adb[@]}" shell dumpsys gfxinfo "$pkg" reset >/dev/null
for _ in 1 2 3 4; do "${adb[@]}" shell input touchscreen swipe $cx $((h * 8 / 10)) $cx $((h * 2 / 10)) 120; sleep 0.4; done
for _ in 1 2 3 4; do "${adb[@]}" shell input touchscreen swipe $cx $((h * 2 / 10)) $cx $((h * 8 / 10)) 120; sleep 0.4; done
sleep 1
frames "scroll"
perf_lines

"${adb[@]}" shell dumpsys gfxinfo "$pkg" reset >/dev/null
for i in 1 2 3 4 5 6; do
  y=$((h * 3 / 10 + i * h / 30))
  "${adb[@]}" shell input stylus swipe $((w / 5)) $y $((w * 4 / 5)) $((y + 6)) 600
done
sleep 2
frames "pen"
perf_lines

"${adb[@]}" shell dumpsys gfxinfo "$pkg" reset >/dev/null
for _ in 1 2 3; do
  "${adb[@]}" shell input keyevent KEYCODE_BACK
  sleep 2
  open_notebook 4
done
frames "back and open"
perf_lines
