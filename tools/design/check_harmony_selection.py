#!/usr/bin/env python3
"""HarmonyOS: selected = fill + accent edge, and `outline` is decoration only (2026-11-28, DS-1).

The ArkTS side of check_selected_edge.py and check_outline_edges.py.

1. A selected state drawn as an `accentContainer` fill alone fails. accentContainer is 1.15 to 1.57:1 against the
   surfaces; WCAG 1.4.11 asks 3:1 of a state. A `.backgroundColor(<cond> ? ...accentContainer... : ...)` passes when an
   accent edge is drawn within eight lines: `InkSelection.` (InkDesign's selected edge), a `.border(` that names
   `accent`, or the line says `// selected-edge: <why>` (a fill that is not a state, or a state shown another way).
   Places found when the check came in are in design/harmony-selected-edge-exceptions.json, per file; that list may
   only shrink.

2. A control's edge drawn in `outline` (1.31:1 light, 1.45:1 dark) fails: a `.border(` that names `outline` but not
   `outlineStrong`. Decoration (a container, a picture's frame, a divider) says `// outline-ok: <why>` on the line.
   Scope: InkDesign and the editor (editor, canvas, math, history), as on Apple; the other screens follow.

    python3 tools/design/check_harmony_selection.py
"""
import collections
import json
import pathlib
import re
import sys

FILL_ROOTS = ["harmony/entry/src/main/ets", "harmony/inkdesign/src/main/ets"]
OUTLINE_ROOTS = ["harmony/inkdesign/src/main/ets", "harmony/entry/src/main/ets/editor", "harmony/entry/src/main/ets/canvas",
                 "harmony/entry/src/main/ets/math", "harmony/entry/src/main/ets/history"]
FILL = re.compile(r"\.backgroundColor\([^?]*\?\s*[^:]*\baccentContainer\b[^:]*:")
EDGE = re.compile(r"InkSelection\.|selectedEdge|chosenEdge|\.border\((?:[^()]|\([^()]*\))*\baccent\b|\.borderColor\(.*\baccent\b")
OUTLINE = re.compile(r"\.border\(.*\.outline\b(?!Strong)")
NEAR = 8
EXCEPTIONS = "design/harmony-selected-edge-exceptions.json"


def fills(repo: pathlib.Path) -> list:
    failures = []
    for root in FILL_ROOTS:
        for path in sorted((repo / root).rglob("*.ets")):
            lines = path.read_text(encoding="utf-8").splitlines()
            for i, line in enumerate(lines):
                if not FILL.search(line) or "selected-edge:" in line:
                    continue
                window = lines[max(0, i - NEAR): i + NEAR + 1]
                # A .border( over several lines counts when its colour names accent.
                text = "\n".join(window)
                if EDGE.search(text):
                    continue
                failures.append(f"{path.relative_to(repo)}:{i + 1}: {line.strip()}")
    return failures


def outlines(repo: pathlib.Path) -> list:
    failures = []
    for root in OUTLINE_ROOTS:
        for path in sorted((repo / root).rglob("*.ets")):
            for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                if "outline-ok:" in line or line.strip().startswith("//"):
                    continue
                if OUTLINE.search(line):
                    failures.append(f"{path.relative_to(repo)}:{number}: {line.strip()}")
    return failures


def main() -> int:
    repo = pathlib.Path(__file__).resolve().parents[2]
    status = 0
    failures = fills(repo)
    allowed_path = repo / EXCEPTIONS
    allowed = json.loads(allowed_path.read_text(encoding="utf-8")) if allowed_path.exists() else {}
    found = collections.Counter(f.split(":")[0] for f in failures)
    over = [f for f in failures if found[f.split(":")[0]] > allowed.get(f.split(":")[0], 0)]
    gone = [name for name, count in allowed.items() if found[name] < count]
    if over:
        print("Selected fill without an accent edge (use InkSelection, or draw the element's selected edge):")
        print("\n".join(over))
        status = 1
    if gone:
        print(f"Fewer selected fills without an edge than {EXCEPTIONS} allows; lower it for:")
        print("\n".join(f"{name}: {found[name]}" for name in gone))
        status = 1
    edges = outlines(repo)
    if edges:
        print("A control's edge in `outline` (use outlineStrong; decoration says `// outline-ok: <why>`):")
        print("\n".join(edges))
        status = 1
    if status == 0:
        print(f"every new selected fill has its accent edge ({sum(found.values())} older ones on the exceptions list); "
              "no control edge in `outline`")
    return status


if __name__ == "__main__":
    sys.exit(main())
