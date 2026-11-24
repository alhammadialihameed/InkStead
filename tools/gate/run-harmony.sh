#!/bin/bash
# Runs the Phase 2 gate's HarmonyOS device tests (harmony/entry/src/ohosTest) on one HarmonyOS tablet or
# phone, one class at a time, and records the results as evidence (docs/spec/tools/evidence/). What to do
# on the day, in order: docs/perf/harmony-device-day.md.
#
# Usage: tools/gate/run-harmony.sh tablet|phone [--plan] [--fresh] [--retry-failed] [--no-build] [--no-regen]
#   --plan      print what would run, check nothing, run nothing
#   --fresh     forget the results of an earlier, unfinished run of this list
#   --retry-failed  run again the classes that ended with a failure; the green ones stay done
#   --no-regen  leave docs/spec/tools/gate.md alone (run tools/gate/regen.sh later)
#   --no-build  install the HAPs built last instead of building them again
#
# - Builds the app and its test HAP once (debug, signed with the signing set in DevEco Studio), installs
#   both, then runs one class at a time with `aa test`, each written as JUnit XML under
#   harmony/build/gate-runs/<device>/ (TEST-<Class>-Harmony<Device>.xml). A class that finished keeps a
#   .done file, so a run that stops halfway goes on where it stopped.
# - A failed test is run once more on its own; one that passes then is listed in flaky-found.txt.
# - Refuses to start unless hdc sees exactly one device, it is a tablet or a phone as asked, and no iOS
#   simulator or Android emulator runs. Builds only with load < 12, under nice.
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
  tablet) DEVICE=Tablet TYPE=tablet ;;
  phone) DEVICE=Phone TYPE=phone ;;
  *) echo "usage: tools/gate/run-harmony.sh tablet|phone [--plan] [--fresh] [--retry-failed] [--no-build] [--no-regen]" >&2; exit 2 ;;
esac

REPO=$(git rev-parse --show-toplevel)
OUT=$REPO/harmony/build/gate-runs/$DEVICE
RUNS=$REPO/tools/gate/harmony-runs.json
BUNDLE=org.inkstead.app
TEST_MODULE=entry_test
DEVECO=${DEVECO_HOME:-/Applications/DevEco-Studio.app/Contents}
export DEVECO_SDK_HOME=${DEVECO_SDK_HOME:-$DEVECO/sdk}
HVIGOR=$DEVECO/tools/hvigor/bin/hvigorw
HDC=$(command -v hdc || echo "$DEVECO/sdk/default/openharmony/toolchains/hdc")
OUTPUTS=$REPO/harmony/entry/build/default/outputs
HAP=$OUTPUTS/default/entry-default-signed.hap
TEST_HAP=$OUTPUTS/ohosTest/entry-ohosTest-signed.hap
CONVERT=$REPO/tools/gate/hypium2junit.py
# Long enough for LiveMath's first answer with the model loading; a class that hangs ends here.
TIMEOUT_MS=600000

LIST=$(python3 -c "
import json
for c in json.load(open('$RUNS'))['$DEVICE']:
    print(c)
")
COUNT=$(echo "$LIST" | grep -c . || true)

if [ $PLAN = 1 ]; then
  echo "Harmony$DEVICE: $COUNT classes, one aa test each:"
  echo "$LIST" | sed 's/^/  /'
  exit 0
fi

# --- the device -----------------------------------------------------------------------------------
[ -x "$HDC" ] || { echo "refusing: no hdc (looked for $HDC; install DevEco Studio or put hdc on PATH)" >&2; exit 3; }
TARGETS=$("$HDC" list targets 2>/dev/null | tr -d '\r' | grep -v -e '^\[Empty\]' -e '^$' || true)
NDEV=$(echo "$TARGETS" | grep -c . || true)
NSIM=$(xcrun simctl list devices booted 2>/dev/null | grep -c '(Booted)' || true)
NEMU=$(adb devices 2>/dev/null | awk '/^emulator-/ && $2 == "device"' | grep -c . || true)
if [ "$NDEV" != 1 ] || [ "$NSIM" != 0 ] || [ "$NEMU" != 0 ]; then
  echo "refusing: need exactly one HarmonyOS device on hdc and no iOS simulator or Android emulator (hdc: $NDEV, simulators: $NSIM, emulators: $NEMU)" >&2
  exit 3
fi
SERIAL=$TARGETS
hdcs() { "$HDC" -t "$SERIAL" "$@"; }
GOT=$(hdcs shell param get const.product.devicetype 2>/dev/null | tr -d '\r' | head -1)
# A foldable unfolded counts as a tablet only if it says so; ask for the kind it reports.
if [ "$GOT" != "$TYPE" ]; then
  echo "refusing: the device is a '$GOT', not a $TYPE" >&2
  exit 3
fi
echo "Harmony$DEVICE list on $SERIAL: $COUNT classes"

hap_has_core() {  # whether the HAP carries the native core (not `unzip -l | grep -q`, see run-android.sh)
  local listing
  listing=$(unzip -l "$1" 2>/dev/null) || return 1
  [[ $listing == *libinkstead_ohos.so* ]]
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
if [ $BUILD = 1 ] || [ ! -f "$HAP" ] || [ ! -f "$TEST_HAP" ]; then
  wait_for_load 12
  echo "assembleHap (app and test HAP)…"
  B0=$(date +%s)
  ( cd "$REPO/harmony" \
    && nice -n 19 "$HVIGOR" --mode module -p module=entry@default -p product=default assembleHap --no-daemon \
    && nice -n 19 "$HVIGOR" --mode module -p module=entry@ohosTest -p isOhosTest=true assembleHap --no-daemon ) \
    > "$OUT/build.log" 2>&1 || { echo "build failed: $OUT/build.log" >&2; tail -20 "$OUT/build.log" >&2; exit 4; }
  echo "  built in $(( $(date +%s) - B0 )) s"
fi
if [ ! -f "$HAP" ] || [ ! -f "$TEST_HAP" ]; then
  echo "refusing: no signed HAPs ($HAP, $TEST_HAP). Set the signing in DevEco Studio first (harmony-device-day.md, step 1)" >&2
  exit 4
fi
CORE=true
hap_has_core "$HAP" || { CORE=false; echo "warning: the HAP has no libinkstead_ohos.so; the app runs on the stub core (harmony/scripts/build-core.sh)" >&2; }
run_commit() {  # the commit this run is made with ("+" when the worktree has changes), for record.py
  local c; c=$(git -C "$REPO" rev-parse --short=8 HEAD)
  git -C "$REPO" diff --quiet HEAD -- 2>/dev/null || c="$c+"
  echo "$c"
}
printf '{"commit": "%s", "core": %s, "started": %d}\n' "$(run_commit)" "$CORE" "$(date +%s)" >> "$OUT/sessions.jsonl"
COMMIT=$(run_commit)
done_here() {  # whether a class's .done marker ($1) is from this commit
  local rc secs c
  read -r rc secs c < "$1"
  [ "${c:-}" = "$COMMIT" ]
}
ls "$OUT"/*.done >/dev/null 2>&1 && python3 "$REPO/tools/gate/record.py" "$OUT"
# Both HAPs of the bundle go in together, as DevEco Studio installs them.
STAGE=/data/local/tmp/inkstead-gate
{ hdcs shell mkdir -p "$STAGE" \
  && hdcs file send "$HAP" "$STAGE/entry.hap" \
  && hdcs file send "$TEST_HAP" "$STAGE/entry_test.hap" \
  && hdcs shell bm install -p "$STAGE"; } > "$OUT/install.log" 2>&1
grep -qi 'install bundle successfully' "$OUT/install.log" \
  || { echo "install failed: $OUT/install.log" >&2; tail -5 "$OUT/install.log" >&2; exit 4; }

# --- one class at a time ----------------------------------------------------------------------------
run_one() {  # $1: Class or Class#test, $2: file name
  hdcs shell aa test -b "$BUNDLE" -m "$TEST_MODULE" -s unittest OpenHarmonyTestRunner \
    -s class "$1" -s timeout "$TIMEOUT_MS" > "$OUT/$2.raw" 2>&1
  nice -n 10 python3 "$CONVERT" "$OUT/$2.raw" "$OUT/$2.xml.d" "$DEVICE" > /dev/null
}

SECS=0 DONE=0 FAILED=0
for cls in $LIST; do
  if [ -f "$OUT/$cls.done" ]; then
    read -r rc secs _ < "$OUT/$cls.done"
    if ! done_here "$OUT/$cls.done"; then
      echo "  $cls: done earlier on another commit, running it again on $COMMIT"
      rm -f "$OUT/$cls.done" "$OUT/$cls.raw" "$OUT"/"$cls".retry.* "$OUT/TEST-$cls-Harmony$DEVICE.xml"
    elif [ $RETRY = 1 ] && [ "$rc" != 0 ]; then
      echo "  $cls: failed earlier (rc $rc), running it again"
      rm -f "$OUT/$cls.done" "$OUT/$cls.raw" "$OUT"/"$cls".retry.* "$OUT/TEST-$cls-Harmony$DEVICE.xml"
    else
      echo "  $cls: done earlier (rc $rc, ${secs} s)"
      SECS=$((SECS + secs)); DONE=$((DONE + 1)); [ "$rc" != 0 ] && FAILED=$((FAILED + 1))
      continue
    fi
  fi
  wait_for_load 30
  C0=$(date +%s)
  run_one "$cls" "$cls"; rc=$?
  if [ $rc != 0 ]; then
    for t in $(python3 "$CONVERT" --failed "$OUT/$cls.raw"); do
      if run_one "$t" "$cls.retry.${t##*#}"; then
        echo "${t/\#/.}" >> "$OUT/flaky-found.txt"
        echo "  FLAKY: $t failed, then passed on its own"
      fi
    done
  fi
  mv -f "$OUT/$cls.xml.d"/TEST-*.xml "$OUT/" 2>/dev/null; rm -rf "$OUT"/*.xml.d
  secs=$(( $(date +%s) - C0 ))
  echo "$rc $secs $COMMIT" > "$OUT/$cls.done"
  SECS=$((SECS + secs)); DONE=$((DONE + 1)); [ $rc != 0 ] && FAILED=$((FAILED + 1))
  printf '  %-40s %s  %4d s\n' "$cls" "$([ $rc = 0 ] && echo ok || echo FAILED)" "$secs"
done

echo "Harmony$DEVICE: $DONE of $COUNT classes, $FAILED with a failure"
echo "  the tests: $((SECS / 60)) min $((SECS % 60)) s; total, with the build: $(( ($(date +%s) - T0) / 60 )) min"
[ -f "$OUT/flaky-found.txt" ] && { echo "flaky (passed on a retry), see $OUT/flaky-found.txt:"; sed 's/^/  /' "$OUT/flaky-found.txt"; }

python3 "$REPO/tools/gate/record.py" "$OUT"
echo "commit docs/spec/tools/evidence/ with the run"
[ $REGEN = 1 ] && "$REPO/tools/gate/regen.sh"
