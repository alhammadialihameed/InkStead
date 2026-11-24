# SPDX-License-Identifier: GPL-3.0-or-later
"""Tool button: one canvas tool as an icon button, with the current ink under it; also Draw with finger."""

from ._common import classes, esc

AR = {
    "Pen, blue": "قلم، أزرق", "Highlighter, yellow": "قلم فسفوري، أصفر", "Eraser": "ممحاة", "Lasso": "أداة التحديد",
    "Tools": "الأدوات", "Draw with finger": "الرسم بالإصبع", "Undo": "تراجع",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# From design/icons (pen, highlighter, eraser, lasso, undo); the hand is drawn here (24 by 24, stroke 1.75).
PATHS = {
    "pen": "M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3",
    "highlighter": "M8.5 13.5l7.3-9.2a1.4 1.4 0 0 1 2-.2l2.1 2.1a1.4 1.4 0 0 1-.2 2l-9.2 7.3z M8.5 13.5l-1 3.5 1.5 1.5 3.5-1 M7.5 18.5L5 21h4",
    "eraser": "M8.5 19.5L3.9 14.9a1.5 1.5 0 0 1 0-2.1l8.9-8.9a1.5 1.5 0 0 1 2.1 0l5.2 5.2a1.5 1.5 0 0 1 0 2.1L12 19.5z M8.2 8.6l7.2 7.2 M12 19.5h8",
    "lasso": "M12 4.5c4.4 0 8 2.1 8 4.7s-3.6 4.6-8 4.6-8-2-8-4.6 3.6-4.7 8-4.7z M7.4 13.1c-1 .6-1.5 1.5-1.2 2.4.5 1.6 2.6 1.9 3.2 3.5.3.7.1 1.4-.4 2",
    "undo": "M9 6.5L4.5 11 9 15.5 M5 11h9.5a5 5 0 0 1 0 10H12",
    "hand": ("M8 12.5V6.2a1.4 1.4 0 0 1 2.8 0V11 M10.8 10.5V4.9a1.4 1.4 0 0 1 2.8 0v5.6 M13.6 10.5V5.9a1.4 1.4 0 0 1 2.8 0"
             "V11 M16.4 11V8.4a1.4 1.4 0 0 1 2.8 0v5.1a7 7 0 0 1-7 7h-.6a6.4 6.4 0 0 1-5-2.4L4.4 14.7a1.4 1.4 0 0 1 2.1-1.8"
             "L8 14.5"),
}


def icon(name: str) -> str:
    return f'<svg class="ic" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


TOOLS = [("pen", "Pen, blue", "ink-blue"), ("highlighter", "Highlighter, yellow", "hl-yellow"),
         ("eraser", "Eraser", None), ("lasso", "Lasso", None)]

CSS = """
.tbw{display:flex;flex-wrap:wrap;align-items:center;gap:var(--gap);padding:6px;border-radius:16px;background:var(--c-surface-raised)}
.tb{position:relative;display:inline-grid;place-items:center;width:var(--s);height:var(--s);border-radius:var(--r);color:var(--e-tool-button-icon);
cursor:pointer;transition:background .12s ease-out,box-shadow .12s ease-out,border-radius .2s var(--spring),transform .15s ease-out}
.tb .ic{width:24px;height:24px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;transition:transform .3s var(--spring)}
.tb .ink{position:absolute;bottom:var(--ib);inset-inline-start:50%;width:14px;height:4px;margin-inline-start:-7px;border-radius:2px;
box-shadow:inset 0 0 0 1px var(--e-tool-button-ink-edge)}
.tb.inked .ic{margin-bottom:6px}
.tb.hover,.tb.pressed{background:var(--e-tool-button-highlight)}
.tb.pressed{transform:scale(.94)}
.tb.sel{background:var(--e-tool-button-selected-fill);color:var(--e-tool-button-selected-icon);box-shadow:inset 0 0 0 1.5px var(--e-tool-button-selected-edge)}
.tb.sel .ic{transform:translateY(-2px)}
.tb.focused{outline:2px solid var(--e-tool-button-focus);outline-offset:2px}
.tb.off{color:var(--e-tool-button-disabled);cursor:default}
.tb.off .ink{background:var(--e-tool-button-disabled)!important;box-shadow:none}
/* iPad and iPhone: 44 pt square buttons with 10 pt corners. */
.tbw.p-apple{--s:44px;--r:10px;--gap:4px;--ib:5px}
/* Android: Material 3 Expressive icon toggle buttons, 48 dp, round; a rounded square when checked. */
.tbw.p-android{--s:48px;--r:999px;--gap:2px;--ib:6px}
.tbw.p-android .tb.sel{--r:14px}
/* HarmonyOS: 40 vp buttons with 12 vp corners in a 48 vp target. */
.tbw.p-harmony{--s:40px;--r:12px;--gap:8px;--ib:3px}
"""


def button(name: str, label: str, ink, cls: str, attrs: str = "", rtl: bool = False) -> str:
    bar = f'<span class="ink" style="background:var(--e-tool-button-{ink})"></span>' if ink else ""
    return (f'<span class="{classes("tb", ink and "inked", cls)}" role="button" aria-label="{ar(label, rtl)}"{attrs}>'
            f'{icon(name)}{bar}</span>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    wrap = classes("tbw", f"p-{platform}")
    if state in ("finger-off", "finger-on"):
        on = state == "finger-on"
        hand = (f'<span class="{classes("tb", on and "sel")}" role="button" aria-pressed="{str(on).lower()}" '
                f'aria-label="{ar("Draw with finger", rtl)}" data-toggle="sel" data-press>{icon("hand")}</span>')
        return (f'<div class="{wrap}" role="toolbar">{hand}'
                f'<span class="tb" role="button" aria-label="{ar("Undo", rtl)}">{icon("undo")}</span></div>')
    dis = state == "disabled"
    pen_chosen = state == "selected"
    items = []
    for i, (name, label, ink) in enumerate(TOOLS):
        sel = not dis and ((i == 0 and pen_chosen) or (i == 1 and not pen_chosen))
        cls = classes(sel and "sel", dis and "off",
                      i == 0 and state == "hover" and "hover", i == 0 and state == "pressed" and "pressed",
                      i == 0 and state == "focused" and "focused")
        attrs = f' aria-pressed="{str(sel).lower()}"'
        attrs += ' aria-disabled="true"' if dis else ""
        attrs += ' data-toggle="sel"' if i < 2 else ""
        attrs += " data-press" if i == 0 else ""
        items.append(button(name, label, ink, cls, attrs, rtl))
    return f'<div class="{wrap}" role="toolbar" aria-label="{ar("Tools", rtl)}">{"".join(items)}</div>'


VARIANT_STATES = [
    ("selected", "Pen with ink bar, chosen"),
    ("finger-off", "Draw with finger: off"),
    ("finger-on", "Draw with finger: on"),
]
