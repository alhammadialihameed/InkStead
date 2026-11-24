# SPDX-License-Identifier: GPL-3.0-or-later
"""Element data: loading `design/elements/*.json` and checking it against the tokens.

Shared by `build.py` (the element pages) and `tools/tokens/test_elements.py` (the contrast test).
The rules are those of "Contrast rules for each part and state" (#237).
"""

from __future__ import annotations

import json
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "tokens"))

import generate as g  # noqa: E402

ELEMENTS_DIR = ROOT / "design" / "elements"
THEMES = g.THEMES
THEME_NAMES = {
    "light": "Light",
    "dark": "Dark",
    "paper": "Paper",
    "hc-light": "High contrast light",
    "hc-dark": "High contrast dark",
    "eink": "E-ink",
}
# High contrast and e-ink use the stricter minimums (#237).
STRICT = {"hc-light", "hc-dark", "eink"}
SURFACES = ["surface", "surface-raised", "surface-sunken"]

# Kind of a part -> (minimum in light, dark and paper; minimum in high contrast and e-ink).
MINIMUM = {
    "text": (4.5, 7.0),
    "part": (3.0, 4.5),
    "disabled": (3.0, 4.5),
    "focus": (3.0, 4.5),
    "decoration": (None, None),
}
KIND_NAMES = {
    "text": "text or icon",
    "part": "part",
    "disabled": "disabled",
    "focus": "focus ring",
    "decoration": "decoration",
}
STATE_KINDS = ["rest", "hover", "pressed", "selected", "disabled", "focused"]
GROUPS = {
    1: "Controls",
    2: "Containers and navigation",
    3: "Feedback and status",
    4: "Lists, rows and tiles",
    5: "Canvas and ink tools",
    6: "Writing and documents",
    7: "Study and tasks",
    8: "Audio, AI and recognition",
    9: "Sync, security and first start",
    10: "System surfaces",
}
PLATFORMS = ["apple", "android", "harmony"]
PLATFORM_NAMES = {"apple": "iPad and iPhone", "android": "Android", "harmony": "HarmonyOS"}
LADDER = {
    "native": "1 Native control",
    "uikit": "2 UIKit control",
    "own-style": "3 Own style on the native control",
    "own-control": "4 Own control",
    "none": "No native control: drawn by us",
}
REQUIRED = [
    "id", "name", "group", "purpose", "surfaces", "parts", "tokens", "states", "checks",
    "variants", "rtl", "large_text", "motion", "reader", "platforms", "sources",
]


def luminance(c: g.Rgba) -> float:
    def channel(v: int) -> float:
        s = v / 255
        return s / 12.92 if s <= 0.04045 else ((s + 0.055) / 1.055) ** 2.4

    return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)


def contrast(a: g.Rgba, b: g.Rgba) -> float:
    hi, lo = sorted((luminance(a), luminance(b)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


def minimum(kind: str, theme: str) -> float | None:
    normal, strict = MINIMUM[kind]
    return strict if theme in STRICT else normal


@dataclass
class Result:
    state: str
    part: str
    token: str
    semantic: str
    against_token: str
    against_semantic: str
    kind: str
    theme: str
    ratio: float
    need: float | None

    @property
    def status(self) -> str:
        if self.need is None:
            return "none"
        return "pass" if self.ratio >= self.need else "fail"


class ElementError(Exception):
    pass


def load_tokens() -> dict[str, dict[str, g.Rgba]]:
    """Theme colors per theme, plus the stored pen palette (ink.json), which is the same in every theme.

    Element tokens may point to an `ink-*` or `hl-*` color only for something that shows a stored color: a pen
    swatch, a tag's dot. Such a part is decoration; its ring or edge carries the contrast.
    """
    model = g.load_model(ROOT)
    out = {}
    for t in THEMES:
        colors = dict(model.themes[t])
        for name, color in model.ink:
            colors.setdefault(name, color)
        out[t] = colors
    return out


def element_files() -> list[Path]:
    return sorted(p for p in ELEMENTS_DIR.glob("*.json"))


def load_element(path: Path) -> dict:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as e:
        raise ElementError(f"{path.name}: {e}") from e
    missing = [k for k in REQUIRED if k not in data]
    if missing:
        raise ElementError(f"{path.name}: missing {', '.join(missing)}")
    if data["id"] != path.stem:
        raise ElementError(f"{path.name}: id must be {path.stem!r}")
    return data


def load_elements() -> list[dict]:
    return [load_element(p) for p in element_files()]


def resolve(element: dict, name: str, colors: dict[str, g.Rgba]) -> str:
    """An element token or a semantic token -> the semantic token it points to."""
    if name in element["tokens"]:
        return element["tokens"][name]
    if name in colors:
        return name
    raise ElementError(f"{element['id']}: unknown token {name!r}")


def validate(element: dict, tokens: dict[str, dict[str, g.Rgba]]) -> list[str]:
    """Problems that are not contrast: names, references, opacity, states without checks."""
    problems = []
    eid = element["id"]
    colors = tokens["light"]
    if element["group"] not in GROUPS:
        problems.append(f"{eid}: unknown group {element['group']}")
    for name, semantic in element["tokens"].items():
        if not name.startswith(eid + "-"):
            problems.append(f"{eid}: element token {name!r} must start with {eid + '-'!r}")
        if semantic not in colors:
            problems.append(f"{eid}: {name} points to unknown token {semantic!r}")
            continue
        for theme in THEMES:
            if tokens[theme][semantic].a != 255:
                problems.append(f"{eid}: {name} points to {semantic}, which is not opaque in {theme}")
    for s in element["surfaces"]:
        if s not in colors:
            problems.append(f"{eid}: unknown surface {s!r}")
    states = {s["key"]: s for s in element["states"]}
    for s in element["states"]:
        if s.get("kind") not in STATE_KINDS:
            problems.append(f"{eid}: state {s['key']!r} has kind {s.get('kind')!r}, not one of {STATE_KINDS}")
    kinds_present = {s.get("kind") for s in element["states"]}
    for needed in ("rest", "disabled", "focused"):
        if needed not in kinds_present and not element.get("not_interactive"):
            problems.append(f"{eid}: no {needed} state")
    checked = set()
    for c in element["checks"]:
        if c["state"] not in states:
            problems.append(f"{eid}: check for unknown state {c['state']!r}")
        if c["kind"] not in MINIMUM:
            problems.append(f"{eid}: check kind {c['kind']!r} is not one of {list(MINIMUM)}")
        if c["part"] not in element["parts"]:
            problems.append(f"{eid}: check part {c['part']!r} is not in parts")
        for key in ("token", "against"):
            name = c[key]
            if name == "surfaces":
                continue
            if name not in element["tokens"] and name not in colors:
                problems.append(f"{eid}: check {key} {name!r} is not a token")
        checked.add(c["state"])
    for key in states:
        if key not in checked:
            problems.append(f"{eid}: state {key!r} has no checks")
    for p in element["platforms"]:
        if p.get("platform") not in PLATFORMS:
            problems.append(f"{eid}: unknown platform {p.get('platform')!r}")
        if p.get("step") not in LADDER:
            problems.append(f"{eid}: platform step {p.get('step')!r} is not one of {list(LADDER)}")
    return problems


def results(element: dict, tokens: dict[str, dict[str, g.Rgba]]) -> list[Result]:
    out = []
    for c in element["checks"]:
        againsts = element["surfaces"] if c["against"] == "surfaces" else [c["against"]]
        for theme in THEMES:
            colors = tokens[theme]
            fg = resolve(element, c["token"], colors)
            for against in againsts:
                bg = resolve(element, against, colors)
                out.append(Result(
                    state=c["state"], part=c["part"], token=c["token"], semantic=fg,
                    against_token=against, against_semantic=bg, kind=c["kind"], theme=theme,
                    ratio=contrast(colors[fg], colors[bg]), need=minimum(c["kind"], theme),
                ))
    return out


def failures(element: dict, tokens: dict[str, dict[str, g.Rgba]]) -> list[str]:
    return [
        f"{element['id']}: {r.theme}, {r.state}, {r.part}: {r.token} ({r.semantic}) on {r.against_token} "
        f"({r.against_semantic}) is {r.ratio:.2f}:1, needs {r.need}:1"
        for r in results(element, tokens)
        if r.status == "fail"
    ]
