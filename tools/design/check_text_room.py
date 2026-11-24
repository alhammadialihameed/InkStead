#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Text has room at the largest font size, and edges mirror in right to left (UI-20, HarmonyOS).

The HarmonyOS parts of the editor that stay as they are in Phase 4 (the canvas and its bars, the tool tray, the page
menu, the sheets, More tools and the tools' panels) are checked for what breaks at the largest font size (2.0) or in
Arabic, where an ArkUI screen can't be rendered without a device:

- fixed-text-size: a Text with a fixed .height(n) or .width(n): at twice the size its words are cut off. Use
  .constraintSize({ minHeight: n }) or { minWidth: n }, so it grows.
- bare-max-lines: .maxLines(n) without .textOverflow(...): the last line is cut off mid-letter. Add an ellipsis.
- one-sided-edge: .padding / .margin with left and right that differ: left and right don't mirror in right to left.
  Use start and end (LengthMetrics), which do (HDS bidirectional layout). A side that is meant to be physical (the
  side the person put the tray on) carries a `// physical` comment on its line.
- unmirrored-icon: an icon with a direction (back, undo, redo, a chevron or arrow to a side) without `directional`:
  in right to left it points the wrong way (Android's icons are autoMirrored, SF Symbols mirror by themselves).

    python3 tools/design/check_text_room.py
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ETS = "harmony/entry/src/main/ets"

# The parts that stay in Phase 4; the library and settings screens are rebuilt there.
FILES = [
    f"{ETS}/editor/ToolTray.ets",
    f"{ETS}/editor/TrayObject.ets",
    f"{ETS}/editor/PageMenu.ets",
    f"{ETS}/editor/PageOverview.ets",
    f"{ETS}/editor/PageCanvas.ets",
    f"{ETS}/editor/NotebookEditor.ets",
    f"{ETS}/canvas/ToolPanels.ets",
    f"{ETS}/canvas/InsertSheets.ets",
    f"{ETS}/canvas/PenSettingsSection.ets",
    f"{ETS}/canvas/StructurePanels.ets",
]

TEXT = re.compile(r"^\s*Text\(")
FIXED = re.compile(r"^\s*\.(height|width)\(\s*\d+(\.\d+)?\s*\)")
EDGE = re.compile(r"\.(padding|margin)\(\{([^{}]*)\}\)")
SIDE = re.compile(r"\b(left|right)\s*:\s*([^,}]+)")
ICON = re.compile(r"InkIcon\(\{[^)]*?path:\s*IconPaths\.(undo|redo|back|chevronLeft|chevronRight|arrowLeft|arrowRight|forward)\b")


def chain(lines: list[str], start: int) -> list[tuple[int, str]]:
    """The attribute lines that follow line `start` (.width(...), .fontSize(...), ...)."""
    out = []
    i = start + 1
    while i < len(lines) and lines[i].lstrip().startswith("."):
        out.append((i, lines[i]))
        i += 1
    return out


def problems(text: str) -> list[tuple[int, str, str]]:
    """(line, rule, source) for each problem in `text`; lines count from 1."""
    lines = text.split("\n")
    found: list[tuple[int, str, str]] = []
    for i, line in enumerate(lines):
        if line.lstrip().startswith("//"):
            continue
        if TEXT.match(line):
            attrs = chain(lines, i)
            for j, attr in attrs:
                if FIXED.match(attr):
                    found.append((j + 1, "fixed-text-size", attr.strip()))
            if any(".maxLines(" in a for _, a in attrs) and not any(".textOverflow(" in a for _, a in attrs):
                j = next(j for j, a in attrs if ".maxLines(" in a)
                found.append((j + 1, "bare-max-lines", lines[j].strip()))
        if "// physical" not in line:
            for m in EDGE.finditer(line):
                sides = dict((k, v.strip()) for k, v in SIDE.findall(m.group(2)))
                if sides and sides.get("left") != sides.get("right"):
                    found.append((i + 1, "one-sided-edge", m.group(0)))
        # The icon's options may run over a few lines.
        call = " ".join(lines[i:i + 4])
        m = ICON.search(line) if "InkIcon({" in line else None
        if m is None and "InkIcon({" in line:
            m = ICON.search(call)
        if m is not None:
            options = call[call.index("InkIcon({"):]
            options = options[:options.index("})") + 2] if "})" in options else options
            if "directional" not in options:
                found.append((i + 1, "unmirrored-icon", f"IconPaths.{m.group(1)}"))
    return found


def main() -> int:
    total = 0
    for rel in FILES:
        path = ROOT / rel
        for line, rule, source in problems(path.read_text(encoding="utf-8")):
            print(f"{rel}:{line}: {rule}: {source}")
            total += 1
    if total:
        print(f"{total} problems: text without room at the largest font size, or edges that don't mirror")
        return 1
    print(f"{len(FILES)} files: text has room and edges mirror")
    return 0


if __name__ == "__main__":
    sys.exit(main())
