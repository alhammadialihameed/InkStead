#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Release builds of the Apple app read no test or demo switch.

A launch argument or environment variable that tests use must not work in a Release build. Outside `#if DEBUG`, app,
widget and share code may read them only where ALLOWED below says so; everything else goes through
`TestSwitches` (apple/Inkstead/App/TestSwitches.swift), which is off in Release.

It fails on, outside code that only a debug build compiles:
- `ProcessInfo.processInfo.arguments` and `.environment`, `CommandLine.arguments`, `getenv` and the arguments' own
  UserDefaults domain, unless ALLOWED lists that file and name;
- `ProcessInfo.processInfo` kept in a variable or passed on, which would hide such a read;
- a direct read of a setting in PROTECTED or MANAGED_AND_SHARED, which a launch argument could change;
- a saved setting whose name starts with test., demo., perf., debug., stub. or fake., or contains "fake" (UserDefaults
  also answers from launch arguments, and a saved value stays).

What it can't see: a setting with an ordinary name used as a hook (PROTECTED lists only the ones found so far), a name put together in code, and a hook behind a
link or another app's data. Those need a person's review. A condition it doesn't know counts as Release.

    python3 tools/design/check_release_hooks.py
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCES = ["apple/Inkstead", "apple/InkDesign/Sources", "apple/InksteadWidgets", "apple/InksteadShare"]

# (file, name read): why a Release build reads it.
ALLOWED = {
    ("apple/Inkstead/App/FrameClock.swift", "-perf.frames"): "measuring, docs/perf/measuring.md",
    ("apple/Inkstead/App/Perf.swift", "-perf.frames"): "measuring, docs/perf/measuring.md",
    ("apple/Inkstead/Library/LibraryStore.swift", "-perf.noWarmEditor"): "measuring, docs/perf/measuring.md",
    ("apple/Inkstead/App/ProtectedSettings.swift", ""): "whether an argument is there, to ignore it",
    ("apple/InksteadWidgets/Shared/GroupSettings.swift", ""): "whether an argument is there, to ignore it",
    ("apple/Inkstead/Core/CoreBridge.swift", "SIMULATOR_DEVICE_NAME"): "the device's name on a simulator",
    ("apple/Inkstead/Documents/DocumentFiles.swift", "environmentKey"): "INKSTEAD_PDFIUM, set by the app for the core",
}

# Settings a launch argument must never change, by name and by the constants that hold the names. A constant with a
# file counts only there: `key` means something else elsewhere.
PROTECTED = {
    '"privacy.appLock"': "", "AppLockRules.key": "",
    '"privacy.crashReports"': "", "CrashSetting.key": "",
    '"privacy.crashReports.endpoint"': "", "CrashEndpoint.key": "",
    '"sync.lanEnabled"': "", "LanPreference.key": "",
    '"library.folder"': "", '"backup.folderBookmark"': "", '"collab.openSharedLibrary"': "",
    '"applock.waiting"': "", '"sync.deviceId"': "", '"systemSearch.library"': "",
    '"web.saveAs"': "", "WebSaveChoice.rememberKey": "", "rememberKey": "apple/Inkstead/Documents/WebNote.swift",
    # What the app and its extensions leave for each other: read through GroupSettings.
    "requestKey": "apple/InksteadWidgets/Shared/CaptureShared.swift",
    "todayKey": "apple/InksteadWidgets/Shared/CaptureShared.swift",
    "bookmarkKey": "apple/Inkstead/Settings/BackupFolder.swift",
    "openSharedKey": "apple/Inkstead/Collaboration/LibraryStore+Collab.swift",
    "enabledPrefix": "apple/Inkstead/Encryption/BiometricKey.swift",
    "lastLibraryKey": "apple/Inkstead/Intents/SystemSearch.swift",
    "Self.lastLibraryKey": "apple/Inkstead/Intents/SystemSearch.swift",
}
# These settings have their own readers and are outside ProtectedSettings.keys.
MANAGED_AND_SHARED = {
    '"com.apple.configuration.managed"', "AIManaged.key",
    '"share.webPages"', '"capture.request"', '"today.snapshot"',
}
MANAGED_SETTINGS_FILE = "apple/Inkstead/AI/AIBasics.swift"
# Files where plain `key` is the name of a protected setting.
PROTECTED_KEY_FILES = {
    "apple/Inkstead/Core/AppLockTypes.swift", "apple/Inkstead/Core/CrashTypes.swift",
    "apple/Inkstead/Core/CloudFolderTypes.swift", "apple/Inkstead/Core/SyncTransports.swift",
    "apple/Inkstead/Encryption/WaitingRequests.swift", "apple/InksteadShare/Shared/SharedWebPages.swift",
    MANAGED_SETTINGS_FILE,
}

SETTING = re.compile(
    r"\.\s*(?:string|data|bool|integer|double|float|object|array|stringArray|dictionary|url|value)\(\s*forKey:\s*"
    r"([\w.]+|\"[^\"]*\")"
    r"|(?:\bdefaults|\bstandard)\s*\.\s*flag\(\s*([\w.]+|\"[^\"]*\")"
    r"|@AppStorage\(\s*([\w.]+|\"[^\"]*\")"
)
# The system may keep the managed settings outside the saved domain. Allow the full lookup after the argument check.
MANAGED_READ = re.compile(
    r"\bif\s+ProtectedSettings\.ignoresArgument\(\s*for:\s*key\s*\)\s*\{\s*return\s+\.argument\s*\}\s*"
    r"guard\s+let\s+\w+\s*=\s*defaults\s*(?P<read>\.\s*object\(\s*forKey:\s*key\s*\))"
)
READ = re.compile(
    r"ProcessInfo\s*\.\s*processInfo\s*\.\s*(?:arguments|environment)\b|\bCommandLine\s*\.\s*(?:arguments|unsafeArgv|argc)\b"
    r"|\bgetenv\s*\(|\bargumentDomain\b|\bNSArgumentDomain\b"
)
ALIAS = re.compile(
    r"ProcessInfo\s*\.\s*processInfo\b(?!\s*\.\s*\w)|:\s*ProcessInfo\s*=\s*\.processInfo\b"
)
SAVED = re.compile(
    r"(?:forKey:\s*|\.flag\(\s*|@AppStorage\(\s*)\"((?:test|demo|perf|debug|stub|fake)\.[^\"]*|[^\"]*fake[^\"]*)\"",
    re.IGNORECASE,
)
# A string constant that names a test setting: `static let key = "test.storeError"`, read by `forKey: Self.key`.
TEST_NAME = r'(?:test|demo|perf|debug|stub|fake)\.[^"]*|[^"]*fake[^"]*'
CONSTANT = re.compile(r'\b(?:let|var)\s+(\w+)\s*(?::\s*String\s*)?=\s*"(' + TEST_NAME + r')"', re.IGNORECASE)
# The name in `.contains("-x")`, `.firstIndex(of: "-x")`, `["X"]` or `getenv(x)`, right after the read.
NAME = re.compile(r"\s*(?:\.\s*\w+\(\s*(?:of:\s*)?\"([^\"]+)\"|\[\s*\"([^\"]+)\"|([A-Za-z_]\w*)\s*\))")
DIRECTIVE = re.compile(r"\s*#(if|elseif|else|endif)\b(.*)")


def needs_debug(condition: str) -> bool:
    """Whether `condition` holds only in a debug build: DEBUG, or DEBUG && something."""
    if "||" in condition or "!(" in condition.replace(" ", ""):
        return False
    return "DEBUG" in (part.strip(" ()") for part in condition.split("&&"))


def needs_release(condition: str) -> bool:
    """Whether `condition` is exactly "not a debug build", so its #else is debug only."""
    return condition.replace(" ", "").strip("()") == "!DEBUG"


def strip_comments(text: str) -> str:
    """`text` with comments blanked, strings kept, and every line where it was."""
    out, i, depth, quote = [], 0, 0, ""
    while i < len(text):
        two = text[i:i + 2]
        if depth:
            if two == "/*" or two == "*/":
                depth += 1 if two == "/*" else -1
                out.append("  ")
                i += 2
            else:
                out.append("\n" if text[i] == "\n" else " ")
                i += 1
        elif quote:
            if quote == '"""' and text.startswith("\\(", i):
                # An interpolation is code, also in a multi-line string: keep it as it is.
                end, depth = i + 2, 1
                while end < len(text) and depth:
                    depth += {"(": 1, ")": -1}.get(text[end], 0)
                    end += 1
                out.append(text[i:end])
                i = end
            elif text[i] == "\\" and i + 1 < len(text):
                # The rest of a multi-line string is text, not code: blank it, so a line in it is never a directive.
                out.append("  " if quote == '"""' else text[i:i + 2])
                i += 2
            elif text.startswith(quote, i):
                out.append(quote)
                i += len(quote)
                quote = ""
            else:
                if text[i] == "\n" and quote == '"':
                    quote = ""
                out.append(" " if quote == '"""' and text[i] != "\n" else text[i])
                i += 1
        elif two == "//":
            end = text.find("\n", i)
            end = len(text) if end < 0 else end
            out.append(" " * (end - i))
            i = end
        elif two == "/*":
            depth = 1
            out.append("  ")
            i += 2
        elif text[i] == '"':
            quote = '"""' if text.startswith('"""', i) else '"'
            out.append(quote)
            i += len(quote)
        else:
            out.append(text[i])
            i += 1
    if depth:
        raise ValueError("/* without */")
    return "".join(out)


def release_code(text: str) -> str:
    """`text` without comments and without what only a debug build compiles; every line stays where it was."""
    out, stack = [], []  # each open #if: [this branch is debug only, its #else is debug only]
    for line in strip_comments(text).split("\n"):
        match = DIRECTIVE.match(line)
        if not match:
            out.append("" if any(frame[0] for frame in stack) else line)
            continue
        kind, condition = match.group(1), match.group(2).strip()
        if kind == "if":
            stack.append([needs_debug(condition), needs_release(condition)])
        elif not stack:
            raise ValueError(f"#{kind} without #if")
        elif kind == "elseif":
            stack[-1] = [stack[-1][1] or needs_debug(condition), stack[-1][1] or needs_release(condition)]
        elif kind == "else":
            stack[-1] = [stack[-1][1], stack[-1][1]]
        else:
            stack.pop()
        out.append("")
    if stack:
        raise ValueError("#if without #endif")
    return "\n".join(out)


def findings(path: str, text: str) -> tuple[list[str], set[tuple[str, str]]]:
    """What Release must not read in `text`, and the ALLOWED entries it uses."""
    try:
        code = release_code(text)
    except ValueError as error:
        return [f"{path}: {error}; the check can't tell what Release compiles"], set()
    found, used = [], set()

    def add(match: re.Match, what: str) -> None:
        found.append((code.count("\n", 0, match.start()) + 1, what))

    for match in READ.finditer(code):
        name = NAME.match(code, match.end())
        key = (path, next((g for g in name.groups() if g), "") if name else "")
        if key in ALLOWED:
            used.add(key)
        else:
            add(match, f"Release reads {key[1] or 'the arguments or environment'}; use TestSwitches")
    for match in ALIAS.finditer(code):
        add(match, "processInfo is kept or passed on, which hides what is read")
    managed_read = MANAGED_READ.search(code) if path == MANAGED_SETTINGS_FILE else None
    for match in SETTING.finditer(code):
        if managed_read and match.start() == managed_read.start("read"):
            continue
        name = next(g for g in match.groups() if g)
        if (name in MANAGED_AND_SHARED or PROTECTED.get(name, path + " not listed") in ("", path)
                or (name == "key" and path in PROTECTED_KEY_FILES)):
            add(match, f"{name} is read without ProtectedSettings or GroupSettings, so a launch argument can change it")
    for match in SAVED.finditer(code):
        add(match, f'Release reads the test setting "{match.group(1)}"; put it in #if DEBUG')
    # A test setting read through a constant of this file. One from another file isn't seen.
    for constant in CONSTANT.finditer(code):
        name, value = constant.groups()
        use = re.compile(r"(?:forKey:\s*|\.flag\(\s*|@AppStorage\(\s*)(?:\w+\.)*" + re.escape(name) + r"\b")
        for match in use.finditer(code):
            add(match, f'Release reads the test setting "{value}" through {name}; put it in #if DEBUG')
    return [f"{path}:{line}: {what}" for line, what in sorted(found)], used


def main() -> int:
    problems, used, files = [], set(), 0
    for source in SOURCES:
        if not (ROOT / source).is_dir():
            problems.append(f"{source}: not found, so nothing in it was checked")
        for file in sorted((ROOT / source).rglob("*.swift")):
            files += 1
            found, allowed = findings(file.relative_to(ROOT).as_posix(), file.read_text(encoding="utf-8"))
            problems += found
            used |= allowed
    problems += [f"{path}: ALLOWED lists {name}, which it no longer reads; take it off" for path, name in sorted(ALLOWED.keys() - used)]
    print("\n".join(problems) if problems else
          f"{files} files: Release reads no test switch ({len(ALLOWED)} allowed reads, each with its reason)")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
