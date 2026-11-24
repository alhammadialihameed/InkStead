# SPDX-License-Identifier: GPL-3.0-or-later
"""Quick capture: the New sheet's three tiles, Notebook, Note and Whiteboard."""

from ._common import classes, esc

AR = {
    "Notebook": "دفتر",
    "Pages to write on": "صفحات للكتابة بالقلم",
    "Note": "ملاحظة",
    "Typed text, Markdown": "نص مكتوب، Markdown",
    "Whiteboard": "سبورة",
    "One endless page": "صفحة واحدة بلا حدود",
}

TILES = [("Notebook", "Pages to write on", "nb"), ("Note", "Typed text, Markdown", "nt"), ("Whiteboard", "One endless page", "wb")]


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.qc-wrap{container-type:inline-size;width:100%;max-width:420px}
.qc-set{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:10px}
.qc-set.stack{grid-template-columns:1fr;max-width:340px}
.qc{position:relative;display:grid;align-content:start;justify-items:start;gap:4px;min-height:104px;padding:12px;cursor:pointer;
background:var(--e-quick-capture-tile);box-shadow:inset 0 0 0 1px var(--e-quick-capture-edge);
transition:transform .3s var(--spring),opacity .3s ease-out}
.qc::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-quick-capture-title);opacity:0;transition:opacity .12s;pointer-events:none}
.qc.hover::after{opacity:.05}.qc.pressed::after{opacity:.09}
.qc.focused{outline:2px solid var(--e-quick-capture-focus);outline-offset:2px}
.qc svg{width:28px;height:28px;margin-bottom:6px;fill:none;stroke:var(--e-quick-capture-icon);stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.qc b{font:600 calc(var(--fs,17px)*.94)/1.25 var(--ui);color:var(--e-quick-capture-title)}
.qc small{font:400 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-quick-capture-line)}
.qc-set.stack .qc{grid-template-columns:auto 1fr;min-height:56px;align-items:center;column-gap:12px}
.qc-set.stack .qc svg{grid-row:1/3;margin:0}
/* Too narrow for three tiles side by side (a narrow window or the largest text): the tiles stack as rows. */
@container (max-width:340px){.qc-set{grid-template-columns:1fr}
.qc-set .qc{grid-template-columns:auto 1fr;min-height:56px;align-items:center;column-gap:12px}
.qc-set .qc svg{grid-row:1/3;margin:0}}
.qc.dis{cursor:default;box-shadow:inset 0 0 0 1px var(--e-quick-capture-disabled)}
.qc.dis svg{stroke:var(--e-quick-capture-disabled)}.qc.dis b,.qc.dis small{color:var(--e-quick-capture-disabled)}
.qc-set.down .qc{transform:translateY(24px);opacity:0}
.qc-set .qc:nth-child(2){transition-delay:30ms}.qc-set .qc:nth-child(3){transition-delay:60ms}
/* iOS 26: tiles in the New sheet with 20 pt corners (concentric with the sheet); pressing scales to 0.97. */
.qc-set.p-apple .qc{border-radius:20px}.qc-set.p-apple .qc.pressed{transform:scale(.97)}
/* Material 3 Expressive: outlined cards with 16 dp corners (large shape), ripple state layer. */
.qc-set.p-android .qc{border-radius:16px}.qc-set.p-android .qc b{font-weight:500}
/* HarmonyOS: cards with 16 vp corners, press effect. */
.qc-set.p-harmony .qc{border-radius:16px}.qc-set.p-harmony .qc b{font-weight:500}
"""

ICONS = {
    "nb": '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 3.5h11.5a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1H6z M9 3.5v17 M12 8h3.5"/></svg>',
    "nt": '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 12h6 M9 15h6 M9 18h3"/></svg>',
    # Not in design/icons yet: whiteboard (a dashed square, as square.dashed in the app), drawn inline.
    "wb": ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7V5a1 1 0 0 1 1-1h2 M10.5 4h3 M17 4h2a1 1 0 0 1 1 1v2 '
           'M20 10.5v3 M20 17v2a1 1 0 0 1-1 1h-2 M13.5 20h-3 M7 20H5a1 1 0 0 1-1-1v-2 M4 13.5v-3"/></svg>'),
}

VARIANT_STATES = [
    ("rest", "New sheet: three tiles"),
    ("v-stack", "Narrow or largest text: tiles as rows"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    dis = state == "disabled"
    mod = state if state in ("hover", "pressed", "focused") else ""
    tiles = []
    for i, (title, line, key) in enumerate(TILES):
        cls = classes("qc", i == 0 and mod, dis and "dis")
        aria = 'role="button"' + (' aria-disabled="true"' if dis else "")
        press = " data-press" if i == 0 and not dis else ""
        tiles.append(f'<span class="{cls}" {aria}{press}>{ICONS[key]}<b>{tr(title, rtl)}</b><small>{tr(line, rtl)}</small></span>')
    set_cls = classes("qc-set", f"p-{platform}", state == "v-stack" and "stack")
    toggle = ' data-toggle="down"' if state == "rest" else ""
    return f'<div class="qc-wrap"><div class="{set_cls}" role="group"{toggle}>{"".join(tiles)}</div></div>'
