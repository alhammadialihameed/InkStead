# SPDX-License-Identifier: GPL-3.0-or-later
"""Button: a labeled action in six variants."""

from ._common import classes, t

CSS = """
.btn-row{display:flex;flex-wrap:wrap;gap:10px;align-items:center}
.btn{position:relative;display:inline-flex;align-items:center;justify-content:center;gap:8px;border:0;cursor:pointer;
font:600 var(--fs,17px)/1.2 var(--ui);white-space:nowrap;transition:transform .12s ease-out}
.btn::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:0;transition:opacity .12s}
.btn.primary{background:var(--e-button-primary-fill);color:var(--e-button-primary-label)}
.btn.secondary{background:var(--e-button-secondary-fill);color:var(--e-button-secondary-label);
box-shadow:inset 0 0 0 1px var(--e-button-secondary-edge)}
.btn.quiet{background:none;color:var(--e-button-quiet-label)}
.btn.danger{background:var(--e-button-danger-fill);color:var(--e-button-danger-label)}
.btn.quiet-danger{background:none;color:var(--e-button-quiet-danger-label)}
.btn.icon{background:none;color:var(--e-button-icon);padding:0!important;width:44px;min-width:44px}
.btn.dis{background:var(--e-button-disabled-fill);color:var(--e-button-disabled-label);box-shadow:none;cursor:default}
.btn.quiet.dis,.btn.icon.dis,.btn.quiet-danger.dis{background:none}
.btn.secondary.dis{box-shadow:inset 0 0 0 1px var(--e-button-disabled-edge)}
.btn.focused{outline:2px solid var(--e-button-focus);outline-offset:2px}
.btn svg{width:22px;height:22px}
/* iOS 26: capsule, 44 pt tall for the main action; pressing scales to 0.97 (our own ButtonStyle). */
.btn.p-apple{min-height:44px;padding:0 20px;border-radius:999px}
.btn.p-apple.pressed{transform:scale(.97)}
.btn.p-apple.hover::after{opacity:.06}
/* Material 3 Expressive: 40 dp, full round, label 14 sp medium; state layers 8 % hover, 10 % pressed (drawn by the platform). */
.btn.p-android{min-height:40px;padding:0 24px;border-radius:999px;font-size:calc(var(--fs,17px)*.82);font-weight:500}
.btn.p-android.hover::after{opacity:.08}.btn.p-android.pressed::after{opacity:.1}
.btn.p-android.icon{width:48px;min-height:48px}
/* HarmonyOS: capsule 40 vp; press effect darkens (drawn by the platform). */
.btn.p-harmony{min-height:40px;padding:0 20px;border-radius:999px;font-size:calc(var(--fs,17px)*.94);font-weight:500}
.btn.p-harmony.hover::after{opacity:.05}.btn.p-harmony.pressed::after{opacity:.1}
.btn.p-harmony.icon{width:40px;min-height:40px}
"""

MORE = ('<svg viewBox="0 0 24 24" aria-hidden="true"><g fill="currentColor"><circle cx="5.5" cy="12" r="1.75"/>'
        '<circle cx="12" cy="12" r="1.75"/><circle cx="18.5" cy="12" r="1.75"/></g></svg>')

LABELS = {"primary": "Import PDF", "secondary": "Choose folder", "quiet": "Cancel", "danger": "Delete",
          "quiet-danger": "Remove", "icon": "More"}

VARIANT_STATES = [
    ("primary", "Primary"), ("secondary", "Secondary"), ("quiet", "Quiet"), ("danger", "Danger"),
    ("quiet-danger", "Quiet danger"), ("icon", "Icon"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state.startswith("quiet-danger"):
        variant, mod = "quiet-danger", state[len("quiet-danger-"):]
    else:
        variant, _, mod = state.partition("-")
    cls = classes("btn", variant, f"p-{platform}", mod == "pressed" and "pressed", mod == "hover" and "hover",
                  mod == "focused" and "focused", mod == "disabled" and "dis")
    label = t(LABELS[variant], rtl)
    dis = ' aria-disabled="true"' if mod == "disabled" else ""
    if variant == "icon":
        return f'<div class="btn-row"><span class="{cls}" role="button" aria-label="{label}"{dis} data-press>{MORE}</span></div>'
    return f'<div class="btn-row"><span class="{cls}" role="button"{dis} data-press>{label}</span></div>'
