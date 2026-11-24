# SPDX-License-Identifier: GPL-3.0-or-later
"""Split view: two open tabs side by side (or top and bottom) with a divider and its grip."""

from ._common import classes, esc

AR = {
    "Lecture 4.pdf": "المحاضرة ٤.pdf",
    "Physics lab": "مختبر الفيزياء",
    "Summary.md": "ملخص.md",
    "page 12 of 62": "صفحة ١٢ من ٦٢",
    "page 3 of 48": "صفحة ٣ من ٤٨",
    "typed note": "ملاحظة مكتوبة",
    "Swap sides": "تبديل الجانبين",
    "Top and bottom": "أعلى وأسفل",
    "Scroll together": "التمرير معًا",
    "Close split view": "إغلاق العرض المقسوم",
    "Divider": "الفاصل",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CHECK = "M5 12.5l4.5 4.5L19 7.5"

CSS = """
.spw{display:grid;gap:12px;width:100%;max-width:520px;font-size:var(--fs,15px)}
.spv{display:flex;width:100%;height:210px;border-radius:12px;overflow:hidden;background:var(--e-split-view-pane);--a:1;--b:1}
.spv.wide{--a:2}
.spv.stack{flex-direction:column;height:300px}
.spv .pn{flex:var(--a) 1 0;min-width:0;min-height:0;display:flex;flex-direction:column;transition:flex-grow .35s var(--spring)}
.spv .pn+.dv+.pn{flex:var(--b) 1 0}
.spv .tb{display:grid;padding:6px 10px;background:var(--e-split-view-bar);min-width:0}
.spv .tb b{font-weight:600;color:var(--e-split-view-title);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.spv .tb small{font-size:.76em;color:var(--e-split-view-meta);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.spv .pg{flex:1;margin:8px;border-radius:4px;min-height:0;background-color:var(--e-split-view-page);
background-image:repeating-linear-gradient(to bottom,transparent 0 11px,var(--e-split-view-line) 11px 12px);background-position:0 10px}
.spv .dv{position:relative;flex:none;display:grid;place-items:center;cursor:col-resize}
.spv.stack .dv{cursor:row-resize}
.spv .dv i{display:block;border-radius:999px;background:var(--e-split-view-grip);transition:height .15s ease-out,width .15s ease-out,background .15s}
.spv .dv.hover i{--gl:44px}
.spv .dv.pressed i{background:var(--e-split-view-grip-active);--gw:6px}
.spv .dv.focused{outline:2px solid var(--e-split-view-focus);outline-offset:2px;z-index:1}
.spv:not(.stack) .dv i{width:var(--gw,4px);height:var(--gl,32px)}
.spv.stack .dv i{height:var(--gw,4px);width:var(--gl,32px)}
.spm{justify-self:center;display:grid;width:min(100%,250px);padding:4px;border-radius:14px;background:var(--e-split-view-menu);
box-shadow:inset 0 0 0 1px var(--e-split-view-menu-edge),0 10px 30px rgba(0,0,0,.18)}
.spm .mi{display:flex;align-items:center;gap:8px;min-height:40px;padding:0 12px;border-radius:9px;color:var(--e-split-view-menu-item)}
.spm .mi .ck{flex:none;width:18px;height:18px;fill:none;stroke:var(--e-split-view-check);stroke-width:2.2;stroke-linecap:round;stroke-linejoin:round;visibility:hidden}
.spm .mi.on .ck{visibility:visible}
.spm .mi.off{color:var(--e-split-view-disabled)}
.spm .sep{height:1px;margin:4px 12px;background:var(--e-split-view-menu-edge)}
/* iPad and iPhone: a 12 pt sunken divider with hairline edges on both sides and a 4 by 32 pt grip. */
.spw.p-apple .dv{width:12px;background:var(--e-split-view-divider);box-shadow:inset 1px 0 0 var(--e-split-view-edge),inset -1px 0 0 var(--e-split-view-edge)}
.spw.p-apple .spv.stack .dv{width:auto;height:12px;box-shadow:inset 0 1px 0 var(--e-split-view-edge),inset 0 -1px 0 var(--e-split-view-edge)}
/* Android: Material 3 panes with 16 dp corners and a 24 dp gap; the VerticalDragHandle (4 by 48 dp) sits in the gap. */
.spw.p-android .spv{gap:0;padding:8px;background:var(--e-split-view-divider)}
.spw.p-android .pn{border-radius:16px;overflow:hidden;background:var(--e-split-view-pane);box-shadow:inset 0 0 0 1px var(--e-split-view-edge)}
.spw.p-android .dv{width:24px}
.spw.p-android .spv.stack .dv{width:auto;height:24px}
.spw.p-android .spv:not(.stack) .dv i{--gl:48px}
.spw.p-android .spv.stack .dv i{--gl:48px}
.spw.p-android .spm{border-radius:4px;padding:8px 0}.spw.p-android .spm .mi{border-radius:0;min-height:48px}
/* HarmonyOS: an 8 vp divider line pair with a capsule grip; menus with 20 vp corners. */
.spw.p-harmony .dv{width:16px;background:var(--e-split-view-divider);box-shadow:inset 1px 0 0 var(--e-split-view-edge),inset -1px 0 0 var(--e-split-view-edge)}
.spw.p-harmony .spv.stack .dv{width:auto;height:16px;box-shadow:inset 0 1px 0 var(--e-split-view-edge),inset 0 -1px 0 var(--e-split-view-edge)}
.spw.p-harmony .spv:not(.stack) .dv i{--gl:40px}
.spw.p-harmony .spm{border-radius:20px}
"""


def pane(name, meta, rtl):
    return (f'<div class="pn"><div class="tb"><b>{ar(name, rtl)}</b><small>{ar(meta, rtl)}</small></div>'
            f'<div class="pg"></div></div>')


def menu(rtl, on=False, off=False):
    ck = f'<svg class="ck" viewBox="0 0 24 24" aria-hidden="true"><path d="{CHECK}"/></svg>'
    st = ' aria-disabled="true"' if off else ""
    return (f'<div class="spm" role="menu"><span class="mi" role="menuitem">{ck}{ar("Swap sides", rtl)}</span>'
            f'<span class="mi" role="menuitem">{ck}{ar("Top and bottom", rtl)}</span>'
            f'<span class="{classes("mi", on and "on", off and "off")}" role="menuitemcheckbox" aria-checked="{str(on).lower()}"{st}>'
            f'{ck}{ar("Scroll together", rtl)}</span><span class="sep"></span>'
            f'<span class="mi" role="menuitem">{ck}{ar("Close split view", rtl)}</span></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    stack = state == "stack"
    dv = classes("dv", state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused")
    second = ("Summary.md", "typed note") if state == "disabled" else ("Physics lab", "page 3 of 48")
    split = (f'<div class="{classes("spv", stack and "stack", state == "pressed" and "wide")}" data-toggle="wide">'
             f'{pane("Lecture 4.pdf", "page 12 of 62", rtl)}'
             f'<div class="{dv}" role="separator" aria-orientation="{"horizontal" if stack else "vertical"}" '
             f'aria-valuenow="{60 if state == "pressed" else 50}" aria-label="{ar("Divider", rtl)}" tabindex="-1" data-press><i></i></div>'
             f'{pane(*second, rtl)}</div>')
    extra = ""
    if state in ("selected", "menu"):
        extra = menu(rtl, on=state == "selected")
    elif state == "disabled":
        extra = menu(rtl, off=True)
    return f'<div class="{classes("spw", f"p-{platform}")}">{split}{extra}</div>'


VARIANT_STATES = [
    ("rest", "Side by side"),
    ("stack", "Top and bottom"),
    ("menu", "Split view menu"),
]
