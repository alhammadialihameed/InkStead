# SPDX-License-Identifier: GPL-3.0-or-later
"""Slider: picks a value in a range by dragging (target retention, eye comfort strength, graph variables, opacity)."""

from ._common import classes, esc

AR = {
    "Target retention": "نسبة التذكر المستهدفة",
    "90 %": "٩٠٪",
    "95 %": "٩٥٪",
    "About 34 reviews a day": "نحو ٣٤ مراجعة في اليوم",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.sld-w{display:grid;gap:6px;width:100%;max-width:400px;padding:10px 14px;border-radius:10px;background:var(--c-surface-raised)}
.sld-w .hd{display:flex;justify-content:space-between;gap:12px;font-size:var(--fs,17px);line-height:1.3}
.sld-w .lbl{color:var(--e-slider-label);min-width:0}
.sld-w .val{color:var(--e-slider-value);font-variant-numeric:tabular-nums;white-space:nowrap}
.sld-w .val .b{display:none}.sld-w:has(.sld.hi) .val .a{display:none}.sld-w:has(.sld.hi) .val .b{display:inline}
.sld-w .hint{font-size:calc(var(--fs,17px)*.76);color:var(--e-slider-hint)}
.sld-w.dis .lbl,.sld-w.dis .val,.sld-w.dis .hint{color:var(--e-slider-label-disabled)}
.sld{position:relative;height:var(--h);--v:.74;cursor:pointer}
.sld.hi{--v:.93}
.sld .trk,.sld .fil{position:absolute;top:50%;height:var(--th);transform:translateY(-50%);border-radius:999px}
.sld .trk{inset-inline:var(--trk-start,0) 0;background:var(--e-slider-track)}
.sld .fil{inset-inline-start:0;width:calc(var(--v) * 100% - var(--gap,0px));background:var(--e-slider-fill);transition:width .3s var(--spring)}
.sld .thm{position:absolute;top:50%;inset-inline-start:calc(var(--v) * 100%);width:var(--kw);height:var(--kh);
margin-inline-start:calc(var(--kw) / -2);transform:translateY(-50%);border-radius:999px;
transition:inset-inline-start .3s var(--spring),width .12s ease-out,margin .12s ease-out}
.sld .stop{display:none}
.sld.hover .thm::after{content:"";position:absolute;inset:calc(-1 * var(--halo));border-radius:999px;background:var(--e-slider-label);opacity:.08}
.sld.focused .thm{outline:2px solid var(--e-slider-focus);outline-offset:2px}
.sld.dis{cursor:default}
.sld.dis .fil{background:var(--e-slider-fill-disabled)}.sld.dis .trk{background:var(--e-slider-track-disabled)}
/* iPad and iPhone: 4 pt track, 28 pt round thumb; our thumb image adds the 1.5 pt edge (UIKit UISlider). */
.sld.p-apple{--h:32px;--th:4px;--kw:28px;--kh:28px;--halo:0px}
.sld.p-apple .thm{background:var(--e-slider-thumb);box-shadow:inset 0 0 0 1.5px var(--e-slider-thumb-edge),0 2px 6px rgba(0,0,0,.16)}
.sld.p-apple.pressed .thm{transform:translateY(-50%) scale(1.12)}
.sld.p-apple.dis .thm{box-shadow:inset 0 0 0 1.5px var(--e-slider-thumb-edge-disabled)}
/* Material 3 Expressive: 16 dp track with a 6 dp gap on each side of a 4 by 44 dp bar thumb, which narrows to
   2 dp while dragged; a stop dot at the end of the track. */
.sld.p-android{--h:44px;--th:16px;--kw:4px;--kh:44px;--gap:8px;--trk-start:calc(var(--v) * 100% + 8px);--halo:0px}
.sld.p-android .trk{transition:inset-inline-start .3s var(--spring)}
.sld.p-android .fil{border-start-end-radius:2px;border-end-end-radius:2px}
.sld.p-android .trk{border-start-start-radius:2px;border-end-start-radius:2px}
.sld.p-android .thm{background:var(--e-slider-fill)}
.sld.p-android.pressed .thm{width:2px;margin-inline-start:-1px}
.sld.p-android .stop{display:block;position:absolute;top:50%;inset-inline-end:6px;width:4px;height:4px;margin-top:-2px;border-radius:2px;background:var(--e-slider-fill)}
.sld.p-android.dis .thm,.sld.p-android.dis .stop{background:var(--e-slider-fill-disabled)}
.sld.p-android.focused .thm{outline-offset:3px}
/* HarmonyOS: 4 vp track, 20 vp round thumb with blockBorderColor. */
.sld.p-harmony{--h:32px;--th:4px;--kw:20px;--kh:20px;--halo:6px}
.sld.p-harmony .thm{background:var(--e-slider-thumb);box-shadow:inset 0 0 0 1.5px var(--e-slider-thumb-edge),0 1px 4px rgba(0,0,0,.16)}
.sld.p-harmony.dis .thm{box-shadow:inset 0 0 0 1.5px var(--e-slider-thumb-edge-disabled)}
"""


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    dis = state == "disabled"
    cls = classes("sld", f"p-{platform}", state == "pressed" and "pressed", state == "hover" and "hover",
                  state == "focused" and "focused", dis and "dis")
    label = ar("Target retention", rtl)
    aria = f'role="slider" aria-label="{label}" aria-valuemin="70" aria-valuemax="97" aria-valuenow="90"'
    aria += ' aria-disabled="true"' if dis else ""
    return (f'<div class="{classes("sld-w", dis and "dis")}"><div class="hd"><span class="lbl">{label}</span>'
            f'<span class="val"><span class="a">{ar("90 %", rtl)}</span><span class="b">{ar("95 %", rtl)}</span></span></div>'
            f'<div class="{cls}" {aria} data-toggle="hi" data-press><span class="trk"></span><span class="fil"></span>'
            f'<span class="stop"></span><span class="thm"></span></div>'
            f'<span class="hint">{ar("About 34 reviews a day", rtl)}</span></div>')
