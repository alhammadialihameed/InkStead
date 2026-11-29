# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests for check_harmony_launch_params.py: each rule fails on the app's own sources with one thing changed."""

import pathlib
import unittest

import check_harmony_launch_params as check

REPO = pathlib.Path(__file__).resolve().parents[2]
ENTRY = check.ETS + "entryability/EntryAbility.ets"
PATHS = [ENTRY, check.HELPER, check.ROUTER, check.WINDOWS, check.PREFS, *check.WINDOW_READERS]
APP = {path: (REPO / path).read_text(encoding="utf-8") for path in PATHS}
MODULE = (REPO / check.MODULE).read_text(encoding="utf-8")


class HarmonyLaunchParams(unittest.TestCase):
    def changed(self, path: str, old: str, new: str) -> list:
        """The files with a problem after one change; the text to change must be there."""
        self.assertIn(old, APP[path])
        return [p for p, _, _ in check.problems({**APP, path: APP[path].replace(old, new, 1)}, MODULE)]

    def test_the_app_today(self):
        self.assertEqual(check.problems(APP, MODULE), [])

    def test_each_test_parameter_read_without_the_debug_check_fails(self):
        for key in ["demo.perf", "touch.record", "coreWetInk", "ui.language", "scan.samples"]:
            for read in [f"want.parameters?.['{key}']", f"want.parameters!['{key}']", f"want['parameters']['{key}']",
                         f"want\n      .parameters?.['{key}']"]:
                with self.subTest(read=read):
                    self.assertEqual(self.changed(ENTRY, f"debugParam(want, '{key}')", read), [ENTRY])

    def test_a_read_in_any_other_file_fails_with_its_line(self):
        other = check.ETS + "perf/Other.ets"
        found = check.problems({**APP, other: "// one\nconst p = want.parameters;\n"}, MODULE)
        self.assertEqual([(p, line) for p, line, _ in found], [(other, 2)])

    def test_a_debug_check_of_its_own_is_not_enough(self):
        new = "BuildProfile.DEBUG && want.parameters?.['demo.perf']"
        self.assertEqual(self.changed(ENTRY, "debugParam(want, 'demo.perf')", new), [ENTRY])

    def test_comments_and_wants_the_app_sends_are_not_reads(self):
        other = check.ETS + "perf/Other.ets"
        text = "/**\n * In want.parameters.\n */\n// want.parameters\nconst w: Want = { parameters: { 'a': 1 } };\n"
        self.assertEqual(check.problems({**APP, other: text}, MODULE), [])
        text = "/* why */ const p = want.parameters;\n"
        self.assertEqual([p for p, _, _ in check.problems({**APP, other: text}, MODULE)], [other])

    def test_the_helper_must_check_before_it_reads(self):
        self.assertEqual(self.changed(check.HELPER, "!BuildProfile.DEBUG", "BuildProfile.DEBUG"), [check.HELPER])
        self.assertEqual(self.changed(check.HELPER, "return undefined;", ""), [check.HELPER])
        self.assertEqual(self.changed(check.HELPER, "import BuildProfile from 'BuildProfile';", ""), [check.HELPER])
        # A second read before the check: one for the extra read, one for the order.
        self.assertEqual(self.changed(check.HELPER, "  if (!BuildProfile", "  want.parameters;\n  if (!BuildProfile"),
                         [check.HELPER, check.HELPER])

    def test_an_allowed_read_is_allowed_once(self):
        line = check.READS[check.WINDOWS][1]
        self.assertEqual(self.changed(check.WINDOWS, line, f"{line}\n    {line}"), [check.WINDOWS])

    def test_the_router_takes_only_the_keys_other_apps_may_send(self):
        for new in ["text(params, 'demo.perf')", "text(params, KEY)", "params?.['demo.perf']", "other(params)"]:
            with self.subTest(new=new):
                self.assertEqual(self.changed(check.ROUTER, "text(params, 'via')", new), [check.ROUTER])

    def test_window_parameters_stay_with_the_window_ability(self):
        new = "WindowCenter.param(want, 'demo.perf')"
        self.assertEqual(self.changed(ENTRY, "debugParam(want, 'demo.perf')", new), [ENTRY])

    def test_the_window_ability_stays_unexported(self):
        head, window = MODULE.split('"name": "WindowAbility"')
        for new in ['"exported": true', '"visible": false']:
            changed = head + '"name": "WindowAbility"' + window.replace('"exported": false', new, 1)
            with self.subTest(new=new):
                self.assertEqual([p for p, _, _ in check.problems(APP, changed)], [check.MODULE])

    def test_a_kept_wet_ink_value_is_for_debug_builds(self):
        self.assertEqual(self.changed(check.PREFS, "if (BuildProfile.DEBUG) {", "if (true) {"), [check.PREFS])


if __name__ == "__main__":
    unittest.main()
