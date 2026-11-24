# SPDX-License-Identifier: GPL-3.0-or-later
"""ePub reader settings: the Aa panel with text size, typeface, page color and columns."""

from ._common import classes, esc

AR = {
    "Text and display": "النص والعرض",
    "Text size": "حجم النص",
    "Typeface": "الخط",
    "System": "النظام",
    "Dyslexia": "عسر القراءة",
    "Page color": "لون الصفحة",
    "White": "أبيض",
    "Sepia": "بني فاتح",
    "Dark": "داكن",
    "Match app": "مثل التطبيق",
    "Columns": "الأعمدة",
    "One": "عمود واحد",
    "Two": "عمودان",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# The page colors are the book's reading colors, not theme colors: each keeps its own paper and text in every theme
# (content, like the stored ink). Match app shows the light and the dark page side by side.
PAGES = [("White", "#ffffff", "#1a1a1a"), ("Sepia", "#f4ecd8", "#3b2f1e"), ("Dark", "#22282a", "#e5eded"),
         ("Match app", "linear-gradient(90deg,#ffffff 50%,#22282a 50%)", "#7a7a7a")]

CSS = """
.ers-wrap{display:grid;justify-items:center;width:100%;padding:6px 0}
.ers{display:grid;gap:14px;width:100%;max-width:330px;padding:16px;border-radius:var(--r);font-family:var(--ui);
background:var(--e-epub-reader-settings-panel);box-shadow:inset 0 0 0 1px var(--e-epub-reader-settings-edge),0 10px 30px rgba(0,0,0,.18);
color:var(--e-epub-reader-settings-text);transform-origin:50% 0;transition:transform .12s ease-out,opacity .12s ease-out}
.ers.out{transform:scale(.94);opacity:0}
.ers h3{margin:0;font:600 var(--fs,17px)/1.25 var(--ui)}
.ers .gl{margin-bottom:8px;font:500 calc(var(--fs,17px)*.72)/1.3 var(--ui);letter-spacing:.03em;text-transform:var(--gcase,uppercase);
color:var(--e-epub-reader-settings-label)}
.ers .sz{display:flex;align-items:center;gap:12px}
.ers .sz b{font:600 13px/1 var(--word,Georgia,serif)}.ers .sz b + span + b{font-size:22px}
.ers .tr{position:relative;flex:1;height:4px;border-radius:2px;background:var(--e-epub-reader-settings-track)}
.ers .tr i{position:absolute;inset-block:0;inset-inline-start:0;width:42%;border-radius:2px;background:var(--e-epub-reader-settings-fill)}
.ers .tr em{position:absolute;top:50%;inset-inline-start:42%;width:var(--th);height:var(--th);margin:calc(var(--th) / -2);border-radius:50%;
background:var(--e-epub-reader-settings-fill)}
.ers .opts{display:grid;grid-auto-flow:column;grid-auto-columns:1fr;gap:6px}
.ers .op{display:grid;place-items:center;min-height:var(--t);padding:0 8px;border-radius:var(--ir);background:var(--e-epub-reader-settings-option);
font-size:calc(var(--fs,17px)*.82);text-align:center;cursor:pointer}
.ers .op.sel{box-shadow:inset 0 0 0 2px var(--e-epub-reader-settings-chosen);font-weight:600}
.ers .op.dis{color:var(--e-epub-reader-settings-disabled);cursor:default}
.ers .op.lit{font-family:"Literata",Georgia,serif}
.ers .pcs{display:flex;flex-wrap:wrap;justify-content:space-between;gap:10px 6px}
.ers .pc{position:relative;display:grid;justify-items:center;gap:6px;min-width:56px;font-size:calc(var(--fs,17px)*.72);text-align:center;cursor:pointer}
.ers .pc span.c{display:grid;place-items:center;width:44px;height:44px;border-radius:50%;font:600 16px/1 Georgia,serif;
box-shadow:inset 0 0 0 1px var(--e-epub-reader-settings-swatch-edge);transition:transform .12s ease-out}
.ers .pc.sel span.c{box-shadow:inset 0 0 0 1px var(--e-epub-reader-settings-swatch-edge),0 0 0 2px var(--e-epub-reader-settings-panel),
0 0 0 4.5px var(--e-epub-reader-settings-chosen)}
.ers .pc.sel{font-weight:600}
.ers .pc.hover span.c{transform:scale(1.05)}
.ers .pc.pressed span.c{transform:scale(.94)}
.ers .pc.focused span.c{outline:2px solid var(--e-epub-reader-settings-focus);outline-offset:6px}
/* iPad and iPhone (iOS 26): a popover from Aa in Liquid Glass (solid fallback drawn), 24 pt corners; a sheet on iPhone. */
.ers.p-apple{--r:24px;--t:36px;--ir:10px;--th:26px}
/* Android: our panel in a Popup, 16 dp corners, segmented buttons 40 dp and full round; group labels in sentence case. */
.ers.p-android{--r:16px;--t:40px;--ir:999px;--th:20px;--gcase:none}
/* HarmonyOS: bindPopup with our builder, 20 vp corners, capsule segments. */
.ers.p-harmony{--r:20px;--t:36px;--ir:999px;--th:22px;--gcase:none}
"""


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    chosen = "Dark" if state == "selected" else "Sepia"
    pcs = []
    for name, bg, fg in PAGES:
        sel = name == chosen
        t = name == "Dark"
        cls = classes("pc", sel and "sel", t and state == "hover" and "hover", t and state == "pressed" and "pressed",
                      t and state == "focused" and "focused")
        extra = (" data-press" if t else "") + (' data-toggle="sel"' if state == "rest" and name in ("Sepia", "Dark") else "")
        pcs.append(f'<span class="{cls}" role="radio" aria-checked="{str(sel).lower()}"{extra}>'
                   f'<span class="c" style="background:{bg};color:{fg}" aria-hidden="true">Aa</span>{ar(name, rtl)}</span>')
    two = "dis" if state == "disabled" else ""
    dd = ' aria-disabled="true"' if two else ""
    return (f'<div class="ers-wrap"><div class="{classes("ers", f"p-{platform}")}" role="dialog" '
            f'aria-label="{ar("Text and display", rtl)}"><h3>{ar("Text and display", rtl)}</h3>'
            f'<div><div class="gl">{ar("Text size", rtl)}</div><div class="sz"><b aria-hidden="true">A</b>'
            f'<span class="tr" role="slider" aria-label="{ar("Text size", rtl)}" aria-valuenow="17"><i></i><em></em></span>'
            f'<b aria-hidden="true">A</b></div></div>'
            f'<div><div class="gl">{ar("Typeface", rtl)}</div><div class="opts" role="radiogroup">'
            f'<span class="op sel lit" role="radio" aria-checked="true">Literata</span>'
            f'<span class="op" role="radio" aria-checked="false">{ar("System", rtl)}</span>'
            f'<span class="op" role="radio" aria-checked="false">{ar("Dyslexia", rtl)}</span></div></div>'
            f'<div><div class="gl">{ar("Page color", rtl)}</div><div class="pcs" role="radiogroup">{"".join(pcs)}</div></div>'
            f'<div><div class="gl">{ar("Columns", rtl)}</div><div class="opts" role="radiogroup">'
            f'<span class="op sel" role="radio" aria-checked="true">{ar("One", rtl)}</span>'
            f'<span class="{classes("op", two)}" role="radio" aria-checked="false"{dd}>{ar("Two", rtl)}</span></div></div>'
            f'</div></div>')
