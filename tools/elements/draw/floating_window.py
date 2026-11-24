# SPDX-License-Identifier: GPL-3.0-or-later
"""Floating window: a tab lifted over the others, and the picture-in-picture window."""

from ._common import classes, esc

AR = {
    "Lecture 4.pdf": "المحاضرة ٤.pdf",
    "Pendulum demo.mov": "تجربة البندول.mov",
    "Move window": "نقل النافذة",
    "Dock beside": "إرساء بجانبها",
    "Close window": "إغلاق النافذة",
    "Pause": "إيقاف مؤقت",
    "Back to the note": "العودة إلى الملاحظة",
    "Resize": "تغيير الحجم",
    "2:14": "٢:١٤",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


PATHS = {
    "sidebar": "M4 5h16v14H4z M9.5 5v14",
    "close": "M6 6l12 12 M18 6L6 18",
    # Not in design/icons: drawn here as 24 by 24 line icons.
    "pause": "M8.5 6v12 M15.5 6v12",
    "back": "M4 5h16v14H4z M15 9l-5 5 M10 9.5V14h4.5",
}


def ic(name: str) -> str:
    return f'<svg class="ic" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.fww{position:relative;width:100%;max-width:520px;height:250px;border-radius:12px;overflow:hidden;background:var(--c-surface);font-size:var(--fs,15px)}
.fww .bg{position:absolute;inset:12px 12px 0;border-radius:6px 6px 0 0;background-color:var(--c-page);
background-image:repeating-linear-gradient(to bottom,transparent 0 13px,var(--c-template-line) 13px 14px);background-position:0 30px}
.fw{position:absolute;top:22px;inset-inline-end:22px;width:min(230px,70%);display:grid;background:var(--e-floating-window-fill);
box-shadow:inset 0 0 0 1px var(--e-floating-window-edge),0 12px 32px rgba(0,0,0,.22);border-radius:var(--r);
transition:transform .35s var(--spring),box-shadow .2s ease-out,inset-inline-end .35s var(--spring),top .35s var(--spring)}
.fw.moved{top:120px;inset-inline-end:calc(100% - 22px - min(230px,70%))}
.fw.pressed{transform:scale(1.03);box-shadow:inset 0 0 0 1px var(--e-floating-window-edge),0 22px 48px rgba(0,0,0,.3)}
.fw.focused{outline:2px solid var(--e-floating-window-focus);outline-offset:2px}
.fw .grab{justify-self:center;display:grid;place-items:center;width:64px;height:16px;cursor:grab}
.fw .grab i{display:block;width:36px;height:5px;border-radius:999px;background:var(--e-floating-window-grab);transition:width .15s ease-out}
.fw.hover .grab i{width:48px}
.fw.pressed .grab i{background:var(--e-floating-window-grab-active);width:48px}
.fw .hd{display:flex;align-items:center;gap:2px;padding:0 4px 4px 12px;min-width:0}
.fw .hd b{flex:1;min-width:0;font-weight:600;color:var(--e-floating-window-title);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.fw .bt{display:grid;place-items:center;flex:none;width:36px;height:36px;border-radius:999px;color:var(--e-floating-window-button)}
.fw .bt.off{color:var(--e-floating-window-disabled)}
.fw svg.ic{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.fw .ct{height:96px;margin:0 8px 8px;border-radius:calc(var(--r) - 6px);background-color:var(--e-floating-window-page);
background-image:repeating-linear-gradient(to bottom,transparent 0 11px,var(--e-floating-window-line) 11px 12px);background-position:0 8px}
.fw .md{height:104px;margin:8px 8px 0;border-radius:calc(var(--r) - 6px);background:var(--e-floating-window-media)}
.fw .pb{display:flex;align-items:center;gap:8px;padding:6px 8px 8px}
.fw .pb .tm{font-size:.8em;font-variant-numeric:tabular-nums;color:var(--e-floating-window-time)}
.fw .tr{flex:1;height:4px;border-radius:2px;background:var(--e-floating-window-track);overflow:hidden}
.fw .tr i{display:block;width:30%;height:100%;background:var(--e-floating-window-progress)}
.fw .cn{position:absolute;bottom:3px;inset-inline-end:3px;width:16px;height:16px;border-bottom:2.5px solid var(--e-floating-window-corner);
border-inline-end:2.5px solid var(--e-floating-window-corner);border-end-end-radius:calc(var(--r) - 3px)}
.fw.pip .cn{display:none}
/* iPad: 16 pt corners, a 36 by 5 pt grab bar like a sheet's. */
.fww.p-apple .fw{--r:16px}
/* Android: 28 dp corners (extra large), 48 dp buttons. */
.fww.p-android .fw{--r:28px}.fww.p-android .fw .bt{width:44px;height:44px}
.fww.p-android .fw .hd{padding-inline-start:16px}
/* HarmonyOS: 24 vp corners (HDS floating panels). */
.fww.p-harmony .fw{--r:24px}
"""


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    pip = state == "pip"
    cls = classes("fw", pip and "pip", state == "hover" and "hover", state == "pressed" and "pressed",
                  state == "focused" and "focused")
    if pip:
        head = (f'<div class="hd"><b>{ar("Pendulum demo.mov", rtl)}</b>'
                f'<span class="bt" role="button" aria-label="{ar("Close window", rtl)}">{ic("close")}</span></div>')
        body = (f'<div class="md"></div><div class="pb"><span class="bt" role="button" aria-label="{ar("Pause", rtl)}">{ic("pause")}</span>'
                f'<span class="tm">{ar("2:14", rtl)}</span><span class="tr"><i></i></span>'
                f'<span class="bt" role="button" aria-label="{ar("Back to the note", rtl)}">{ic("back")}</span></div>')
        name = "Pendulum demo.mov"
    else:
        off = state == "disabled"
        dis = ' aria-disabled="true"' if off else ""
        dock = (f'<span class="{classes("bt", off and "off")}" role="button" aria-label="{ar("Dock beside", rtl)}"'
                f'{dis}>{ic("sidebar")}</span>')
        head = (f'<div class="hd"><b>{ar("Lecture 4.pdf", rtl)}</b>{dock}'
                f'<span class="bt" role="button" aria-label="{ar("Close window", rtl)}">{ic("close")}</span></div>')
        body = f'<div class="ct"></div><span class="cn" role="button" aria-label="{ar("Resize", rtl)}"></span>'
        name = "Lecture 4.pdf"
    return (f'<div class="{classes("fww", f"p-{platform}")}"><div class="bg"></div>'
            f'<div class="{cls}" role="group" aria-label="{ar(name, rtl)}" data-toggle="moved" data-press>'
            f'<span class="grab" role="button" aria-label="{ar("Move window", rtl)}"><i></i></span>{head}{body}</div></div>')


VARIANT_STATES = [
    ("rest", "Floating tab"),
    ("pip", "Picture in picture"),
]
