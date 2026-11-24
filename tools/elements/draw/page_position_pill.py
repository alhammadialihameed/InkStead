# SPDX-License-Identifier: GPL-3.0-or-later
"""Page position pill: page number and zoom while scrolling or pinching, the page scrubber and Go to page."""

from ._common import classes, esc

AR = {
    "47": "٤٧", "48": "٤٨", "23": "٢٣", "150 %": "١٥٠ ٪",
    "Page": "صفحة", "of": "من", "Go": "انتقال",
    "Page 47 of 48": "صفحة ٤٧ من ٤٨",
    "Page 23": "صفحة ٢٣",
    "Forces and motion": "القوى والحركة",
    "Go to page": "الانتقال إلى صفحة",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.ppw{position:relative;width:100%;max-width:520px;height:220px;border-radius:12px;overflow:hidden;background:var(--c-surface);
font-size:var(--fs,15px);font-variant-numeric:tabular-nums}
.ppw .pg{position:absolute;inset:14px 34px -10px 34px;border-radius:4px;background-color:var(--c-page);
background-image:repeating-linear-gradient(to bottom,transparent 0 15px,var(--c-template-line) 15px 16px);background-position:0 24px}
.ppw .ind{position:absolute;top:58px;inset-inline-end:6px;width:5px;height:56px;border-radius:999px;background:var(--e-page-position-pill-indicator);
transition:background .15s,width .15s}
.ppw .ind.drag{background:var(--e-page-position-pill-indicator-active);width:7px}
.pp{position:absolute;bottom:14px;inset-inline-end:44px;display:inline-flex;align-items:center;gap:6px;min-height:var(--h);padding:0 14px;
border-radius:999px;background:var(--e-page-position-pill-fill);color:var(--e-page-position-pill-label);font-weight:600;white-space:nowrap;
box-shadow:inset 0 0 0 1px var(--e-page-position-pill-edge),0 4px 14px rgba(0,0,0,.16);cursor:pointer;transition:opacity .2s ease-out,transform .12s ease-out}
.pp .of{font-weight:500;color:var(--e-page-position-pill-muted)}
.pp.hide{opacity:0}
.pp.hover::after,.pp.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-page-position-pill-label);opacity:.06}
.pp.pressed{transform:scale(.96)}.pp.pressed::after{opacity:.12}
.pp.focused{outline:2px solid var(--e-page-position-pill-focus);outline-offset:2px}
.pp.zoom{bottom:auto;top:22px;inset-inline-end:auto;inset-inline-start:50%;transform:translateX(-50%)}
[dir=rtl] .pp.zoom{transform:translateX(50%)}
.pp.go{gap:6px;padding:6px 4px 6px 12px;font-weight:500;inset-inline-end:10px}
.pp .fd{display:inline-grid;place-items:center;min-width:3.2em;min-height:34px;padding:0 8px;border-radius:8px;background:var(--e-page-position-pill-field);
box-shadow:inset 0 0 0 1px var(--e-page-position-pill-field-edge);color:var(--e-page-position-pill-label);font-weight:600}
.pp .fd.empty::after{content:"";width:2px;height:1.1em;background:var(--e-page-position-pill-label)}
.pp .gb{display:inline-flex;align-items:center;min-height:36px;padding:0 10px;border-radius:999px;font-weight:600;color:var(--e-page-position-pill-go)}
.pp .gb.off{color:var(--e-page-position-pill-disabled)}
.ppb{position:absolute;top:36px;inset-inline-end:22px;display:flex;gap:10px;align-items:center;padding:8px 12px 8px 8px;border-radius:14px;
background:var(--e-page-position-pill-fill);box-shadow:inset 0 0 0 1px var(--e-page-position-pill-edge),0 8px 24px rgba(0,0,0,.18)}
.ppb .th{width:44px;aspect-ratio:210/297;border-radius:3px;background:var(--e-page-position-pill-thumb);
box-shadow:inset 0 0 0 1px var(--e-page-position-pill-thumb-edge)}
.ppb .tx{display:grid;gap:2px}.ppb b{font-weight:600;color:var(--e-page-position-pill-label)}
.ppb small{font-size:.82em;color:var(--e-page-position-pill-muted)}
/* iPad and iPhone: a 32 pt capsule with SF tabular numbers. */
.ppw.p-apple .pp{--h:32px}
/* Android: a 32 dp full-round pill, label 14 sp medium. */
.ppw.p-android .pp{--h:32px;font-weight:500}.ppw.p-android .ppb{border-radius:16px}
/* HarmonyOS: a 28 vp capsule (HDS pill), the bubble with 16 vp corners. */
.ppw.p-harmony .pp{--h:30px}.ppw.p-harmony .ppb{border-radius:16px}
"""


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    ind = classes("ind", state in ("scrub", "pressed") and "drag")
    if state == "zoom":
        pill = f'<span class="pp zoom" role="status">{ar("150 %", rtl)}</span>'
    elif state in ("goto", "disabled"):
        empty = state == "disabled"
        val = "" if empty else ar("23", rtl)
        d = ' aria-disabled="true"' if empty else ""
        pill = (f'<span class="pp go" role="group" aria-label="{ar("Go to page", rtl)}">{ar("Page", rtl)}'
                f'<span class="{classes("fd", empty and "empty")}" role="textbox" inputmode="numeric">{val}</span>'
                f'<span class="of">{ar("of", rtl)} {ar("48", rtl)}</span>'
                f'<span class="{classes("gb", empty and "off")}" role="button"{d}>{ar("Go", rtl)}</span></span>')
    else:
        cls = classes("pp", state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused")
        pill = (f'<span class="{cls}" role="button" aria-label="{ar("Page 47 of 48", rtl)}" data-toggle="hide" data-press>'
                f'{ar("47", rtl)}<span class="of">/ {ar("48", rtl)}</span></span>')
    bubble = ""
    if state == "scrub":
        bubble = (f'<div class="ppb" aria-hidden="true"><span class="th"></span><span class="tx"><b>{ar("Page 23", rtl)}</b>'
                  f'<small>{ar("Forces and motion", rtl)}</small></span></div>')
    return (f'<div class="{classes("ppw", f"p-{platform}")}"><div class="pg"></div>'
            f'<span class="{ind}" role="scrollbar" aria-valuenow="47" aria-valuemax="48"></span>{bubble}{pill}</div>')


VARIANT_STATES = [
    ("rest", "Page number pill"),
    ("zoom", "Zoom pill while pinching"),
    ("scrub", "Page scrubber"),
    ("goto", "Go to page"),
]
