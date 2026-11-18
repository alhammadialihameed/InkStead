# SPDX-License-Identifier: GPL-3.0-or-later
"""Color picker: eyedropper, Palette, Spectrum and Sliders, opacity, recent colors and your own palettes."""

from ._common import classes, esc

AR = {
    "Color": "اللون", "Fountain pen": "قلم حبر", "Eyedropper": "القطارة", "Palette": "اللوحة", "Spectrum": "الطيف",
    "Sliders": "المنزلقات", "Opacity": "العتامة", "100 %": "١٠٠٪", "Recent": "الأخيرة", "My palettes · Physics": "لوحاتي · الفيزياء",
    "Add to palette": "إضافة إلى اللوحة", "Red": "الأحمر", "Green": "الأخضر", "Blue": "الأزرق", "214": "٢١٤", "40": "٤٠",
    "31": "٣١", "Black": "أسود", "Gray": "رمادي", "Light blue": "أزرق فاتح", "Pink": "وردي", "Olive": "زيتوني",
    "Orange": "برتقالي", "Brown": "بني", "Purple": "بنفسجي", "White": "أبيض", "Yellow": "أصفر", "Picked: red": "المختار: أحمر",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


PALETTE = [("Black", "ink-black"), ("Gray", "ink-gray"), ("Blue", "ink-blue"), ("Light blue", "ink-light-blue"),
           ("Red", "ink-red"), ("Pink", "ink-pink"), ("Green", "ink-green"), ("Olive", "ink-olive"), ("Orange", "ink-orange"),
           ("Brown", "ink-brown"), ("Purple", "ink-purple"), ("White", "ink-white"), ("Yellow", "hl-yellow"),
           ("Green", "hl-green"), ("Pink", "hl-pink"), ("Light blue", "hl-blue")]
RECENT = [("Blue", "ink-blue"), ("Red", "ink-red"), ("Green", "ink-green"), ("Yellow", "hl-yellow"), ("Purple", "ink-purple"),
          ("Black", "ink-black")]
MINE = [("Blue", "ink-blue"), ("Orange", "ink-orange"), ("Olive", "ink-olive"), ("Brown", "ink-brown")]

# The eyedropper is drawn here (24 by 24, stroke 1.75); plus is from design/icons.
EYEDROPPER = '<svg class="ic" viewBox="0 0 24 24" aria-hidden="true"><path d="M14.5 5.5l4 4 M16.5 3.5a2.1 2.1 0 0 1 3 3l-2 2-3-3z M14.8 7.2L6 16l-1.5 3.5L8 18l8.8-8.8"/></svg>'
PLUS = '<svg class="ic" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14 M5 12h14"/></svg>'

C = "var(--e-color-picker-{})"
HUES = ", ".join(C.format(t) for t in ["ink-red", "ink-orange", "hl-yellow", "ink-green", "ink-light-blue", "ink-blue", "ink-purple",
                                         "ink-pink", "ink-red"])

CSS = """
.cpw{position:relative;display:grid;gap:12px;width:100%;max-width:320px;padding:14px;border-radius:var(--r);font-size:var(--fs,15px);
background:var(--e-color-picker-panel);box-shadow:inset 0 0 0 1px var(--e-color-picker-edge),0 10px 30px rgba(0,0,0,.16)}
.cpw .ic{width:22px;height:22px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.cpw .hd{display:flex;align-items:center;gap:8px}
.cpw .hd b{flex:1;min-width:0;font-weight:600;color:var(--e-color-picker-title)}
.cpw .hd b small{display:block;font-weight:500;font-size:.8em;color:var(--e-color-picker-label)}
.cpw .eye{display:grid;place-items:center;width:40px;height:40px;flex:none;border-radius:999px;color:var(--e-color-picker-icon)}
.cpw .eye.on{background:var(--e-color-picker-on-fill);color:var(--e-color-picker-on-icon);box-shadow:inset 0 0 0 1.5px var(--e-color-picker-on-edge)}
.cpw .tabs{display:flex;flex-wrap:wrap;gap:2px;padding:3px;border-radius:18px;background:var(--e-color-picker-track)}
.cpw .tabs span{flex:1 1 auto;display:flex;align-items:center;justify-content:center;min-height:32px;padding:2px 8px;border-radius:999px;text-align:center;
font-size:.88em;font-weight:500;color:var(--e-color-picker-label)}
.cpw .tabs span.sel{background:var(--e-color-picker-thumb);color:var(--e-color-picker-title);font-weight:600;
box-shadow:inset 0 0 0 1px var(--e-color-picker-tab-edge),0 2px 6px rgba(0,0,0,.1)}
.cpw .grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(32px,1fr));gap:6px 4px;justify-items:center}
.cpw .row{display:flex;flex-wrap:wrap;align-items:center;gap:4px}
.cpw .sw{display:grid;place-items:center;width:36px;height:36px;border-radius:999px;cursor:pointer;transition:background .12s}
.cpw .sw i{display:block;width:26px;height:26px;border-radius:999px;box-shadow:inset 0 0 0 1px var(--e-color-picker-ring);
outline:0 solid var(--e-color-picker-chosen);outline-offset:0;transition:outline-offset .12s,outline-width .12s,transform .3s var(--spring)}
.cpw .sw.sq i{border-radius:6px}
.cpw .sw.sel i{outline-width:2px;outline-offset:2px}
.cpw .sw.hover,.cpw .sw.pressed{background:var(--e-color-picker-highlight)}
.cpw .sw.pressed i{transform:scale(.9)}
.cpw .sw.focused{outline:2px solid var(--e-color-picker-focus);outline-offset:0}
.cpw .add{color:var(--e-color-picker-icon)}
.cpw .add i{display:grid;place-items:center;box-shadow:inset 0 0 0 1px var(--e-color-picker-ring)}
.cpw .add .ic{width:18px;height:18px}
.cpw .add.off{color:var(--e-color-picker-disabled);cursor:default}.cpw .add.off i{box-shadow:inset 0 0 0 1px var(--e-color-picker-disabled)}
.cpw .gl{display:flex;justify-content:space-between;gap:8px;font-size:.8em;font-weight:600;color:var(--e-color-picker-label)}
.cpw .gl span{font-weight:500;font-variant-numeric:tabular-nums}
.cpw .spec{position:relative;height:150px;border-radius:12px;box-shadow:inset 0 0 0 1px var(--e-color-picker-ring)}
.cpw .tr{position:relative;height:28px;border-radius:999px;box-shadow:inset 0 0 0 1px var(--e-color-picker-ring)}
.cpw .op{background-color:var(--e-color-picker-panel);background-size:100% 100%,12px 12px,12px 12px;background-position:0 0,0 0,6px 6px}
.cpw .mk{position:absolute;top:50%;width:22px;height:22px;margin:-11px 0 0 -11px;border-radius:999px;
box-shadow:inset 0 0 0 3px var(--e-color-picker-marker),0 0 0 1.5px var(--e-color-picker-marker-edge),inset 0 0 0 4.5px var(--e-color-picker-marker-edge)}
[dir=rtl] .cpw .mk{margin:-11px -11px 0 0}
.cpw .arrow{position:absolute;bottom:-9px;inset-inline-start:calc(50% - 9px);width:18px;height:18px;transform:rotate(45deg);
background:var(--e-color-picker-panel);box-shadow:1px 1px 0 0 var(--e-color-picker-edge)}
.cpw .tab-p,.cpw .tab-s,.cpw .tab-l{display:none}
.cpw.t-p .tab-p,.cpw.t-s .tab-s,.cpw.t-l .tab-l{display:grid;gap:10px}
.cpw.t-p .tab-p{display:grid}
/* iPad and iPhone: a popover with 20 pt corners and its arrow pointing at the wheel. */
.cpw.p-apple{--r:20px}
/* Android: our popup with 16 dp corners and no arrow, as Material surfaces have none. */
.cpw.p-android{--r:16px}.cpw.p-android .arrow{display:none}
/* HarmonyOS: bindPopup with 16 vp corners and its arrow. */
.cpw.p-harmony{--r:16px}
.cpe{position:relative;width:100%;max-width:320px;height:180px;border-radius:12px;overflow:hidden;background-color:var(--c-page);
background-image:repeating-linear-gradient(to bottom,transparent 0 23px,var(--c-template-line) 23px 24px)}
.cpe svg{position:absolute;inset:0;width:100%;height:100%}
.cpe .loupe{position:absolute;inset-inline-start:118px;top:30px;width:76px;height:76px;border-radius:999px;background:var(--e-color-picker-ink-red);
box-shadow:inset 0 0 0 4px var(--e-color-picker-marker),inset 0 0 0 5.5px var(--e-color-picker-marker-edge),0 0 0 1.5px var(--e-color-picker-marker-edge),0 6px 16px rgba(0,0,0,.2)}
.cpe .loupe::after{content:"";position:absolute;inset:34px;border-radius:2px;box-shadow:0 0 0 1.5px var(--e-color-picker-marker),0 0 0 3px var(--e-color-picker-marker-edge)}
"""


def swatch(name, token, rtl, cls="", attrs=""):
    sq = " sq" if token.startswith("hl-") else ""
    return (f'<span class="{classes("sw", cls)}{sq}" role="radio" aria-label="{ar(name, rtl)}"{attrs}>'
            f'<i style="background:{C.format(token)}"></i></span>')


def track(label, value, gradient, pos, rtl, cls=""):
    return (f'<div><div class="gl">{ar(label, rtl)}<span>{ar(value, rtl)}</span></div>'
            f'<div class="{classes("tr", cls)}" role="slider" aria-label="{ar(label, rtl)}" style="background-image:{gradient}">'
            f'<span class="mk" style="inset-inline-start:{pos}"></span></div></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "eyedropper":
        ink = C.format("ink-red")
        return (f'<div class="cpe" role="img" aria-label="{ar("Picked: red", rtl)}"><svg viewBox="0 0 320 180" aria-hidden="true">'
                f'<path d="M30 74c30-14 50 10 80-2s40-12 70 0 60 6 110-6" fill="none" style="stroke:{ink}" stroke-width="5" '
                f'stroke-linecap="round"/></svg><span class="loupe"></span></div>')
    tab = {"selected": "s", "sliders": "l"}.get(state, "p")
    dis = state == "disabled"
    sub = {"hover": "hover", "pressed": "pressed", "focused": "focused"}.get(state, "")
    pal = "".join(swatch(n, t, rtl, classes(t == "ink-blue" and "sel", t == "ink-red" and sub),
                         f' aria-checked="{str(t == "ink-blue").lower()}"' + (' data-press' if t == "ink-red" else "")
                         + (' data-toggle="sel"' if t in ("ink-blue", "ink-red") else ""))
                  for n, t in PALETTE)
    spec_bg = (f"linear-gradient(to bottom,{C.format('ink-white')},transparent 42%,transparent 58%,{C.format('ink-black')}),"
               f"linear-gradient(to right,{HUES})")
    spec = (f'<div class="spec" role="slider" aria-label="{ar("Spectrum", rtl)}" style="background-image:{spec_bg}">'
            f'<span class="mk" style="inset-inline-start:72%;top:48%"></span></div>')
    black = C.format("ink-black")
    way = "to left" if rtl else "to right"
    sliders = (track("Red", "31", f"linear-gradient({way},{black},{C.format('ink-red')})", "12%", rtl)
               + track("Green", "40", f"linear-gradient({way},{black},{C.format('ink-green')})", "16%", rtl)
               + track("Blue", "214", f"linear-gradient({way},{black},{C.format('ink-blue')})", "84%", rtl))
    checker = (f"linear-gradient({way},transparent,{C.format('ink-blue')}),"
               f"conic-gradient({C.format('ink-white')} 25%,var(--e-color-picker-track) 0 50%,{C.format('ink-white')} 0 75%,"
               f"var(--e-color-picker-track) 0),conic-gradient({C.format('ink-white')} 25%,var(--e-color-picker-track) 0 50%,"
               f"{C.format('ink-white')} 0 75%,var(--e-color-picker-track) 0)")
    opacity = track("Opacity", "100 %", checker, "calc(100% - 14px)", rtl, "op")
    recent = "".join(swatch(n, t, rtl) for n, t in RECENT)
    add_attrs = ' aria-disabled="true"' if dis else ""
    mine = "".join(swatch(n, t, rtl) for n, t in MINE) + (
        f'<span class="{classes("sw add", dis and "off")}" role="button" aria-label="{ar("Add to palette", rtl)}"{add_attrs}>'
        f'<i>{PLUS}</i></span>')
    tabs = "".join(f'<span class="{classes(k == tab and "sel")}" role="tab" aria-selected="{str(k == tab).lower()}">{ar(n, rtl)}</span>'
                   for k, n in (("p", "Palette"), ("s", "Spectrum"), ("l", "Sliders")))
    eye_on = state == "selected"
    return (f'<div class="{classes("cpw", f"p-{platform}", f"t-{tab}")}" role="dialog" aria-label="{ar("Color", rtl)}">'
            f'<div class="hd"><b>{ar("Color", rtl)}<small>{ar("Fountain pen", rtl)}</small></b>'
            f'<span class="{classes("eye", eye_on and "on")}" role="button" aria-pressed="{str(eye_on).lower()}" '
            f'aria-label="{ar("Eyedropper", rtl)}">{EYEDROPPER}</span></div>'
            f'<div class="tabs" role="tablist">{tabs}</div>'
            f'<div class="tab-p"><div class="grid" role="radiogroup">{pal}</div></div>'
            f'<div class="tab-s">{spec}</div><div class="tab-l">{sliders}</div>{opacity}'
            f'<div><div class="gl">{ar("Recent", rtl)}</div><div class="row">{recent}</div></div>'
            f'<div><div class="gl">{ar("My palettes · Physics", rtl)}</div><div class="row">{mine}</div></div>'
            f'<span class="arrow" aria-hidden="true"></span></div>')


VARIANT_STATES = [
    ("rest", "Palette"),
    ("selected", "Spectrum, eyedropper on"),
    ("sliders", "Sliders"),
    ("eyedropper", "Eyedropper: the loupe on the page"),
]
