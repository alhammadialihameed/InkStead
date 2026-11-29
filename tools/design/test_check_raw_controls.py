# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests for check_raw_controls.py (#240)."""

import json
import tempfile
import unittest
from pathlib import Path

import check_raw_controls as check


def tree(files: dict[str, str]) -> Path:
    root = Path(tempfile.mkdtemp())
    for rel, text in files.items():
        path = root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
    return root


class Counting(unittest.TestCase):
    def test_raw_controls_on_every_platform(self):
        self.assertEqual(check.count('Toggle("Sync", isOn: $on)\nButton { go() } label: {}', "swift"),
                         {"raw-control": 2})
        self.assertEqual(check.count(".buttonStyle(.borderedProminent)", "swift"), {"raw-control": 1})
        self.assertEqual(check.count("Switch(checked = on, onCheckedChange = {})", "kotlin"),
                         {"raw-control": 1})
        self.assertEqual(check.count("Button({ type: ButtonType.Capsule })", "arkts"), {"raw-control": 1})

    def test_names_that_only_look_like_controls(self):
        # Our own names, members and words in prose are not raw controls.
        for text, platform in [
            ("InkSwitch(on: $on)", "swift"),
            ("myToggle(x)", "swift"),
            ("menu.Button(x)", "kotlin"),
            ("SettingsToggle(x)", "kotlin"),
            ("Text('Search (DOC-04)')", "arkts"),
            ("// Toggle(\"x\") is the old way", "swift"),
        ]:
            self.assertEqual(check.count(text, platform), {}, text)

    def test_a_native_control_marked_with_its_reason_is_not_counted(self):
        marked = "Tabs({ barPosition: BarPosition.End }) {  // ink-native: HDS tab bar is the system Tabs (#236)"
        self.assertEqual(check.count(marked, "arkts"), {})
        # The mark needs a reason, and only covers its own line.
        self.assertEqual(check.count("Tabs({ index: 0 }) {  // ink-native:", "arkts"), {"raw-control": 1})
        self.assertEqual(check.count("// ink-native: HDS tab bar is the system Tabs\nTabs({ index: 0 }) {", "arkts"),
                         {"raw-control": 1})

    def test_content_colors_marked_with_their_reason_are_not_counted(self):
        line = "const STAGE = '#000000';  // ink-content: the presentation stage is black on every theme"
        self.assertEqual(check.count(line, "arkts"), {})
        table = "\n".join([
            "// ink-content-begin: the folder colors a person picks from",
            "new PaletteColor('red', '#D62828', '#F06A6A'),",
            "new PaletteColor('blue', '#1F5FBF', '#6A9BEF'),",
            "// ink-content-end",
            "const EDGE = '#1A1A1A';",
        ])
        self.assertEqual(check.count(table, "arkts"), {"fixed-color": 1})
        # Only fixed colors: a raw control or opacity on a token on a content line still counts.
        self.assertEqual(check.count("Button({ type: ButtonType.Circle }) // ink-content: the stage's own button",
                                     "arkts"), {"raw-control": 1})
        # The mark needs a reason.
        self.assertEqual(check.count("const A = '#000000'; // ink-content:", "arkts"), {"fixed-color": 1})

    def test_fixed_colors_and_opacity_on_tokens(self):
        self.assertEqual(check.count("Color(red: 0.2, green: 0.4, blue: 0.6)", "swift"), {"fixed-color": 1})
        self.assertEqual(check.count("colors.accent.opacity(0.4)", "swift"), {"token-opacity": 1})
        self.assertEqual(check.count("view.opacity(fade)", "swift"), {})
        self.assertEqual(check.count("Color(0xFF00687A)", "kotlin"), {"fixed-color": 1})
        self.assertEqual(check.count("t.accent.copy(alpha = 0.3f)", "kotlin"), {"token-opacity": 1})
        self.assertEqual(check.count(".fontColor('#00687A')", "arkts"), {"fixed-color": 1})
        self.assertEqual(check.count("withAlpha(t.accent, 0.4)", "arkts"), {"token-opacity": 1})

    def test_a_url_in_a_string_is_not_a_comment(self):
        self.assertEqual(check.count('let u = "https://x"; Toggle("a", isOn: $b)', "swift"), {"raw-control": 1})


class TheList(unittest.TestCase):
    def setUp(self):
        self.root = tree({
            "apple/Inkstead/Settings/Sync.swift": 'Toggle("a", isOn: $a)\nToggle("b", isOn: $b)\n',
            "apple/InkDesign/Sources/InkDesign/InkSwitch.swift": 'Toggle("", isOn: $on)\n',
            "android/app/src/test/java/X.kt": "Switch(checked = true, onCheckedChange = {})\n",
            "harmony/entry/src/main/ets/pages/Home.ets": "Button('New')\n",
        })

    def test_the_library_and_tests_are_left_out(self):
        found = check.scan(self.root)
        self.assertEqual(set(found), {"apple/Inkstead/Settings/Sync.swift", "harmony/entry/src/main/ets/pages/Home.ets"})

    def test_the_generated_token_files_are_the_color_source(self):
        root = self.root
        for path in ("android/inkdesign/src/main/kotlin/org/inkstead/app/design/Tokens.kt",
                     "harmony/entry/src/main/ets/design/Tokens.ets"):
            (root / path).parent.mkdir(parents=True, exist_ok=True)
            (root / path).write_text('let x = Color(red: 1, green: 0, blue: 0)\nColor(0xFF112233)\n$r("app.color.x")\n', encoding="utf-8")
        self.assertFalse({p for p in check.scan(root) if "/design/Tokens." in p})

    def test_a_screen_not_on_the_list_fails(self):
        found = check.scan(self.root)
        problems = check.compare(found, {"apple/Inkstead/Settings/Sync.swift": {"raw-control": 2}})
        self.assertEqual(len(problems), 1)
        self.assertIn("Home.ets", problems[0])
        self.assertIn("not on the list", problems[0])

    def test_a_count_may_not_grow_and_must_be_lowered(self):
        found = check.scan(self.root)
        allowed = {"apple/Inkstead/Settings/Sync.swift": {"raw-control": 1},
                   "harmony/entry/src/main/ets/pages/Home.ets": {"raw-control": 3}}
        problems = check.compare(found, allowed)
        self.assertTrue(any("listed with 1" in p for p in problems))
        self.assertTrue(any("went down from 3 to 1" in p for p in problems))

    def test_update_only_lowers(self):
        found = check.scan(self.root)
        allowed = {"apple/Inkstead/Settings/Sync.swift": {"raw-control": 1},
                   "harmony/entry/src/main/ets/pages/Home.ets": {"raw-control": 3},
                   "android/app/src/main/java/Gone.kt": {"raw-control": 2}}
        self.assertEqual(check.lowered(found, allowed), {
            "apple/Inkstead/Settings/Sync.swift": {"raw-control": 1},
            "harmony/entry/src/main/ets/pages/Home.ets": {"raw-control": 1},
        })

    def test_main_passes_with_its_baseline(self):
        check.main(["--root", str(self.root), "--baseline"])
        doc = json.loads((self.root / check.EXCEPTIONS).read_text(encoding="utf-8"))
        self.assertEqual(len(doc["files"]), 2)
        self.assertEqual(check.main(["--root", str(self.root)]), 0)

    def test_main_also_checks_that_text_has_room(self):
        check.main(["--root", str(self.root), "--baseline"])
        tray = self.root / "harmony/entry/src/main/ets/editor/ToolTray.ets"
        tray.parent.mkdir(parents=True, exist_ok=True)
        tray.write_text("Text(label)\n  .height(32)\n", encoding="utf-8")
        self.assertEqual(check.main(["--root", str(self.root)]), 1)
        tray.write_text("Text(label)\n  .constraintSize({ minHeight: 32 })\n", encoding="utf-8")
        self.assertEqual(check.main(["--root", str(self.root)]), 0)


class TheRepository(unittest.TestCase):
    def test_main_keeps_to_its_list(self):
        found = check.scan(check.ROOT)
        self.assertEqual(check.compare(found, check.read_list(check.ROOT)), [])


if __name__ == "__main__":
    unittest.main()
