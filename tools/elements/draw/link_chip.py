# SPDX-License-Identifier: GPL-3.0-or-later
"""Link chip: a link on the page, the Back to page pill after following one, and Linked from at the page's top."""

from ._common import classes, esc

AR = {
    "see": "انظر", "Lab 3: springs, p. 41": "المختبر ٣: النوابض، ص ٤١",
    "Page deleted": "حُذفت الصفحة", "Back to page 48": "العودة إلى الصفحة ٤٨", "Linked from 2": "مرتبطة من ٢",
    "Hooke's law": "قانون هوك",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.lk-pg{position:relative;width:100%;max-width:440px;min-height:120px;padding:30px 24px 22px;border-radius:10px;display:flex;flex-wrap:wrap;
align-items:center;gap:8px 10px;background-color:var(--c-page);box-shadow:0 0 0 1px var(--c-outline);
background-image:repeating-linear-gradient(to bottom,transparent 0 31px,var(--c-template-line) 31px 32px);background-position:0 10px}
.lk-pg.tp{padding-top:64px}
.lk-ink{font:400 calc(var(--fs,17px)*1.2)/1 "Caveat","Bradley Hand","Segoe Print",cursive;color:var(--e-link-chip-ink)}
.lk{display:inline-flex;align-items:center;gap:6px;min-height:32px;padding:4px 11px 4px 9px;cursor:pointer;
font:600 calc(var(--fs,17px)*.82)/1.2 var(--ui);color:var(--e-link-chip-text);background:var(--e-link-chip-fill);
box-shadow:inset 0 0 0 1.5px var(--e-link-chip-edge);transition:transform .12s ease-out,background .12s,color .12s}
.lk svg{width:16px;height:16px;flex:none;fill:none;stroke:currentColor;stroke-width:1.9;stroke-linecap:round;stroke-linejoin:round}
.lk.hover{box-shadow:inset 0 0 0 2.5px var(--e-link-chip-edge)}
.lk.pressed{background:var(--e-link-chip-pressed-fill);color:var(--e-link-chip-pressed-text);transform:scale(.97)}
.lk.focused{outline:2px solid var(--e-link-chip-focus);outline-offset:2px}
.lk.broken{box-shadow:none;outline:1.5px dashed var(--e-link-chip-edge);outline-offset:-1.5px;cursor:default}
.lk.broken small{font-weight:500}
.lk-pill{position:absolute;top:14px;left:50%;transform:translateX(-50%);display:inline-flex;align-items:center;gap:6px;min-height:34px;
padding:0 14px 0 10px;border-radius:999px;cursor:pointer;font:600 calc(var(--fs,17px)*.82)/1 var(--ui);white-space:nowrap;
background:var(--e-link-chip-pill);color:var(--e-link-chip-pill-text);box-shadow:0 4px 14px rgba(0,0,0,.18);transition:opacity .2s ease-out}
[dir=rtl] .lk-pill{transform:translateX(50%)}
[dir=rtl] .lk-pill svg{transform:scaleX(-1)}
.lk-pill.hide{opacity:0}
.lk-pill svg{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.lk-pg .from{position:absolute;top:14px;inset-inline-end:16px}
.lk-h{font:600 calc(var(--fs,17px)*1.3)/1.1 "Caveat","Bradley Hand","Segoe Print",cursive;color:var(--e-link-chip-ink)}
/* iPad and iPhone: 8 pt chip corners; the Back pill a capsule; pressing scales to 0.97. */
.p-apple .lk{border-radius:8px}
/* Android: 8 dp chip corners as an assist chip; ripple on press. */
.p-android .lk{border-radius:8px;font-weight:500}
/* HarmonyOS: capsule chips (HDS), press effect. */
.p-harmony .lk{border-radius:999px;font-weight:500}
"""

LINK = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1'
        'M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1"/></svg>')
ALERT = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 4l9 16H3z M12 10v4 M12 17.2v.01"/></svg>'
BACK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M19 12H5 M11 6l-6 6 6 6"/></svg>'

HOOKE = "Hooke's law"

VARIANT_STATES = [
    ("rest", "Link on the page"),
    ("v-back", "Back to page pill"),
    ("v-from", "Linked from"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = f"p-{platform}"
    if state == "v-back":
        return (f'<div class="lk-pg tp {p}"><span class="lk-pill" role="button" data-toggle="hide" data-press>{BACK}'
                f'{tr("Back to page 48", rtl)}</span><span class="lk-h">{tr(HOOKE, rtl)}</span></div>')
    if state == "v-from":
        return (f'<div class="lk-pg tp {p}"><span class="lk from" role="button">{LINK}{tr("Linked from 2", rtl)}</span>'
                f'<span class="lk-h">{tr(HOOKE, rtl)}</span></div>')
    if state == "disabled":
        chip = (f'<span class="lk broken" role="link" aria-disabled="true">{ALERT}{tr("Lab 3: springs, p. 41", rtl)}'
                f'<small>· {tr("Page deleted", rtl)}</small></span>')
    else:
        cls = classes("lk", state in ("hover", "pressed", "focused") and state)
        chip = f'<span class="{cls}" role="link" data-press>{LINK}{tr("Lab 3: springs, p. 41", rtl)}</span>'
    return f'<div class="lk-pg {p}"><span class="lk-ink">{tr("see", rtl)}</span>{chip}</div>'
