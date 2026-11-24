#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The commit a device run is made with, for the .done markers and record.py (run-ios.sh, run-android.sh,
run-harmony.sh).

    run_commit.py <repo>      prints  abc12345  or  abc12345+1f2e3d

A clean worktree is its HEAD. A worktree with changes is HEAD + "+" + a short hash of those changes, so a run on
other changes is another commit and keeps no green of the one before. What the gate writes itself after a run
(regen.sh: gate.md and runs.json; record.py: the evidence; run-harmony.sh: harmony-runs.json) is no change:
before, a regen made the next --retry-failed run every class again.
"""

from __future__ import annotations

import hashlib
import subprocess
import sys

# The gate's own output, which a run or a regen writes.
OWN = [
    "docs/spec/tools/gate.md",
    "docs/spec/tools/evidence",
    "tools/gate/runs.json",
    "tools/gate/harmony-runs.json",
]


def git(repo: str, *args: str) -> bytes:
    return subprocess.run(["git", "-C", repo, *args], check=True, capture_output=True).stdout


def run_commit(repo: str) -> str:
    head = git(repo, "rev-parse", "--short=8", "HEAD").decode().strip()
    paths = ["--", "."] + [f":(exclude){p}" for p in OWN]
    diff = git(repo, "diff", "--binary", "HEAD", *paths)
    digest = hashlib.sha1(diff)
    new = [f for f in git(repo, "ls-files", "-z", "--others", "--exclude-standard", *paths).split(b"\0") if f]
    for name in sorted(new):
        digest.update(b"\0new\0" + name + b"\0")
        try:
            with open(f"{repo}/{name.decode()}", "rb") as fh:
                digest.update(fh.read())
        except OSError:
            pass
    if not diff and not new:
        return head
    return f"{head}+{digest.hexdigest()[:6]}"


if __name__ == "__main__":
    print(run_commit(sys.argv[1] if len(sys.argv) > 1 else "."))
