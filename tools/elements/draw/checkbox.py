# SPDX-License-Identifier: GPL-3.0-or-later
"""Checkbox: a task in a list or a note, and a choice of several in settings."""

from ._common import classes, esc

AR = {
    "Hand in the lab report": "تسليم تقرير المختبر",
    "Friday · Chemistry": "الجمعة · الكيمياء",
    "Show page numbers": "إظهار أرقام الصفحات",
    "Show dates": "إظهار التواريخ",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.ckb-row{display:flex;align-items:flex-start;gap:12px;min-height:44px;padding:10px 14px;border-radius:10px;
background:var(--c-surface-raised);width:100%;max-width:420px}
.ckb-row .txt{flex:1;min-width:0;font-size:var(--fs,17px);line-height:1.3;color:var(--e-checkbox-label)}
.ckb-row .meta{display:block;font-size:calc(var(--fs,17px)*.76);color:var(--e-checkbox-meta)}
.ckb-row:has(.ckb.on) .lbl{color:var(--e-checkbox-label-done);text-decoration:line-through}
.ckb-row.dis .lbl,.ckb-row.dis .meta,.ckb-row.dis:has(.ckb.on) .lbl{color:var(--e-checkbox-label-disabled)}
.ckb{position:relative;flex:none;display:grid;place-items:center;box-sizing:border-box;cursor:pointer;
box-shadow:inset 0 0 0 var(--edge) var(--e-checkbox-edge);transition:background .12s ease-out,box-shadow .12s ease-out}
.ckb svg{width:var(--ck);height:var(--ck);transform:scale(.6);opacity:0;transition:transform .3s var(--spring),opacity .12s ease-out}
.ckb svg path{fill:none;stroke:var(--e-checkbox-check);stroke-width:var(--sw);stroke-linecap:round;stroke-linejoin:round}
.ckb.on{background:var(--e-checkbox-box-on);box-shadow:inset 0 0 0 var(--edge) var(--e-checkbox-box-on)}
.ckb.on svg{transform:none;opacity:1}
.ckb.hover::after{content:"";position:absolute;inset:calc(-1 * var(--halo));border-radius:999px;background:var(--e-checkbox-label);opacity:.08}
.ckb.pressed::after{content:"";position:absolute;inset:calc(-1 * var(--halo));border-radius:999px;background:var(--e-checkbox-label);opacity:.12}
.ckb.focused{outline:2px solid var(--e-checkbox-focus);outline-offset:2px}
.ckb.dis{box-shadow:inset 0 0 0 var(--edge) var(--e-checkbox-edge-disabled);cursor:default}
.ckb.dis.on{background:var(--e-checkbox-box-disabled-on);box-shadow:inset 0 0 0 var(--edge) var(--e-checkbox-box-disabled-on)}
.ckb.dis svg path{stroke:var(--e-checkbox-check-disabled)}
/* iPad and iPhone: our own ToggleStyle, a 22 pt rounded square (no system checkbox, #236); pressed scales to 0.94. */
.ckb.p-apple{width:22px;height:22px;margin-top:1px;border-radius:6px;--edge:1.5px;--ck:16px;--sw:2.6;--halo:0px;transition:transform .12s ease-out,background .12s}
.ckb.p-apple.pressed{transform:scale(.94)}.ckb.p-apple.pressed::after,.ckb.p-apple.hover::after{display:none}
/* Material 3: 18 dp box, 2 dp edge, 2 dp corners, in a 40 dp state layer. */
.ckb.p-android{width:18px;height:18px;margin:3px 3px 0;border-radius:2px;--edge:2px;--ck:16px;--sw:2.6;--halo:11px}
.ckb.p-android.focused{outline-offset:13px;border-radius:2px}
/* HarmonyOS: Checkbox with shape ROUNDED_SQUARE, 20 vp, 1.5 vp edge. */
.ckb.p-harmony{width:20px;height:20px;margin-top:1px;border-radius:5px;--edge:1.5px;--ck:15px;--sw:2.6;--halo:6px}
/* Settings choice on iPad and iPhone: a checkmark at the trailing end of the chosen row, no box. */
.ckb-list{display:grid;width:100%;max-width:420px;border-radius:10px;background:var(--c-surface-raised);padding:0 14px}
.ckb-list .r{display:flex;align-items:center;gap:12px;min-height:44px;font-size:var(--fs,17px);color:var(--e-checkbox-label)}
.ckb-list .r span{flex:1}
.ckb-list .r svg{width:20px;height:20px;flex:none}
.ckb-list .r svg path{fill:none;stroke:var(--e-checkbox-mark);stroke-width:2.6;stroke-linecap:round;stroke-linejoin:round}
"""

CHECK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'

VARIANT_STATES = [
    ("on", "Task in a list or a note"),
    ("setting", "Settings choice on iPad and iPhone: a checkmark"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "setting":
        return (f'<div class="ckb-list" role="list"><div class="r" role="checkbox" aria-checked="true">'
                f'<span>{ar("Show page numbers", rtl)}</span>{CHECK}</div>'
                f'<div class="r" role="checkbox" aria-checked="false"><span>{ar("Show dates", rtl)}</span></div></div>')
    on = state in ("on", "pressed-on", "disabled-on")
    dis = state.startswith("disabled")
    cls = classes("ckb", f"p-{platform}", on and "on", state == "pressed-on" and "pressed",
                  state == "hover-off" and "hover", state == "focused-off" and "focused", dis and "dis")
    label, meta = ar("Hand in the lab report", rtl), ar("Friday · Chemistry", rtl)
    aria = f'role="checkbox" aria-checked="{str(on).lower()}" aria-label="{label}"'
    aria += ' aria-disabled="true"' if dis else ""
    return (f'<div class="{classes("ckb-row", dis and "dis")}"><span class="{cls}" {aria} data-toggle="on" data-press>'
            f'{CHECK}</span><span class="txt"><span class="lbl">{label}</span><span class="meta">{meta}</span></span></div>')
