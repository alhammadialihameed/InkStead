# SPDX-License-Identifier: GPL-3.0-or-later
"""Stepper: raises or lowers a small whole number one step at a time (daily limits in deck presets)."""

from ._common import classes, esc

AR = {
    "New cards a day": "بطاقات جديدة في اليوم",
    "Up to 200 reviews": "حتى ٢٠٠ مراجعة",
    "20": "٢٠",
    "21": "٢١",
    "0": "٠",
    "1": "١",
    "Fewer": "أقل",
    "More": "أكثر",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.stp-row{display:flex;align-items:center;gap:12px;min-height:44px;padding:8px 14px;border-radius:10px;
background:var(--c-surface-raised);width:100%;max-width:440px;flex-wrap:wrap}
.stp-row .txt{flex:1 1 9em;min-width:0;font-size:var(--fs,17px);line-height:1.3;color:var(--e-stepper-label)}
.stp-row .hint{display:block;font-size:calc(var(--fs,17px)*.76);color:var(--e-stepper-hint)}
.stp-row.dis .txt,.stp-row.dis .hint{color:var(--e-stepper-label-disabled)}
.stp{display:inline-flex;align-items:center;flex:none;font:500 var(--fs,17px)/1 var(--ui);color:var(--e-stepper-value);cursor:pointer}
.stp .v{font-variant-numeric:tabular-nums;min-width:2ch;text-align:center}
.stp .v .b{display:none}.stp.up .v .a{display:none}.stp.up .v .b{display:inline}
.stp .bt{position:relative;display:grid;place-items:center;color:var(--e-stepper-symbol)}
.stp .bt svg{width:var(--ic);height:var(--ic)}
.stp .bt svg path{fill:none;stroke:currentColor;stroke-width:2.2;stroke-linecap:round}
.stp .bt.hover::after,.stp .bt.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-stepper-symbol);opacity:.08}
.stp .bt.pressed::after{opacity:.14}
.stp .bt.focused{outline:2px solid var(--e-stepper-focus);outline-offset:2px}
.stp .bt.off{color:var(--e-stepper-symbol-disabled);cursor:default}
.stp.dis .v,.stp-row.dis .stp .v{color:var(--e-stepper-label-disabled)}
/* iPad and iPhone: the value as text before a capsule of − and + (UIStepper, 94 by 32 pt) with a divider. */
.stp.p-apple{gap:12px;--ic:18px}
.stp.p-apple .cap{display:inline-flex;align-items:center;height:32px;border-radius:999px;background:var(--e-stepper-fill)}
.stp.p-apple .bt{width:47px;height:32px;border-radius:999px}
.stp.p-apple .dv{width:1px;height:18px;background:var(--e-stepper-divider)}
/* Android: no Material 3 stepper. Two outlined icon buttons, 40 dp in a 48 dp target, the value between them. */
.stp.p-android{gap:8px;--ic:20px}
.stp.p-android .cap{display:contents}.stp.p-android .dv{display:none}
.stp.p-android .bt{width:40px;height:40px;border-radius:999px;box-shadow:inset 0 0 0 1px var(--e-stepper-edge)}
.stp.p-android .bt.off{box-shadow:inset 0 0 0 1px var(--e-stepper-edge-disabled)}
.stp.p-android .bt.minus{order:-1}
/* HarmonyOS: the Counter shape: − value + inside one rounded box. */
.stp.p-harmony{--ic:18px}
.stp.p-harmony .cap{display:contents}.stp.p-harmony .dv{display:none}
.stp.p-harmony{height:32px;border-radius:16px;background:var(--e-stepper-fill)}
.stp.p-harmony .bt{width:36px;height:32px;border-radius:16px}
.stp.p-harmony .bt.minus{order:-1}
.stp.p-harmony .v{padding:0 4px}
"""

MINUS = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 12h12"/></svg>'
PLUS = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 6v12M6 12h12"/></svg>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    dis = state == "disabled"
    limit = state == "at-limit"
    low, high = ("0", "1") if limit else ("20", "21")
    minus = classes("bt", "minus", (dis or limit) and "off")
    plus = classes("bt", "plus", dis and "off", state == "hover" and "hover", state == "pressed" and "pressed",
                   state == "focused" and "focused")
    dmin = ' aria-disabled="true"' if dis or limit else ""
    dplus = ' aria-disabled="true"' if dis else ""
    value = (f'<span class="v" aria-live="polite"><span class="a">{ar(low, rtl)}</span>'
             f'<span class="b">{ar(high, rtl)}</span></span>')
    buttons = (f'<span class="cap"><span class="{minus}" role="button" aria-label="{ar("Fewer", rtl)}"{dmin}>{MINUS}</span>'
               f'<span class="dv"></span><span class="{plus}" role="button" aria-label="{ar("More", rtl)}"{dplus} data-press>{PLUS}</span></span>')
    body = value + buttons
    return (f'<div class="{classes("stp-row", dis and "dis")}"><span class="txt">{ar("New cards a day", rtl)}'
            f'<span class="hint">{ar("Up to 200 reviews", rtl)}</span></span>'
            f'<span class="{classes("stp", f"p-{platform}", dis and "dis")}" data-toggle="up">{body}</span></div>')
