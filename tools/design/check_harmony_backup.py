#!/usr/bin/env python3
"""HarmonyOS: the system backup never takes keys, caches or the search index (2026-11-28).

Privacy spec 08 point 6, ORG-08 and SYN-03: keys stay in the system keystore and caches stay out of system
backups. On Android three prefs files with Keystore-sealed secrets went into the OS backup, which broke unlock
after a restore. HarmonyOS backs up an app's files only through a BackupExtensionAbility (an extension of type
"backup" in module.json5 with a backup_config.json profile). Today the app declares none, so nothing is backed up.
This check fails the day one is added without excluding the folders below.

    python3 tools/design/check_harmony_backup.py
"""
import json
import pathlib
import re
import sys

MODULE = "harmony/entry/src/main/module.json5"
PROFILE = "harmony/entry/src/main/resources/base/profile/backup_config.json"
BASE = "/data/storage/el2/base"
# What must never reach a system backup, and why.
MUST_EXCLUDE = {
    f"{BASE}/files/keys/": "sync seeds (sync.json), crdt-cache.sqlite, downloaded models (app data folder)",
    f"{BASE}/files/index": "the search index folders (index, index-<library>)",
    f"{BASE}/cache/": "caches and exports",
    f"{BASE}/preferences/biometrics": "biometric unlock enrolment; its key is a this-device-only asset",
}
BACKUP_TYPE = re.compile(r'"type"\s*:\s*"backup"')


def declares_backup(module_text: str) -> bool:
    return BACKUP_TYPE.search(module_text) is not None


def covers(exclude: str, path: str) -> bool:
    prefix = exclude.rstrip("*")
    return path.startswith(prefix) or prefix.rstrip("/") == path.rstrip("/")


def problems(module_text: str, profile_text) -> list:
    """The paths left in the backup, with why each must stay out; [] when there is no backup or all are out."""
    if not declares_backup(module_text):
        return []
    if profile_text is None:
        return [("(no backup_config.json)", "a backup extension needs a profile that excludes the private data")]
    config = json.loads(re.sub(r"^\s*//.*$", "", profile_text, flags=re.M))
    if not config.get("allowToBackupRestore", False):
        return []
    excludes = [e for e in config.get("excludes", []) if isinstance(e, str)]
    return [(path, why) for path, why in MUST_EXCLUDE.items() if not any(covers(e, path) for e in excludes)]


def main() -> int:
    repo = pathlib.Path(__file__).resolve().parents[2]
    module_text = (repo / MODULE).read_text(encoding="utf-8")
    profile = repo / PROFILE
    found = problems(module_text, profile.read_text(encoding="utf-8") if profile.is_file() else None)
    if found:
        print("The HarmonyOS system backup would take private data:")
        for path, why in found:
            print(f"  {path}: {why}")
        return 1
    print("system backup: off" if not declares_backup(module_text) else "system backup: private data excluded")
    return 0


if __name__ == "__main__":
    sys.exit(main())
