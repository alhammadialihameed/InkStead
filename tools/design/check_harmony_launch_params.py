#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""HarmonyOS: a test launch parameter is never read without the debug check (2026-11-30).

EntryAbility is exported, so any app can start it with any want parameter. Test and measurement parameters
(demo.perf, touch.record, coreWetInk, ui.language, scan.samples) are for debug builds only. They are read through
debugParam (common/LaunchParams.ets), which answers undefined in a release build before it looks at the want.

This check fails when:
  - debugParam no longer starts with the BuildProfile.DEBUG check;
  - want parameters are read anywhere else, except the reads in READS below;
  - IntentRouter, which reads what other apps may send, takes a key that is not in OPEN_KEYS;
  - WindowCenter's readers are used outside WindowAbility and AppStage, or WindowAbility becomes exported;
  - the coreWetInk value kept from a debug run is read without the debug check.

It reads the source text, not the types: it finds `.parameters` and `['parameters']`, not a want copied some other
way (JSON.stringify, Object.entries).

    python3 tools/design/check_harmony_launch_params.py
"""
import json
import pathlib
import re
import sys

SOURCES = ["harmony/entry/src/main/ets", "harmony/inkdesign/src/main/ets"]
ETS = "harmony/entry/src/main/ets/"
MODULE = "harmony/entry/src/main/module.json5"
HELPER = ETS + "common/LaunchParams.ets"
ROUTER = ETS + "capture/IntentRouter.ets"
WINDOWS = ETS + "workspace/WindowCenter.ets"
PREFS = ETS + "canvas/CanvasPrefs.ets"

# The lines that may read want parameters, each once, and why.
READS = {
    HELPER: ["return want.parameters?.[name];"],  # debugParam, checked below
    ROUTER: ["const params = want.parameters;"],  # meant for other apps; its keys are checked below
    WINDOWS: ["const id = want.parameters?.[WINDOW_ID_KEY];",  # WindowAbility is not exported
              "const value = want.parameters?.[key];"],
}
# The keys other apps may send (the service card, shortcuts, reminders), read in IntentRouter. Never a test key.
OPEN_KEYS = {"inksteadReminderAction", "inksteadReminderTask", "inksteadReminderId", "capture", "via", "params"}
# Who may use WindowCenter.idOf and WindowCenter.param.
WINDOW_READERS = {ETS + "windowability/WindowAbility.ets", ETS + "abilitystage/AppStage.ets"}

READ = re.compile(r"""\.\s*parameters\b|\[\s*['"`]parameters['"`]\s*\]""")
GUARDED = re.compile(r"export function debugParam\([^)]*\)[^{]*\{\s*"
                     r"if \(!BuildProfile\.DEBUG\) \{\s*return undefined;\s*\}\s*"
                     r"return want\.parameters\?\.\[name\];\s*\}")
WINDOW_USE = re.compile(r"\bWindowCenter\s*\.\s*(?:idOf|param)\b")
ROUTER_KEY = re.compile(r"\btext\(\s*params\s*,\s*([^)]*?)\s*\)")
PARAMS = re.compile(r"\bparams\b")
WET_INK = re.compile(r"""CanvasPrefs\.bool\(\s*['"]coreWetInk['"]""")
WET_INK_GUARDED = re.compile(r"if \(BuildProfile\.DEBUG\) \{\s*s\.coreWetInk = " + WET_INK.pattern)


def code(text: str) -> str:
    """The text with its comment lines emptied, so line numbers stay. A comment after code stays in."""
    return "\n".join("" if re.match(r"\s*(//|/\*|\*(\s|/|$))", line) and not re.search(r"\*/\s*\S", line) else line
                     for line in text.split("\n"))


def line_of(text: str, at: int) -> int:
    return text.count("\n", 0, at) + 1


def router_problems(text: str) -> list:
    """IntentRouter's keys: string literals in OPEN_KEYS, and `params` used for nothing but text(params, key)."""
    found = []
    start = text.find("static handle(want: Want)")
    if start < 0:
        return [(ROUTER, 1, "IntentRouter.handle(want) was not found; update this check with it")]
    for m in ROUTER_KEY.finditer(text, start):
        key = m.group(1)
        if key[:1] not in "'\"" or key.strip("'\"") not in OPEN_KEYS:
            found.append((ROUTER, line_of(text, m.start()),
                          f"{key} is not a key other apps may send; a test parameter goes through debugParam"))
    rest = ROUTER_KEY.sub(lambda m: re.sub(r"[^\n]", " ", m.group(0)), text[start:])
    for m in PARAMS.finditer(rest):
        line = rest[rest.rfind("\n", 0, m.start()) + 1:].split("\n", 1)[0].strip()
        if line != READS[ROUTER][0]:
            found.append((ROUTER, line_of(text, start + m.start()), "read launch parameters with text(params, 'key')"))
    return found


def window_exported(module_text: str) -> bool:
    """Whether WindowAbility is exported; anything but a plain false counts."""
    abilities = json.loads(code(module_text))["module"]["abilities"]
    return any(a.get("exported") is not False for a in abilities if a["name"] == "WindowAbility")


def problems(files: dict, module_text: str) -> list:
    """(file, line, what is wrong) for the ArkTS sources (path → text) and module.json5."""
    found = []
    files = {path: code(text) for path, text in files.items()}
    for path, text in sorted(files.items()):
        allowed = list(READS.get(path, []))
        for m in READ.finditer(text):
            number = line_of(text, m.start())
            line = text.split("\n")[number - 1].strip()
            if line in allowed:
                allowed.remove(line)
            else:
                found.append((path, number, "a launch parameter is read without the debug check; use debugParam"))
        if path != WINDOWS and path not in WINDOW_READERS:
            found += [(path, line_of(text, m.start()), "only WindowAbility and AppStage read a window's parameters")
                      for m in WINDOW_USE.finditer(text)]
    helper = files.get(HELPER, "")
    if not GUARDED.search(helper) or "import BuildProfile from 'BuildProfile';" not in helper:
        found.append((HELPER, 1, "debugParam must return undefined when BuildProfile.DEBUG is off, before its read"))
    found += router_problems(files.get(ROUTER, ""))
    if window_exported(module_text):
        found.append((MODULE, 1, "WindowAbility must stay \"exported\": false; its parameters are not checked"))
    prefs = files.get(PREFS, "")
    if len(WET_INK.findall(prefs)) != len(WET_INK_GUARDED.findall(prefs)):
        found.append((PREFS, 1, "the kept coreWetInk is read only inside if (BuildProfile.DEBUG)"))
    return found


def main() -> int:
    repo = pathlib.Path(__file__).resolve().parents[2]
    files = {p.relative_to(repo).as_posix(): p.read_text(encoding="utf-8")
             for source in SOURCES for suffix in ("*.ets", "*.ts") for p in (repo / source).rglob(suffix)}
    found = problems(files, (repo / MODULE).read_text(encoding="utf-8"))
    for path, line, what in found:
        print(f"{path}:{line}: {what}")
    if found:
        return 1
    print(f"launch parameters: test parameters are debug-only ({len(files)} files)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
