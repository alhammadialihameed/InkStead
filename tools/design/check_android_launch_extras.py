#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Android: a test launch extra is never read without the debug check (2026-11-30).

MainActivity is exported, so any app can start it with any extra. The extras for tests and measurements (TEST_KEYS)
are read only through DebugExtras, which answers nothing in a release build before it looks at the intent.

This check fails when:
  - DebugExtras loses its BuildConfig.DEBUG check, or gets another function;
  - a test extra's name is used anywhere but in a call of DebugExtras;
  - an intent is read in a file or with a key that is not in READS;
  - the code or the build file brings back PERF_HOOKS, which answered test extras in a release build;
  - the manifest's exported components, their permissions, actions or link schemes are not those in EXPORTED.

It reads the source text, not the types: an intent kept under another name is found by its get...Extra call, its
dataString or its extras, but its .data or .action only when the name ends in "intent". It does not see components
that libraries add to the merged manifest, nor what the code does with a value it may read.

    python3 tools/design/check_android_launch_extras.py
"""
import pathlib
import re
import sys
import xml.etree.ElementTree as ET

SOURCES = ["android/app/src", "android/inkdesign/src"]
# Not in a release build.
SKIP = {"test", "androidTest", "debug"}
BUILD = "android/app/build.gradle.kts"
APP = "android/app/src/main/java/org/inkstead/app/"
HELPER = APP + "perf/DebugExtras.kt"
NS = "{http://schemas.android.com/apk/res/android}"

TEST_KEYS = ["demo.handwriting", "demo.perf", "perf.frames", "perf.playerEveryFrame", "tray.narrowMode",
             "touch.record", "inkstead.scanOwnCamera", "inkstead.scanSamples", "inkstead.scanSamplesNext"]

BATTERY = {"BatteryManager.EXTRA_LEVEL", "BatteryManager.EXTRA_SCALE", "BatteryManager.EXTRA_PLUGGED"}
# Who reads an intent, and which keys or parts of it. Never a test extra.
READS = {
    # Exported: other apps can send these.
    APP + "capture/QuickCapture.kt": {"action", "dataString", "EXTRA_USE_STYLUS_MODE"},  # the notes role
    APP + "knowledge/KnowledgeHost.kt": {"dataString"},  # inkstead:// links; LinkSafety asks before it writes
    APP + "reader/PendingShare.kt": {"action", "Intent.EXTRA_TEXT"},  # a shared link
    APP + "sync/OAuthRedirectActivity.kt": {"data"},  # the core checks the sign-in's state
    APP + "tasks/ArrivedReminder.kt": {"Reminders.EXTRA_TASK", "Reminders.EXTRA_TITLE", "Reminders.EXTRA_PATH",
                                       "Reminders.EXTRA_LINE", "Reminders.EXTRA_AT"},  # KnowledgeLinkActivity
    APP + "workspace/WorkspaceScreen.kt": {"EXTRA_PATH"},  # "Open in new window", through MainActivity
    # ReminderReceiver is not exported; ReminderClockReceiver is, and reads only the action.
    APP + "tasks/Reminders.kt": {"action", "key", "EXTRA_ID", "EXTRA_TASK", "EXTRA_TITLE", "EXTRA_BODY", "EXTRA_PATH",
                                 "EXTRA_LINE", "EXTRA_AT", "EXTRA_LATER", "EXTRA_TASKS", "EXTRA_IDS"},
    # Not exported, or from the system.
    APP + "audio/RecordingService.kt": {"action"},
    APP + "study/StudyReminder.kt": {"action"},
    APP + "study/StudyTimer.kt": {"action"},
    APP + "audio/NotebookLiveTranscript.kt": BATTERY,
    APP + "speech/VoiceNoteAudio.kt": BATTERY,
    APP + "selection/SelectionActions.kt": {"Intent.EXTRA_PROCESS_TEXT"},  # the answer of an app the person chose
    # Not a launch intent: a copied text's own extras, a file to share, something dropped on a pane.
    APP + "sync/DeviceAuth.kt": {"extras"},
    APP + "ui/ExchangeUi.kt": {"clipData"},
    APP + "workspace/PaneDrag.kt": {"clipData"},
}

VIEW = "android.intent.action.VIEW"
# Exported component: (its permission, its actions, its link schemes).
EXPORTED = {
    ".MainActivity": (None, {"android.intent.action.MAIN", "android.intent.action.SEND"}, set()),
    ".sync.OAuthRedirectActivity": (None, {VIEW}, {"org.inkstead.app"}),
    ".knowledge.KnowledgeLinkActivity": (None, {VIEW}, {"inkstead"}),
    ".capture.QuickCaptureActivity": (None, {"android.intent.action.CREATE_NOTE"}, set()),
    ".assistant.NotesAppFunctionService": ("android.permission.BIND_APP_FUNCTION_SERVICE",
                                           {"android.app.appfunctions.AppFunctionService"}, set()),
    ".widget.CaptureTileService": ("android.permission.BIND_QUICK_SETTINGS_TILE",
                                   {"android.service.quicksettings.action.QS_TILE"}, set()),
    ".widget.CaptureWidgetReceiver": (None, {"android.appwidget.action.APPWIDGET_UPDATE"}, set()),
    ".tasks.ReminderClockReceiver": (None, {
        "android.intent.action.BOOT_COMPLETED", "android.intent.action.TIME_SET",
        "android.intent.action.TIMEZONE_CHANGED", "android.intent.action.MY_PACKAGE_REPLACED",
        "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED"}, set()),
    ".audio.PlaybackService": (None, {"androidx.media3.session.MediaSessionService"}, set()),
}

FLAG = ("fun flag(intent: Intent?, name: String): Boolean = "
        "BuildConfig.DEBUG && intent?.getBooleanExtra(name, false) == true")
TEXT = ("fun text(intent: Intent?, name: String): String? = "
        "if (BuildConfig.DEBUG) intent?.getStringExtra(name) else null")
EXTRA = re.compile(r"\b(?:get\w*Extra|hasExtra)\s*\(")
PART = re.compile(r"\b(extras|dataString|clipData)\b(?!\s*\()|\b(getExtras|getIntent|parseUri)\s*\(|\b(IntentCompat)\b"
                  r"|\b\w*[iI]ntent\s*\??\.\s*(data|action|type|categories|scheme)\b")
KEY = re.compile(r"""['"](%s)['"]""" % "|".join(re.escape(k) for k in TEST_KEYS))
CALL = re.compile(r"DebugExtras\.(?:flag|text)\(\s*\w+\s*,\s*$")


def code(text: str) -> str:
    """The text with its comment lines emptied, so line numbers stay. A comment after code stays in."""
    return "\n".join("" if re.match(r"\s*(//|/\*|\*(\s|/|$))", line) and not re.search(r"\*/\s*\S", line) else line
                     for line in text.split("\n"))


def line_of(text: str, at: int) -> int:
    return text.count("\n", 0, at) + 1


def first_argument(text: str, at: int) -> str:
    """The first argument of the call whose opening bracket ends at [at]."""
    depth = 0
    for i in range(at, len(text)):
        if text[i] in "([{<":
            depth += 1
        elif text[i] in ")]}>" and depth:
            depth -= 1
        elif text[i] in ",)" and not depth:
            return text[at:i].strip()
    return text[at:].strip()


def helper_problems(text: str) -> list:
    lines = [line.strip() for line in text.split("\n")]
    functions = [line for line in lines if re.search(r"\b(fun|val|var)\b", line)]
    if sorted(functions) != sorted([FLAG, TEXT]) or len(EXTRA.findall(text)) != 2 \
            or "import org.inkstead.app.BuildConfig" not in lines:
        return [(HELPER, 1, "DebugExtras has only flag and text, and both check BuildConfig.DEBUG before the intent")]
    return []


def source_problems(files: dict) -> list:
    found = []
    for path, raw in sorted(files.items()):
        text = code(raw)
        for m in KEY.finditer(text):
            if not CALL.search(text[:m.start()]):
                found.append((path, line_of(text, m.start()), f"read {m.group(1)} with DebugExtras, nothing else"))
        if "PERF_HOOKS" in text:
            found.append((path, line_of(text, text.index("PERF_HOOKS")), "no test hooks in a release build"))
        if path == HELPER:
            continue
        allowed = READS.get(path, set())
        reads = [(m.start(), first_argument(text, m.end())) for m in EXTRA.finditer(text)]
        reads += [(m.start(), next(g for g in m.groups() if g)) for m in PART.finditer(text)]
        for at, what in sorted(reads):
            if what not in allowed:
                found.append((path, line_of(text, at), f"an intent's {what} is read, which is not in READS: "
                              "use DebugExtras for a test extra"))
    return found


def exported(manifest: str) -> dict:
    """Exported components, as in EXPORTED. One with an intent filter counts unless it says false."""
    found = {}
    application = ET.fromstring(manifest).find("application")
    for c in application if application is not None else []:
        if c.tag not in ("activity", "activity-alias", "service", "receiver", "provider"):
            continue
        value = c.get(NS + "exported")
        if value == "false" or (value is None and c.find("intent-filter") is None):
            continue
        found[c.get(NS + "name")] = (
            c.get(NS + "permission"),
            {a.get(NS + "name") for a in c.iter("action")},
            {d.get(NS + "scheme") for d in c.iter("data") if d.get(NS + "scheme")},
        )
    return found


def manifest_problems(manifests: dict) -> list:
    found, seen = [], {}
    for path, text in sorted(manifests.items()):
        for name, now in exported(text).items():
            seen[name] = now
            if name not in EXPORTED:
                found.append((path, 1, f"{name} is exported and not in EXPORTED: any app can start it"))
            elif now != EXPORTED[name]:
                found.append((path, 1, f"{name}: its permission, actions or link schemes are not those in EXPORTED"))
    found += [(min(manifests, default="AndroidManifest.xml"), 1, f"{name} is not exported any more; take it out of EXPORTED")
              for name in EXPORTED if name not in seen]
    return found


def problems(files: dict, manifests: dict, build: str) -> list:
    """(file, line, what is wrong) for the sources and manifests (path → text) and the build file."""
    found = helper_problems(code(files.get(HELPER, ""))) + source_problems(files) + manifest_problems(manifests)
    if "PERF_HOOKS" in code(build):
        found.append((BUILD, line_of(build, build.index("PERF_HOOKS")), "no test hooks in a release build"))
    return found


def load() -> tuple:
    repo = pathlib.Path(__file__).resolve().parents[2]
    files, manifests = {}, {}
    for source in SOURCES:
        for p in (repo / source).rglob("*"):
            if not p.is_file() or p.relative_to(repo / source).parts[0] in SKIP:
                continue
            name = p.relative_to(repo).as_posix()
            if p.suffix in (".kt", ".java"):
                files[name] = p.read_text(encoding="utf-8")
            elif p.name == "AndroidManifest.xml":
                manifests[name] = p.read_text(encoding="utf-8")
    return files, manifests, (repo / BUILD).read_text(encoding="utf-8")


def main() -> int:
    files, manifests, build = load()
    found = problems(files, manifests, build)
    for path, line, what in found:
        print(f"{path}:{line}: {what}")
    if found:
        return 1
    print(f"launch extras: test extras are debug-only, {len(EXPORTED)} exported components as listed ({len(files)} files)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
