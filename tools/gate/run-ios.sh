#!/bin/bash
# Runs the Phase 2 gate's "Runs still needed" list for one Apple device on the one booted simulator, then
# remakes docs/spec/tools/gate.md (docs/spec/tools/gate.md, "Runs still needed").
#
# Usage: tools/gate/run-ios.sh ipad|iphone [--plan] [--fresh] [--retry-failed] [--no-build] [--no-regen]
#   --plan      print what would run, check nothing, run nothing
#   --fresh     forget the results of an earlier, unfinished run of this list
#   --retry-failed  run again the classes that ended with a failure (say the simulator died
#               halfway); the green ones stay done
#   --no-regen  leave docs/spec/tools/gate.md alone (run tools/gate/regen.sh later)
#   --no-build  reuse the last build-for-testing (apple/build/DerivedDataGate)
#
# - At the end, tools/gate/record.py writes the run's results to docs/spec/tools/evidence/ (commit that file):
#   the gate is remade from the committed runs, not from build folders that only this Mac has.
# - One test class per xcodebuild run, each with its own result bundle under apple/build/gate-runs/<device>/.
#   A class that finished keeps a .done file, so a run that stops halfway goes on where it stopped.
# - A failed test is run once more on its own; one that passes then is listed in flaky-found.txt.
# - Refuses to start unless exactly one simulator is booted, it is the right kind, and no Android emulator
#   runs. Builds only with load < 12, under nice, with -jobs 4.
# - Prints the time per class, per list and in total.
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
  ipad) DEVICE=iPad ;;
  iphone) DEVICE=iPhone ;;
  *) echo "usage: tools/gate/run-ios.sh ipad|iphone [--plan] [--fresh] [--retry-failed] [--no-build] [--no-regen]" >&2; exit 2 ;;
esac

REPO=$(git rev-parse --show-toplevel)
OUT=$REPO/apple/build/gate-runs/$DEVICE
DD=$REPO/apple/build/DerivedDataGate
RUNS=$REPO/tools/gate/runs.json

# The list: InksteadTests/<Class> and InksteadUITests/<Class>, from tools/gate/runs.json.
LIST=$(python3 -c "
import json, sys
r = json.load(open('$RUNS'))['$DEVICE']
for target in ('InksteadTests', 'InksteadUITests'):
    for c in r.get(target, []):
        print(f'{target}/{c}')
")
COUNT=$(echo "$LIST" | grep -c . || true)

if [ $PLAN = 1 ]; then
  echo "$DEVICE: $COUNT classes, one xcodebuild test-without-building each:"
  echo "$LIST" | sed 's/^/  /'
  exit 0
fi

# --- the device -----------------------------------------------------------------------------------
BOOTED=$(xcrun simctl list devices booted -j | python3 -c "
import json, sys
for runtime, devs in json.load(sys.stdin)['devices'].items():
    for d in devs:
        print(d['udid'] + '\t' + d['name'])
")
NBOOTED=$(echo "$BOOTED" | grep -c . || true)
NEMU=0
if command -v adb >/dev/null; then NEMU=$(adb devices | grep -c '^emulator-' || true); fi
if [ "$NBOOTED" != 1 ] || [ "$NEMU" != 0 ]; then
  echo "refusing: need exactly one booted simulator and no Android emulator (booted: $NBOOTED, emulators: $NEMU)" >&2
  [ -n "$BOOTED" ] && echo "$BOOTED" | sed 's/^/  /' >&2
  exit 3
fi
UDID=$(echo "$BOOTED" | cut -f1)
NAME=$(echo "$BOOTED" | cut -f2)
case $NAME in
  *"$DEVICE"*) ;;
  *) echo "refusing: the booted simulator is '$NAME', not an $DEVICE" >&2; exit 3 ;;
esac
echo "$DEVICE list on '$NAME' ($UDID): $COUNT classes"
[ -d "$REPO/apple/Frameworks" ] && ls "$REPO"/apple/Frameworks/*.xcframework >/dev/null 2>&1 \
  || echo "warning: the core is not linked (apple/scripts/link-core.sh); the app runs on the stub" >&2

wait_for_load() {  # $1: the most the 1-minute load may be
  while awk "BEGIN{exit !($(sysctl -n vm.loadavg | awk '{print $2}') >= $1)}"; do
    echo "  waiting: load $(sysctl -n vm.loadavg | awk '{print $2}') (needs < $1)"
    sleep 30
  done
}

RETRIES=$REPO/build/gate-runs/retries/$DEVICE
[ $FRESH = 1 ] && rm -rf "$OUT" "$RETRIES"
mkdir -p "$OUT" "$RETRIES"
# The commit this run is made with (HEAD, or HEAD+<hash> with changes other than the gate's own), for record.py.
run_commit() {  # HEAD, or HEAD+<hash of the changes>; the gate's own files don't count (run_commit.py)
  python3 "${GATE:-$REPO/tools/gate}/run_commit.py" "$REPO"
}
# Each start of the runner, for record.py: a result belongs to the last start before it, so classes run
# again later (--retry-failed) get their own commit and the earlier ones keep theirs.
printf '{"commit": "%s", "core": %s, "started": %d}\n' "$(run_commit)" \
  "$(ls "$REPO"/apple/Frameworks/*.xcframework >/dev/null 2>&1 && echo true || echo false)" "$(date +%s)" \
  >> "$OUT/sessions.jsonl"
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
T0=$(date +%s)

# --- build once -----------------------------------------------------------------------------------
XCTESTRUN=$(find "$DD/Build/Products" -name '*.xctestrun' 2>/dev/null | head -1)
if [ $BUILD = 1 ] || [ -z "$XCTESTRUN" ]; then
  wait_for_load 12
  echo "build-for-testing…"
  B0=$(date +%s)
  ( cd "$REPO/apple" && nice -n 19 xcodebuild build-for-testing -project Inkstead.xcodeproj -scheme Inkstead \
      -destination 'generic/platform=iOS Simulator' -derivedDataPath "$DD" -jobs 4 ARCHS=arm64 ONLY_ACTIVE_ARCH=YES ) \
    > "$OUT/build.log" 2>&1 || { echo "build failed: $OUT/build.log" >&2; tail -20 "$OUT/build.log" >&2; exit 4; }
  echo "  built in $(( $(date +%s) - B0 )) s"
  XCTESTRUN=$(find "$DD/Build/Products" -name '*.xctestrun' | head -1)
fi

# --- one class at a time ----------------------------------------------------------------------------
run_one() {  # $1: Target/Class or Target/Class/test, $2: bundle name, $3: its folder
  rm -rf "$3/$2.xcresult"
  nice -n 19 xcodebuild test-without-building -xctestrun "$XCTESTRUN" -destination "id=$UDID" \
    -only-testing:"$1" -resultBundlePath "$3/$2.xcresult" > "$3/$2.log" 2>&1
}

failed_tests() {  # $1: bundle -> Target/Class/test of each failure
  xcrun xcresulttool get test-results tests --path "$1" 2>/dev/null | python3 -c "
import json, sys
def walk(n, target=None, cls=None):
    t = n.get('nodeType')
    if t == 'Unit test bundle' or t == 'UI test bundle': target = n.get('name')
    if t == 'Test Suite': cls = n.get('name')
    if t == 'Test Case' and n.get('result') == 'Failed':
        print(f\"{target}/{cls}/{n.get('name', '').rstrip('()')}\")
    for c in n.get('children', []) or []: walk(c, target, cls)
try:
    for n in json.load(sys.stdin).get('testNodes', []): walk(n)
except ValueError:
    pass
"
}

SECS_InksteadTests=0 SECS_InksteadUITests=0  # bash 3.2 on macOS: no associative arrays
DONE=0 FAILED=0
for item in $LIST; do
  target=${item%%/*}
  name=${item//\//.}
  if [ -f "$OUT/$name.done" ]; then
    read -r rc secs _ < "$OUT/$name.done"
    if ! done_here "$OUT/$name.done"; then
      echo "  $item: done earlier on another commit, running it again on $COMMIT"
      rm -rf "$OUT/$name.done" "$OUT/$name.log" "$OUT/$name.xcresult" "$RETRIES/$name".retry.*
    elif [ $RETRY = 1 ] && [ "$rc" != 0 ]; then
      # Ran before and failed: its old results go, and it runs again.
      echo "  $item: failed earlier (rc $rc), running it again"
      rm -rf "$OUT/$name.done" "$OUT/$name.log" "$OUT/$name.xcresult" "$RETRIES/$name".retry.*
    else
      echo "  $item: done earlier (rc $rc, ${secs} s)"
      eval "SECS_$target=\$(( SECS_$target + secs ))"
      DONE=$((DONE + 1)); [ "$rc" != 0 ] && FAILED=$((FAILED + 1))
      continue
    fi
  fi
  wait_for_load 30
  C0=$(date +%s)
  run_one "$item" "$name" "$OUT"; rc=$?
  if [ $rc != 0 ] && [ -d "$OUT/$name.xcresult" ]; then
    for t in $(failed_tests "$OUT/$name.xcresult"); do
      # Retries go outside apple/, where evidence.py does not look: a pass on a retry is flaky, not green.
      if run_one "$t" "$name.retry.${t##*/}" "$RETRIES"; then
        echo "$t" >> "$OUT/flaky-found.txt"
        echo "  FLAKY: $t failed, then passed on its own"
      fi
    done
  fi
  secs=$(( $(date +%s) - C0 ))
  echo "$rc $secs $COMMIT" > "$OUT/$name.done"
  eval "SECS_$target=\$(( SECS_$target + secs ))"
  DONE=$((DONE + 1)); [ $rc != 0 ] && FAILED=$((FAILED + 1))
  printf '  %-48s %s  %4d s\n' "$item" "$([ $rc = 0 ] && echo ok || echo FAILED)" "$secs"
done

echo "$DEVICE: $DONE of $COUNT classes, $FAILED with a failure"
for target in InksteadTests InksteadUITests; do
  eval "s=\$SECS_$target"
  echo "  $target: $((s / 60)) min $((s % 60)) s"
done
echo "  total, with the build: $(( ($(date +%s) - T0) / 60 )) min"
[ -f "$OUT/flaky-found.txt" ] && { echo "flaky (passed on a retry), see $OUT/flaky-found.txt:"; sed 's/^/  /' "$OUT/flaky-found.txt"; }

# The run's evidence goes in the repo (docs/spec/tools/evidence/), so it counts wherever the gate is remade.
python3 "$REPO/tools/gate/record.py" "$OUT"
echo "commit docs/spec/tools/evidence/ with the run"
[ $REGEN = 1 ] && "$REPO/tools/gate/regen.sh"
