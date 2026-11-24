# SPDX-License-Identifier: GPL-3.0-or-later
"""Width picker: three quick widths for the pen in hand, drawn as dots at their real relative size."""

from ._common import classes, esc

AR = {"0.3 mm": "٠٫٣ مم", "0.5 mm": "٠٫٥ مم", "1.0 mm": "١٫٠ مم", "Width": "السُّمك"}

WIDTHS = [("0.3 mm", 4), ("0.5 mm", 7), ("1.0 mm", 12)]


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.wpw{display:flex;flex-wrap:wrap;align-items:center;gap:8px 12px;padding:10px 12px;border-radius:16px;background:var(--c-surface-raised);
font-size:var(--fs,15px);--i:1;cursor:pointer}
.wpw.big{--i:2}
.wp{position:relative;display:grid;grid-template-columns:repeat(3,var(--sw));flex:none}
.wp .sg{position:relative;z-index:1;display:grid;place-items:center;height:var(--h);color:var(--e-width-picker-dot)}
.wp .sg b{display:block;border-radius:999px;background:currentColor}
.wp .thumb{position:absolute;z-index:0;top:var(--pad);bottom:var(--pad);inset-inline-start:var(--pad);width:calc(var(--sw) - 2 * var(--pad));
transform:translateX(calc(var(--i) * var(--sw)));transition:transform .3s var(--spring)}
[dir=rtl] .wp .thumb{transform:translateX(calc(var(--i) * var(--sw) * -1))}
.wp .sg.hover::before,.wp .sg.pressed::before{content:"";position:absolute;inset:var(--pad);border-radius:inherit;background:var(--e-width-picker-dot);opacity:.08}
.wp .sg.pressed::before{opacity:.14}.wp .sg.pressed b{transform:scale(.85)}
.wp.focused{outline:2px solid var(--e-width-picker-focus);outline-offset:2px}
.wpw .val{color:var(--e-width-picker-value);font-variant-numeric:tabular-nums;white-space:nowrap}
.wpw .val .v2,.wpw.big .val .v1{display:none}.wpw.big .val .v2{display:inline}
.wpw.dis{cursor:default}.wpw.dis .val{color:var(--e-width-picker-disabled)}
.wpw.dis .wp .sg{color:var(--e-width-picker-disabled)}
/* iPad and iPhone: a sunken capsule; the chosen width sits on a raised thumb with our 1.5 pt accent edge (UIKit images). */
.wpw.p-apple .wp{--sw:44px;--h:36px;--pad:3px;border-radius:999px;background:var(--e-width-picker-track)}
.wpw.p-apple .sg{border-radius:999px}
.wpw.p-apple .thumb{border-radius:999px;background:var(--e-width-picker-thumb);
box-shadow:inset 0 0 0 1.5px var(--e-width-picker-selected-edge),0 2px 6px rgba(0,0,0,.12)}
.wpw.p-apple.dis .thumb{box-shadow:inset 0 0 0 1.5px var(--e-width-picker-disabled)}
/* Android: Material 3 outlined segmented buttons, 40 dp; the chosen segment is filled with an accent edge. */
.wpw.p-android .wp{--sw:52px;--h:40px;--pad:0px}
.wpw.p-android .thumb{display:none}
.wpw.p-android .sg{box-shadow:inset 0 0 0 1px var(--e-width-picker-edge);margin-inline-start:-1px;transition:background .12s,box-shadow .12s}
.wpw.p-android .s0{margin-inline-start:0;border-start-start-radius:999px;border-end-start-radius:999px}
.wpw.p-android .s2{border-start-end-radius:999px;border-end-end-radius:999px}
.wpw.p-android:not(.big) .s1,.wpw.p-android.big .s2{z-index:2;background:var(--e-width-picker-selected-fill);color:var(--e-width-picker-dot-on-fill);
box-shadow:inset 0 0 0 1.5px var(--e-width-picker-selected-edge)}
.wpw.p-android .sg.hover::before,.wpw.p-android .sg.pressed::before{inset:0}
.wpw.p-android.dis .sg,.wpw.p-android.dis:not(.big) .s1{background:none;color:var(--e-width-picker-disabled);box-shadow:inset 0 0 0 1px var(--e-width-picker-disabled)}
/* HarmonyOS: SegmentButton, capsule type; the chosen width sits on an accent capsule that slides. */
.wpw.p-harmony .wp{--sw:44px;--h:36px;--pad:3px;border-radius:999px;background:var(--e-width-picker-track)}
.wpw.p-harmony .sg{border-radius:999px}
.wpw.p-harmony .thumb{border-radius:999px;background:var(--e-width-picker-pill)}
.wpw.p-harmony:not(.big) .s1,.wpw.p-harmony.big .s2{color:var(--e-width-picker-dot-on-pill)}
.wpw.p-harmony.dis .thumb{background:var(--e-width-picker-disabled)}
.wpw.p-harmony.dis:not(.big) .s1{color:var(--e-width-picker-dot-on-pill-disabled)}
"""


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    big = state == "selected"
    dis = state == "disabled"
    chosen = 2 if big else 1
    segs = []
    for i, (label, d) in enumerate(WIDTHS):
        cls = classes("sg", f"s{i}", i == 2 and state == "hover" and "hover", i == 2 and state == "pressed" and "pressed")
        segs.append(f'<span class="{cls}" role="radio" aria-checked="{str(i == chosen).lower()}" aria-label="{ar(label, rtl)}">'
                    f'<b style="width:{d}px;height:{d}px"></b></span>')
    wp = classes("wp", state == "focused" and "focused")
    extra = ' aria-disabled="true"' if dis else ""
    return (f'<div class="{classes("wpw", f"p-{platform}", big and "big", dis and "dis")}" data-toggle="big" data-press>'
            f'<div class="{wp}" role="radiogroup" aria-label="{ar("Width", rtl)}"{extra}><span class="thumb"></span>{"".join(segs)}</div>'
            f'<span class="val"><span class="v1">{ar("0.5 mm", rtl)}</span><span class="v2">{ar("1.0 mm", rtl)}</span></span></div>')
