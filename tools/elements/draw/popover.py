# SPDX-License-Identifier: GPL-3.0-or-later
"""Popover: a small floating panel anchored to the thing that opened it (pen settings, card mark, speaker name)."""

from ._common import classes, esc

AR = {
    "Ballpoint pen": "قلم حبر جاف",
    "Width": "السُّمك",
    "Fine": "رفيع",
    "Medium": "متوسط",
    "Bold": "عريض",
    "Pressure changes width": "الضغط يغيّر السُّمك",
    "On": "مفعّل",
    "Reset": "إعادة الضبط",
    "Card": "بطاقة",
    "Physics deck": "مجموعة الفيزياء",
    "What sets a pendulum's period?": "ما الذي يحدد زمن دورة البندول؟",
    "Due tomorrow": "مستحقة غدًا",
    "Edit card": "تعديل البطاقة",
    "Speaker 2": "المتحدث ٢",
    "Who is speaking?": "من المتحدث؟",
    "Lecturer": "المحاضر",
    "Me": "أنا",
    "New name": "اسم جديد",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CHECK = '<svg class="pop-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'
PLUS = '<svg class="pop-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14 M5 12h14"/></svg>'

CSS = """
.pop-wrap{display:grid;justify-items:center;width:100%;padding:8px 0}
.pop{position:relative;display:grid;gap:12px;width:100%;max-width:290px;padding:var(--pad);border-radius:var(--r);font-family:var(--ui);
background:var(--e-popover-panel);box-shadow:inset 0 0 0 1px var(--e-popover-edge),0 10px 30px rgba(0,0,0,.18);
color:var(--e-popover-text);transform-origin:50% 0;transition:transform .25s ease-out,opacity .25s ease-out}
.pop.out{transform:scale(.94);opacity:0}
.pop .pop-i{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round;flex:none}
.pop h3{margin:0;font:600 var(--fs,17px)/1.25 var(--ui);color:var(--e-popover-title)}
.pop h3 small{display:block;font-weight:400;font-size:calc(var(--fs,17px)*.76);color:var(--e-popover-label)}
.pop .gl{font:500 calc(var(--fs,17px)*.72)/1.3 var(--ui);letter-spacing:.03em;text-transform:var(--gcase,uppercase);
color:var(--e-popover-label);margin-bottom:6px}
.pop .opts{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:8px}
.pop .op{position:relative;display:grid;justify-items:center;gap:6px;padding:10px 4px 8px;border-radius:12px;background:var(--e-popover-option);
font:500 calc(var(--fs,17px)*.76)/1.2 var(--ui);color:var(--e-popover-text);cursor:pointer;text-align:center;
transition:box-shadow .2s ease-out}
.pop .op b{display:block;border-radius:999px;background:var(--e-popover-option-icon)}
.pop .op.sel{box-shadow:inset 0 0 0 2px var(--e-popover-selected-edge);font-weight:600}
.pop .op.hover::after,.pop .op.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-popover-text);opacity:.06}
.pop .op.pressed::after{opacity:.12}
.pop .op.pressed{transform:scale(.97)}
.pop .op.focused{outline:2px solid var(--e-popover-focus);outline-offset:2px}
.pop .ln{display:flex;align-items:center;justify-content:space-between;gap:10px;min-height:40px;font-size:calc(var(--fs,17px)*.88)}
.pop .ln em{font-style:normal;color:var(--e-popover-label)}
.pop .ft{display:flex;justify-content:flex-end}
.pop .tb{display:inline-flex;align-items:center;gap:6px;min-height:36px;padding:0 10px;border-radius:999px;
font:500 calc(var(--fs,17px)*.88)/1.2 var(--ui);color:var(--e-popover-action);cursor:pointer}
.pop .tb.dis{color:var(--e-popover-action-disabled);cursor:default}
.pop .nm{display:flex;align-items:center;gap:10px;min-height:44px;padding:0 10px;border-radius:10px;font-size:calc(var(--fs,17px)*.94)}
.pop .nm .tk{margin-inline-start:auto;color:var(--e-popover-selected-edge)}
.pop .nm.sel{box-shadow:inset 0 0 0 1.5px var(--e-popover-selected-edge);font-weight:600}
.pop q{display:block;quotes:none;font-size:calc(var(--fs,17px)*.94);line-height:1.35}
/* iPad and iPhone (iOS 26): a popover in Liquid Glass (P4 clear) anchored to its tool, no arrow, 24 pt corners;
   drawn as the solid fallback. On iPhone it stays a popover (.presentationCompactAdaptation(.popover)). */
.pop.p-apple{--pad:16px;--r:24px}
/* Android: our panel in a Popup, 16 dp corners and Material's level 3 shadow; group labels in sentence case. */
.pop.p-android{--pad:16px;--r:16px;--gcase:none}
/* HarmonyOS: bindPopup with our builder: 20 vp corners and the popup's arrow toward its anchor. */
.pop.p-harmony{--pad:16px;--r:20px;--gcase:none;margin-top:8px}
.pop.p-harmony::before{content:"";position:absolute;top:-7px;left:50%;width:14px;height:14px;margin-left:-7px;transform:rotate(45deg);
background:var(--e-popover-panel);box-shadow:-1px -1px 0 var(--e-popover-edge);border-radius:2px 0 0 0}
"""

VARIANT_STATES = [("v-card", "Card mark details"), ("v-speaker", "Speaker name")]

QUESTION = "What sets a pendulum's period?"

WIDTHS = [("Fine", 5), ("Medium", 9), ("Bold", 14)]


def panel(platform: str, inner: str, label: str, toggle: bool = False) -> str:
    tog = ' data-toggle="out"' if toggle else ""
    return (f'<div class="pop-wrap"><div class="{classes("pop", f"p-{platform}")}" role="dialog" aria-label="{label}"{tog}>'
            f'{inner}</div></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "v-card":
        inner = (f'<h3>{ar("Card", rtl)}<small>{ar("Physics deck", rtl)}</small></h3>'
                 f'<q>{ar(QUESTION, rtl)}</q>'
                 f'<div class="ln"><em>{ar("Due tomorrow", rtl)}</em><span class="tb" role="button">{ar("Edit card", rtl)}</span></div>')
        return panel(platform, inner, ar("Card", rtl))
    if state == "v-speaker":
        inner = (f'<h3>{ar("Speaker 2", rtl)}<small>{ar("Who is speaking?", rtl)}</small></h3><div>'
                 f'<div class="nm sel" role="option" aria-selected="true">{ar("Lecturer", rtl)}<span class="tk">{CHECK}</span></div>'
                 f'<div class="nm" role="option" aria-selected="false">{ar("Me", rtl)}</div></div>'
                 f'<div class="ft"><span class="tb" role="button">{PLUS}{ar("New name", rtl)}</span></div>')
        return panel(platform, inner, ar("Speaker 2", rtl))
    chosen = "Bold" if state == "selected" else "Medium"
    opts = []
    for name, size in WIDTHS:
        sel = name == chosen
        t = name == "Bold"
        cls = classes("op", sel and "sel", t and state == "hover" and "hover", t and state == "pressed" and "pressed",
                      t and state == "focused" and "focused")
        press = " data-press" if t else ""
        opts.append(f'<span class="{cls}" role="radio" aria-checked="{str(sel).lower()}"{press}>'
                    f'<b style="width:{size}px;height:{size}px"></b>{ar(name, rtl)}</span>')
    dis = state == "disabled"
    dd = ' aria-disabled="true"' if dis else ""
    inner = (f'<h3>{ar("Ballpoint pen", rtl)}</h3><div><div class="gl">{ar("Width", rtl)}</div>'
             f'<div class="opts" role="radiogroup">{"".join(opts)}</div></div>'
             f'<div class="ln">{ar("Pressure changes width", rtl)}<em>{ar("On", rtl)}</em></div>'
             f'<div class="ft"><span class="{classes("tb", dis and "dis")}" role="button"{dd}>{ar("Reset", rtl)}</span></div>')
    return panel(platform, inner, ar("Ballpoint pen", rtl), toggle=True)
