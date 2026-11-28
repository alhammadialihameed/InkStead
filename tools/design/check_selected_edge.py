#!/usr/bin/env python3
"""Fails on a selected state drawn as an accent-container fill alone (DS-1, 2026-11-28).

accent-container is 1.15 to 1.57:1 against the surfaces, so a control whose only sign of being on is that fill reads as
off; WCAG 1.4.11 asks 3:1 of a state. The selected look is the fill plus a 1.5 pt accent edge: `.inkSelected(...)` in
InkDesign (InkSelected.swift), or the element's own selected edge token drawn beside the fill.

A line is a selected fill when it fills with `accentContainer` (or a token that is one: `selectedFill`, `fillSelected`)
under a condition (`? ... :`). It passes when an accent edge is drawn within eight lines of it: a `strokeBorder` or
`stroke` with `accent`, `selectedEdge`, `openEdge` or `Edge(`, or the fill is marked `// selected-edge: <why>` (a fill that
is not a state, or a state shown another way). Swift files under apple/Inkstead and apple/InkDesign/Sources.

The places found when the check came in (design/selected-edge-exceptions.json, per file) are allowed until their owners
move them to .inkSelected; that list may only shrink: a file over its count, or a new file, fails.

    python3 tools/design/check_selected_edge.py
"""
import collections
import json
import pathlib
import re
import sys

ROOTS = ["apple/Inkstead", "apple/InkDesign/Sources"]
FILL = re.compile(r"\?\s*[^:]*\b(accentContainer|selectedFill\(|fillSelected\()[^:]*:")
EDGE = re.compile(r"(strokeBorder|stroke)\([^)]*(accent\b|accent\)|Edge\(|selectedEdge|openEdge|\.ring\(|look\.edge)|inkSelected\(|"
                  r"selectedEdge\(")
NEAR = 8


def main() -> int:
    repo = pathlib.Path(__file__).resolve().parents[2]
    failures = []
    for root in ROOTS:
        for path in sorted((repo / root).rglob("*.swift")):
            lines = path.read_text(encoding="utf-8").splitlines()
            for i, line in enumerate(lines):
                if "fill" not in line.lower() or not FILL.search(line) or "selected-edge:" in line:
                    continue
                window = lines[max(0, i - NEAR): i + NEAR + 1]
                if any(EDGE.search(other) for other in window):
                    continue
                failures.append(f"{path.relative_to(repo)}:{i + 1}: {line.strip()}")
    allowed = json.loads((repo / "design/selected-edge-exceptions.json").read_text(encoding="utf-8"))
    found = collections.Counter(f.split(":")[0] for f in failures)
    over = [f for f in failures if found[f.split(":")[0]] > allowed.get(f.split(":")[0], 0)]
    gone = [name for name, count in allowed.items() if found[name] < count]
    if over:
        print("Selected fill without an accent edge (use .inkSelected, or draw the element's selected edge):")
        print("\n".join(over))
        return 1
    if gone:
        print("Fewer selected fills without an edge than design/selected-edge-exceptions.json allows; lower it for:")
        print("\n".join(f"{name}: {found[name]}" for name in gone))
        return 1
    left = sum(found.values())
    print(f"every new selected fill has its accent edge ({left} older ones on the exceptions list)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
