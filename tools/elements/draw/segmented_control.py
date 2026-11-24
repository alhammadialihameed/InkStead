# SPDX-License-Identifier: GPL-3.0-or-later
"""Segmented control: two to four choices of one kind, side by side; one is chosen."""

from ._common import classes, esc

AR = {"Pages": "الصفحات", "Outline": "المخطط", "Bookmarks": "الإشارات"}

LABELS = ["Pages", "Outline", "Bookmarks"]


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.seg{position:relative;display:grid;grid-template-columns:repeat(var(--n),minmax(0,1fr));width:100%;max-width:min(100%,24em);
--i:0;font:500 calc(var(--fs,17px)*.88)/1.2 var(--ui);cursor:pointer}
.seg.two{--i:1}
.seg .sg{position:relative;z-index:1;display:flex;align-items:center;justify-content:center;gap:6px;min-width:0;padding:6px 8px;
text-align:center;overflow-wrap:anywhere;color:var(--e-segmented-control-label);transition:color .2s ease-out}
.seg .sg svg{display:none;width:18px;height:18px;flex:none}
.seg .sg svg path{fill:none;stroke:currentColor;stroke-width:2.4;stroke-linecap:round;stroke-linejoin:round}
.seg:not(.two) .s0,.seg.two .s1{color:var(--e-segmented-control-label-selected);font-weight:600}
.seg .thumb{position:absolute;z-index:0;top:var(--pad);bottom:var(--pad);inset-inline-start:var(--pad);
width:calc((100% - 2 * var(--pad)) / var(--n));transform:translateX(calc(var(--i) * 100%));transition:transform .3s var(--spring)}
[dir=rtl] .seg .thumb{transform:translateX(calc(var(--i) * -100%))}
.seg .sg.hover::before,.seg .sg.pressed::before{content:"";position:absolute;inset:var(--pad);border-radius:inherit;background:var(--e-segmented-control-label);opacity:.08}
.seg .sg.pressed::before{opacity:.14}
.seg.focused{outline:2px solid var(--e-segmented-control-focus);outline-offset:2px}
.seg.dis{cursor:default}.seg.dis .sg,.seg.dis:not(.two) .s0,.seg.dis.two .s1{color:var(--e-segmented-control-label-disabled)}
/* iPad and iPhone (iOS 26): a capsule track with a raised capsule thumb that slides; our 1 pt edge on the thumb
   is the selection mark (UIKit UISegmentedControl, #236). */
.seg.p-apple{min-height:36px;--pad:3px;border-radius:999px;background:var(--e-segmented-control-track)}
.seg.p-apple .sg{border-radius:999px}
.seg.p-apple .thumb{border-radius:999px;background:var(--e-segmented-control-thumb);box-shadow:inset 0 0 0 1px var(--e-segmented-control-edge),0 2px 6px rgba(0,0,0,.12)}
.seg.p-apple.dis .thumb{box-shadow:inset 0 0 0 1px var(--e-segmented-control-edge-disabled)}
/* Material 3: outlined segmented buttons, 40 dp, full round ends; the chosen one is filled and shows a check. */
.seg.p-android{min-height:40px;--pad:0px;font-size:calc(var(--fs,17px)*.82)}
.seg.p-android .thumb{display:none}
.seg.p-android .sg{box-shadow:inset 0 0 0 1px var(--e-segmented-control-edge);margin-inline-start:-1px}
.seg.p-android .s0{margin-inline-start:0;border-start-start-radius:999px;border-end-start-radius:999px}
.seg.p-android .sg:last-of-type{border-start-end-radius:999px;border-end-end-radius:999px}
.seg.p-android:not(.two) .s0,.seg.p-android.two .s1{background:var(--e-segmented-control-fill-selected);color:var(--e-segmented-control-label-on-fill)}
.seg.p-android:not(.two) .s0 svg,.seg.p-android.two .s1 svg{display:block}
.seg.p-android .sg.hover::before,.seg.p-android .sg.pressed::before{inset:0}
.seg.p-android.dis .sg{box-shadow:inset 0 0 0 1px var(--e-segmented-control-edge-disabled)}
.seg.p-android.dis:not(.two) .s0,.seg.p-android.dis.two .s1{background:var(--e-segmented-control-track);color:var(--e-segmented-control-label-disabled)}
/* HarmonyOS: SegmentButton, capsule type: a capsule track; the chosen capsule is filled with accent and slides. */
.seg.p-harmony{min-height:36px;--pad:3px;border-radius:999px;background:var(--e-segmented-control-track);font-size:calc(var(--fs,17px)*.82)}
.seg.p-harmony .sg{border-radius:999px}
.seg.p-harmony .thumb{border-radius:999px;background:var(--e-segmented-control-pill)}
.seg.p-harmony:not(.two) .s0,.seg.p-harmony.two .s1{color:var(--e-segmented-control-label-on-pill)}
.seg.p-harmony.dis .thumb{background:var(--e-segmented-control-pill-disabled)}
.seg.p-harmony.dis:not(.two) .s0,.seg.p-harmony.dis.two .s1{color:var(--e-segmented-control-label-on-pill-disabled)}
"""

CHECK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    chosen = 1 if state == "selected" else 0
    dis = state == "disabled"
    cls = classes("seg", f"p-{platform}", chosen and "two", state == "focused" and "focused", dis and "dis")
    segs = []
    for i, name in enumerate(LABELS):
        mark = classes("sg", f"s{i}", i == chosen and "sel", i == 2 and state == "hover" and "hover",
                       i == 2 and state == "pressed" and "pressed")
        flip = ' data-toggle="sel"' if i < 2 else ""
        segs.append(f'<span class="{mark}" role="radio" aria-checked="{str(i == chosen).lower()}"{flip}>'
                    f'{CHECK}{ar(name, rtl)}</span>')
    extra = ' aria-disabled="true"' if dis else ""
    return (f'<div class="{cls}" style="--n:{len(LABELS)}" role="radiogroup"{extra} data-toggle="two" data-press>'
            f'<span class="thumb"></span>{"".join(segs)}</div>')
