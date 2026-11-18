# SPDX-License-Identifier: GPL-3.0-or-later
"""Extra margin: writing room added beside or below a PDF page, opened by pulling the page edge."""

from ._common import classes, esc

AR = {
    "3.2 Pendulums": "٣٫٢ البندول",
    "A simple pendulum is a mass on a string of length L. For small angles its period does not depend on the amplitude.":
        "البندول البسيط كتلة معلّقة بخيط طوله L. ولزوايا صغيرة لا يعتمد زمنه الدوري على السعة.",
    "Extra margin": "هامش إضافي",
    "55 % · Let go to add": "٥٥٪ · اترك لإضافته",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# The PDF page is content: the page token on the stage and the PDF's own black text (#1a1a1a). The ink in the
# margin is a stored ink color (ink-blue, #1f5fbf), the same in every theme.

CSS = """
.xm-wrap{display:flex;justify-content:center;width:100%;padding:8px 22px}
.xm{display:flex;align-items:stretch;font-family:var(--ui)}
.xm.below{flex-direction:column;align-items:flex-start}
.xm .pg{width:170px;padding:12px;border-radius:var(--pr) 0 0 var(--pr);background:var(--c-page);color:#1a1a1a;
font:400 11px/1.5 Georgia,"Times New Roman",serif;box-shadow:0 1px 3px rgba(0,0,0,.18)}
[dir=rtl] .xm .pg{border-radius:0 var(--pr) var(--pr) 0}
.xm.below .pg{border-radius:var(--pr) var(--pr) 0 0}
.xm .pg b{display:block;margin-bottom:4px;font-size:12px}
.xm .mg{position:relative;width:var(--w,68px);background-color:var(--e-extra-margin-paper);
background-image:repeating-linear-gradient(to bottom,transparent 0 13px,var(--e-extra-margin-lines) 13px 14px);
box-shadow:inset 1px 0 0 var(--e-extra-margin-join),0 1px 3px rgba(0,0,0,.18);border-radius:0 var(--pr) var(--pr) 0;
transition:width .3s cubic-bezier(.25,1.1,.4,1)}
[dir=rtl] .xm .mg{box-shadow:inset -1px 0 0 var(--e-extra-margin-join),0 1px 3px rgba(0,0,0,.18);border-radius:var(--pr) 0 0 var(--pr)}
.xm .mg.wide{--w:94px}
.xm.below .mg{width:170px;height:58px;box-shadow:inset 0 1px 0 var(--e-extra-margin-join),0 1px 3px rgba(0,0,0,.18);
border-radius:0 0 var(--pr) var(--pr)}
.xm .mg svg{position:absolute;inset-inline-start:8px;top:18px;width:48px;height:22px}
.xm .mg svg path{fill:none;stroke:#1f5fbf;stroke-width:2;stroke-linecap:round}
.xm .hd{position:absolute;top:50%;inset-inline-end:calc(-1 * var(--hw) / 2);width:var(--hw);height:var(--hh);margin-top:calc(-1 * var(--hh) / 2);
display:grid;place-items:center;border-radius:var(--hr);background:var(--e-extra-margin-handle);
box-shadow:inset 0 0 0 1px var(--e-extra-margin-handle-edge),0 1px 3px rgba(0,0,0,.16);cursor:ew-resize}
.xm.below .hd{top:auto;bottom:calc(-1 * var(--hw) / 2);inset-inline-end:auto;left:50%;margin:0 0 0 calc(-1 * var(--hh) / 2);
width:var(--hh);height:var(--hw)}
.xm .hd i{display:flex;gap:3px}
.xm .hd i::before,.xm .hd i::after{content:"";width:1.5px;height:14px;border-radius:1px;background:var(--e-extra-margin-grip)}
.xm.below .hd i{transform:rotate(90deg)}
.xm .hd.hover{box-shadow:inset 0 0 0 1px var(--e-extra-margin-handle-edge),0 4px 10px rgba(0,0,0,.2);transform:scale(1.06)}
.xm .hd.pressed{transform:scale(1.1)}
.xm .hd.focused{outline:2px solid var(--e-extra-margin-focus);outline-offset:2px}
.xm .hd.dis{box-shadow:inset 0 0 0 1px var(--e-extra-margin-disabled);cursor:default}
.xm .hd.dis i::before,.xm .hd.dis i::after{background:var(--e-extra-margin-disabled)}
.xm .lb{position:absolute;top:8px;inset-inline-start:50%;transform:translateX(-50%);white-space:nowrap;padding:5px 10px;border-radius:999px;
font:600 calc(var(--fs,17px)*.72)/1.2 var(--ui);font-variant-numeric:tabular-nums;color:var(--e-extra-margin-label);
background:var(--e-extra-margin-handle);box-shadow:inset 0 0 0 1px var(--e-extra-margin-handle-edge),0 4px 12px rgba(0,0,0,.18);z-index:1}
[dir=rtl] .xm .lb{transform:translateX(50%)}
/* iPad and iPhone: a slim capsule tab, 12 by 40 pt (a 44 pt target around it). */
.xm.p-apple{--pr:4px;--hw:14px;--hh:40px;--hr:999px}
/* Android: a Material 3 drag handle turned upright, 16 by 48 dp. */
.xm.p-android{--pr:4px;--hw:16px;--hh:48px;--hr:8px}
/* HarmonyOS: a 14 by 44 vp tab with HDS rounded corners. */
.xm.p-harmony{--pr:6px;--hw:14px;--hh:44px;--hr:7px}
"""

VARIANT_STATES = [("v-below", "Below the page")]

INK = '<svg viewBox="0 0 48 22" aria-hidden="true"><path d="M3 15c5-9 9-10 11-3s5 6 9-2 7-6 9 1 6 4 12-6"/></svg>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    below = state == "v-below"
    pull = state == "pressed"
    hcls = classes("hd", state == "hover" and "hover", pull and "pressed", state == "focused" and "focused",
                   state == "disabled" and "dis")
    value = "55" if pull else "40"
    aria = f'role="slider" aria-label="{ar("Extra margin", rtl)}" aria-valuenow="{value}" aria-valuemin="0" aria-valuemax="100"'
    if state == "disabled":
        aria += ' aria-disabled="true"'
    label = f'<span class="lb">{ar("55 % · Let go to add", rtl)}</span>' if pull else ""
    tog = ' data-toggle="wide"' if state == "rest" else ""
    margin = (f'<div class="{classes("mg", pull and "wide")}"{tog}>{label}{INK if not below else ""}'
              f'<span class="{hcls}" {aria} data-press><i></i></span></div>')
    page = (f'<div class="pg"><b>{ar("3.2 Pendulums", rtl)}</b>'
            f'{ar("A simple pendulum is a mass on a string of length L. For small angles its period does not depend on the amplitude.", rtl)}</div>')
    return (f'<div class="xm-wrap"><div class="{classes("xm", f"p-{platform}", below and "below")}">{page}{margin}</div></div>')
