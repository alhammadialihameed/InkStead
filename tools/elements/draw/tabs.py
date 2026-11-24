# SPDX-License-Identifier: GPL-3.0-or-later
"""Tabs: switch between views of one screen (Study: Decks and Statistics; a Markdown note's views)."""

from ._common import classes, esc

AR = {"Decks": "المجموعات", "Statistics": "الإحصاءات"}

LABELS = ["Decks", "Statistics"]


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.tbs{position:relative;display:grid;grid-template-columns:repeat(var(--n),minmax(0,1fr));width:100%;max-width:min(100%,22em);
--i:0;font:500 calc(var(--fs,17px)*.88)/1.2 var(--ui);cursor:pointer}
.tbs.two{--i:1}
.tbs .tb{position:relative;z-index:1;display:flex;align-items:center;justify-content:center;min-width:0;padding:6px 10px;
text-align:center;overflow-wrap:anywhere;color:var(--e-tabs-label);transition:color .2s ease-out}
.tbs .tb.hover::before,.tbs .tb.pressed::before{content:"";position:absolute;inset:var(--pad);border-radius:inherit;background:var(--e-tabs-label);opacity:.08}
.tbs .tb.pressed::before{opacity:.14}
.tbs .tb.dis{color:var(--e-tabs-label-disabled);cursor:default}
.tbs .mv{position:absolute;z-index:0;top:var(--pad);bottom:var(--pad);inset-inline-start:var(--pad);
width:calc((100% - 2 * var(--pad)) / var(--n));transform:translateX(calc(var(--i) * 100%));transition:transform .3s var(--spring)}
[dir=rtl] .tbs .mv{transform:translateX(calc(var(--i) * -100%))}
.tbs.focused{outline:2px solid var(--e-tabs-focus);outline-offset:2px}
/* iPad and iPhone: tabs are a segmented control (HIG keeps the tab bar for app sections): sunken capsule track,
   raised thumb with our 1 pt edge as the selection mark. */
.tbs.p-apple{min-height:36px;--pad:3px;border-radius:999px;background:var(--e-tabs-track)}
.tbs.p-apple .tb{border-radius:999px}
.tbs.p-apple .mv{border-radius:999px;background:var(--e-tabs-thumb);box-shadow:inset 0 0 0 1px var(--e-tabs-edge),0 2px 6px rgba(0,0,0,.12)}
.tbs.p-apple:not(.two) .t0,.tbs.p-apple.two .t1{color:var(--e-tabs-label-selected);font-weight:600}
/* Material 3: primary tabs, 48 dp, label in accent when chosen, a 3 dp indicator with round top corners under the
   label, a 1 dp divider under the row. */
.tbs.p-android{min-height:48px;--pad:0px;font-size:calc(var(--fs,17px)*.82);max-width:min(100%,26em);
box-shadow:inset 0 -1px 0 var(--e-tabs-divider)}
.tbs.p-android .mv,.tbs.p-harmony .mv{top:auto;height:var(--bar)}
.tbs.p-android .mv::after,.tbs.p-harmony .mv::after{content:"";display:block;height:100%;margin:0 auto;width:var(--bar-w);
background:var(--e-tabs-indicator);border-radius:var(--bar-r)}
.tbs.p-android{--bar:3px;--bar-w:4.2em;--bar-r:3px 3px 0 0}
.tbs.p-android:not(.two) .t0,.tbs.p-android.two .t1{color:var(--e-tabs-label-active)}
/* HarmonyOS: Tabs with SubTabBarStyle: label in accent and bold when chosen, a 2 vp indicator under it. */
.tbs.p-harmony{min-height:48px;--pad:0px;font-size:calc(var(--fs,17px)*.94);--bar:2px;--bar-w:3em;--bar-r:1px}
.tbs.p-harmony:not(.two) .t0,.tbs.p-harmony.two .t1{color:var(--e-tabs-label-active);font-weight:600}
"""


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    chosen = 1 if state == "selected" else 0
    cls = classes("tbs", f"p-{platform}", chosen and "two", state == "focused" and "focused")
    tabs = []
    for i, name in enumerate(LABELS):
        dis = i == 1 and state == "disabled"
        mark = classes("tb", f"t{i}", i == chosen and "sel", i == 1 and state == "hover" and "hover",
                       i == 1 and state == "pressed" and "pressed", dis and "dis")
        extra = ' aria-disabled="true"' if dis else ' data-toggle="sel"'
        tabs.append(f'<span class="{mark}" role="tab" aria-selected="{str(i == chosen).lower()}"{extra}>{ar(name, rtl)}</span>')
    return (f'<div class="{cls}" style="--n:{len(LABELS)}" role="tablist" data-toggle="two" data-press>'
            f'<span class="mv"></span>{"".join(tabs)}</div>')
