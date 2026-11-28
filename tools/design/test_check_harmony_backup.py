# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests for check_harmony_backup.py."""

import json
import unittest

import check_harmony_backup as check

WITH_BACKUP = '"extensionAbilities": [{ "name": "Backup", "type": "backup", "srcEntry": "./ets/b.ets" }]'
WITHOUT = '"extensionAbilities": [{ "name": "Work", "type": "workScheduler" }]'
ALL = ["/data/storage/el2/base/files/keys/", "/data/storage/el2/base/files/index*",
       "/data/storage/el2/base/cache/", "/data/storage/el2/base/preferences/biometrics*"]


def profile(excludes, allow=True) -> str:
    return json.dumps({"allowToBackupRestore": allow, "includes": ["/data/storage/el2/base/files/"],
                       "excludes": excludes})


def paths(found) -> list:
    return [p for p, _ in found]


class HarmonyBackup(unittest.TestCase):
    def test_no_backup_extension_backs_up_nothing(self):
        self.assertEqual(check.problems(WITHOUT, None), [])

    def test_a_backup_extension_without_a_profile_fails(self):
        self.assertEqual(paths(check.problems(WITH_BACKUP, None)), ["(no backup_config.json)"])

    def test_every_private_folder_must_be_excluded(self):
        self.assertEqual(check.problems(WITH_BACKUP, profile(ALL)), [])
        left = check.problems(WITH_BACKUP, profile(ALL[1:]))
        self.assertEqual(paths(left), ["/data/storage/el2/base/files/keys/"])
        # Like the Android finding: the sealed-secret preferences left in.
        self.assertEqual(paths(check.problems(WITH_BACKUP, profile(ALL[:3]))),
                         ["/data/storage/el2/base/preferences/biometrics"])

    def test_a_wider_exclude_covers_the_folders_under_it(self):
        self.assertEqual(check.problems(WITH_BACKUP, profile(["/data/storage/el2/base/"])), [])

    def test_backup_switched_off_in_the_profile(self):
        self.assertEqual(check.problems(WITH_BACKUP, profile([], allow=False)), [])

    def test_the_app_today(self):
        import pathlib
        repo = pathlib.Path(__file__).resolve().parents[2]
        module_text = (repo / check.MODULE).read_text(encoding="utf-8")
        self.assertFalse(check.declares_backup(module_text))


if __name__ == "__main__":
    unittest.main()
