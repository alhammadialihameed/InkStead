#!/usr/bin/env python3
"""HarmonyOS: makes core/ClosedLibrary.ets from every `InkLibrary` method in the binding's index.d.ts (STUB-1, 2026-12-03).

When the library can't be opened, the app gets a ClosedLibrary instead of an in-memory sample library. Each of its
methods throws `LibraryNotOpen`, so nothing can be saved into memory as if it were the library, and no read looks like
an empty library to code that acts on it. Optional members (`name?(…)` and `name?: (…) => …`) are made too, so that a
caller's `lib.name?.()` throws as well instead of reading "not supported" or "nothing there".

    python3 tools/design/gen_closed_library.py          # writes the file
    python3 tools/design/gen_closed_library.py --check  # fails when the file isn't what the interface gives now, or
                                                        # when any of its methods does anything but refuse
"""
import pathlib
import re
import sys

DTS = "harmony/entry/src/main/cpp/types/libinkstead_ohos/index.d.ts"
OUT = "harmony/entry/src/main/ets/core/ClosedLibrary.ets"
BUILTIN = {
    "Promise", "ArrayBuffer", "Uint8Array", "Array", "Record", "Map", "Set", "Object", "Date", "Error",
    "string", "number", "boolean", "void", "null", "undefined", "bigint", "unknown", "any", "never", "object",
}


def members(dts: str) -> list:
    """Each member of every `export interface InkLibrary` block, as one line, in order."""
    out = []
    for block in re.finditer(r"^export interface InkLibrary \{\n(.*?)^\}", dts, re.S | re.M):
        depth = 0
        cur = ""
        in_doc = False
        for line in block.group(1).split("\n"):
            s = line.strip()
            if depth == 0 and not cur:
                if s.startswith("/**") or in_doc:
                    in_doc = not s.endswith("*/")
                    continue
                if not s or s.startswith("//"):
                    continue
            cur += (" " if cur else "") + s
            depth += s.count("(") - s.count(")") + s.count("{") - s.count("}")
            if depth == 0 and cur.endswith(";"):
                out.append(cur)
                cur = ""
    return out


def methods(dts: str) -> list:
    """(name, params, return type) of each method, the optional ones and optional function properties included."""
    out = []
    for m in members(dts):
        found = (re.match(r"^([A-Za-z_$][\w$]*)\??\s*\((.*)\)\s*:\s*(.+);$", m) or
                 re.match(r"^([A-Za-z_$][\w$]*)\?\s*:\s*\((.*)\)\s*=>\s*(.+);$", m))
        if found is None:
            raise SystemExit(f"not a method: {m}")
        out.append((found.group(1), found.group(2).strip(), found.group(3).strip()))
    return out


def is_promise(ret: str) -> bool:
    """Whether a return type is one Promise only (not a union with one), so the refusal is a rejected promise."""
    if not (ret.startswith("Promise<") and ret.endswith(">")):
        return False
    # The `<` after `Promise` closes only at the very end.
    depth = 0
    for i, ch in enumerate(ret[len("Promise"):], start=len("Promise")):
        depth += (ch == "<") - (ch == ">")
        if depth == 0 and i < len(ret) - 1:
            return False
    return True


def refusal(ret: str) -> str:
    """The one body a member may have: a rejected promise for a Promise, a throw for everything else."""
    if is_promise(ret):
        return f"    return Promise.reject<{ret[len('Promise<'):-1]}>(new LibraryNotOpen());\n"
    return "    throw new LibraryNotOpen();\n"


def bodies_only_throw(text: str) -> list:
    """The ClosedLibrary members whose body is anything but the one refusal for their return type."""
    cls = text[text.index("export class ClosedLibrary"):]
    bad = []
    for found in re.finditer(r"^  ([A-Za-z_$][\w$]*)\((.*?)\): (.*?) \{\n(.*?)^  \}", cls, re.S | re.M):
        if found.group(4) != refusal(found.group(3)):
            bad.append(found.group(1))
    return bad


def exported_types(dts: str) -> set:
    return set(re.findall(r"^export\s+(?:declare\s+)?(?:interface|class|type|enum)\s+([A-Za-z_$][\w$]*)", dts, re.M))


def render(dts: str) -> str:
    ms = methods(dts)
    known = exported_types(dts)
    used = set()
    for _, params, ret in ms:
        for word in re.findall(r"\b[A-Z][A-Za-z0-9_]*\b", params + " " + ret):
            if word in known and word not in BUILTIN:
                used.add(word)
    used.add("InkLibrary")
    lines = [
        "// SPDX-License-Identifier: GPL-3.0-or-later",
        "// Made by tools/design/gen_closed_library.py from the binding's index.d.ts, and checked by it in the",
        "// design rules (--check). Don't edit by hand: run it again.",
        "",
        "import {",
        "  " + ",\n  ".join(sorted(used, key=str.lower)),
        "} from 'libinkstead_ohos.so';",
        "",
        "/** The error of every call on a library that couldn't be opened. */",
        "export class LibraryNotOpen extends Error {",
        "  constructor() {",
        "    super('The library is not open');",
        "    this.name = 'LibraryNotOpen';",
        "  }",
        "}",
        "",
        "/**",
        " * The library when the real one couldn't be opened (STUB-1). Every call throws LibraryNotOpen, and one that returns",
        " * a Promise rejects with it: nothing is kept in memory as if it were saved, and no read looks like an empty library",
        " * to code that removes or replaces on one.",
        " */",
        "export class ClosedLibrary implements InkLibrary {",
    ]
    for i, (name, params, ret) in enumerate(ms):
        if i > 0:
            lines.append("")
        lines.append(f"  {name}({params}): {ret} {{")
        # A Promise is refused with a rejected one, so a caller's `.catch` gets it instead of an uncaught throw.
        lines.append(refusal(ret).rstrip("\n"))
        lines.append("  }")
    lines.append("}")
    return "\n".join(lines) + "\n"


def main() -> int:
    dts = pathlib.Path(DTS).read_text()
    text = render(dts)
    out = pathlib.Path(OUT)
    if "--check" in sys.argv:
        if not out.exists() or out.read_text() != text:
            print(f"{OUT} doesn't match {DTS}: run tools/design/gen_closed_library.py", file=sys.stderr)
            return 1
        bad = bodies_only_throw(out.read_text())
        if bad:
            print(f"{OUT}: these don't only throw: {', '.join(bad)}", file=sys.stderr)
            return 1
        print(f"{OUT} matches {DTS} ({len(methods(dts))} methods)")
        return 0
    out.write_text(text)
    print(f"wrote {OUT} ({len(methods(dts))} methods)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
