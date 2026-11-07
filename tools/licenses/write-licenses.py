#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Writes the list of the core's Rust crates for an app's Settings › About › Licenses.

The crates and their versions come from core/Cargo.lock; each crate's license comes from its
Cargo.toml in the local Cargo registry (~/.cargo/registry/src), which a build of the core has
filled. The core's own crates (no registry source) are left out: they are Inkstead itself.

    tools/licenses/write-licenses.py android harmony     # the files these apps read
    tools/licenses/write-licenses.py ipad                 # the iPad's file
    tools/licenses/write-licenses.py --check android      # fails when the file is out of date

Run it again after core/Cargo.lock changes and check the files in.
"""
import json
import os
import re
import sys
from glob import glob

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
LOCK = os.path.join(ROOT, "core", "Cargo.lock")

# Where each app reads the list.
TARGETS = {
    "android": "android/app/src/main/assets/licenses/core-crates.json",
    "harmony": "harmony/entry/src/main/resources/rawfile/licenses/core-crates.json",
    "ipad": "apple/Inkstead/Resources/CoreCrates.json",
}


def packages(lock_text):
    """The [[package]] entries of a Cargo.lock as dicts of name, version and source."""
    out = []
    for block in lock_text.split("[[package]]")[1:]:
        fields = dict(re.findall(r'^(name|version|source) = "([^"]*)"', block, re.M))
        if "name" in fields and "version" in fields:
            out.append(fields)
    return out


def registry_dirs():
    home = os.environ.get("CARGO_HOME") or os.path.join(os.path.expanduser("~"), ".cargo")
    return glob(os.path.join(home, "registry", "src", "*"))


def license_of(name, version, dirs):
    """The crate's license expression from its Cargo.toml, or "" when the source is not here."""
    for d in dirs:
        toml = os.path.join(d, f"{name}-{version}", "Cargo.toml")
        if not os.path.exists(toml):
            continue
        with open(toml, encoding="utf-8") as f:
            text = f.read()
        # Only the [package] table: the license line comes before the next table.
        package = re.split(r"^\[(?!package\])", text, flags=re.M)[0] if text.lstrip().startswith("[package]") else text
        m = re.search(r'^license\s*=\s*"([^"]*)"', package, re.M)
        if m:
            return m.group(1)
        if re.search(r"^license-file\s*=", package, re.M):
            return "See its license file"
        return ""
    return ""


def crate_list():
    with open(LOCK, encoding="utf-8") as f:
        pkgs = packages(f.read())
    dirs = registry_dirs()
    crates = []
    seen = set()
    for p in pkgs:
        if not p.get("source", "").startswith("registry+"):
            continue
        key = (p["name"], p["version"])
        if key in seen:
            continue
        seen.add(key)
        crates.append({"name": p["name"], "version": p["version"], "license": license_of(p["name"], p["version"], dirs)})
    crates.sort(key=lambda c: (c["name"].lower(), c["version"]))
    return crates


def render(crates):
    return json.dumps({"source": "core/Cargo.lock", "crates": crates}, indent=1, ensure_ascii=False) + "\n"


def main(argv):
    check = "--check" in argv
    names = [a for a in argv if not a.startswith("--")]
    unknown = [n for n in names if n not in TARGETS]
    if not names or unknown:
        print("usage: write-licenses.py [--check] " + "|".join(TARGETS) + " ...", file=sys.stderr)
        return 2
    text = render(crate_list())
    missing = sum(1 for c in json.loads(text)["crates"] if not c["license"])
    status = 0
    for n in names:
        path = os.path.join(ROOT, TARGETS[n])
        if check:
            current = open(path, encoding="utf-8").read() if os.path.exists(path) else ""
            if current != text:
                print(f"{TARGETS[n]} is out of date; run tools/licenses/write-licenses.py {n}", file=sys.stderr)
                status = 1
            continue
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)
        print(f"wrote {TARGETS[n]}")
    if missing:
        print(f"{missing} crates have no license here (their source is not in the Cargo registry)", file=sys.stderr)
    return status


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
