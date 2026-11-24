#!/bin/bash
# Runs the Phase 2 gate's "Runs still needed" list for one Android emulator, then remakes
# docs/spec/tools/gate.md (docs/spec/tools/gate.md, "Runs still needed").
#
# Usage: tools/gate/run-android.sh tablet|phone [--plan] [--fresh] [--retry-failed] [--no-build] [--no-regen]
#   --plan      print what would run, check nothing, run nothing
#   --fresh     forget the results of an earlier, unfinished run of this list
#   --retry-failed  run again the classes that ended with a failure (say the emulator died
#               halfway); the green ones stay done
#   --no-regen  leave docs/spec/tools/gate.md alone (run tools/gate/regen.sh later)
#   --no-build  install the APKs built last instead of building them again
#
# - Builds and installs the app and its tests once, then runs one test class at a time with
#   `am instrument`, each written as JUnit XML under android/build/gate-runs/<device>/. A class that
#   finished keeps a .done file, so a run that stops halfway goes on where it stopped.
# - A failed test is run once more on its own; one that passes then is listed in flaky-found.txt.
# - Refuses to start unless exactly one emulator runs, it is Inkstead_Tablet or Inkstead_Phone as asked,
#   and no iOS simulator is booted. Builds only with load < 12, under nice, with --max-workers=2.
# - Prints the time per class and in total.
set -uo pipefail

KIND=${1:-}
shift || true
PLAN=0 FRESH=0 RETRY=0 BUILD=1 REGEN=1
for a in "$@"; do
  case $a in
    --plan) PLAN=1 ;;
    --fresh) FRESH=1 ;;
    --retry-failed) RETRY=1 ;;
    --no-build) BUILD=0 ;;
    --no-regen) REGEN=0 ;;
    *) echo "unknown option $a" >&2; exit 2 ;;
  esac
done
case $KIND in
  tablet) DEVICE=Tablet AVD=Inkstead_Tablet ;;
  phone) DEVICE=Phone AVD=Inkstead_Phone ;;
  *) echo "usage: tools/gate/run-android.sh tablet|phone [--plan] [--fresh] [--retry-failed] [--no-build] [--no-regen]" >&2; exit 2 ;;
esac

REPO=$(git rev-parse --show-toplevel)
OUT=$REPO/android/build/gate-runs/$DEVICE
RUNS=$REPO/tools/gate/runs.json
APP_ID=org.inkstead.app
RUNNER=$APP_ID.test/androidx.test.runner.AndroidJUnitRunner
APK=$REPO/android/app/build/outputs/apk/debug/app-debug.apk
TEST_APK=$REPO/android/app/build/outputs/apk/androidTest/debug/app-debug-androidTest.apk
CONVERT=$REPO/tools/gate/instrument2junit.py

LIST=$(python3 -c "
import json
for c in json.load(open('$RUNS'))['$DEVICE']:
    print(c)
")
COUNT=$(echo "$LIST" | grep -c . || true)

if [ $PLAN = 1 ]; then
  echo "$DEVICE: $COUNT classes, one am instrument each:"
  echo "$LIST" | sed 's/^/  /'
  exit 0
fi

# --- the device -----------------------------------------------------------------------------------
EMUS=$(adb devices | awk '/^emulator-/ && $2 == "device" {print $1}')
NEMU=$(echo "$EMUS" | grep -c . || true)
NSIM=$(xcrun simctl list devices booted 2>/dev/null | grep -c '(Booted)' || true)
if [ "$NEMU" != 1 ] || [ "$NSIM" != 0 ]; then
  echo "refusing: need exactly one Android emulator and no booted iOS simulator (emulators: $NEMU, simulators: $NSIM)" >&2
  exit 3
fi
SERIAL=$EMUS
NAME=$(adb -s "$SERIAL" emu avd name 2>/dev/null | head -1 | tr -d '\r')
if [ "$NAME" != "$AVD" ]; then
  echo "refusing: the emulator runs '$NAME', not $AVD" >&2
  exit 3
fi
echo "$DEVICE list on $AVD ($SERIAL): $COUNT classes"

# Whether the APK carries the native core. Not `unzip -l | grep -q`: grep stops at the first match, unzip
# gets SIGPIPE, and under pipefail the pipe fails although the library is there.
apk_has_core() {
  local listing
  listing=$(unzip -l "$1" 2>/dev/null) || return 1
  [[ $listing == *libinkstead_ffi.so* ]]
}

wait_for_load() {  # $1: the most the 1-minute load may be
  while awk "BEGIN{exit !($(sysctl -n vm.loadavg | awk '{print $2}') >= $1)}"; do
    echo "  waiting: load $(sysctl -n vm.loadavg | awk '{print $2}') (needs < $1)"
    sleep 30
  done
}

[ $FRESH = 1 ] && rm -rf "$OUT"
mkdir -p "$OUT"
T0=$(date +%s)

# --- build and install once -------------------------------------------------------------------------
if [ $BUILD = 1 ] || [ ! -f "$APK" ] || [ ! -f "$TEST_APK" ]; then
  wait_for_load 12
  echo "assembleDebug assembleDebugAndroidTest…"
  B0=$(date +%s)
  ( cd "$REPO/android" && nice -n 19 ./gradlew --max-workers=2 :app:assembleDebug :app:assembleDebugAndroidTest ) \
    > "$OUT/build.log" 2>&1 || { echo "build failed: $OUT/build.log" >&2; tail -20 "$OUT/build.log" >&2; exit 4; }
  echo "  built in $(( $(date +%s) - B0 )) s"
fi
CORE=true
apk_has_core "$APK" || { CORE=false; echo "warning: the APK has no libinkstead_ffi.so; the app runs on the stub core" >&2; }
# The commit this run is made with (HEAD, or HEAD+<hash> with changes other than the gate's own), for record.py.
run_commit() {  # HEAD, or HEAD+<hash of the changes>; the gate's own files don't count (run_commit.py)
  python3 "${GATE:-$REPO/tools/gate}/run_commit.py" "$REPO"
}
# Each start of the runner, for record.py: a result belongs to the last start before it, so classes run
# again later (--retry-failed) get their own commit and the earlier ones keep theirs.
printf '{"commit": "%s", "core": %s, "started": %d}\n' "$(run_commit)" "$CORE" "$(date +%s)" >> "$OUT/sessions.jsonl"
COMMIT=$(run_commit)
# Whether a class's .done marker ($1) is from this commit: one from another commit (or from before markers
# had one) means the class runs again, so --retry-failed or a resumed run never keeps an old commit's result.
done_here() {
  local rc secs c
  read -r rc secs c < "$1"
  [ "${c:-}" = "$COMMIT" ]
}
# Results already in the folder go into the evidence first, under the commit they ran on.
ls "$OUT"/*.done >/dev/null 2>&1 && python3 "$REPO/tools/gate/record.py" "$OUT"
adb -s "$SERIAL" install -r -t "$APK" > "$OUT/install.log" 2>&1 \
  && adb -s "$SERIAL" install -r -t "$TEST_APK" >> "$OUT/install.log" 2>&1 \
  || { echo "install failed: $OUT/install.log" >&2; exit 4; }

# --- one class at a time ----------------------------------------------------------------------------
run_one() {  # $1: Class or Class#test, $2: file name
  adb -s "$SERIAL" shell am instrument -r -w -e class "$1" "$RUNNER" > "$OUT/$2.raw" 2>&1
  nice -n 10 python3 "$CONVERT" "$OUT/$2.raw" "$OUT/$2.xml.d" "$DEVICE" > /dev/null
}

SECS=0 DONE=0 FAILED=0
for cls in $LIST; do
  short=${cls##*.}
  if [ -f "$OUT/$short.done" ]; then
    read -r rc secs _ < "$OUT/$short.done"
    if ! done_here "$OUT/$short.done"; then
      echo "  $short: done earlier on another commit, running it again on $COMMIT"
      rm -f "$OUT/$short.done" "$OUT/$short.raw" "$OUT"/"$short".retry.* "$OUT/TEST-$short-$DEVICE.xml"
    elif [ $RETRY = 1 ] && [ "$rc" != 0 ]; then
      # Ran before and failed: its old results go, and it runs again.
      echo "  $short: failed earlier (rc $rc), running it again"
      rm -f "$OUT/$short.done" "$OUT/$short.raw" "$OUT"/"$short".retry.* "$OUT/TEST-$short-$DEVICE.xml"
    else
      echo "  $short: done earlier (rc $rc, ${secs} s)"
      SECS=$((SECS + secs)); DONE=$((DONE + 1)); [ "$rc" != 0 ] && FAILED=$((FAILED + 1))
      continue
    fi
  fi
  wait_for_load 30
  C0=$(date +%s)
  run_one "$cls" "$short"; rc=$?
  if [ $rc != 0 ]; then
    for t in $(python3 "$CONVERT" --failed "$OUT/$short.raw"); do
      if run_one "$t" "$short.retry.${t##*#}"; then
        echo "${t/\#/.}" >> "$OUT/flaky-found.txt"
        echo "  FLAKY: $t failed, then passed on its own"
      fi
    done
  fi
  # The class's result: the XML of its full run (a retry that passed is listed as flaky, not counted green).
  mv -f "$OUT/$short.xml.d"/TEST-*.xml "$OUT/" 2>/dev/null; rm -rf "$OUT"/*.xml.d
  secs=$(( $(date +%s) - C0 ))
  echo "$rc $secs $COMMIT" > "$OUT/$short.done"
  SECS=$((SECS + secs)); DONE=$((DONE + 1)); [ $rc != 0 ] && FAILED=$((FAILED + 1))
  printf '  %-40s %s  %4d s\n' "$short" "$([ $rc = 0 ] && echo ok || echo FAILED)" "$secs"
done

echo "$DEVICE: $DONE of $COUNT classes, $FAILED with a failure"
echo "  the tests: $((SECS / 60)) min $((SECS % 60)) s; total, with the build: $(( ($(date +%s) - T0) / 60 )) min"
[ -f "$OUT/flaky-found.txt" ] && { echo "flaky (passed on a retry), see $OUT/flaky-found.txt:"; sed 's/^/  /' "$OUT/flaky-found.txt"; }

# The run's evidence goes in the repo (docs/spec/tools/evidence/), so it counts wherever the gate is remade.
python3 "$REPO/tools/gate/record.py" "$OUT"
echo "commit docs/spec/tools/evidence/ with the run"
[ $REGEN = 1 ] && "$REPO/tools/gate/regen.sh"
