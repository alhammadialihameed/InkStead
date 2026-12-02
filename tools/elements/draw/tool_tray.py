# SPDX-License-Identifier: GPL-3.0-or-later
"""Tool tray: the floating pen tray, the side rail, the docked bar, the iPhone floating bar and pen fan,
the collapsed HarmonyOS pen panel and More tools."""

import math

from ._common import classes, esc

AR = {
    "Tools": "الأدوات", "Ballpoint pen, black": "قلم حبر جاف، أسود", "Fountain pen, blue": "قلم حبر، أزرق",
    "Highlighter, yellow, 8 mm": "قلم فسفوري، أصفر، ٨ مم", "Eraser": "ممحاة", "Lasso": "أداة التحديد",
    "Black": "أسود", "Blue": "أزرق", "Red": "أحمر", "Yellow": "أصفر", "Green": "أخضر", "Pink": "وردي",
    "More colors": "ألوان أخرى", "More tools": "أدوات أخرى", "Collapse pen panel": "طي لوحة القلم",
    "Open pen panel": "فتح لوحة القلم", "Pen, blue": "قلم، أزرق", "Highlighter": "قلم فسفوري", "Pencil": "قلم رصاص",
    "Ruler": "مسطرة", "Width, 0.5 mm": "السُّمك، ٠٫٥ مم", "Draw with finger": "الرسم بالإصبع", "8": "٨",
    "Inserts": "إدراج", "Aids": "أدوات مساعدة", "Text": "نص", "Image": "صورة", "Shapes": "أشكال",
    "Edit the tray": "تعديل الشريط",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# From design/icons; the hand and the grip are drawn here (24 by 24, stroke 1.75).
PATHS = {
    "pen": "M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3",
    "pencil": "M4.5 19.5l1.1-4.6L15.6 4.9a2 2 0 0 1 2.8 0l.7.7a2 2 0 0 1 0 2.8L9.1 18.4z M14.2 6.3l3.5 3.5 M5.6 14.9l3.5 3.5",
    "highlighter": "M8.5 13.5l7.3-9.2a1.4 1.4 0 0 1 2-.2l2.1 2.1a1.4 1.4 0 0 1-.2 2l-9.2 7.3z M8.5 13.5l-1 3.5 1.5 1.5 3.5-1 M7.5 18.5L5 21h4",
    "eraser": "M8.5 19.5L3.9 14.9a1.5 1.5 0 0 1 0-2.1l8.9-8.9a1.5 1.5 0 0 1 2.1 0l5.2 5.2a1.5 1.5 0 0 1 0 2.1L12 19.5z M8.2 8.6l7.2 7.2 M12 19.5h8",
    "lasso": "M12 4.5c4.4 0 8 2.1 8 4.7s-3.6 4.6-8 4.6-8-2-8-4.6 3.6-4.7 8-4.7z M7.4 13.1c-1 .6-1.5 1.5-1.2 2.4.5 1.6 2.6 1.9 3.2 3.5.3.7.1 1.4-.4 2",
    "ruler": "M3.5 15.5l12-12 5 5-12 12z M7 12l2 2 M9.8 9.2l1.5 1.5 M12.6 6.4l2 2 M6.2 14.8l1.2 1.2",
    "text": "M5 6.5v-2h14v2 M12 4.5v15 M9 19.5h6",
    "image": "M4 5h16v14H4z M4 16l5-5 4 4 2-2 5 5 M15.5 8.5a1.3 1.3 0 1 0 0 .01",
    "shapes": "M4 4h7v7H4z M17.5 13.5a3.5 3.5 0 1 1 0 7 3.5 3.5 0 0 1 0-7z M17.5 3.5l4 7h-8z M4 20.5l7-7",
    "more": "M6 12h.01 M12 12h.01 M18 12h.01",
    "hand": ("M8 12.5V6.2a1.4 1.4 0 0 1 2.8 0V11 M10.8 10.5V4.9a1.4 1.4 0 0 1 2.8 0v5.6 M13.6 10.5V5.9a1.4 1.4 0 0 1 2.8 0"
             "V11 M16.4 11V8.4a1.4 1.4 0 0 1 2.8 0v5.1a7 7 0 0 1-7 7h-.6a6.4 6.4 0 0 1-5-2.4L4.4 14.7a1.4 1.4 0 0 1 2.1-1.8"
             "L8 14.5"),
    "grip": "M10 7v10 M14 7v10",
}


def icon(name: str) -> str:
    more = ' style="stroke-width:3"' if name == "more" else ""
    return f'<svg class="ic" viewBox="0 0 24 24" aria-hidden="true"{more}><path d="{PATHS[name]}"/></svg>'


BARREL = '<rect class="b" x="10" y="28" width="20" height="68" rx="4"/>'
BAND = '<rect class="k" x="10" y="28" width="20" height="7"/>'
TOPS = {
    "ballpoint": '<path class="b" d="M13 30L20 9l7 21z"/><path class="k" d="M18.4 14L20 8l1.6 6z"/>' + BARREL + BAND,
    "fountain": '<path class="k e" d="M12 30c0-11 8-26 8-26s8 15 8 26z"/><path class="slit" d="M20 10v14"/>' + BARREL + BAND,
    "highlighter": '<path class="k e" d="M11 30V14l18-7v23z"/>' + BARREL + BAND,
    "eraser": '<rect class="er" x="10" y="9" width="20" height="24" rx="6"/>' + BARREL,
    "lasso": '<ellipse class="ls" cx="20" cy="15" rx="12" ry="8"/>' + BARREL + '<rect class="lb" x="10" y="28" width="20" height="7"/>',
}

PENS = [("ballpoint", "Ballpoint pen, black", "ink-black"), ("fountain", "Fountain pen, blue", "ink-blue"),
        ("highlighter", "Highlighter, yellow, 8 mm", "hl-yellow"), ("eraser", "Eraser", None), ("lasso", "Lasso", None)]

CSS = """
.tt{position:relative;width:100%;max-width:400px;border-radius:12px;overflow:hidden;background:var(--c-surface);font-size:var(--fs,15px);container-type:inline-size}
.tt .pg{position:absolute;inset:10px 18px -12px;border-radius:4px;background-color:var(--c-page);
background-image:repeating-linear-gradient(to bottom,transparent 0 17px,var(--c-template-line) 17px 18px);background-position:0 26px}
.tt.main{height:150px;display:flex;align-items:flex-end;justify-content:center;padding-bottom:14px}
.tt .ic{width:24px;height:24px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
/* The tray: Liquid Glass drawn as its solid fallback, a 1 pt edge and a shadow. */
.tray{position:relative;display:inline-flex;align-items:flex-end;gap:2px;height:64px;padding:0 var(--tp);border-radius:var(--tr);
background:var(--e-tool-tray-fill);box-shadow:inset 0 0 0 1px var(--e-tool-tray-edge),0 8px 24px rgba(0,0,0,.16);overflow:hidden}
.tray .pen{position:relative;display:block;width:28px;height:67px;border-radius:8px 8px 0 0;transform:translateY(24px);cursor:pointer;
transition:transform .3s var(--spring),background .12s ease-out}
.tray .pen.sel{transform:translateY(4px)}
.tray .pen svg{display:block;width:28px;height:67px;overflow:visible}
.tray .pen .b{fill:var(--e-tool-tray-barrel);stroke:var(--e-tool-tray-pen-edge);stroke-width:1.4}
.tray .pen .k{fill:var(--ink)}.tray .pen .e{stroke:var(--e-tool-tray-pen-edge);stroke-width:1.4}
.tray .pen .slit{stroke:var(--e-tool-tray-barrel);stroke-width:1.4}
.tray .pen .er{fill:var(--e-tool-tray-highlight);stroke:var(--e-tool-tray-pen-edge);stroke-width:1.4}
.tray .pen .ls{fill:none;stroke:var(--e-tool-tray-lasso);stroke-width:2.6;stroke-dasharray:4 3}
.tray .pen .lb{fill:var(--e-tool-tray-lasso)}
.tray .pen .wn{position:absolute;top:28px;inset-inline:3px;padding:1px 0;border-radius:3px;text-align:center;background:var(--e-tool-tray-plate);
color:var(--e-tool-tray-number);font:600 calc(var(--fs,15px)*.66)/1.2 var(--ui)}
.tray .pen.hover,.tray .pen.pressed{background:var(--e-tool-tray-highlight)}
.tray .pen.pressed{transform:translateY(26px)}
.tray .pen.focused{outline:2px solid var(--e-tool-tray-focus);outline-offset:-2px}
.tray.off .pen .b,.tray.off .pen .e,.tray.off .pen .er{stroke:var(--e-tool-tray-disabled)}
.tray.off .pen .k,.tray.off .pen .lb{fill:var(--e-tool-tray-disabled)}.tray.off .pen .ls{stroke:var(--e-tool-tray-disabled)}
.tray .cols{display:flex;align-items:center;gap:6px;align-self:center;margin-inline:8px 2px}
.tt .sw{display:block;width:22px;height:22px;flex:none;border-radius:999px;box-shadow:inset 0 0 0 1px var(--e-tool-tray-swatch-ring);
outline:0 solid var(--e-tool-tray-chosen);outline-offset:0;transition:outline-offset .12s,outline-width .12s}
.tt .sw.sq{border-radius:5px}
.tt .sw.sel{outline-width:2px;outline-offset:2px}
.tt .wheel{background:conic-gradient(var(--e-tool-tray-ink-red),var(--e-tool-tray-ink-orange),var(--e-tool-tray-hl-yellow),
var(--e-tool-tray-ink-green),var(--e-tool-tray-ink-light-blue),var(--e-tool-tray-ink-blue),var(--e-tool-tray-ink-purple),var(--e-tool-tray-ink-red))}
.tray.off .sw{background:var(--e-tool-tray-highlight)!important;box-shadow:inset 0 0 0 1px var(--e-tool-tray-disabled);outline:0}
.tt .btn{display:inline-grid;place-items:center;width:40px;height:40px;flex:none;border-radius:999px;color:var(--e-tool-tray-icon);align-self:center}
.tray .grip{width:24px;color:var(--e-tool-tray-muted);margin-inline-start:2px}
/* iPad and iPhone: a Liquid Glass tray with 22 pt corners. */
.tt.p-apple .tray{--tr:22px;--tp:12px}
/* Android: Material 3 Expressive floating toolbar shape, full round, 3 dp shadow. */
.tt.p-android .tray{--tr:999px;--tp:20px}
/* HarmonyOS: the floating pen panel with 16 vp corners and a grip that collapses it. */
.tt.p-harmony .tray{--tr:16px;--tp:10px}
.tt.p-harmony .tray .grip{display:inline-grid}
.tt:not(.p-harmony) .tray .grip{display:none}
/* Tool buttons in the rail, the docked bar and the iPhone bar. */
.tt .tb{position:relative;display:inline-grid;place-items:center;width:var(--b,44px);height:var(--b,44px);flex:none;border-radius:10px;color:var(--e-tool-tray-icon)}
.tt .tb .ink{position:absolute;bottom:5px;inset-inline-start:50%;width:14px;height:4px;margin-inline-start:-7px;border-radius:2px;
box-shadow:inset 0 0 0 1px var(--e-tool-tray-swatch-ring)}
.tt .tb.inked .ic{margin-bottom:6px}
.tt .tb.sel{background:var(--e-tool-tray-selected-fill);color:var(--e-tool-tray-selected-icon);box-shadow:inset 0 0 0 1.5px var(--e-tool-tray-selected-edge)}
.tt .tb.sel .ic{transform:translateY(-2px)}
.tt .dot{display:block;width:8px;height:8px;border-radius:999px;background:var(--e-tool-tray-icon)}
.tt .bar{position:absolute;display:flex;align-items:center;gap:6px;background:var(--e-tool-tray-fill);
box-shadow:inset 0 0 0 1px var(--e-tool-tray-edge),0 8px 24px rgba(0,0,0,.16)}
.tt.rail{height:390px}
/* The rail set to Right: a physical side, in Arabic too (Ali, 3 Dec). */
.tt.rail .pg{inset-block:10px -12px;left:18px;right:90px}
.tt.rail .bar{top:12px;bottom:12px;right:12px;width:56px;flex-direction:column;justify-content:flex-start;padding:6px 0;border-radius:16px}
.tt.rail .sw{margin:4px 0}
.tt.docked{height:150px}
.tt.docked .pg{top:72px}
.tt.docked .bar{top:0;inset-inline:0;height:56px;padding:0 8px;border-radius:0;box-shadow:inset 0 -1px 0 var(--e-tool-tray-edge);--b:40px}
.tt.docked .bar .gap{flex:1}
.tt.phone{height:170px}
.tt.phone{display:flex;align-items:flex-end;justify-content:center;padding-bottom:14px}
.tt.phone .bar{position:relative;height:56px;padding:0 6px;border-radius:22px;gap:2px}
.tt.fan,.tt.collapsed{height:300px}
.tt.fan .arc{position:absolute;inset-block-end:0;inset-inline-start:0;width:270px;height:300px}
.tt.fan .fi,.tt.collapsed .fi{position:absolute;display:grid;place-items:center;width:48px;height:48px;margin:-24px 0 0 -24px;border-radius:999px;
background:var(--e-tool-tray-fill);color:var(--e-tool-tray-icon);box-shadow:inset 0 0 0 1px var(--e-tool-tray-edge),0 4px 14px rgba(0,0,0,.16)}
.tt.fan .fi.sel{background:var(--e-tool-tray-selected-fill);color:var(--e-tool-tray-selected-icon);
box-shadow:inset 0 0 0 1.5px var(--e-tool-tray-selected-edge),0 4px 14px rgba(0,0,0,.16)}
.tt.fan .fi .ink,.tt.collapsed .fi .ink{position:absolute;bottom:7px;width:14px;height:4px;border-radius:2px;box-shadow:inset 0 0 0 1px var(--e-tool-tray-swatch-ring)}
.tt.fan .fi.inked .ic,.tt.collapsed .fi .ic{margin-bottom:6px}
.tt.collapsed .fi{inset-inline-end:16px;bottom:16px;margin:0;width:48px;height:48px}
.tt.more{background:none;overflow:visible}
@container (max-width:350px){.tt .tray,.tt.phone .bar,.tt.docked .bar,.tt.fan .arc{zoom:.86}}
@container (max-width:300px){.tt .tray,.tt.phone .bar,.tt.docked .bar,.tt.fan .arc{zoom:.74}}
@container (max-width:250px){.tt .tray,.tt.phone .bar,.tt.docked .bar,.tt.fan .arc{zoom:.64}}
.mt{display:grid;gap:10px;padding:14px;border-radius:16px;background:var(--e-tool-tray-fill);box-shadow:inset 0 0 0 1px var(--e-tool-tray-edge),0 8px 24px rgba(0,0,0,.14)}
.mt .gl{font-size:calc(var(--fs,15px)*.8);font-weight:600;color:var(--e-tool-tray-muted)}
.mt .tiles{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:8px}
.mt .tile{display:grid;justify-items:center;gap:4px;padding:10px 4px;border-radius:12px;background:var(--e-tool-tray-tile);color:var(--e-tool-tray-icon);
font-size:calc(var(--fs,15px)*.86);text-align:center;overflow-wrap:anywhere}
.mt .row{display:flex;align-items:center;gap:10px;min-height:44px;color:var(--e-tool-tray-icon)}
"""


def pen(kind: str, label: str, ink, cls: str, attrs: str, rtl: bool) -> str:
    style = f' style="--ink:var(--e-tool-tray-{ink})"' if ink else ""
    num = f'<span class="wn" aria-hidden="true">{ar("8", rtl)}</span>' if kind == "highlighter" else ""
    return (f'<span class="{classes("pen", cls)}" role="radio" aria-label="{ar(label, rtl)}"{attrs}{style}>'
            f'<svg viewBox="0 0 40 96" aria-hidden="true">{TOPS[kind]}</svg>{num}</span>')


def swatches(hl: bool, rtl: bool, wheel: bool = True) -> str:
    cols = [("Yellow", "hl-yellow"), ("Green", "hl-green"), ("Pink", "hl-pink")] if hl else \
        [("Black", "ink-black"), ("Blue", "ink-blue"), ("Red", "ink-red")]
    out = "".join(f'<span class="{classes("sw", hl and "sq", i == 0 and "sel")}" role="radio" aria-checked="{str(i == 0).lower()}" '
                  f'aria-label="{ar(n, rtl)}" style="background:var(--e-tool-tray-{t})"></span>' for i, (n, t) in enumerate(cols))
    if wheel:
        out += f'<span class="sw wheel" role="button" aria-label="{ar("More colors", rtl)}"></span>'
    return out


def tb(name: str, label: str, rtl: bool, ink=None, sel: bool = False) -> str:
    bar = f'<span class="ink" style="background:var(--e-tool-tray-{ink})"></span>' if ink else ""
    pressed = f' aria-pressed="{str(sel).lower()}"' if ink or sel else ""
    return (f'<span class="{classes("tb", ink and "inked", sel and "sel")}" role="button" aria-label="{ar(label, rtl)}"{pressed}>'
            f'{icon(name)}{bar}</span>')


def more_btn(rtl: bool) -> str:
    return f'<span class="btn" role="button" aria-label="{ar("More tools", rtl)}">{icon("more")}</span>'


def tray(state: str, platform: str, rtl: bool) -> str:
    dis = state == "disabled"
    hl = state == "selected"
    chosen = -1 if dis else (2 if hl else 0)
    pens = []
    for i, (kind, label, ink) in enumerate(PENS):
        cls = classes(i == chosen and "sel", i == 1 and state == "hover" and "hover", i == 3 and state == "pressed" and "pressed",
                      i == 1 and state == "focused" and "focused")
        attrs = f' aria-checked="{str(i == chosen).lower()}"'
        attrs += ' aria-disabled="true"' if dis else ""
        attrs += ' data-toggle="sel"' if i in (0, 2) else ""
        attrs += " data-press" if i == 3 else ""
        pens.append(pen(kind, label, ink, cls, attrs, rtl))
    grip = f'<span class="btn grip" role="button" aria-label="{ar("Collapse pen panel", rtl)}">{icon("grip")}</span>'
    return (f'<div class="{classes("tt", "main", f"p-{platform}")}"><div class="pg"></div>'
            f'<div class="{classes("tray", dis and "off")}" role="toolbar" aria-label="{ar("Tools", rtl)}">{"".join(pens)}'
            f'<span class="cols">{swatches(hl, rtl)}</span>{more_btn(rtl)}{grip}</div></div>')


def fan(rtl: bool) -> str:
    items = [("pen", "Pen, blue", "ink-blue"), ("pencil", "Pencil", "ink-gray"), ("highlighter", "Highlighter", "hl-yellow"),
             ("eraser", "Eraser", None), ("lasso", "Lasso", None), ("ruler", "Ruler", None), ("more", "More tools", None)]
    ox, oy, r = 46, 254, 190
    out = []
    for i, (name, label, ink) in enumerate(items):
        a = math.radians(90 - i * 90 / (len(items) - 1))
        x, y = ox + r * math.cos(a), oy - r * math.sin(a)
        bar = f'<span class="ink" style="background:var(--e-tool-tray-{ink})"></span>' if ink else ""
        out.append(f'<span class="{classes("fi", ink and "inked", i == 0 and "sel")}" role="button" aria-label="{ar(label, rtl)}" '
                   f'style="inset-inline-start:{x:.1f}px;top:{y:.1f}px">{icon(name)}{bar}</span>')
    hub = (f'<span class="fi inked sel" role="button" aria-label="{ar("Pen, blue", rtl)}" style="inset-inline-start:{ox}px;top:{oy}px">'
           f'{icon("pen")}<span class="ink" style="background:var(--e-tool-tray-ink-blue)"></span></span>')
    return f'<div class="tt fan"><div class="pg"></div><div class="arc">{"".join(out)}{hub}</div></div>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "rail":
        body = (tb("pen", "Pen, blue", rtl, "ink-blue", True) + tb("highlighter", "Highlighter", rtl, "hl-yellow")
                + tb("eraser", "Eraser", rtl) + tb("lasso", "Lasso", rtl) + swatches(False, rtl, wheel=False) + more_btn(rtl))
        return f'<div class="tt rail"><div class="pg"></div><div class="bar" role="toolbar" aria-label="{ar("Tools", rtl)}">{body}</div></div>'
    if state == "docked":
        body = (tb("pen", "Pen, blue", rtl, "ink-blue", True) + tb("highlighter", "Highlighter", rtl, "hl-yellow")
                + tb("eraser", "Eraser", rtl) + '<span class="gap"></span>' + swatches(False, rtl, wheel=False)
                + f'<span class="btn" role="button" aria-label="{ar("Width, 0.5 mm", rtl)}"><span class="dot"></span></span>'
                + more_btn(rtl))
        return f'<div class="tt docked"><div class="pg"></div><div class="bar" role="toolbar" aria-label="{ar("Tools", rtl)}">{body}</div></div>'
    if state == "phone":
        body = (tb("pen", "Pen, blue", rtl, "ink-blue", True) + swatches(False, rtl)
                + f'<span class="btn" role="button" aria-label="{ar("Width, 0.5 mm", rtl)}"><span class="dot"></span></span>'
                + more_btn(rtl) + tb("hand", "Draw with finger", rtl, sel=False))
        return f'<div class="tt phone"><div class="pg"></div><div class="bar" role="toolbar" aria-label="{ar("Tools", rtl)}">{body}</div></div>'
    if state == "fan":
        return fan(rtl)
    if state == "collapsed":
        return (f'<div class="tt collapsed"><div class="pg"></div><span class="fi" role="button" aria-label="{ar("Open pen panel", rtl)}">'
                f'{icon("pen")}<span class="ink" style="background:var(--e-tool-tray-ink-blue)"></span></span></div>')
    if state == "more":
        def tile(name, label):
            return f'<span class="tile" role="button">{icon(name)}<span>{ar(label, rtl)}</span></span>'
        return (f'<div class="tt more"><div class="mt" role="dialog" aria-label="{ar("More tools", rtl)}">'
                f'<span class="gl">{ar("Inserts", rtl)}</span><div class="tiles">{tile("text", "Text")}{tile("image", "Image")}'
                f'{tile("shapes", "Shapes")}</div><span class="gl">{ar("Aids", rtl)}</span><div class="tiles">{tile("ruler", "Ruler")}'
                f'{tile("lasso", "Lasso")}{tile("pencil", "Pencil")}</div>'
                f'<span class="row" role="button">{icon("pen")}{ar("Edit the tray", rtl)}</span></div></div>')
    return tray(state, platform, rtl)


VARIANT_STATES = [
    ("rest", "Floating tray (iPad, Liquid Glass fallback)"),
    ("rail", "Side rail"),
    ("docked", "Docked on top"),
    ("phone", "iPhone floating bar"),
    ("fan", "Pen fan (iPhone)"),
    ("collapsed", "HarmonyOS pen panel, collapsed"),
    ("more", "More tools"),
]
