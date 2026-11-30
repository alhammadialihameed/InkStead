#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Everything the app shares waits for the app lock (UI-26).

ShareLink and the system's other ready-made ways out open by themselves: the app can't check its lock between the tap
and the sheet. So in the Apple app:

- none of them is used (ShareLink, Transferable types, fileExporter, fileMover, printing, "open in", an export picker,
  mail and message screens). Share with ShareAnchor (Encryption/UnlockedShare.swift);
- UIActivityViewController is made only where the lock is checked first;
- ShareSheet is shown only by unlockedSheet;
- .draggable isn't used, and a drag item, its provider or a text drag delegate is made only where what it gives checks
  the lock when another app asks for it (Encryption/UnlockedDrag.swift).

An exception has `// ink-share: <why it can't open over the lock>` on its own line. Each one needs a reason and a
security review. The check reads text: it can't follow a type alias or another wrapper. It can't see the drags the
system adds by itself (web pages, PDFs, selected text, text fields with their own delegate), and it doesn't know about
the clipboard.

    python3 tools/design/check_share_sheets.py
"""

from __future__ import annotations

import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from check_raw_controls import _strip_comment  # noqa: E402

ROOTS = ("apple/Inkstead", "apple/InkDesign/Sources", "apple/InksteadWidgets")

WAYS_OUT = re.compile(
    r"\bShareLink\b|\bSharePreview\b|:\s*(?:[\w.]+\s*,\s*)*Transferable\b|\bTransferRepresentation\b"
    r"|\.fileExporter\b|\.fileMover\b|\bUIPrintInteractionController\b|\bUIDocumentInteractionController\b"
    r"|\bforExporting\s*:|\bMFMailComposeViewController\b|\bMFMessageComposeViewController\b"
    r"|\bUIActivityViewController\s*(?:\.init\s*)?\("
)
DRAGS = re.compile(
    r"\.draggable\s*[({]|\.dragContainer\b|\bNSItemProvider\s*(?:\.init\s*)?\(|\bUIDragItem\s*(?:\.init\s*)?\("
    r"|\bUIDragInteraction\s*(?:\.init\s*)?\(|\btextDragDelegate\s*=(?!=)"
)
SHEET = re.compile(r"(?<![\w.])ShareSheet\s*\(")
PRESENTER = re.compile(r"\.(unlockedSheet|sheet|popover|fullScreenCover)\s*\(")
MARK = re.compile(r"//\s*ink-share:\s*\S.{9,}")
# How many lines above a ShareSheet its presenter may be.
NEAR = 8


def problems(text: str) -> list[tuple[int, str]]:
    """The line numbers that break a rule, with what is wrong."""
    lines = text.splitlines()
    code = [_strip_comment(line) for line in lines]
    found: list[tuple[int, str]] = []
    for i, line in enumerate(code):
        if MARK.search(lines[i]):
            continue
        if WAYS_OUT.search(line):
            found.append((i + 1, "opens without the app lock's check"))
        if DRAGS.search(line):
            found.append((i + 1, "a drag without the app lock's check"))
        if SHEET.search(line):
            above = [PRESENTER.search(other) for other in reversed(code[max(0, i - NEAR): i + 1])]
            nearest = next((m.group(1) for m in above if m), None)
            if nearest != "unlockedSheet":
                found.append((i + 1, "a ShareSheet outside unlockedSheet"))
    return found


def main() -> int:
    repo = pathlib.Path(__file__).resolve().parents[2]
    failures = []
    files = 0
    for root in ROOTS:
        for path in sorted((repo / root).rglob("*.swift")):
            files += 1
            for number, what in problems(path.read_text(encoding="utf-8")):
                failures.append(f"{path.relative_to(repo)}:{number}: {what}")
    if not files:
        print("no Swift files found")
        return 1
    if failures:
        print("Share with ShareAnchor and drag with UnlockedDrag (apple/Inkstead/Encryption), so the app lock is checked:")
        print("\n".join(failures))
        return 1
    print(f"{files} files: everything shared waits for the app lock")
    return 0


if __name__ == "__main__":
    sys.exit(main())
