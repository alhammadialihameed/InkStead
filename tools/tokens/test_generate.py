# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests for generate.py. Run: python3 -m unittest discover -s tools/tokens"""

import io
import json
import shutil
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import generate as g  # noqa: E402


class ColorParsing(unittest.TestCase):
    def test_hex6(self):
        self.assertEqual(g.parse_color("#00687a", "t"), g.Rgba(0x00, 0x68, 0x7A, 255))

    def test_hex8_keeps_alpha(self):
        c = g.parse_color("#ffffff14", "t")
        self.assertEqual(c.a, 0x14)
        self.assertEqual(c.argb, 0x14FFFFFF)

    def test_rgba(self):
        c = g.parse_color("rgba(10, 20, 22, 0.40)", "t")
        self.assertEqual((c.r, c.g, c.b, c.a), (10, 20, 22, 102))
        self.assertEqual(c.opacity, 0.4)

    def test_half_alpha_stays_half(self):
        self.assertEqual(g.parse_color("rgba(0, 0, 0, 0.5)", "t").opacity, 0.5)

    def test_rejects_unknown_formats(self):
        for bad in ("#fff", "red", "rgba(300, 0, 0, 1)", "rgba(0, 0, 0, 2)", 12):
            with self.subTest(bad=bad), self.assertRaises(g.TokenError):
                g.parse_color(bad, "t")


class Names(unittest.TestCase):
    def test_camel(self):
        self.assertEqual(g.camel("on-accent-container"), "onAccentContainer")
        self.assertEqual(g.camel("hc-dark"), "hcDark")
        self.assertEqual(g.camel("surface"), "surface")

    def test_keyword_safe_motion_names(self):
        self.assertEqual(g.easing_name("in"), "easeIn")
        self.assertEqual(g.easing_name("in-out"), "easeInOut")
        self.assertEqual(g.spring_name("snappy"), "springSnappy")


class RealTokens(unittest.TestCase):
    """Runs against the tokens in the repository."""

    @classmethod
    def setUpClass(cls):
        cls.model = g.load_model(g.ROOT)
        cls.files = g.generate(g.ROOT)

    def test_every_theme_has_the_same_keys(self):
        names = {t: [n for n, _ in colors] for t, colors in self.model.themes.items()}
        self.assertEqual(set(names), set(g.THEMES))
        for theme, keys in names.items():
            self.assertEqual(keys, names["light"], theme)

    def test_headers(self):
        for path, text in self.files.items():
            lines = text.splitlines()
            with self.subTest(path=str(path)):
                self.assertEqual(lines[0], "// " + g.GENERATED_LINE)
                self.assertEqual(lines[1], "// " + g.SPDX_LINE)
                self.assertTrue(text.endswith("\n"))

    def test_every_color_reaches_every_file(self):
        swift = self.files[g.SWIFT_OUT]
        kotlin = self.files[g.KOTLIN_OUT]
        arkts = self.files[g.ARKTS_OUT]
        for theme in g.THEMES:
            for (name, a), (_, k), (_, h) in zip(*(g.theme_colors(self.model, theme, p) for p in g.PLATFORMS)):
                with self.subTest(theme=theme, name=name):
                    self.assertIn(g.swift_color(a), swift)
                    self.assertIn(f"{g.camel(name)} = {g.kotlin_color(k)}", kotlin)
                    self.assertIn(f"{g.camel(name)}: '{g.arkts_color(h)}'", arkts)
        for theme in g.THEMES:
            self.assertIn(f"static let {g.camel(theme)} = Color(", swift)
            self.assertIn(f"val {g.camel(theme)} = Colors(", kotlin)
            self.assertIn(f"export const {g.camel(theme)}: ThemeColors = {{", arkts)

    def test_android_keeps_its_material_surfaces(self):
        # Lumen on Android: the M3 surface and primary roles; Apple keeps the Lumen white surface and tint fill.
        self.assertIn("surface: SwiftUI.Color(hex: 0xFFFFFF)", self.files[g.SWIFT_OUT])
        self.assertIn("surface = Color(0xFFFBFAFF),", self.files[g.KOTLIN_OUT])
        dark = dict(g.theme_colors(self.model, "dark", "apple")), dict(g.theme_colors(self.model, "dark", "android"))
        self.assertEqual((dark[0]["accent-fill"].rgb, dark[1]["accent-fill"].rgb), (0x2E66FF, 0x5B8CFF))
        self.assertEqual((dark[0]["on-accent-fill"].rgb, dark[1]["on-accent-fill"].rgb), (0xFFFFFF, 0x00133F))

    def test_known_values(self):
        self.assertIn("surface: SwiftUI.Color(hex: 0xFFFFFF)", self.files[g.SWIFT_OUT])
        self.assertIn("static let s4: CGFloat = 16", self.files[g.SWIFT_OUT])
        self.assertIn("static let medium: TimeInterval = 0.18", self.files[g.SWIFT_OUT])
        self.assertIn("val s4 = 16.dp", self.files[g.KOTLIN_OUT])
        self.assertIn("val body = 17.sp", self.files[g.KOTLIN_OUT])
        self.assertIn("const val medium: Int = 180", self.files[g.KOTLIN_OUT])
        self.assertIn("static readonly s4: number = 16;", self.files[g.ARKTS_OUT])

    def test_the_harmony_app_reaches_every_token_through_the_library(self):
        # #240: the tokens live in harmony/inkdesign; design/Tokens.ets in the app forwards each name.
        forward = self.files[g.ARKTS_FORWARD]
        self.assertTrue(str(g.ARKTS_OUT).startswith("harmony/inkdesign/"))
        self.assertIn("} from 'inkdesign';", forward)
        for name in ("ThemeColors", "light", "hcDark", "eink", "ThemeId", "themeIds", "themeColors", "Ink",
                     "Spacing", "Radius", "Size", "TypeSize", "LineHeight", "FontWeights", "Spring", "Motion"):
            with self.subTest(name=name):
                self.assertRegex(forward, rf"\n  {name},?\n")
        self.assertNotIn("#", forward.split("\n", 4)[-1])

    def test_touch_target_is_each_platforms_own(self):
        # 44pt on iPad, 48dp on Android, 48vp on HarmonyOS (design/accessibility.md).
        self.assertIn("static let hitTarget: CGFloat = 44", self.files[g.SWIFT_OUT])
        self.assertIn("val hitTarget = 48.dp", self.files[g.KOTLIN_OUT])
        self.assertIn("static readonly hitTarget: number = 48;", self.files[g.ARKTS_OUT])

    def test_named_animations_reach_every_file(self):
        # design/motion.md's named animations, the same on every platform.
        swift, kotlin, arkts = (self.files[o] for o in (g.SWIFT_OUT, g.KOTLIN_OUT, g.ARKTS_OUT))
        for name, _ in self.model.animations:
            with self.subTest(name=name):
                self.assertIn(f"static let {g.camel(name)} = Named.", swift)
                self.assertIn(f"val {g.camel(name)} = Named(", kotlin)
                self.assertIn(f"static readonly {g.camel(name)}: MotionNamed = ", arkts)
        self.assertIn("static let popover = Named.tween(duration: medium, curve: easeOut, exit: easeIn)", swift)
        self.assertIn("val popover = Named(medium, easeOut, easeIn)", kotlin)
        self.assertIn("static let sheet = Named.spring(springSmooth)", swift)
        self.assertIn("val sheet = Named(450, easeOut, easeOut, springSmooth)", kotlin)
        self.assertIn("static readonly scaleEnter: number = 0.94;", arkts)
        # Ordinary crossfades are the Lumen fade; Reduce Motion has its own 160 ms linear fade.
        self.assertIn("static let crossfade = Named.tween(duration: medium, curve: easeOut, exit: easeOut)", swift)
        self.assertIn("static let reducedFade = Named.tween(duration: reducedCrossfade, curve: easeLinear, exit: easeLinear)", swift)
        self.assertIn("val toast = Named(toastRise, easeOut, easeIn)", kotlin)
        self.assertIn("const val toastHold: Int = 4000", kotlin)

    def test_lumen_motion_tokens_reach_every_file(self):
        # quick, standard, emphasized, fade and breathe: Apple's values on Apple, Material 3 springs on Android,
        # each with its Reduce Motion fallback and off in e-ink mode.
        swift, kotlin, arkts = (self.files[o] for o in (g.SWIFT_OUT, g.KOTLIN_OUT, g.ARKTS_OUT))
        self.assertEqual([n for n, _ in self.model.motion_tokens],
                         ["quick", "standard", "emphasized", "fade", "breathe"])
        self.assertIn("static let quick = Token(named: Named.spring(springQuick), loops: false, "
                      "reduced: reducedFade, eink: nil)", swift)
        self.assertIn("val quick = Token(Named(168, easeOut, easeOut, springSpatialFast), false, reducedFade, null)", kotlin)
        self.assertIn("val fade = Token(Named(157, easeOut, easeOut, springEffectsDefault), false, reducedFade, null)", kotlin)
        self.assertIn("static let fade = Token(named: Named.tween(duration: medium, curve: easeOut, exit: easeOut)", swift)
        self.assertIn("static let breathe = Token(named: Named.tween(duration: breathePeriod, curve: easeInOut, "
                      "exit: easeInOut), loops: true, reduced: nil, eink: nil)", swift)
        self.assertIn("val breathe = Token(Named(breathePeriod, easeInOut, easeInOut), true, null, null)", kotlin)
        self.assertIn("const val breathePeriod: Int = 3800", kotlin)
        self.assertIn("static readonly breathe: MotionToken = { named: { duration: 3800,", arkts)
        self.assertIn("val springSpatialDefault = Spring(dampingRatio = 0.9f, stiffness = 700.0f)", kotlin)
        self.assertIn("static let springStandard = Spring(response: 0.42, dampingFraction: 1.0)", swift)

    def test_output_is_deterministic(self):
        self.assertEqual(self.files, g.generate(g.ROOT))

    def test_committed_files_are_current(self):
        self.assertEqual(g.stale_files(g.ROOT, self.files), [],
                         "run python3 tools/tokens/generate.py")


class CheckMode(unittest.TestCase):
    """Runs the command line on a copy of design/tokens in a temporary folder."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp)
        shutil.copytree(g.ROOT / g.TOKENS_DIR, self.tmp / g.TOKENS_DIR)

    def run_main(self, *args):
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            code = g.main(["--root", str(self.tmp), *args])
        return code, out.getvalue() + err.getvalue()

    def test_check_fails_before_generating_and_passes_after(self):
        code, text = self.run_main("--check")
        self.assertEqual(code, 1)
        self.assertIn("out of date", text)

        self.assertEqual(self.run_main()[0], 0)
        self.assertEqual(self.run_main("--check")[0], 0)

    def test_check_fails_after_a_token_changes(self):
        self.run_main()
        path = self.tmp / g.TOKENS_DIR / "color.dark.json"
        data = json.loads(path.read_text())
        data["color"]["accent"]["$value"] = "#123456"
        path.write_text(json.dumps(data))

        code, text = self.run_main("--check")
        self.assertEqual(code, 1)
        for rel in (g.SWIFT_OUT, g.KOTLIN_OUT, g.ARKTS_OUT):
            self.assertIn(str(rel), text)

    def test_check_fails_after_a_hand_edit(self):
        self.run_main()
        path = self.tmp / g.KOTLIN_OUT
        path.write_text(path.read_text() + "// edited\n")
        code, text = self.run_main("--check")
        self.assertEqual(code, 1)
        self.assertIn(str(g.KOTLIN_OUT), text)

    def test_missing_key_in_one_theme_is_an_error(self):
        path = self.tmp / g.TOKENS_DIR / "color.paper.json"
        data = json.loads(path.read_text())
        del data["color"]["lasso"]
        path.write_text(json.dumps(data))

        code, text = self.run_main("--check")
        self.assertEqual(code, 2)
        self.assertIn("color.paper.json", text)
        self.assertIn("lasso", text)

    def test_unknown_platform_is_an_error(self):
        path = self.tmp / g.TOKENS_DIR / "size.json"
        data = json.loads(path.read_text())
        data["size"]["swatch"]["$extensions"] = {g.PLATFORM_KEY: {"windows": "30px"}}
        path.write_text(json.dumps(data))

        code, text = self.run_main("--check")
        self.assertEqual(code, 2)
        self.assertIn("windows", text)

    def edit_motion(self, change):
        path = self.tmp / g.TOKENS_DIR / "motion.json"
        data = json.loads(path.read_text())
        change(data["motion"])
        path.write_text(json.dumps(data))
        return self.run_main("--check")

    def test_named_animation_with_an_unknown_easing_is_an_error(self):
        def change(motion):
            motion["animation"]["popover"]["$value"]["easing"] = "wobbly"
        code, text = self.edit_motion(change)
        self.assertEqual(code, 2)
        self.assertIn("wobbly", text)

    def test_named_animation_needs_a_spring_or_a_tween(self):
        def change(motion):
            motion["animation"]["sheet"]["$value"] = {"spring": "smooth", "duration": "long"}
        code, text = self.edit_motion(change)
        self.assertEqual(code, 2)
        self.assertIn("animation.sheet", text)

    def test_reduced_fade_must_stay_a_tween(self):
        def change(motion):
            motion["animation"]["reduced-fade"]["$value"] = {"spring": "smooth"}
        code, text = self.edit_motion(change)
        self.assertEqual(code, 2)
        self.assertIn("reduced-fade", text)

    def test_crossfade_must_stay_a_tween(self):
        # Reduced motion turns every named animation into the crossfade.
        def change(motion):
            motion["animation"]["crossfade"]["$value"] = {"spring": "smooth"}
        code, text = self.edit_motion(change)
        self.assertEqual(code, 2)
        self.assertIn("crossfade", text)

    def test_motion_token_eink_must_be_off(self):
        def change(motion):
            motion["token"]["quick"]["$value"]["eink"] = "fade"
        code, text = self.edit_motion(change)
        self.assertEqual(code, 2)
        self.assertIn("token.quick", text)

    def test_only_a_loop_holds_still(self):
        def change(motion):
            motion["token"]["standard"]["$value"]["reduced"] = "still"
        code, text = self.edit_motion(change)
        self.assertEqual(code, 2)
        self.assertIn("token.standard", text)

    def test_motion_token_falls_back_to_a_tween(self):
        def change(motion):
            motion["token"]["fade"]["$value"]["reduced"] = "sheet"
        code, text = self.edit_motion(change)
        self.assertEqual(code, 2)
        self.assertIn("token.fade", text)

    def test_a_loop_must_be_a_tween(self):
        def change(motion):
            motion["token"]["breathe"]["$value"]["animation"] = {"spring": "smooth"}
        code, text = self.edit_motion(change)
        self.assertEqual(code, 2)
        self.assertIn("loop", text)

    def test_motion_names_must_not_collide(self):
        # A duration named like a token would declare the same name twice in Swift and Kotlin.
        def change(motion):
            motion["duration"]["fade"] = {"$type": "duration", "$value": "100ms"}
        code, text = self.edit_motion(change)
        self.assertEqual(code, 2)
        self.assertIn("duration.fade", text)

    def test_unknown_theme_file_is_an_error(self):
        shutil.copy(self.tmp / g.TOKENS_DIR / "color.light.json",
                    self.tmp / g.TOKENS_DIR / "color.sepia.json")
        code, text = self.run_main()
        self.assertEqual(code, 2)
        self.assertIn("sepia", text)


if __name__ == "__main__":
    unittest.main()


class HandBuiltColorMaps(unittest.TestCase):
    """InkDesign's withMoreContrast() builds the theme colors by hand: a token it leaves out broke Android (#916)."""

    CONTRAST = Path("android/inkdesign/src/main/kotlin/org/inkstead/app/design/Contrast.kt")

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp)
        shutil.copytree(g.ROOT / g.TOKENS_DIR, self.tmp / g.TOKENS_DIR)
        self.names = [g.camel(n) for n, _ in g.load_model(self.tmp).themes[g.THEMES[0]]]

    def write(self, rel, text):
        path = self.tmp / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def colors_call(self, names):
        rows = "\n".join(f"    {n} = lerp({n}, outlineStrong, 0.5f), // a comment, with a comma" for n in names)
        return f"fun InkTokens.Colors.withMoreContrast(): InkTokens.Colors = InkTokens.Colors(\n{rows}\n)\n"

    def test_the_real_contrast_map_passes_every_token(self):
        self.assertEqual(g.hand_color_maps(g.ROOT, [n for n, _ in g.load_model(g.ROOT).themes[g.THEMES[0]]]), [])

    def test_a_map_without_a_new_token_stops_the_generator(self):
        self.write(self.CONTRAST, self.colors_call([n for n in self.names if n != "answerInk"]))
        with self.assertRaises(g.TokenError) as e:
            g.generate(self.tmp)
        self.assertIn("Contrast.kt:1: InkTokens.Colors without answerInk", str(e.exception))
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            self.assertEqual(g.main(["--root", str(self.tmp), "--check"]), 2)
        self.assertIn("answerInk", err.getvalue())

    def test_a_complete_map_passes_and_a_gone_token_is_named(self):
        self.write(self.CONTRAST, self.colors_call(self.names))
        self.assertEqual(g.hand_color_maps(self.tmp, [n for n, _ in g.load_model(self.tmp).themes[g.THEMES[0]]]), [])
        self.write(self.CONTRAST, self.colors_call(self.names + ["oldToken"]))
        self.assertIn("no longer tokens: oldToken", "\n".join(g.hand_color_maps(self.tmp, [n for n, _ in g.load_model(self.tmp).themes[g.THEMES[0]]])))

    def test_positional_colors_are_refused_and_build_folders_skipped(self):
        self.write("android/app/src/main/x/P.kt", "val c = InkTokens.Colors(a, b)\n")
        self.write("android/app/build/generated/G.kt", "val c = InkTokens.Colors(surface = s)\n")
        problems = g.hand_color_maps(self.tmp, [n for n, _ in g.load_model(self.tmp).themes[g.THEMES[0]]])
        self.assertEqual(problems, ["android/app/src/main/x/P.kt:1: pass the theme colors by name"])
