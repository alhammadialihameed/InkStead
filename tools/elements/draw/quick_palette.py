# SPDX-License-Identifier: GPL-3.0-or-later
"""Quick palette: a ring of tools around the pen tip, opened by squeezing the pen."""

import math

from ._common import classes, esc

AR = {
    "Quick palette": "اللوحة السريعة", "Blue fountain pen": "قلم حبر أزرق", "Black ballpoint": "قلم جاف أسود",
    "Red pen": "قلم أحمر", "Sketch pencil": "قلم رصاص للرسم", "Yellow highlighter": "قلم فسفوري أصفر", "Green pen": "قلم أخضر",
    "Eraser": "ممحاة", "Lasso": "أداة التحديد", "Color picker": "منتقي الألوان", "Undo": "تراجع",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# From design/icons; the palette icon is drawn here (24 by 24, stroke 1.75).
PATHS = {
    "pen": "M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3",
    "pencil": "M4.5 19.5l1.1-4.6L15.6 4.9a2 2 0 0 1 2.8 0l.7.7a2 2 0 0 1 0 2.8L9.1 18.4z M14.2 6.3l3.5 3.5 M5.6 14.9l3.5 3.5",
    "highlighter": "M8.5 13.5l7.3-9.2a1.4 1.4 0 0 1 2-.2l2.1 2.1a1.4 1.4 0 0 1-.2 2l-9.2 7.3z M8.5 13.5l-1 3.5 1.5 1.5 3.5-1 M7.5 18.5L5 21h4",
    "eraser": "M8.5 19.5L3.9 14.9a1.5 1.5 0 0 1 0-2.1l8.9-8.9a1.5 1.5 0 0 1 2.1 0l5.2 5.2a1.5 1.5 0 0 1 0 2.1L12 19.5z M8.2 8.6l7.2 7.2 M12 19.5h8",
    "lasso": "M12 4.5c4.4 0 8 2.1 8 4.7s-3.6 4.6-8 4.6-8-2-8-4.6 3.6-4.7 8-4.7z M7.4 13.1c-1 .6-1.5 1.5-1.2 2.4.5 1.6 2.6 1.9 3.2 3.5.3.7.1 1.4-.4 2",
    "palette": "M12 3.5a8.5 8.5 0 1 0 0 17c1.4 0 1.9-.9 1.9-1.9s-.9-1.4-.9-2.4.9-1.4 1.9-1.4h1.9a3.7 3.7 0 0 0 3.7-3.7c0-4.2-3.8-7.6-8.5-7.6z M7.5 11h.01 M10 7.5h.01 M15 7.5h.01",
    "undo": "M9 6.5L4.5 11 9 15.5 M5 11h9.5a5 5 0 0 1 0 10H12",
}

ITEMS = [("pen", "Blue fountain pen", "ink-blue"), ("pen", "Black ballpoint", "ink-black"), ("pen", "Red pen", "ink-red"),
         ("pencil", "Sketch pencil", "ink-gray"), ("highlighter", "Yellow highlighter", "hl-yellow"), ("pen", "Green pen", "ink-green"),
         ("eraser", "Eraser", None), ("lasso", "Lasso", None), ("palette", "Color picker", None), ("undo", "Undo", None)]

CSS = """
.qpw{position:relative;width:100%;max-width:400px;height:330px;border-radius:12px;overflow:hidden;container-type:inline-size;
background-color:var(--c-page);background-image:repeating-linear-gradient(to bottom,transparent 0 27px,var(--c-template-line) 27px 28px)}
.qpw .ring{position:absolute;top:50%;inset-inline-start:50%;width:var(--box);height:var(--box);margin-top:calc(var(--box) / -2);
margin-inline-start:calc(var(--box) / -2)}
.qpw .trk{position:absolute;inset:calc(var(--box) / 2 - var(--rad));border-radius:999px;box-shadow:0 0 0 1px var(--e-quick-palette-track)}
.qpw .tip{position:absolute;top:50%;inset-inline-start:50%;width:8px;height:8px;margin:-4px;border-radius:999px;background:var(--e-quick-palette-tip)}
.qpw .it{position:absolute;display:grid;place-items:center;width:var(--s);height:var(--s);margin-top:calc(var(--s) / -2);
margin-inline-start:calc(var(--s) / -2);border-radius:999px;background:var(--e-quick-palette-item);color:var(--e-quick-palette-icon);
box-shadow:inset 0 0 0 1px var(--e-quick-palette-edge),0 4px 14px rgba(0,0,0,.18);cursor:pointer;
transition:background .12s ease-out,box-shadow .12s ease-out,transform .2s var(--spring)}
.qpw .it svg{width:24px;height:24px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.qpw .it.inked svg{margin-bottom:6px}
.qpw .it .ink{position:absolute;bottom:var(--ib);inset-inline-start:50%;width:16px;height:4px;margin-inline-start:-8px;border-radius:2px;
box-shadow:inset 0 0 0 1px var(--e-quick-palette-ink-edge)}
.qpw .it.cur{background:var(--e-quick-palette-current);color:var(--e-quick-palette-current-icon);
box-shadow:inset 0 0 0 1px var(--e-quick-palette-edge),inset 0 0 0 3px var(--e-quick-palette-current-ring),0 4px 14px rgba(0,0,0,.18)}
.qpw .it.hover,.qpw .it.pressed{background:var(--e-quick-palette-highlight)}
.qpw .it.pressed{transform:scale(.92)}
.qpw .it.focused::after{content:"";position:absolute;inset:3px;border-radius:999px;box-shadow:inset 0 0 0 2px var(--e-quick-palette-focus)}
.qpw .it.off{color:var(--e-quick-palette-disabled);cursor:default}
@container (max-width:330px){.qpw .ring{zoom:.8}}
@container (max-width:270px){.qpw .ring{zoom:.7}}
/* iPad (Apple Pencil Pro): 52 pt plates on a 112 pt radius. */
.qpw.p-apple{--s:52px;--rad:112px;--box:280px;--ib:9px}
/* Android: 48 dp plates on a 104 dp radius. */
.qpw.p-android{--s:48px;--rad:104px;--box:260px;--ib:8px}
/* HarmonyOS: 48 vp plates on a 100 vp radius. */
.qpw.p-harmony{--s:48px;--rad:100px;--box:252px;--ib:8px}
"""

RADIUS = {"apple": 112, "android": 104, "harmony": 100}
BOX = {"apple": 280, "android": 260, "harmony": 252}


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    r, box = RADIUS.get(platform, 112), BOX.get(platform, 280)
    current = 2 if state == "selected" else 0
    subject = {"hover": 6, "pressed": 2, "focused": 7}.get(state)
    items = []
    for i, (name, label, ink) in enumerate(ITEMS):
        a = math.radians(-90 + i * 36)
        x, y = box / 2 + r * math.cos(a), box / 2 + r * math.sin(a)
        off = state == "disabled" and name == "undo"
        cls = classes("it", ink and "inked", i == current and "cur", i == subject and state, off and "off")
        attrs = f' aria-pressed="{str(i == current).lower()}"' if ink else ""
        attrs += ' aria-disabled="true"' if off else ""
        attrs += ' data-toggle="cur"' if i in (0, 2) else ""
        attrs += " data-press" if i == 2 else ""
        bar = f'<span class="ink" style="background:var(--e-quick-palette-{ink})"></span>' if ink else ""
        items.append(f'<span class="{cls}" role="button" aria-label="{ar(label, rtl)}"{attrs} '
                     f'style="inset-inline-start:{x:.1f}px;top:{y:.1f}px"><svg viewBox="0 0 24 24" aria-hidden="true">'
                     f'<path d="{PATHS[name]}"/></svg>{bar}</span>')
    return (f'<div class="{classes("qpw", f"p-{platform}")}"><div class="ring" role="menu" aria-label="{ar("Quick palette", rtl)}">'
            f'<span class="trk"></span><span class="tip"></span>{"".join(items)}</div></div>')
