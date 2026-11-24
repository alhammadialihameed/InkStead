# SPDX-License-Identifier: GPL-3.0-or-later
"""Tab bar: the app's five sections on phones (Today, Notes, Study, Tasks, Voice; P8, P11), and the Android rail."""

from ._common import classes, esc

AR = {"Today": "اليوم", "Notes": "الملاحظات", "Study": "الدراسة", "Tasks": "المهام", "Voice": "الصوت",
      "Tab bar": "شريط الأقسام", "New": "جديد"}

TABS = ["Today", "Notes", "Study", "Tasks", "Voice"]

# Each icon: a body that fills when the tab is chosen, inner lines cut out of the fill, and lines that always stay
# strokes. Drawn here (24 by 24, stroke 1.75): calendar, cards and checklist are not in design/icons.
ICONS = {
    "Today": ("M4 6.5h16v13.5H4z", "M4 10.5h16", "M8.5 3.5v4 M15.5 3.5v4"),
    "Notes": ("M6 3.5h11.5a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1H6z", "M9 3.5v17 M12 8h3.5", ""),
    "Study": ("M8 7.5h12v12.5H8z", "M11 11.5h6 M11 14.5h4", "M5 16.5V4.5h11.5"),
    "Tasks": ("M6.5 4h11a2.5 2.5 0 0 1 2.5 2.5v11a2.5 2.5 0 0 1-2.5 2.5h-11A2.5 2.5 0 0 1 4 17.5v-11A2.5 2.5 0 0 1 6.5 4z",
              "M8 12.2l2.8 2.8L16.2 9.6", ""),
    "Voice": ("M12 3.5a2.5 2.5 0 0 1 2.5 2.5v5.5a2.5 2.5 0 0 1-5 0V6A2.5 2.5 0 0 1 12 3.5z", "",
              "M6.5 11.5a5.5 5.5 0 0 0 11 0 M12 17v3.5"),
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


def glyph(name: str) -> str:
    body, cut, keep = ICONS[name]
    parts = f'<path class="bd" d="{body}"/>'
    if cut:
        parts += f'<path class="ct" d="{cut}"/>'
    if keep:
        parts += f'<path d="{keep}"/>'
    return f'<svg class="tbb-i" viewBox="0 0 24 24" aria-hidden="true">{parts}</svg>'


CSS = """
.tbb{position:relative;display:flex;align-items:stretch;width:100%;max-width:440px;font-family:var(--ui);--cut:var(--e-tab-bar-bar)}
.tbb .it{position:relative;flex:1 1 0;min-width:0;display:grid;justify-items:center;align-content:center;gap:var(--ig);
padding:var(--ipad);color:var(--e-tab-bar-label);cursor:pointer;text-align:center}
.tbb .tbb-i{width:var(--is);height:var(--is);fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;
position:relative;z-index:1}
.tbb .it .bd{fill:transparent;transition:fill .2s ease-out}
.tbb .it .ct{transition:stroke .2s ease-out}
.tbb .it.sel{color:var(--e-tab-bar-selected)}
.tbb .it.sel .bd{fill:currentColor}
.tbb .it.sel .ct{stroke:var(--cut)}
.tbb .it .lb{position:relative;z-index:1;font:500 var(--lfs)/1.15 var(--ui);max-width:100%;overflow-wrap:anywhere}
.tbb .it.sel .lb{font-weight:600}
.tbb .it .pill{position:absolute;z-index:0;border-radius:999px;background:transparent;transition:background .25s ease-out,transform .3s var(--spring)}
.tbb .it.hover .pill,.tbb .it.pressed .pill{background:var(--e-tab-bar-label);opacity:.08}
.tbb .it.pressed .pill{opacity:.14}
.tbb .it.dis{color:var(--e-tab-bar-label-disabled);cursor:default}
.tbb .it.focused{outline:2px solid var(--e-tab-bar-focus);outline-offset:-2px;border-radius:var(--fr)}
/* iPhone (iOS 26): a floating Liquid Glass capsule above the home indicator (P4 clear glass, P11 no Search tab).
   The chosen tab rests on a lighter capsule and its symbol fills; labels are 10 pt and do not grow with Dynamic Type.
   Drawn as the solid fallback: surface-raised with the 1 pt outline-strong edge. */
.tbb.p-apple{--is:24px;--ig:2px;--ipad:6px 2px;--lfs:10.5px;--fr:999px;--cut:var(--e-tab-bar-highlight);min-height:62px;padding:4px;
border-radius:999px;background:var(--e-tab-bar-bar);box-shadow:inset 0 0 0 1px var(--e-tab-bar-edge),0 8px 24px rgba(0,0,0,.14)}
.tbb.p-apple .it .pill{inset:0}
.tbb.p-apple .it.sel .pill{background:var(--e-tab-bar-highlight);opacity:1}
/* Material 3: navigation bar, full width, surface-raised, a 64 by 32 dp pill (the active indicator) behind the chosen
   icon, label 12 sp under it. P1: the accent marks the chosen tab. No edge. */
.tbb.p-android{--is:24px;--ig:4px;--ipad:12px 0 16px;--lfs:calc(var(--fs,17px)*.7);--fr:16px;--cut:var(--e-tab-bar-indicator);
min-height:80px;background:var(--e-tab-bar-bar);border-radius:0 0 12px 12px}
.tbb.p-android .it .pill{top:12px;left:50%;width:56px;height:32px;margin-left:-28px}
.tbb.p-android .it.sel .pill{background:var(--e-tab-bar-indicator);opacity:1}
.tbb.p-android .it .tbb-i{margin-top:4px;margin-bottom:4px}
/* HarmonyOS: the HDS bottom tab bar, 56 vp, icon 24 vp over a 10 fp label, a hairline over it; the chosen tab's icon
   fills in the accent (P1). At most five tabs (P8). */
.tbb.p-harmony{--is:24px;--ig:2px;--ipad:6px 0 8px;--lfs:calc(var(--fs,17px)*.6);--fr:12px;min-height:56px;
background:var(--e-tab-bar-bar);box-shadow:inset 0 1px 0 var(--e-tab-bar-divider);border-radius:0 0 12px 12px}
.tbb.p-harmony .it .pill{inset:2px 6px;border-radius:12px}
/* Android navigation rail (tablets): 96 dp wide, items stacked, the same pill. */
.tbb.rail{flex-direction:column;width:96px;max-width:96px;min-height:0;padding:12px 0;gap:4px;border-radius:12px;
--ipad:4px 0 8px}
.tbb.rail .it{flex:none}
.tbb.rail .it .pill{top:4px}
"""

VARIANT_STATES = [("v-rail", "Android navigation rail (tablets)")]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    rail = state == "v-rail"
    if rail:
        platform, state = "android", "rest"
    chosen = "Study" if state == "selected" else "Notes"
    items = []
    for name in TABS:
        sel = name == chosen
        target = name == "Study"
        dis = name == "Voice" and state == "disabled"
        cls = classes("it", sel and "sel", target and state == "hover" and "hover", target and state == "pressed" and "pressed",
                      target and state == "focused" and "focused", dis and "dis")
        attrs = f'role="tab" aria-selected="{str(sel).lower()}"'
        if dis:
            attrs += ' aria-disabled="true"'
        if name in ("Notes", "Study") and not dis:
            attrs += ' data-toggle="sel"'
        if target:
            attrs += " data-press"
        items.append(f'<span class="{cls}" {attrs}><span class="pill"></span>{glyph(name)}'
                     f'<span class="lb">{ar(name, rtl)}</span></span>')
    cls = classes("tbb", f"p-{platform}", rail and "rail")
    return f'<div class="{cls}" role="tablist" aria-label="{ar("Tab bar", rtl)}">{"".join(items)}</div>'
