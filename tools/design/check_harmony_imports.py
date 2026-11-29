#!/usr/bin/env python3
"""HarmonyOS: every name the app imports from 'inkdesign' is exported by harmony/inkdesign/Index.ets (2026-11-28).

A new InkDesign class was used by 29 files while Index.ets never exported it; only the full hvigor build said so.
This reads Index.ets (`export { a, b as c } from '…'`, `export * from '…'` resolved to that file's exports, and
declarations in Index.ets itself) and every `import { … } from 'inkdesign'` under harmony/entry/src, and fails on a
name that is not exported.

    python3 tools/design/check_harmony_imports.py
"""
import pathlib
import re
import sys

INDEX = "harmony/inkdesign/Index.ets"
APP = "harmony/entry/src"
DECL = re.compile(r"^export\s+(?:default\s+)?(?:declare\s+)?(?:abstract\s+)?"
                  r"(?:class|struct|function|const|let|var|enum|interface|type)\s+([A-Za-z_$][\w$]*)", re.M)
NAMED = re.compile(r"export\s*(?:type\s*)?\{([^}]*)\}\s*from\s*'([^']+)'", re.S)
STAR = re.compile(r"export\s*\*\s*from\s*'([^']+)'")
IMPORT = re.compile(r"import\s*(?:type\s*)?\{([^}]*)\}\s*from\s*'inkdesign'", re.S)


def names(block: str, exported: bool) -> list:
    out = []
    for part in block.split(","):
        part = re.sub(r"//.*", "", part).strip()
        if part.startswith("type "):
            part = part[5:].strip()
        if not part:
            continue
        bits = part.split(" as ")
        out.append(bits[-1].strip() if exported else bits[0].strip())
    return out


def module_exports(path: pathlib.Path) -> set:
    for candidate in (path, path.with_suffix(".ets"), path.with_suffix(".ts")):
        if candidate.is_file():
            text = candidate.read_text(encoding="utf-8")
            found = set(DECL.findall(text))
            for block, _ in NAMED.findall(text):
                found.update(names(block, True))
            return found
    return set()


def main() -> int:
    repo = pathlib.Path(__file__).resolve().parents[2]
    index = repo / INDEX
    text = index.read_text(encoding="utf-8")
    exported = set(DECL.findall(text))
    for block, _ in NAMED.findall(text):
        exported.update(names(block, True))
    for module in STAR.findall(text):
        exported.update(module_exports(index.parent / module))
    failures = []
    for path in sorted((repo / APP).rglob("*.ets")):
        source = path.read_text(encoding="utf-8")
        for m in IMPORT.finditer(source):
            line = source.count("\n", 0, m.start()) + 1
            for name in names(m.group(1), False):
                if name not in exported:
                    failures.append(f"{path.relative_to(repo)}:{line}: '{name}' is not exported by {INDEX}")
    if failures:
        print("Imported from 'inkdesign' but not exported:")
        print("\n".join(failures))
        return 1
    print(f"every name imported from 'inkdesign' is exported ({len(exported)} exports)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
