#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""No test is skipped without saying why (docs/release/ready-for-1.0.md, section 6).

A skipped test names its reason where it is skipped:

- core: `#[ignore = "why"]`, never a bare `#[ignore]` (a release timing, a model or samples not in the repository, a
  peer for manual testing, or an issue number);
- Android: `@Ignore("why")`, never a bare `@Ignore`;
- Apple: `XCTSkip("why")`, `XCTSkipIf(condition, "why")` and `XCTSkipUnless(condition, "why")`, never without the
  message;
- HarmonyOS: no `xit(` or `it.skip(`; a test that can't run on the Mac goes in ohosTest.

    python3 tools/gate/check_skips.py
"""
import pathlib
import re
import sys

RULES = [
    # (folder, file glob, pattern of a skip without a reason, what to write instead)
    ("core", "*.rs", re.compile(r"#\[ignore\]"), '#[ignore = "why"]'),
    ("android", "*.kt", re.compile(r"@Ignore\b(?!\s*\()"), '@Ignore("why")'),
    ("apple", "*.swift", re.compile(r"\bXCTSkip\(\s*\)|\bXCTSkip(?:If|Unless)\(\s*[^,()]*(?:\([^()]*\)[^,()]*)*\)"),
     'XCTSkipIf(condition, "why")'),
    ("harmony", "*.ets", re.compile(r"\bxit\(|\bit\.skip\("), "a test in ohosTest"),
]


def problems(repo: pathlib.Path) -> list[str]:
    found = []
    for folder, glob, pattern, instead in RULES:
        for path in sorted((repo / folder).rglob(glob)):
            if any(part in ("target", "build", "node_modules", ".build", "oh_modules") for part in path.parts):
                continue
            for number, line in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
                if pattern.search(line):
                    found.append(f"{path.relative_to(repo)}:{number}: a skip without its reason; write {instead}")
    return found


def main() -> int:
    repo = pathlib.Path(__file__).resolve().parents[2]
    found = problems(repo)
    for line in found:
        print(line)
    print(f"{len(found)} skipped tests without a reason")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
