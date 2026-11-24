# SPDX-License-Identifier: GPL-3.0-or-later
"""Text box: typed text on a handwritten page, its editing frame, and the on-page checkbox object with its offer."""

from ._common import classes, esc

AR = {
    "Acceleration is nearly constant": "التسارع ثابت تقريبًا",
    "measure each length 3 times": "قِس كل طول ٣ مرات",
    "plot T² against L": "ارسم T² مقابل L",
    "try L = 0.50 m": "جرّب L = 0.50 m",
    "Make a checkbox": "اجعله مربع اختيار",
    "Text box": "مربع نص",
    "Checkbox": "مربع اختيار",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.tbx-pg{width:100%;max-width:440px;padding:26px 26px 22px;display:grid;gap:14px;justify-items:start;border-radius:10px;
background-color:var(--c-page);background-image:repeating-linear-gradient(to bottom,transparent 0 31px,var(--c-template-line) 31px 32px);
background-position:0 8px;box-shadow:0 0 0 1px var(--c-outline)}
.tbx{position:relative;padding:6px 12px;font:400 calc(var(--fs,17px)*1.06)/1.4 var(--word);color:var(--e-text-box-text);cursor:text;
outline:1.5px solid transparent;outline-offset:0;transition:outline-color .15s ease-out}
.tbx .hd{position:absolute;top:50%;width:9px;height:24px;margin-top:-12px;border-radius:999px;background:var(--e-text-box-handle);
box-shadow:inset 0 0 0 1.5px var(--e-text-box-frame);opacity:0;transition:opacity .15s ease-out,width .15s}
.tbx .hd.s{inset-inline-start:-5px}.tbx .hd.e{inset-inline-end:-5px}
.tbx .cur{display:none;width:2px;height:1.15em;vertical-align:-.2em;margin-inline-start:1px;background:var(--e-text-box-cursor)}
.tbx.hover{outline:1px solid var(--e-text-box-frame)}
.tbx.edit{outline-color:var(--e-text-box-frame)}
.tbx.edit .hd{opacity:1}.tbx.edit .cur{display:inline-block;animation:tbx-blink 1s steps(1) infinite}
@keyframes tbx-blink{50%{opacity:0}}
.tbx.pressed{outline-color:var(--e-text-box-frame)}.tbx.pressed .hd{opacity:1}
.tbx.pressed .hd.e{width:12px;margin-inline-end:-1.5px;background:var(--e-text-box-frame)}
.tbx.focused{outline:2px solid var(--e-text-box-focus);outline-offset:2px}
.tbx.font{font-family:"Caveat","Bradley Hand","Segoe Print","Comic Sans MS",cursive;font-size:calc(var(--fs,17px)*1.3)}
.tbx-cl{display:grid;gap:10px}
.tbx-ln{display:flex;align-items:center;gap:12px;font:400 calc(var(--fs,17px)*1.15)/1.3 "Caveat","Bradley Hand","Segoe Print",cursive;color:var(--e-text-box-text)}
.tbx-cb{position:relative;flex:none;width:22px;height:22px;border-radius:4px;box-shadow:inset 0 0 0 2px var(--e-text-box-checkbox);cursor:pointer}
.tbx-cb svg{position:absolute;inset:-3px -6px -2px -2px;width:30px;height:28px;fill:none;stroke:var(--e-text-box-checkbox);stroke-width:2.6;
stroke-linecap:round;stroke-linejoin:round;opacity:0;transition:opacity .15s}
.tbx-cb.on svg{opacity:1}
.tbx-cb.focused{outline:2px solid var(--e-text-box-focus);outline-offset:3px}
.tbx-sq{flex:none;width:24px;height:24px}
.tbx-sq path{fill:none;stroke:var(--e-text-box-checkbox);stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.tbx-of{display:inline-flex;align-items:center;gap:6px;min-height:32px;padding:0 12px;border-radius:999px;cursor:pointer;
font:600 calc(var(--fs,17px)*.8)/1 var(--ui);background:var(--e-text-box-offer);color:var(--e-text-box-offer-label);
box-shadow:0 4px 12px rgba(0,0,0,.16);transform-origin:var(--from,left) center;transition:transform .2s var(--spring)}
[dir=rtl] .tbx-of{--from:right}
.tbx-of svg{width:16px;height:16px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
/* iPad and iPhone: the frame and round side handles of iPadOS text; UITextView's caret in our lasso color. */
.p-apple .tbx{border-radius:6px}
/* Android: square 4 dp frame corners; the Compose cursor brush in lasso; 48 dp handle targets. */
.p-android .tbx{border-radius:4px}.p-android .tbx-of{min-height:32px;border-radius:8px}
/* HarmonyOS: 8 vp frame corners; TextArea caretColor in lasso. */
.p-harmony .tbx{border-radius:8px}
"""

CHECK = '<svg viewBox="0 0 30 28" aria-hidden="true"><path d="M5 14.5l5.5 6L26 4"/></svg>'
SQUARE = '<svg class="tbx-sq" viewBox="0 0 24 24" aria-hidden="true"><path d="M4.5 5.2c5-.6 10.2-.8 15.3-.3.4 4.8.5 9.6.1 14.4-5 .5-10 .4-15-.1-.5-4.6-.6-9.3-.4-14z"/></svg>'
BOX_ICON = '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="4.5" y="4.5" width="15" height="15" rx="3"/><path d="M8.5 12.5l2.5 2.5 4.5-5"/></svg>'

VARIANT_STATES = [
    ("selected", "Editing frame"),
    ("v-font", "Font menu: the box shows each font as you choose"),
    ("v-checkbox", "Checkbox on the page"),
    ("v-offer", "Make a checkbox, next to a drawn square"),
]


def box(state, rtl) -> str:
    cls = {"hover": "hover", "pressed": "pressed", "selected": "edit", "focused": "focused", "v-font": "edit font"}.get(state, "")
    data = ' data-toggle="edit" data-press' if state == "rest" else ""
    ro = ' aria-readonly="true"' if state == "disabled" else ""
    return (f'<div class="{classes("tbx", cls)}" role="textbox" aria-label="{tr("Text box", rtl)}"{ro}{data}>'
            f'{tr("Acceleration is nearly constant", rtl)}<span class="cur"></span>'
            f'<span class="hd s"></span><span class="hd e"></span></div>')


def checkbox_line(text, rtl, *, on=False, cls="", data="") -> str:
    return (f'<div class="tbx-ln"><span class="{classes("tbx-cb", on and "on", cls)}" role="checkbox" '
            f'aria-checked="{str(on).lower()}" aria-label="{tr(text, rtl)}"{data}>{CHECK}</span>{tr(text, rtl)}</div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = f"p-{platform}"
    if state in ("v-checkbox", "checked"):
        data = ' data-toggle="on" data-press'
        lines = (checkbox_line("measure each length 3 times", rtl, on=True)
                 + checkbox_line("plot T² against L", rtl, on=state == "checked", data=data)
                 + checkbox_line("try L = 0.50 m", rtl))
        return f'<div class="tbx-pg {p}"><div class="tbx-cl">{lines}</div></div>'
    if state == "v-offer":
        return (f'<div class="tbx-pg {p}"><div class="tbx-ln">{SQUARE}{tr("plot T² against L", rtl)}</div>'
                f'<span class="tbx-of" role="button">{BOX_ICON}{tr("Make a checkbox", rtl)}</span></div>')
    return f'<div class="tbx-pg {p}">{box(state, rtl)}</div>'
