# SPDX-License-Identifier: GPL-3.0-or-later
"""Folder look picker: a folder's color and symbol, with a live preview."""

from ._common import classes, esc

AR = {
    "Physics": "الفيزياء",
    "Color": "اللون",
    "Symbol": "الرمز",
    "Blue": "أزرق",
    "Red": "أحمر",
    "Amber": "كهرماني",
    "Graphite": "رصاصي",
    "Slate": "أردوازي",
    "Ink": "حبر",
    "Folder": "مجلد",
    "Notebook": "دفتر",
    "Star": "نجمة",
    "Atom": "ذرّة",
    "Flask": "دورق",
    "Globe": "كرة أرضية",
    "Music": "موسيقى",
    "Heart": "قلب",
    "Calculator": "آلة حاسبة",
    "Pen": "قلم",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.fl{width:100%;max-width:340px;display:grid;gap:10px;font-family:var(--ui)}
.fl svg{fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.fl .pv{display:flex;align-items:center;gap:12px}
.fl .pv .fd{position:relative;width:56px;height:44px;margin-top:8px;border-radius:9px;display:grid;place-items:center;
background:var(--e-folder-look-picker-color-1);color:var(--e-folder-look-picker-preview-symbol)}
.fl .pv .fd::before{content:"";position:absolute;top:-7px;inset-inline-start:0;width:46%;height:14px;border-radius:7px 7px 0 0;background:inherit}
.fl .pv .fd svg{position:relative;width:24px;height:24px;stroke-width:1.9}
.fl .pv b{font:600 var(--fs,17px)/1.3 var(--ui);color:var(--e-folder-look-picker-title)}
.fl .lb{font:600 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-folder-look-picker-label);margin-top:4px}
.fl .cl{display:flex;flex-wrap:wrap;gap:12px}
.fl .sw{position:relative;width:var(--d);height:var(--d);border-radius:50%;cursor:pointer;
box-shadow:inset 0 0 0 1px var(--e-folder-look-picker-edge);transition:outline-color .12s}
.fl .sw.sel{outline:2.5px solid var(--e-folder-look-picker-ring);outline-offset:2px}
.fl .sw .ck{display:none;position:absolute;inset:0;margin:auto;width:60%;height:60%;border-radius:50%;place-items:center;
background:var(--e-folder-look-picker-ring);color:var(--e-folder-look-picker-check)}
.fl .sw .ck svg{width:70%;height:70%;stroke-width:3}
.fl .sw.sel .ck{display:grid}
.fl .k1{background:var(--e-folder-look-picker-color-1)}.fl .k2{background:var(--e-folder-look-picker-color-2)}
.fl .k3{background:var(--e-folder-look-picker-color-3)}.fl .k4{background:var(--e-folder-look-picker-color-4)}
.fl .k5{background:var(--e-folder-look-picker-color-5)}.fl .k6{background:var(--e-folder-look-picker-color-6)}
.fl .sy{display:grid;grid-template-columns:repeat(auto-fill,var(--t));gap:10px}
.fl .st{position:relative;width:var(--t);height:var(--t);display:grid;place-items:center;cursor:pointer;
background:var(--e-folder-look-picker-tile);color:var(--e-folder-look-picker-symbol);transition:transform .15s var(--spring),background .12s}
.fl .st svg{width:55%;height:55%}
.fl .st.sel{background:var(--e-folder-look-picker-selected-fill);color:var(--e-folder-look-picker-selected-symbol);
box-shadow:inset 0 0 0 2px var(--e-folder-look-picker-ring)}
.fl .st.hover::after,.fl .st.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:.08}
.fl .st.pressed{transform:scale(.92)}
.fl .st.focused{outline:2px solid var(--e-folder-look-picker-focus);outline-offset:2px}
.fl.dis .lb{color:var(--e-folder-look-picker-disabled)}
.fl.dis .st,.fl.dis .sw{cursor:default}
.fl.dis .st{color:var(--e-folder-look-picker-disabled)}
.fl.dis .st.sel{box-shadow:inset 0 0 0 2px var(--e-folder-look-picker-disabled);color:var(--e-folder-look-picker-disabled);
background:var(--e-folder-look-picker-tile)}
.fl.dis .sw.sel{outline-color:var(--e-folder-look-picker-disabled)}
.fl.dis .sw .ck{background:var(--e-folder-look-picker-disabled);color:var(--e-folder-look-picker-gap)}
/* iPad and iPhone: as Reminders' list look, round 30 pt swatches and round symbol tiles of 44 pt. */
.fl.p-apple{--d:30px;--t:44px}.fl.p-apple .st{border-radius:50%}
/* Material 3: 40 dp swatches with the check inside the chosen one; 48 dp symbol tiles with 12 dp corners. */
.fl.p-android{--d:40px;--t:48px}.fl.p-android .st{border-radius:12px}.fl.p-android .cl{gap:8px}
/* HarmonyOS: 32 vp swatches, 44 vp symbol tiles with 10 vp corners. */
.fl.p-harmony{--d:32px;--t:44px}.fl.p-harmony .st{border-radius:10px}
"""

CHECK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'

SYMBOLS = [
    ("Folder", '<path d="M3.5 6.5a1 1 0 0 1 1-1H9l2 2h8.5a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1h-15a1 1 0 0 1-1-1z"/>'),
    ("Atom", '<path d="M12 10.8a1.2 1.2 0 1 0 0 2.4a1.2 1.2 0 1 0 0-2.4z M3 12A9 3.5 0 1 1 21 12A9 3.5 0 1 1 3 12z M7.5 4.2A9 3.5 60 1 1 16.5 19.8A9 3.5 60 1 1 7.5 4.2z M16.5 4.2A9 3.5 -60 1 1 7.5 19.8A9 3.5 -60 1 1 16.5 4.2z"/>'),
    ("Notebook", '<path d="M6 3.5h11.5a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1H6z M9 3.5v17 M12 8h3.5"/>'),
    ("Star", '<path d="M12 3.8l2.5 5.1 5.6.8-4 4 .9 5.6-5-2.7-5 2.7.9-5.6-4-4 5.6-.8z"/>'),
    ("Flask", '<path d="M9.5 3.5h5 M10.5 3.5v6L5 19a1 1 0 0 0 .9 1.5h12.2A1 1 0 0 0 19 19l-5.5-9.5v-6 M7.5 15h9"/>'),
    ("Globe", '<path d="M12 3.5a8.5 8.5 0 1 0 0 17a8.5 8.5 0 1 0 0-17z M3.5 12h17 M12 3.5c2.5 2.6 2.5 14.4 0 17 M12 3.5c-2.5 2.6-2.5 14.4 0 17"/>'),
    ("Music", '<path d="M9 18a2.5 2.5 0 1 1-5 0a2.5 2.5 0 1 1 5 0z M20 16a2.5 2.5 0 1 1-5 0a2.5 2.5 0 1 1 5 0z M9 18V6l11-2.5V16"/>'),
    ("Heart", '<path d="M12 19.5s-7.5-4.6-7.5-9.7A4.3 4.3 0 0 1 12 7.4a4.3 4.3 0 0 1 7.5 2.4c0 5.1-7.5 9.7-7.5 9.7z"/>'),
    ("Calculator", '<path d="M6.5 3.5h11a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1h-11a1 1 0 0 1-1-1v-15a1 1 0 0 1 1-1z M8.5 6.5h7v3h-7z M9 13h.01 M12 13h.01 M15 13h.01 M9 16.5h.01 M12 16.5h.01 M15 16.5h.01"/>'),
    ("Pen", '<path d="M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3"/>'),
]
COLORS = [("k1", "Blue"), ("k2", "Red"), ("k3", "Amber"), ("k4", "Graphite"), ("k5", "Slate"), ("k6", "Ink")]


def svg(path: str) -> str:
    return f'<svg viewBox="0 0 24 24" aria-hidden="true">{path}</svg>'


def picker(state: str, platform: str, rtl: bool) -> str:
    chosen = 1 if state == "selected" else 0
    mod = {"hover": "hover", "pressed": "pressed", "focused": "focused"}.get(state, "")
    dis = state == "disabled"
    sws = "".join(
        f'<span class="{classes("sw", k, i == 0 and "sel")}" role="radio" aria-checked="{str(i == 0).lower()}" '
        f'aria-label="{tr(name, rtl)}"><span class="ck">{CHECK}</span></span>' for i, (k, name) in enumerate(COLORS))
    tiles = []
    for i, (name, path) in enumerate(SYMBOLS):
        attrs = ' data-toggle="sel"' if i < 2 else ""
        attrs += " data-press" if i == 1 else ""
        tiles.append(f'<span class="{classes("st", i == chosen and "sel", i == 1 and mod)}" role="radio" '
                     f'aria-checked="{str(i == chosen).lower()}" aria-label="{tr(name, rtl)}"{attrs}>{svg(path)}</span>')
    preview = (f'<div class="pv" aria-hidden="true"><span class="fd">{svg(SYMBOLS[chosen][1])}</span>'
               f'<b>{tr("Physics", rtl)}</b></div>')
    return (f'<div class="{classes("fl", f"p-{platform}", dis and "dis")}"{" aria-disabled=true" if dis else ""}>{preview}'
            f'<div class="lb">{tr("Color", rtl)}</div><div class="cl" role="radiogroup">{sws}</div>'
            f'<div class="lb">{tr("Symbol", rtl)}</div><div class="sy" role="radiogroup">{"".join(tiles)}</div></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    return picker(state, platform, rtl)
