#!/bin/bash
# Remakes docs/spec/tools/gate.md after a device run (tools/gate/run-ios.sh, run-android.sh). The device
# run measures only the iPad, iPhone and Android emulator columns; Core, Android JVM and HarmonyOS are kept
# as the committed gate.md has them. The runs are the committed ones in docs/spec/tools/evidence/ (record.py,
# which the runners call), so a regen on any Mac keeps everyone's; newer local runs count too: from the
# worktrees in ~/Documents/Inkstead, from this worktree wherever it is, and from GATE_ROOTS (see evidence.py).
# Usage: tools/gate/regen.sh
set -euo pipefail
REPO=$(git rev-parse --show-toplevel)
cd "$REPO"
WORK=$REPO/build/gate-runs
mkdir -p "$WORK"
cp docs/spec/tools/gate.md "$WORK/gate-before.md"
gh pr list --state merged --limit 400 --json number,title,body,mergedAt > "$WORK/prs.json" 2>/dev/null \
  || echo '[]' > "$WORK/prs.json"
nice -n 10 python3 tools/gate/evidence.py "$WORK/evidence.json" --root "$REPO"
# No cargo, JVM or HarmonyOS results in a device run: those columns come from gate-before.md.
python3 tools/gate/inventory.py . "$WORK/evidence.json" "$WORK/prs.json" /dev/null "$WORK/no-jvm" /dev/null \
  "$WORK/inventory.json" >/dev/null
python3 tools/gate/render.py "$WORK/inventory.json" docs/spec/tools/gate.md "$(git rev-parse --short HEAD)" "$(date +%F)" \
  --previous "$WORK/gate-before.md" --keep 'Core,Android JVM,HarmonyOS' \
  --runs tools/gate/runs.json --flaky tools/gate/flaky.txt --devices docs/perf/device-checks.md
git --no-pager diff --stat -- docs/spec/tools/gate.md tools/gate/runs.json || true
