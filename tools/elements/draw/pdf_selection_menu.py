# SPDX-License-Identifier: GPL-3.0-or-later
"""PDF selection menu: the bar over selected text on a PDF or in a book: five named colors, then the actions."""

from ._common import classes, esc

AR = {
    "Yellow": "أصفر",
    "Green": "أخضر",
    "Pink": "وردي",
    "Blue": "أزرق",
    "Orange": "برتقالي",
    "highlight": "تظليل",
    "Copy": "نسخ",
    "Add note": "إضافة ملاحظة",
    "Look up": "بحث عن المعنى",
    "Clip to note": "اقتطاع إلى ملاحظة",
    "Flashcard": "بطاقة مراجعة",
    "More": "المزيد",
    "Selection actions": "إجراءات التحديد",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# The dots are stored colors (hl-* in design/tokens/ink.json; Orange #ffb766 from decision 2), the same in every
# theme: content, like the PDF's own text (#1a1a1a). The page is the page token on the stage.
COLORS = [("Yellow", "#ffe14d"), ("Green", "#9be67a"), ("Pink", "#ff9ccb"), ("Blue", "#8ccbff"), ("Orange", "#ffb766")]
ACTIONS = ["Copy", "Add note", "Look up", "Clip to note", "Flashcard"]

MORE = ('<svg class="psm-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 12h.01 M12 12h.01 M18 12h.01" '
        'stroke-width="2.6"/></svg>')

CSS = """
.psm-page{position:relative;display:grid;grid-template-columns:minmax(0,1fr);justify-items:center;gap:12px;width:100%;
min-width:0;flex:1 1 100%;contain:inline-size;padding:14px 12px 16px;border-radius:10px;background:var(--c-page)}
.psm-page .txt{max-width:340px;margin:0;font:400 15px/1.55 Georgia,"Times New Roman",serif;color:#1a1a1a}
.psm-page .txt .sx{background:color-mix(in srgb,var(--c-lasso) 22%,transparent);border-radius:2px}
.psm{position:relative;display:flex;flex-wrap:wrap;align-items:center;justify-content:center;gap:2px;max-width:100%;
padding:var(--pad);border-radius:var(--r);font-family:var(--ui);background:var(--e-pdf-selection-menu-bar);
box-shadow:inset 0 0 0 1px var(--e-pdf-selection-menu-edge),0 8px 24px rgba(0,0,0,.18);
transform-origin:50% 100%;transition:transform .12s ease-out,opacity .12s ease-out}
.psm.out{transform:scale(.94);opacity:0}
.psm .dots{display:flex;align-items:stretch;max-width:100%}
.psm .dot{display:grid;place-items:center;flex:0 1 var(--t);min-width:34px;height:var(--t);border-radius:50%;cursor:pointer}
.psm .dot i{display:block;width:var(--d);height:var(--d);border-radius:50%;box-shadow:inset 0 0 0 1.5px var(--e-pdf-selection-menu-color-edge)}
.psm .dot.focused i{outline:2px solid var(--e-pdf-selection-menu-focus);outline-offset:2px}
.psm .dot.pressed i{transform:scale(.9)}
.psm .acts{display:flex;flex-wrap:wrap;justify-content:center;align-items:center;gap:2px}
.psm .dots::after{content:"";flex:none;width:1px;margin:8px 4px;background:var(--e-pdf-selection-menu-divider)}
.psm .it{position:relative;display:inline-flex;align-items:center;justify-content:center;min-height:var(--t);min-width:var(--t);
padding:0 8px;border-radius:var(--ir);font:500 var(--lfs)/1.15 var(--ui);color:var(--e-pdf-selection-menu-label);cursor:pointer;
white-space:nowrap}
.psm .it.hover,.psm .it.pressed{background:var(--e-pdf-selection-menu-highlight)}
.psm .it.pressed{transform:scale(.96)}
.psm .it.focused{outline:2px solid var(--e-pdf-selection-menu-focus);outline-offset:-2px}
.psm .it.open{background:var(--e-pdf-selection-menu-open);color:var(--e-pdf-selection-menu-open-label);
box-shadow:inset 0 0 0 1.5px var(--e-pdf-selection-menu-open-edge)}
.psm .it.dis{color:var(--e-pdf-selection-menu-disabled);cursor:default}
.psm .psm-i{width:22px;height:22px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
/* iPhone (decision 30): the five colors on top, then an even 3 by 2 grid of 44 pt cells. */
.psm.grid{display:grid;width:100%;max-width:330px}
.psm.grid .dots{justify-content:space-around;border-bottom:1px solid var(--e-pdf-selection-menu-divider);padding-bottom:2px}
.psm.grid .dots::after{display:none}
.psm.grid .acts{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));padding-top:2px}
.psm.grid .it{white-space:normal;text-align:center;padding:4px 6px}
/* iPad and iPhone (iOS 26): our bar above the words, 14 pt corners; Liquid Glass with this solid fallback
   (decision 1 B: the raised surface over the page in every theme). */
.psm.p-apple{--pad:3px;--r:14px;--t:44px;--d:24px;--ir:10px;--lfs:calc(var(--fs,17px)*.86)}
/* Android: the shape of Material 3 Expressive's floating toolbar, 16 dp corners, 48 dp targets. */
.psm.p-android{--pad:4px;--r:16px;--t:48px;--d:24px;--ir:12px;--lfs:calc(var(--fs,17px)*.82)}
/* HarmonyOS: the HDS text selection menu's shape, 20 vp corners, 44 vp items. */
.psm.p-harmony{--pad:4px;--r:20px;--t:44px;--d:24px;--ir:14px;--lfs:calc(var(--fs,17px)*.82)}
"""

VARIANT_STATES = [("v-phone", "On iPhone: colors on top, actions in a 3 by 2 grid")]

TEXT = ("The restoring force comes from gravity. The <span class=\"sx\">angular frequency is ω = √(g/L)</span>, "
        "so the period does not depend on the mass.")
TEXT_AR = "القوة المعيدة مصدرها الجاذبية. <span class=\"sx\">التردد الزاوي هو ω = √(g/L)</span>، فلا يعتمد الزمن الدوري على الكتلة."


def bar(state: str, platform: str, rtl: bool, grid: bool = False) -> str:
    dots = []
    for name, color in COLORS:
        y = name == "Yellow"
        cls = classes("dot", y and state == "focused" and "focused")
        dots.append(f'<span class="{cls}" role="button" aria-label="{ar(name, rtl)} {ar("highlight", rtl)}">'
                    f'<i style="background:{color}"></i></span>')
    items = []
    for name in ACTIONS:
        c = name == "Copy"
        cls = classes("it", c and state == "hover" and "hover", c and state == "pressed" and "pressed",
                      c and state == "disabled" and "dis")
        attrs = ' role="button"' + (' aria-disabled="true"' if c and state == "disabled" else "") + (" data-press" if c else "")
        items.append(f'<span class="{cls}"{attrs}>{ar(name, rtl)}</span>')
    more_open = state == "selected"
    tog = ' data-toggle="open"' if state == "rest" else ""
    items.append(f'<span class="{classes("it", more_open and "open")}" role="button" aria-label="{ar("More", rtl)}" '
                 f'aria-expanded="{str(more_open).lower()}"{tog}>{MORE}</span>')
    return (f'<div class="{classes("psm", f"p-{platform}", grid and "grid")}" role="toolbar" '
            f'aria-label="{ar("Selection actions", rtl)}"><span class="dots">{"".join(dots)}</span>'
            f'<span class="acts">{"".join(items)}</span></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    grid = state == "v-phone"
    text = TEXT_AR if rtl else TEXT
    return f'<div class="psm-page">{bar("rest" if grid else state, platform, rtl, grid)}<p class="txt">{text}</p></div>'
