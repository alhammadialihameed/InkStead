# SPDX-License-Identifier: GPL-3.0-or-later
"""Font picker (M12): the font menu with More fonts…, the font catalog with a preview, and fonts in this library."""

from ._common import classes, esc

AR = {
    "System": "خط النظام",
    "Serif": "خط مذيّل",
    "Rounded": "خط مستدير",
    "Monospace": "خط ثابت العرض",
    "Atkinson Hyperlegible": "Atkinson Hyperlegible",
    "More fonts…": "خطوط أخرى…",
    "Offline": "غير متصل",
    "Easy to read": "سهلة القراءة",
    "Photosynthesis turns light into sugar.": "البناء الضوئي يحوّل الضوء إلى سكر.",
    "Lexend": "Lexend",
    "Noto Naskh Arabic": "Noto Naskh Arabic",
    "Open Font License · 180 KB": "رخصة الخطوط المفتوحة · 180 ك.ب",
    "Open Font License · 240 KB": "رخصة الخطوط المفتوحة · 240 ك.ب",
    "Open Font License · 310 KB": "رخصة الخطوط المفتوحة · 310 ك.ب",
    "Get": "تنزيل",
    "Downloading": "جارٍ التنزيل",
    "Downloaded": "تم التنزيل",
    "Fonts in this library": "الخطوط في هذه المكتبة",
    "180 KB · Used in 3 notes": "180 ك.ب · مستخدم في 3 ملاحظات",
    "240 KB · Not used": "240 ك.ب · غير مستخدم",
    "Remove": "إزالة",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.fp{width:100%;max-width:340px;display:grid;padding:4px;box-shadow:inset 0 0 0 1px var(--e-font-picker-divider);font-family:var(--ui)}
.fp svg{fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round;flex:none}
.fp-r{position:relative;display:flex;align-items:center;gap:10px;min-height:44px;padding:4px 10px;border-radius:8px;cursor:pointer;
font-size:var(--fs,17px);line-height:1.3;color:var(--e-font-picker-name);transition:background .12s}
.fp-r .ck{width:calc(var(--fs,17px)*1.06);height:calc(var(--fs,17px)*1.06);color:var(--e-font-picker-check);stroke-width:2.4;visibility:hidden}
.fp-r.sel .ck{visibility:visible}
.fp-r .nm{flex:1;min-width:0}
.fp-r .nm small{display:block;font:400 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-font-picker-meta)}
.fp-r.more{color:var(--e-font-picker-more);font-weight:500}
.fp-r.hover,.fp-r.pressed{background:var(--e-font-picker-hover)}
.fp-r.focused{outline:2px solid var(--e-font-picker-focus);outline-offset:-2px}
.fp-r.dis{color:var(--e-font-picker-disabled);cursor:default}
.fp-sep{height:1px;margin:4px 10px;background:var(--e-font-picker-divider)}
.fp-h{padding:8px 10px 4px;font:600 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-font-picker-meta)}
.fp-c{display:grid;grid-template-columns:minmax(0,1fr) auto;align-items:center;gap:4px 12px;padding:10px;min-height:44px}
.fp-c + .fp-c{box-shadow:0 -1px 0 var(--e-font-picker-divider)}
.fp-c .nm{font:600 calc(var(--fs,17px)*.88)/1.3 var(--ui);color:var(--e-font-picker-name)}
.fp-c .pv{grid-column:1/-1;font-size:calc(var(--fs,17px)*1.06);line-height:1.35;color:var(--e-font-picker-preview)}
.fp-c .mt{grid-column:1/-1;font-size:calc(var(--fs,17px)*.7);color:var(--e-font-picker-meta)}
.fp-c .act{grid-row:1;grid-column:2;display:inline-flex;align-items:center;gap:4px;min-height:44px;padding:0 4px;
font:600 calc(var(--fs,17px)*.88)/1 var(--ui);color:var(--e-font-picker-get)}
.fp-c .act svg{width:calc(var(--fs,17px)*1.06);height:calc(var(--fs,17px)*1.06)}
.fp-c .act.done{color:var(--e-font-picker-check)}
.fp-c .act.rm{color:var(--e-font-picker-remove)}
.fp-c .ring{width:calc(var(--fs,17px)*1.3);height:calc(var(--fs,17px)*1.3);transform:rotate(-90deg)}
.fp-c .ring circle{fill:none;stroke-width:3}
.fp-c .ring .tk{stroke:var(--e-font-picker-track)}.fp-c .ring .pg{stroke:var(--e-font-picker-progress);}
.f-serif{font-family:"Literata",Georgia,"Times New Roman",serif}
.f-round{font-family:ui-rounded,"SF Pro Rounded","Nunito",var(--ui)}
.f-mono{font-family:var(--mono)}
.f-atk{font-family:"Atkinson Hyperlegible",Verdana,var(--ui)}
.f-lex{font-family:"Lexend",Verdana,var(--ui)}
.f-naskh{font-family:"Noto Naskh Arabic","Geeza Pro",serif}
/* iOS: a popover list with 13 pt corners; the check leads, as in iOS menus. */
.fp.p-apple{border-radius:13px}
/* Material 3 menu: 4 dp corners, 48 dp rows; the chosen font has a leading check. */
.fp.p-android{border-radius:4px;padding:8px 0}
.fp.p-android .fp-r{min-height:48px;border-radius:0;padding:0 12px}
/* HarmonyOS menu: 20 vp corners; the tick sits at the end of the row. */
.fp.p-harmony{border-radius:20px}
.fp.p-harmony .fp-r .ck{order:2}
"""

CHECK = '<svg class="ck" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'
DOWN = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 4.5v11M7.5 11l4.5 4.5 4.5-4.5M5.5 19.5h13"/></svg>'
DONE = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'

VARIANT_STATES = [
    ("rest", "Font menu"),
    ("v-catalog", "More fonts: the catalog"),
    ("v-library", "Fonts in this library"),
]

FONTS = [("System", ""), ("Serif", "f-serif"), ("Rounded", "f-round"), ("Monospace", "f-mono"),
         ("Atkinson Hyperlegible", "f-atk")]


def menu(state: str, platform: str, rtl: bool) -> str:
    chosen = "Atkinson Hyperlegible" if state == "selected" else "System"
    rows = []
    for name, font in FONTS:
        sel = name == chosen
        cls = classes("fp-r", font, sel and "sel", state == "pressed" and name == "Serif" and "pressed",
                      state == "focused" and name == "Serif" and "focused")
        data = ' data-toggle="sel" data-press' if name == "Atkinson Hyperlegible" else ""
        rows.append(f'<div class="{cls}" role="menuitemradio" aria-checked="{str(sel).lower()}"{data}>{CHECK}'
                    f'<span class="nm">{tr(name, rtl)}</span></div>')
    dis = state == "disabled"
    hint = f'<small>{tr("Offline", rtl)}</small>' if dis else ""
    more = classes("fp-r", "more", state == "hover" and "hover", dis and "dis")
    rows.append('<div class="fp-sep"></div>')
    rows.append(f'<div class="{more}" role="menuitem"{" aria-disabled=true" if dis else ""}>{CHECK}'
                f'<span class="nm">{tr("More fonts…", rtl)}{hint}</span></div>')
    return f'<div class="fp p-{platform}" role="menu">{"".join(rows)}</div>'


def catalog(platform: str, rtl: bool) -> str:
    preview = tr("Photosynthesis turns light into sugar.", rtl)
    items = [
        ("Atkinson Hyperlegible", "f-atk", "Open Font License · 180 KB", f'<span class="act done" role="img" aria-label="{tr("Downloaded", rtl)}">{DONE}</span>'),
        ("Lexend", "f-lex", "Open Font License · 240 KB", f'<span class="act" role="img" aria-label="{tr("Downloading", rtl)}"><svg class="ring" viewBox="0 0 24 24"><circle class="tk" cx="12" cy="12" r="9.5" pathLength="100"/><circle class="pg" cx="12" cy="12" r="9.5" pathLength="100" stroke-dasharray="62 100"/></svg></span>'),
        ("Noto Naskh Arabic", "f-naskh", "Open Font License · 310 KB", f'<span class="act" role="button">{DOWN}{tr("Get", rtl)}</span>'),
    ]
    rows = "".join(f'<div class="fp-c"><span class="nm">{tr(n, rtl)}</span>{a}<span class="pv {f}">{preview}</span>'
                   f'<span class="mt">{tr(m, rtl)}</span></div>' for n, f, m, a in items)
    return f'<div class="fp p-{platform}"><div class="fp-h">{tr("Easy to read", rtl)}</div>{rows}</div>'


def library(platform: str, rtl: bool) -> str:
    rows = (f'<div class="fp-c"><span class="nm f-atk">{tr("Atkinson Hyperlegible", rtl)}</span>'
            f'<span class="mt">{tr("180 KB · Used in 3 notes", rtl)}</span></div>'
            f'<div class="fp-c"><span class="nm f-lex">{tr("Lexend", rtl)}</span>'
            f'<span class="act rm" role="button">{tr("Remove", rtl)}</span>'
            f'<span class="mt">{tr("240 KB · Not used", rtl)}</span></div>')
    return f'<div class="fp p-{platform}"><div class="fp-h">{tr("Fonts in this library", rtl)}</div>{rows}</div>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "v-catalog":
        return catalog(platform, rtl)
    if state == "v-library":
        return library(platform, rtl)
    return menu(state, platform, rtl)
