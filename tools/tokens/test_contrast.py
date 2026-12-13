# SPDX-License-Identifier: GPL-3.0-or-later
"""Contrast of the color tokens (UI-22). Run: python3 -m unittest discover -s tools/tokens

Every pair a screen draws text or a control edge with is checked in every
theme: 4.5:1 for text, 3:1 for large text, icons and control borders (WCAG 2.2
AA), and 7:1 for text in the high-contrast themes.
"""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import generate as g  # noqa: E402

SURFACES = ["surface", "surface-grouped", "surface-raised", "surface-sunken"]

# Text: foreground, background.
TEXT = [
    *[(fg, bg) for fg in ("on-surface", "on-surface-muted", "accent", "danger", "warning", "success") for bg in SURFACES],
    ("on-accent", "accent"),
    ("on-accent-fill", "accent-fill"),
    # The Undo action on a toast: the toast is an inverse surface (on-surface behind, surface text).
    ("accent-inverse", "on-surface"),
    ("surface", "on-surface"),
    ("on-accent-container", "accent-container"),
    # Secondary text in a selected row or the active tab.
    ("on-surface-muted", "accent-container"),
    ("on-danger", "danger"),
    *[("on-surface", c) for c in ("danger-container", "warning-container", "success-container")],
    ("danger", "danger-container"),
    ("warning", "warning-container"),
    ("success", "success-container"),
]

# Icons, control borders and the focus ring: 3:1.
NON_TEXT = [
    *[(fg, bg) for fg in ("outline-strong", "focus-ring", "accent", "accent-fill", "tint") for bg in SURFACES],
    ("accent", "accent-container"),
]

HIGH_CONTRAST = {"hc-light", "hc-dark"}


def luminance(c: g.Rgba) -> float:
    def channel(v: int) -> float:
        s = v / 255
        return s / 12.92 if s <= 0.04045 else ((s + 0.055) / 1.055) ** 2.4

    return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)


def contrast(a: g.Rgba, b: g.Rgba) -> float:
    hi, lo = sorted((luminance(a), luminance(b)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


class Contrast(unittest.TestCase):
    def test_wcag_formula(self):
        black, white = g.Rgba(0, 0, 0, 255), g.Rgba(255, 255, 255, 255)
        self.assertAlmostEqual(contrast(black, white), 21.0, places=2)
        self.assertAlmostEqual(contrast(white, white), 1.0)
        # #767676 on white is the classic 4.5:1 gray.
        self.assertAlmostEqual(contrast(g.Rgba(0x76, 0x76, 0x76, 255), white), 4.54, places=2)

    def test_every_pair_in_every_theme(self):
        model = g.load_model(g.ROOT)
        failures = []
        # Every platform's own colors: Android has its Material 3 surfaces and primary roles.
        for platform, theme in ((p, t) for p in g.PLATFORMS for t in g.THEMES):
            colors = dict(g.theme_colors(model, theme, platform))
            text_min = 7.0 if theme in HIGH_CONTRAST else 4.5
            for pairs, minimum in ((TEXT, text_min), (NON_TEXT, 3.0)):
                for fg, bg in pairs:
                    self.assertEqual(colors[fg].a, 255, f"{platform} {theme} {fg} must be opaque")
                    ratio = contrast(colors[fg], colors[bg])
                    if ratio < minimum:
                        failures.append(f"{platform} {theme}: {fg} on {bg} is {ratio:.2f}:1, needs {minimum}:1")
        self.assertEqual(failures, [], "\n".join(failures))

    def test_muted_text_under_the_default_eye_comfort_tint(self):
        # Android's eye comfort lays a warm overlay over the whole window (PlainDisplayRules.tint:
        # rgb 1, 0.58, 0.16 at alpha 0.4 x strength; 0.5 by default). Secondary text must stay
        # readable on every grey under it, not only on the bare surfaces.
        model = g.load_model(g.ROOT)
        failures = []
        for theme in g.THEMES:
            colors = dict(g.theme_colors(model, theme, "android"))
            for bg in (*SURFACES, "accent-container"):
                ratio = contrast(
                    under_comfort_tint(colors["on-surface-muted"]), under_comfort_tint(colors[bg]))
                if ratio < 4.5:
                    failures.append(f"android {theme}: on-surface-muted on {bg} under the tint is {ratio:.2f}:1")
        self.assertEqual(failures, [], "\n".join(failures))


DEFAULT_COMFORT_ALPHA = 0.4 * 0.5


def under_comfort_tint(c: g.Rgba, alpha: float = DEFAULT_COMFORT_ALPHA) -> g.Rgba:
    tint = (255, 0.58 * 255, 0.16 * 255)
    r, gr, b = (round(v * (1 - alpha) + t * alpha) for v, t in zip((c.r, c.g, c.b), tint))
    return g.Rgba(r, gr, b, 255)


if __name__ == "__main__":
    unittest.main()
