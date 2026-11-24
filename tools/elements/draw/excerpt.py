# SPDX-License-Identifier: GPL-3.0-or-later
"""Excerpt: a clipping taken with the excerpt pen, with a link back to its source page."""

from ._common import classes, esc

AR = {
    "Mechanics, p. 112": "الميكانيكا، ص ١١٢",
    "Lecture 4.pdf, p. 12": "المحاضرة ٤.pdf، ص ١٢",
    "Excerpt": "مقتطف",
    "Pendulums": "البندول",
    "3 excerpts": "٣ مقتطفات",
    "Source not found": "المصدر غير موجود",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


PDF = ('<svg class="exr-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 '
       'M9 13h1.5a1.25 1.25 0 0 1 0 2.5H9V13v5"/></svg>')

# The clipping is a picture of the source page: its text keeps the PDF's own black (#1a1a1a) on the clipping's own
# paper (excerpt-clip). The notebook page around it is the page token on the stage.
CLIP_EN = "For small angles sin θ ≈ θ, so the period T = 2π√(L/g) does not depend on the amplitude."
CLIP_2 = "The restoring force is −mg sin θ, along the arc."

CSS = """
.exr-page{display:grid;grid-template-columns:minmax(0,1fr);justify-items:center;gap:12px;width:100%;min-width:0;flex:1 1 100%;
contain:inline-size;padding:22px 16px;border-radius:10px;background-color:var(--c-page);
background-image:repeating-linear-gradient(to bottom,transparent 0 23px,var(--c-template-line) 23px 24px)}
.exr{position:relative;display:grid;width:100%;max-width:270px;border-radius:var(--r);overflow:visible;font-family:var(--ui);
box-shadow:0 0 0 1px var(--e-excerpt-edge),0 2px 8px rgba(0,0,0,.12);transition:transform .3s cubic-bezier(.25,1.1,.4,1),opacity .3s}
.exr.out{transform:translateY(-14px) scale(.96);opacity:0}
.exr .clip{padding:12px 14px;border-radius:var(--r) var(--r) 0 0;background:var(--e-excerpt-clip);color:#1a1a1a;
font:400 14px/1.5 Georgia,"Times New Roman",serif;text-align:left}
.exr .ft{position:relative;display:flex;align-items:center;gap:8px;min-height:var(--t);padding:6px 12px;border-radius:0 0 var(--r) var(--r);
background:var(--e-excerpt-footer);box-shadow:inset 0 1px 0 var(--e-excerpt-edge);
font:600 calc(var(--fs,17px)*.8)/1.25 var(--ui);color:var(--e-excerpt-source);cursor:pointer}
.exr .ft.hover,.exr .ft.pressed{background:var(--e-excerpt-highlight)}
.exr .ft.focused{outline:2px solid var(--e-excerpt-focus);outline-offset:-2px}
.exr .ft.dis{color:var(--e-excerpt-disabled);cursor:default}
.exr .ft small{font-weight:500}
.exr .exr-i{width:18px;height:18px;flex:none;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.exr.sel{box-shadow:0 0 0 2px var(--e-excerpt-select-halo),0 0 0 4px var(--e-excerpt-select),0 0 0 6px var(--e-excerpt-select-halo)}
.exr .h{position:absolute;width:12px;height:12px;margin:-6px;border-radius:50%;background:var(--e-excerpt-select-halo);
box-shadow:inset 0 0 0 2px var(--e-excerpt-select)}
.exr .h.a{top:-3px;left:-3px}.exr .h.b{top:-3px;right:-3px}.exr .h.c{bottom:-3px;left:-3px}.exr .h.d{bottom:-3px;right:-3px}
.exr-pane{display:grid;gap:10px;width:100%;max-width:330px;padding:12px;border-radius:16px;background:var(--e-excerpt-footer);
box-shadow:inset 0 0 0 1px var(--e-excerpt-edge)}
.exr-pane .hd{display:flex;align-items:baseline;justify-content:space-between;gap:8px;padding:0 2px;
font:600 calc(var(--fs,17px)*.94)/1.25 var(--ui);color:var(--e-excerpt-title)}
.exr-pane .hd small{font-weight:400;font-size:calc(var(--fs,17px)*.76);color:var(--e-excerpt-meta)}
.exr-pane .exr{max-width:none}
.exr-pdf{display:grid;justify-items:center;width:100%;padding:16px 14px;border-radius:10px;background:var(--c-page)}
.exr-pdf p{position:relative;margin:0;max-width:280px;padding:8px 10px;font:400 14px/1.5 Georgia,"Times New Roman",serif;color:#1a1a1a;
outline:1.5px dashed var(--c-lasso);outline-offset:2px;border-radius:12px}
/* iPad and iPhone: 12 pt corners like a pasted image; 44 pt footer target. */
.exr.p-apple{--r:12px;--t:44px}
/* Android: the OutlinedCard's 12 dp corners, a 48 dp footer target. */
.exr.p-android{--r:12px;--t:48px}
/* HarmonyOS: 16 vp corners, a 48 vp footer target. */
.exr.p-harmony{--r:16px;--t:48px}
"""

VARIANT_STATES = [("v-collection", "In a collection"), ("v-taking", "While taking, with the excerpt pen")]


def card(state: str, platform: str, rtl: bool, text: str = CLIP_EN, source: str = "Mechanics, p. 112",
         toggle: bool = False) -> str:
    sel = state == "selected"
    dis = state == "disabled"
    fcls = classes("ft", state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused",
                   dis and "dis")
    fattrs = 'role="link"' + (' aria-disabled="true"' if dis else "") + " data-press"
    extra = f' · <small>{ar("Source not found", rtl)}</small>' if dis else ""
    handles = '<span class="h a"></span><span class="h b"></span><span class="h c"></span><span class="h d"></span>' if sel else ""
    tog = ' data-toggle="out"' if toggle else ""
    return (f'<div class="{classes("exr", f"p-{platform}", sel and "sel")}" role="group" aria-label="{ar("Excerpt", rtl)}"{tog}>'
            f'{handles}<div class="clip" dir="ltr" lang="en">{esc(text)}</div>'
            f'<span class="{fcls}" {fattrs}>{PDF}<span>{ar(source, rtl)}{extra}</span></span></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "v-collection":
        return (f'<div class="exr-pane"><div class="hd">{ar("Pendulums", rtl)}<small>{ar("3 excerpts", rtl)}</small></div>'
                f'{card("rest", platform, rtl)}{card("rest", platform, rtl, CLIP_2, "Lecture 4.pdf, p. 12")}</div>')
    if state == "v-taking":
        return f'<div class="exr-pdf"><p dir="ltr" lang="en">{esc(CLIP_EN)}</p></div>'
    return f'<div class="exr-page">{card(state, platform, rtl, toggle=state == "rest")}</div>'
