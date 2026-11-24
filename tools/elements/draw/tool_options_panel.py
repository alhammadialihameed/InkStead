# SPDX-License-Identifier: GPL-3.0-or-later
"""Tool options panel: eraser, tape, text box style and highlighter options; a bar at the top with the side rail."""

from ._common import classes, esc

AR = {
    "Eraser": "الممحاة", "Whole stroke": "الخط كاملًا", "Part": "جزء", "Size": "الحجم", "Erases": "تمحو",
    "Pen ink": "حبر القلم", "Highlighter": "القلم الفسفوري", "Shapes and images": "الأشكال والصور", "Clear page": "مسح الصفحة",
    "Tape": "الشريط", "Color": "اللون", "Pattern": "النقش", "Plain": "سادة", "Lined": "مسطر", "Grid": "شبكة",
    "Freehand": "يدوي", "Show all tape": "إظهار كل الشريط", "Text box": "مربع النص", "Font": "الخط", "Literata, 17": "Literata، ١٧",
    "Align": "المحاذاة", "Start": "البداية", "Center": "الوسط", "End": "النهاية", "Border": "حد", "Stroke": "خط",
    "Fill within lines": "تعبئة داخل الخطوط", "Gap that still closes": "الفجوة التي تُغلق", "Small": "صغيرة", "Medium": "متوسطة",
    "Large": "كبيرة", "Yellow": "أصفر", "Green": "أخضر", "Pink": "وردي", "Light blue": "أزرق فاتح", "Black": "أسود", "Blue": "أزرق",
    "Small size": "حجم صغير", "Medium size": "حجم متوسط", "Large size": "حجم كبير",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


PATHS = {
    "eraser": "M8.5 19.5L3.9 14.9a1.5 1.5 0 0 1 0-2.1l8.9-8.9a1.5 1.5 0 0 1 2.1 0l5.2 5.2a1.5 1.5 0 0 1 0 2.1L12 19.5z M8.2 8.6l7.2 7.2 M12 19.5h8",
    "pen": "M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3",
    "highlighter": "M8.5 13.5l7.3-9.2a1.4 1.4 0 0 1 2-.2l2.1 2.1a1.4 1.4 0 0 1-.2 2l-9.2 7.3z M8.5 13.5l-1 3.5 1.5 1.5 3.5-1 M7.5 18.5L5 21h4",
    "image": "M4 5h16v14H4z M4 16l5-5 4 4 2-2 5 5 M15.5 8.5a1.3 1.3 0 1 0 0 .01",
    "check": "M5 12.5l4.5 4.5L19 7.5",
    "chevron": "M6 9.5l6 6 6-6",
}


def icon(name: str, cls: str = "ic") -> str:
    return f'<svg class="{cls}" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.top{position:relative;display:grid;gap:10px;width:100%;max-width:320px;padding:14px;border-radius:var(--r);font-size:var(--fs,15px);
background:var(--e-tool-options-panel-fill);box-shadow:inset 0 0 0 1px var(--e-tool-options-panel-edge),0 10px 30px rgba(0,0,0,.16)}
.top .ic{width:22px;height:22px;flex:none;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.top .tt{font-weight:600;font-size:1.06em;color:var(--e-tool-options-panel-title)}
.top .gl{font-size:.8em;font-weight:600;color:var(--e-tool-options-panel-label);margin-bottom:-4px}
.top .ch{display:flex;flex-wrap:wrap;gap:2px;padding:3px;border-radius:18px;background:var(--e-tool-options-panel-track)}
.top .ch span{position:relative;flex:1 1 0;display:flex;align-items:center;justify-content:center;min-height:32px;padding:2px 10px;border-radius:999px;
text-align:center;font-size:.9em;font-weight:500;color:var(--e-tool-options-panel-label);cursor:pointer;transition:background .2s,box-shadow .2s}
.top .ch span.sel{background:var(--e-tool-options-panel-thumb);color:var(--e-tool-options-panel-text);font-weight:600;
box-shadow:inset 0 0 0 1px var(--e-tool-options-panel-choice-edge),0 2px 6px rgba(0,0,0,.1)}
.top .ch span.focused{outline:2px solid var(--e-tool-options-panel-focus);outline-offset:2px}
.top .ch b{display:block;border-radius:999px;background:var(--e-tool-options-panel-text)}
.top .row{display:flex;align-items:center;gap:10px;min-height:44px;margin:0 -8px;padding:0 8px;border-radius:10px;color:var(--e-tool-options-panel-text);cursor:pointer}
.top .row .lb{flex:1;min-width:0}
.top .row .ck{width:20px;height:20px;stroke:var(--e-tool-options-panel-check);stroke-width:2.4}
.top .row.hover,.top .row.pressed{background:var(--e-tool-options-panel-highlight)}
.top .row.danger{color:var(--e-tool-options-panel-danger);font-weight:600}
.top .row.off{color:var(--e-tool-options-panel-disabled);cursor:default}
.top .sws{display:flex;flex-wrap:wrap;gap:4px}
.top .sw{display:grid;place-items:center;width:40px;height:40px}
.top .sw i{display:block;width:26px;height:26px;border-radius:6px;box-shadow:inset 0 0 0 1px var(--e-tool-options-panel-ring)}
.top .sw.round i{border-radius:999px}
.top .sw.sel i{outline:2px solid var(--e-tool-options-panel-chosen);outline-offset:2px}
.top .arrow{position:absolute;bottom:-9px;inset-inline-start:calc(50% - 9px);width:18px;height:18px;transform:rotate(45deg);
background:var(--e-tool-options-panel-fill);box-shadow:1px 1px 0 0 var(--e-tool-options-panel-edge)}
/* iPad and iPhone: a popover with 20 pt corners and its arrow pointing at the tool. */
.top.p-apple{--r:20px}
/* Android: our popup with 16 dp corners and no arrow. */
.top.p-android{--r:16px}.top.p-android .arrow{display:none}
/* HarmonyOS: bindPopup with 16 vp corners and its arrow. */
.top.p-harmony{--r:16px}
.tob{position:relative;width:100%;max-width:400px;height:170px;border-radius:12px;overflow:hidden;background-color:var(--c-page);
background-image:repeating-linear-gradient(to bottom,transparent 0 23px,var(--c-template-line) 23px 24px);background-position:0 80px}
.tob .top{position:absolute;top:0;inset-inline:0;max-width:none;display:flex;flex-wrap:wrap;align-items:center;gap:8px 12px;padding:8px 12px;
border-radius:0;box-shadow:inset 0 -1px 0 var(--e-tool-options-panel-edge),0 4px 12px rgba(0,0,0,.1)}
.tob .top .ch{flex:0 1 auto}.tob .top .row{margin:0;min-height:36px}
"""


def choices(items, chosen, rtl, focus=None, dots=False):
    out = []
    for i, it in enumerate(items):
        inner = f'<b style="width:{it}px;height:{it}px"></b>' if dots else ar(it, rtl)
        label = ar(["Small size", "Medium size", "Large size"][i], rtl) if dots else ar(it, rtl)
        flip = ' data-toggle="sel"' if i < 2 and not dots else ""
        out.append(f'<span class="{classes(i == chosen and "sel", i == focus and "focused")}" role="radio" '
                   f'aria-checked="{str(i == chosen).lower()}" aria-label="{label}"{flip}>{inner}</span>')
    return f'<div class="ch" role="radiogroup">{"".join(out)}</div>'


def row(name, label, rtl, on=True, cls="", attrs=""):
    check = icon("check", "ic ck") if on else '<span class="ic"></span>'
    lead = icon(name) if name else ""
    return (f'<span class="{classes("row", cls)}" role="checkbox" aria-checked="{str(on).lower()}"{attrs}>{lead}'
            f'<span class="lb">{ar(label, rtl)}</span>{check}</span>')


def swatches(items, chosen, rtl, round_=False):
    return '<div class="sws" role="radiogroup">' + "".join(
        f'<span class="{classes("sw", round_ and "round", i == chosen and "sel")}" role="radio" aria-checked="{str(i == chosen).lower()}" '
        f'aria-label="{ar(n, rtl)}"><i style="background:var(--e-tool-options-panel-{t})"></i></span>' for i, (n, t) in enumerate(items)) + "</div>"


def card(body, platform, label, rtl):
    return (f'<div class="{classes("top", f"p-{platform}")}" role="dialog" aria-label="{ar(label, rtl)}">{body}'
            f'<span class="arrow" aria-hidden="true"></span></div>')


TAPE = [("Yellow", "hl-yellow"), ("Green", "hl-green"), ("Pink", "hl-pink"), ("Light blue", "hl-blue")]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "selected":
        body = (f'<span class="tt">{ar("Tape", rtl)}</span><span class="gl">{ar("Color", rtl)}</span>{swatches(TAPE, 0, rtl)}'
                f'<span class="gl">{ar("Pattern", rtl)}</span>{choices(["Plain", "Lined", "Grid"], 0, rtl)}'
                f'<span class="gl">{ar("Size", rtl)}</span>{choices([6, 10, 15], 1, rtl, dots=True)}'
                f'{row(None, "Freehand", rtl)}{row(None, "Show all tape", rtl, on=False)}')
        return card(body, platform, "Tape", rtl)
    if state == "textbox":
        body = (f'<span class="tt">{ar("Text box", rtl)}</span><span class="gl">{ar("Font", rtl)}</span>'
                f'<span class="row" role="button"><span class="lb">{ar("Literata, 17", rtl)}</span>{icon("chevron")}</span>'
                f'<span class="gl">{ar("Color", rtl)}</span>{swatches([("Black", "ink-black"), ("Blue", "ink-blue")], 0, rtl, True)}'
                f'<span class="gl">{ar("Align", rtl)}</span>{choices(["Start", "Center", "End"], 0, rtl)}'
                f'{row(None, "Border", rtl)}')
        return card(body, platform, "Text box", rtl)
    if state == "highlighter":
        body = (f'<span class="tt">{ar("Highlighter", rtl)}</span>{choices(["Stroke", "Fill within lines"], 1, rtl)}'
                f'<span class="gl">{ar("Size", rtl)}</span>{choices([6, 10, 15], 2, rtl, dots=True)}'
                f'<span class="gl">{ar("Gap that still closes", rtl)}</span>{choices(["Small", "Medium", "Large"], 1, rtl)}')
        return card(body, platform, "Highlighter", rtl)
    if state == "bar":
        body = (f'<span class="tt">{ar("Eraser", rtl)}</span>{choices(["Whole stroke", "Part"], 0, rtl)}'
                f'{choices([6, 10, 15], 1, rtl, dots=True)}<span class="row danger" role="button">{icon("eraser")}{ar("Clear page", rtl)}</span>')
        return f'<div class="tob"><div class="top p-{platform}" role="toolbar" aria-label="{ar("Eraser", rtl)}">{body}</div></div>'
    dis = state == "disabled"
    sub = state if state in ("hover", "pressed") else ""
    clear_cls = classes("row", "off" if dis else "danger")
    clear_attr = ' aria-disabled="true"' if dis else ""
    body = (f'<span class="tt">{ar("Eraser", rtl)}</span>'
            f'{choices(["Whole stroke", "Part"], 0, rtl, focus=1 if state == "focused" else None)}'
            f'<span class="gl">{ar("Size", rtl)}</span>{choices([6, 10, 15], 1, rtl, dots=True)}'
            f'<span class="gl">{ar("Erases", rtl)}</span>{row("pen", "Pen ink", rtl)}'
            f'{row("highlighter", "Highlighter", rtl, cls=sub, attrs=" data-press")}{row("image", "Shapes and images", rtl, on=False)}'
            f'<span class="{clear_cls}" role="button"{clear_attr}>{icon("eraser")}{ar("Clear page", rtl)}</span>')
    return card(body, platform, "Eraser", rtl)


VARIANT_STATES = [
    ("rest", "Eraser options"),
    ("selected", "Tape options"),
    ("textbox", "Text box style"),
    ("highlighter", "Highlighter: fill within lines"),
    ("bar", "Options bar at the top, with the side rail"),
]
