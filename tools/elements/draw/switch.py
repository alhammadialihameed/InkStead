# SPDX-License-Identifier: GPL-3.0-or-later
"""Switch: an on/off setting at the trailing end of a row."""

from ._common import classes, t

CSS = """
.sw-row{display:flex;align-items:center;gap:12px;min-height:44px;padding:6px 14px;border-radius:10px;
background:var(--c-surface-raised);width:100%;max-width:420px}
.sw-row .lbl{flex:1;min-width:0;font-size:var(--fs,17px);line-height:1.3;color:var(--e-switch-label)}
.sw-row .hint{display:block;font-size:calc(var(--fs,17px)*.76);color:var(--e-switch-hint)}
.sw-row.dis .lbl{color:var(--e-switch-label-disabled)}.sw-row.dis .hint{color:var(--e-switch-label-disabled)}
.sw{position:relative;flex:none;border-radius:999px;background:var(--e-switch-track-off);
box-shadow:inset 0 0 0 var(--edge) var(--e-switch-edge-off);transition:background .3s var(--spring),box-shadow .3s var(--spring)}
.sw .knob{position:absolute;top:50%;inset-inline-start:var(--pad);width:var(--k-off);height:var(--k-off);border-radius:999px;
transform:translateY(-50%);background:var(--e-switch-knob-off);
transition:inset-inline-start .3s var(--spring),width .3s var(--spring),height .3s var(--spring),background .3s var(--spring)}
.sw.on{background:var(--e-switch-track-on);box-shadow:inset 0 0 0 var(--edge) var(--e-switch-track-on)}
.sw.on .knob{inset-inline-start:calc(var(--w) - var(--k-on) - var(--pad-on));width:var(--k-on);height:var(--k-on);background:var(--e-switch-knob-on)}
.sw .knob svg{display:none}
.sw.hover{filter:none}
.sw.hover::after{content:"";position:absolute;inset:calc(-1 * var(--halo));border-radius:999px;background:var(--e-switch-label);opacity:.08}
.sw.pressed .knob{width:var(--k-press);height:var(--k-press)}
.sw.on.pressed .knob{inset-inline-start:calc(var(--w) - var(--k-press) - var(--pad-on))}
.sw.focused{outline:2px solid var(--e-switch-focus);outline-offset:2px}
.sw.dis{background:var(--e-switch-track-disabled);box-shadow:inset 0 0 0 var(--edge) var(--e-switch-edge-disabled)}
.sw.dis .knob{background:var(--e-switch-knob-disabled-off)}
.sw.dis.on{background:var(--e-switch-track-disabled-on);box-shadow:inset 0 0 0 var(--edge) var(--e-switch-track-disabled-on)}
.sw.dis.on .knob{background:var(--e-switch-knob-disabled-on)}
/* iOS: 51 by 31, knob 27; our own style adds the 1.5 pt edge so the off state reaches 3:1 (#236). */
.sw.p-apple{--w:51px;width:51px;height:31px;--pad:2px;--pad-on:2px;--k-off:27px;--k-on:27px;--k-press:33px;--edge:1.5px;--halo:0px}
.sw.p-apple .knob{box-shadow:0 2px 4px rgba(0,0,0,.18)}
.sw.p-apple.hover::after{display:none}
/* Material 3: 52 by 32, 2 dp edge, thumb 16 off, 24 on, 28 pressed, check icon on the thumb when on. */
.sw.p-android{--w:52px;width:52px;height:32px;--pad:8px;--pad-on:4px;--k-off:16px;--k-on:24px;--k-press:28px;--edge:2px;--halo:4px}
.sw.p-android.on .knob svg{display:block;margin:auto;height:100%}
.sw.p-android.pressed .knob{--pad:2px}
/* HarmonyOS: 40 by 24, knob 20; our edge added as on iOS. */
.sw.p-harmony{--w:40px;width:40px;height:24px;--pad:2px;--pad-on:2px;--k-off:20px;--k-on:20px;--k-press:20px;--edge:1.5px;--halo:4px}
"""

CHECK = ('<svg viewBox="0 0 24 24" width="16" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5" fill="none" '
         'stroke="var(--e-switch-track-on)" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    on = state in ("on", "pressed-on", "disabled-on")
    dis = state.startswith("disabled")
    cls = classes("sw", f"p-{platform}", on and "on", state == "pressed-on" and "pressed",
                  state == "hover-off" and "hover", state == "focused-off" and "focused", dis and "dis")
    label, hint = t("Show streak", rtl), t("On the Study screen", rtl)
    aria = f'role="switch" aria-checked="{str(on).lower()}" aria-label="{label}"'
    aria += ' aria-disabled="true"' if dis else ""
    return (f'<div class="{classes("sw-row", dis and "dis")}"><span class="lbl">{label}<span class="hint">{hint}</span>'
            f'</span><span class="{cls}" {aria} data-toggle="on" data-press><span class="knob">{CHECK}</span></span></div>')
