# SPDX-License-Identifier: GPL-3.0-or-later
"""Sticker picker: stickers by group to place on a page, and a placed sticker, selected on the page."""

from ._common import classes, esc

AR = {
    "Study": "دراسة", "Arrows": "أسهم", "Shapes": "أشكال", "Mine": "ملصقاتي",
    "Stickers": "الملصقات", "Star": "نجمة", "Check": "صح", "Arrow": "سهم", "Heart": "قلب", "Idea": "فكرة",
    "Still downloading": "ما زال يُنزَّل",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


L = "var(--e-sticker-picker-art-line)"
ART = {
    "Star": f'<svg viewBox="0 0 24 24"><path d="M12 3l2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1-4.4-4.3 6.1-.9z" '
            f'fill="var(--e-sticker-picker-art-yellow)" stroke="{L}" stroke-width="1.2" stroke-linejoin="round"/></svg>',
    "Check": f'<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="9" fill="var(--e-sticker-picker-art-green)" stroke="{L}" '
             f'stroke-width="1.2"/><path d="M7.5 12.5l3 3 6-6.5" fill="none" stroke="{L}" stroke-width="2" stroke-linecap="round" '
             f'stroke-linejoin="round"/></svg>',
    "Arrow": '<svg viewBox="0 0 24 24"><path d="M4 16c5-8 10-9 15-8M15 4l4 4-4 4" fill="none" stroke="var(--e-sticker-picker-art-red)" '
             'stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>',
    "Heart": f'<svg viewBox="0 0 24 24"><path d="M12 20s-7-4.4-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.6-7 10-7 10z" '
             f'fill="var(--e-sticker-picker-art-pink)" stroke="{L}" stroke-width="1.2" stroke-linejoin="round"/></svg>',
    "Idea": f'<svg viewBox="0 0 24 24"><path d="M12 3a6 6 0 0 0-3.5 10.9V16h7v-2.1A6 6 0 0 0 12 3z" fill="var(--e-sticker-picker-art-blue)" '
            f'stroke="{L}" stroke-width="1.2" stroke-linejoin="round"/><path d="M9.5 19h5M10.5 21.5h3" stroke="{L}" stroke-width="1.4" '
            f'stroke-linecap="round"/></svg>',
}
GRID = ["Star", "Check", "Arrow", "Heart", "Idea", "Star", "Heart", "Check"]
CLOUD = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 18a4 4 0 0 1-.6-8A5.5 5.5 0 0 1 17 9a4.5 4.5 0 0 1 .5 9z'
         'M12 11v5M9.8 13.8L12 16l2.2-2.2"/></svg>')

CSS = """
.stk{display:grid;gap:12px;width:100%;max-width:340px;padding:2px;font-size:var(--fs,15px)}
.stk .seg{display:flex;padding:3px;gap:2px;background:var(--e-sticker-picker-track)}
.stk .seg span{flex:1;display:inline-flex;align-items:center;justify-content:center;min-height:32px;padding:0 8px;white-space:nowrap;
font:500 calc(var(--fs,15px)*.9)/1.2 var(--ui);color:var(--e-sticker-picker-tab)}
.stk .seg span.sel{background:var(--e-sticker-picker-tab-fill);color:var(--e-sticker-picker-tab-label);font-weight:600;
box-shadow:inset 0 0 0 1px var(--e-sticker-picker-tab-edge)}
.stk .gr{display:grid;grid-template-columns:repeat(4,1fr);gap:8px}
.stk .t{position:relative;aspect-ratio:1;display:grid;place-items:center;cursor:pointer;background:var(--e-sticker-picker-tile);
box-shadow:inset 0 0 0 1px var(--e-sticker-picker-tile-edge);transition:transform .12s ease-out}
.stk .t svg{width:62%;height:62%}
.stk .t::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-sticker-picker-tab-label);opacity:0;transition:opacity .12s}
.stk .t.hover::after{opacity:.06}.stk .t.pressed::after{opacity:.1}
.stk .t.focused{outline:2px solid var(--e-sticker-picker-focus);outline-offset:2px}
.stk .t.dis{cursor:default;box-shadow:inset 0 0 0 1px var(--e-sticker-picker-disabled);color:var(--e-sticker-picker-disabled)}
.stk .t.dis svg{width:46%;height:46%;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.stk-pg{position:relative;width:100%;max-width:340px;height:190px;border-radius:10px;background-color:var(--c-page);
background-image:repeating-linear-gradient(to bottom,transparent 0 27px,var(--c-template-line) 27px 28px);box-shadow:0 0 0 1px var(--c-outline)}
.stk-pl{position:absolute;left:50%;top:50%;width:96px;height:96px;margin:-48px 0 0 -48px;transform:rotate(-6deg);
outline:1.5px dashed var(--e-sticker-picker-frame);outline-offset:4px;animation:stk-land .45s var(--spring)}
@keyframes stk-land{from{transform:rotate(-6deg) scale(.6);opacity:0}}
.stk-pl.again{animation-name:stk-land2}@keyframes stk-land2{from{transform:rotate(-6deg) scale(.6);opacity:0}}
.stk-pl svg{width:100%;height:100%}
.stk-pl .h{position:absolute;width:12px;height:12px;border-radius:999px;background:var(--e-sticker-picker-handle);
box-shadow:inset 0 0 0 1.5px var(--e-sticker-picker-frame)}
.stk-pl .h1{top:-10px;left:-10px}.stk-pl .h2{top:-10px;right:-10px}.stk-pl .h3{bottom:-10px;left:-10px}.stk-pl .h4{bottom:-10px;right:-10px}
.stk-pl .rot{position:absolute;top:-34px;left:50%;margin-left:-6px;width:12px;height:12px;border-radius:999px;background:var(--e-sticker-picker-frame)}
.stk-pl .rot::after{content:"";position:absolute;left:5px;top:12px;width:1.5px;height:12px;background:var(--e-sticker-picker-frame)}
/* iPad and iPhone: a segmented control over a grid of 12 pt tiles; tiles scale to 0.97 when pressed. */
.p-apple .seg{border-radius:9px}.p-apple .seg span{border-radius:7px}.p-apple .t{border-radius:12px}.p-apple .t.pressed{transform:scale(.97)}
/* Material 3: primary tabs would underline; we keep the segmented buttons row, full round; 12 dp tiles with ripple. */
.p-android .seg{border-radius:999px}.p-android .seg span{border-radius:999px}.p-android .t{border-radius:12px}
/* HarmonyOS: capsule SegmentButton; 16 vp tiles with the press effect. */
.p-harmony .seg{border-radius:999px}.p-harmony .seg span{border-radius:999px}.p-harmony .t{border-radius:16px}
"""

VARIANT_STATES = [
    ("rest", "Picker: Study"),
    ("selected", "Sticker on the page, selected"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = f"p-{platform}"
    if state == "selected":
        return (f'<div class="stk-pg {p}" role="img" aria-label="{tr("Star", rtl)}"><div class="stk-pl" aria-selected="true" data-toggle="again">{ART["Star"]}'
                f'<span class="h h1"></span><span class="h h2"></span><span class="h h3"></span><span class="h h4"></span>'
                f'<span class="rot"></span></div></div>')
    tabs = "".join(f'<span class="{classes(i == 0 and "sel")}" role="tab" aria-selected="{str(i == 0).lower()}">{tr(t, rtl)}</span>'
                   for i, t in enumerate(["Study", "Arrows", "Shapes", "Mine"]))
    tiles = []
    for i, name in enumerate(GRID):
        target = i == 1
        if target and state == "disabled":
            tiles.append(f'<span class="t dis" role="button" aria-disabled="true" aria-label="{tr("Still downloading", rtl)}">{CLOUD}</span>')
            continue
        cls = classes("t", target and state in ("hover", "pressed", "focused") and state)
        data = " data-press" if target and state == "rest" else ""
        tiles.append(f'<span class="{cls}" role="button" aria-label="{tr(name, rtl)}"{data}>{ART[name]}</span>')
    return (f'<div class="stk {p}"><div class="seg" role="tablist" aria-label="{tr("Stickers", rtl)}">{tabs}</div>'
            f'<div class="gr">{"".join(tiles)}</div></div>')
