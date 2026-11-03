#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Builds Inkstead Text, the reading font of the apps, and the handwriting font.

Inkstead Text is Literata for Latin, Greek and Cyrillic with the Arabic of
Markazi Text merged in, so every platform gets one family that covers both
scripts without relying on font fallback. Markazi is drawn small for its em,
so its Arabic is scaled up to sit well next to Literata's x-height.

Both fonts are under the SIL Open Font License 1.1 without reserved names.
The output goes to design/fonts/ and is copied into the three apps.

The handwriting font is Caveat (OFL 1.1, no reserved name) at the two
weights the prototypes use for handwritten text: 500 for lines and 600 for
headings, such as those of the sample notebook "Welcome to Inkstead".

    pip install fonttools==4.60.1
    python3 tools/fonts/build.py
"""

from __future__ import annotations

import hashlib
import shutil
import sys
import tempfile
import urllib.request
from pathlib import Path

from fontTools import merge, subset
from fontTools.ttLib import TTFont
from fontTools.ttLib.scaleUpem import scale_upem
from fontTools.varLib import instancer

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "design" / "fonts"

BASE = "https://raw.githubusercontent.com/google/fonts/main/ofl/"
SOURCES = {
    "literata": (BASE + "literata/Literata%5Bopsz,wght%5D.ttf",
                 "b41138c9373112f32abb589cc22e8674b06ed4048b0c513be922bdd26f274440"),
    "literata-italic": (BASE + "literata/Literata-Italic%5Bopsz,wght%5D.ttf",
                        "d483dfaeba9cbf4ce71d32a52ee65df82f7e35b15fff8d1011cdb242d1fcd465"),
    "markazi": (BASE + "markazitext/MarkaziText%5Bwght%5D.ttf",
                "424b7331681160ff2a4b209bfc356ea9564d429a7daea43ee4dc28de8ff4f9fe"),
    "caveat": (BASE + "caveat/Caveat%5Bwght%5D.ttf",
               "0bdb6b660482d31531b3945849fba5916b3ef8695da7024a9e6b9ee3c4157988"),
}

# (style name, weight) of the handwriting font, written as Caveat-<style>.ttf.
CAVEAT_STYLES = [("Medium", 500), ("SemiBold", 600)]

FAMILY = "Inkstead Text"
# Arabic height relative to Markazi's own em. 1.25 puts the bowl of heh
# close to Literata's x-height without making alef taller than its ascenders.
ARABIC_SCALE = 1.25
# Literata's text optical size; the apps use it from 13 to 30 pt.
OPSZ = 12

# (style name, PostScript suffix, weight, italic)
STYLES = [
    ("Regular", "Regular", 400, False),
    ("Italic", "Italic", 400, True),
    ("SemiBold", "SemiBold", 600, False),
    ("Bold", "Bold", 700, False),
]

ARABIC_RANGES = [
    (0x0600, 0x06FF), (0x0750, 0x077F), (0x0870, 0x089F), (0x08A0, 0x08FF),
    (0xFB50, 0xFDFF), (0xFE70, 0xFEFF), (0x200C, 0x200F),
]


def fetch(name: str, cache: Path) -> Path:
    url, digest = SOURCES[name]
    path = cache / f"{name}.ttf"
    if not path.exists():
        with urllib.request.urlopen(url) as response:
            path.write_bytes(response.read())
    actual = hashlib.sha256(path.read_bytes()).hexdigest()
    if actual != digest:
        sys.exit(f"{name}: checksum mismatch ({actual}); update SOURCES on purpose if upstream changed")
    return path


def unhinted_options() -> subset.Options:
    # Hinting is dropped: the apps only render on high-density screens, and
    # the Arabic outlines are rescaled below, which would break its hints.
    options = subset.Options()
    options.layout_features = ["*"]
    options.layout_scripts = ["*"]
    options.name_IDs = ["*"]
    options.name_languages = ["*"]
    options.notdef_outline = True
    options.glyph_names = True
    options.hinting = False
    return options


def arabic_part(markazi: Path, weight: int, work: Path) -> Path:
    font = instancer.instantiateVariableFont(TTFont(markazi), {"wght": weight})
    subsetter = subset.Subsetter(unhinted_options())
    subsetter.populate(unicodes=[u for lo, hi in ARABIC_RANGES for u in range(lo, hi + 1)])
    subsetter.subset(font)
    # Make the glyphs ARABIC_SCALE times bigger: shrink the em they are drawn
    # on, then rescale every table to Literata's 1000 units.
    font["head"].unitsPerEm = round(font["head"].unitsPerEm / ARABIC_SCALE)
    scale_upem(font, 1000)
    path = work / f"arabic-{weight}.ttf"
    font.save(path)
    return path


def latin_part(source: Path, weight: int, work: Path, tag: str) -> Path:
    font = instancer.instantiateVariableFont(TTFont(source), {"opsz": OPSZ, "wght": weight})
    subsetter = subset.Subsetter(unhinted_options())
    subsetter.populate(unicodes=font.getBestCmap().keys())
    subsetter.subset(font)
    path = work / f"latin-{tag}.ttf"
    font.save(path)
    return path


def rename(font: TTFont, style: str, suffix: str, weight: int, italic: bool) -> None:
    ribbi = style in ("Regular", "Italic", "Bold")
    family = FAMILY if ribbi else f"{FAMILY} {style}"
    sub = style if ribbi else "Regular"
    postscript = f"{FAMILY.replace(' ', '')}-{suffix}"
    names = font["name"]
    names.names = [n for n in names.names if n.nameID > 25 or n.nameID in (0, 13, 14)]
    values = {1: family, 2: sub, 3: f"{postscript};inkstead", 4: f"{FAMILY} {style}",
              5: "Version 1.000", 6: postscript, 16: FAMILY, 17: style}
    for name_id, value in values.items():
        names.setName(value, name_id, 3, 1, 0x409)
        names.setName(value, name_id, 1, 0, 0)
    os2 = font["OS/2"]
    os2.usWeightClass = weight
    os2.fsSelection &= ~0b1100001  # italic, bold, regular
    if italic:
        os2.fsSelection |= 0b1
    elif weight == 700:
        os2.fsSelection |= 0b100000
    elif weight == 400:
        os2.fsSelection |= 0b1000000
    font["head"].macStyle = (1 if weight == 700 else 0) | (2 if italic else 0)
    font["post"].italicAngle = font["post"].italicAngle if italic else 0


def widen_metrics(font: TTFont, arabic: TTFont) -> None:
    """Keep Arabic marks and descenders inside the line box on every platform."""
    hhea, os2 = font["hhea"], font["OS/2"]
    a_hhea, a_os2 = arabic["hhea"], arabic["OS/2"]
    hhea.ascent = max(hhea.ascent, a_hhea.ascent)
    hhea.descent = min(hhea.descent, a_hhea.descent)
    os2.sTypoAscender, os2.sTypoDescender = hhea.ascent, hhea.descent
    os2.usWinAscent = max(os2.usWinAscent, a_os2.usWinAscent)
    os2.usWinDescent = max(os2.usWinDescent, a_os2.usWinDescent)
    os2.ulUnicodeRange1 |= a_os2.ulUnicodeRange1
    os2.ulUnicodeRange2 |= a_os2.ulUnicodeRange2
    os2.ulUnicodeRange3 |= a_os2.ulUnicodeRange3
    os2.ulCodePageRange1 |= a_os2.ulCodePageRange1


def caveat(source: Path, style: str, weight: int) -> TTFont:
    """One static weight of Caveat, without hinting, named so each platform can ask for it."""
    font = instancer.instantiateVariableFont(TTFont(source), {"wght": weight})
    subsetter = subset.Subsetter(unhinted_options())
    subsetter.populate(unicodes=font.getBestCmap().keys())
    subsetter.subset(font)
    postscript = f"Caveat-{style}"
    names = font["name"]
    names.names = [n for n in names.names if n.nameID > 25 or n.nameID in (0, 13, 14)]
    values = {1: f"Caveat {style}", 2: "Regular", 3: f"{postscript};inkstead", 4: f"Caveat {style}",
              5: "Version 1.000", 6: postscript, 16: "Caveat", 17: style}
    for name_id, value in values.items():
        names.setName(value, name_id, 3, 1, 0x409)
        names.setName(value, name_id, 1, 0, 0)
    font["OS/2"].usWeightClass = weight
    return font


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        cache = ROOT / "tools" / "fonts" / ".cache"
        cache.mkdir(exist_ok=True)
        literata = fetch("literata", cache)
        literata_italic = fetch("literata-italic", cache)
        markazi = fetch("markazi", cache)
        for style, suffix, weight, italic in STYLES:
            latin = latin_part(literata_italic if italic else literata, weight, work, suffix)
            arabic = arabic_part(markazi, weight, work)
            merged = merge.Merger(options=merge.Options(drop_tables=["vhea", "vmtx"])).merge([str(latin), str(arabic)])
            widen_metrics(merged, TTFont(arabic))
            rename(merged, style, suffix, weight, italic)
            target = OUT / f"InksteadText-{suffix}.ttf"
            merged.save(target)
            print(f"{target.relative_to(ROOT)}  {target.stat().st_size // 1024} KB")
        source = fetch("caveat", cache)
        for style, weight in CAVEAT_STYLES:
            target = OUT / f"Caveat-{style}.ttf"
            caveat(source, style, weight).save(target)
            print(f"{target.relative_to(ROOT)}  {target.stat().st_size // 1024} KB")
    for license_name in ("Literata", "MarkaziText", "Caveat"):
        src = Path(__file__).with_name(f"OFL-{license_name}.txt")
        shutil.copy(src, OUT / src.name)


if __name__ == "__main__":
    main()
