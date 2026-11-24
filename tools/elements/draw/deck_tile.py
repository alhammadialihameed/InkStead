# SPDX-License-Identifier: GPL-3.0-or-later
"""Deck tile: a deck on Study's shelf, drawn as a stack of cards with its new, learning and due counts."""

from ._common import classes, esc

AR = {
    "Physics": "الفيزياء", "Genetics": "علم الوراثة", "Arabic verbs": "الأفعال العربية",
    "48 cards": "٤٨ بطاقة", "112 cards": "١١٢ بطاقة", "64 cards": "٦٤ بطاقة",
    "12": "١٢", "5": "٥", "17": "١٧",
    "new": "جديدة", "learning": "قيد التعلم", "due": "مستحقة",
    "Nothing due": "لا شيء مستحق", "Next in 6 h": "التالية بعد ٦ س",
    "New deck": "مجموعة جديدة",
    "Downloading…": "جارٍ التنزيل…",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


PLUS = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14 M5 12h14"/></svg>'

CSS = """
.dk{position:relative;width:176px;display:grid;gap:10px;cursor:pointer}
.dk svg{fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.dk-stack{position:relative;height:124px;margin:10px 10px 0 0;transition:transform .2s var(--spring)}
[dir=rtl] .dk-stack{margin:10px 0 0 10px}
.dk-stack i{position:absolute;inset:0;border-radius:var(--r);background:var(--e-deck-tile-card-back);
box-shadow:inset 0 0 0 1px var(--e-deck-tile-edge)}
.dk-stack i:nth-child(1){transform:translate(10px,-10px) rotate(4deg)}
.dk-stack i:nth-child(2){transform:translate(5px,-5px) rotate(2deg)}
.dk-face{position:absolute;inset:0;display:grid;align-content:space-between;padding:12px 14px;border-radius:var(--r);
background:var(--e-deck-tile-card);box-shadow:inset 0 0 0 1px var(--e-deck-tile-edge),0 1px 3px rgba(0,0,0,.1)}
.dk-face::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-deck-tile-name);opacity:0;transition:opacity .12s}
.dk-name{font:600 calc(var(--fs,17px)*1.06)/1.25 var(--word);color:var(--e-deck-tile-name)}
.dk-total{font:500 calc(var(--fs,17px)*.76)/1.2 var(--ui);color:var(--e-deck-tile-meta)}
.dk-counts{display:flex;flex-wrap:wrap;gap:2px 10px;font:500 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-deck-tile-meta)}
.dk-counts b{font-weight:700;font-variant-numeric:tabular-nums}
.dk-counts .n{color:var(--e-deck-tile-new)}.dk-counts .l{color:var(--e-deck-tile-learning)}.dk-counts .d{color:var(--e-deck-tile-due)}
.dk.hover .dk-stack{transform:translateY(-3px)}
.dk.hover .dk-face::after{opacity:.04}
.dk.pressed .dk-stack{transform:scale(.97)}
.dk.focused .dk-face{outline:2px solid var(--e-deck-tile-focus);outline-offset:2px}
.dk.dis{cursor:default}
.dk.dis .dk-stack i{box-shadow:inset 0 0 0 1px var(--e-deck-tile-disabled)}
.dk.dis .dk-face{box-shadow:inset 0 0 0 1px var(--e-deck-tile-disabled)}
.dk.dis .dk-name,.dk.dis .dk-total,.dk.dis .dk-counts{color:var(--e-deck-tile-disabled)}
.dk-new .dk-face{background:none;box-shadow:inset 0 0 0 1.5px var(--e-deck-tile-add-edge);border:0;
background-image:none;display:grid;place-content:center;justify-items:center;gap:6px;color:var(--e-deck-tile-add)}
.dk-new .dk-face svg{width:28px;height:28px}
.dk-new .dk-name{font-family:var(--ui);font-size:calc(var(--fs,17px)*.88);color:var(--e-deck-tile-add)}
.dk-new .dk-stack{margin:10px 0 0}
/* iPad and iPhone: 14 pt corners, the press scales to 0.97 and the pointer lifts the stack. */
.dk.p-apple{--r:14px}
/* Material 3: 12 dp corners (a card's shape); ripple on the front card. */
.dk.p-android{--r:12px}.dk.p-android.pressed .dk-stack{transform:none}
.dk.p-android.pressed .dk-face::after{opacity:.1}
/* HarmonyOS: 16 vp corners; the press effect darkens. */
.dk.p-harmony{--r:16px}.dk.p-harmony.pressed .dk-stack{transform:none}
.dk.p-harmony.pressed .dk-face::after{opacity:.08}
"""

VARIANT_STATES = [
    ("v-none", "Nothing due today"),
    ("v-new", "New deck"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = f"p-{platform}"
    if state == "v-new":
        return (f'<div class="{classes("dk", "dk-new", p)}" role="button" data-press><div class="dk-stack">'
                f'<div class="dk-face">{PLUS}<span class="dk-name">{ar("New deck", rtl)}</span></div></div></div>')
    dis = state == "disabled"
    mod = state if state in ("hover", "pressed", "focused") else ""
    if state == "v-none":
        name, total = "Genetics", "64 cards"
        counts = f'<span>{ar("Nothing due", rtl)}</span><span>{ar("Next in 6 h", rtl)}</span>'
    elif dis:
        name, total = "Arabic verbs", "112 cards"
        counts = f'<span>{ar("Downloading…", rtl)}</span>'
    else:
        name, total = "Physics", "48 cards"
        counts = (f'<span class="n"><b>{ar("12", rtl)}</b> {ar("new", rtl)}</span>'
                  f'<span class="l"><b>{ar("5", rtl)}</b> {ar("learning", rtl)}</span>'
                  f'<span class="d"><b>{ar("17", rtl)}</b> {ar("due", rtl)}</span>')
    aria = ' aria-disabled="true"' if dis else ""
    return (f'<div class="{classes("dk", p, mod, dis and "dis")}" role="button"{aria} data-press data-toggle="hover">'
            f'<div class="dk-stack"><i></i><i></i><div class="dk-face"><span class="dk-name">{ar(name, rtl)}</span>'
            f'<span class="dk-total">{ar(total, rtl)}</span></div></div><div class="dk-counts">{counts}</div></div>')
