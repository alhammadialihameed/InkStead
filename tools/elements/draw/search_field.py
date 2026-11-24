# SPDX-License-Identifier: GPL-3.0-or-later
"""Search field: searches notes, handwriting, PDFs and transcripts, or narrows a list or a picker."""

from ._common import classes, esc

AR = {
    "Search notes and handwriting": "ابحث في الملاحظات والكتابة اليدوية",
    "oxidation": "أكسدة",
    "Cancel": "إلغاء",
    "Search": "بحث",
    "Clear": "مسح",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.sf-w{display:flex;align-items:center;gap:12px;width:100%;max-width:420px}
.sf{position:relative;flex:1;min-width:0;display:flex;align-items:center;gap:8px;min-height:var(--h);padding:0 var(--px);
border-radius:999px;background:var(--e-search-field-fill);box-shadow:inset 0 0 0 1px var(--e-search-field-edge);
font-size:var(--fs,17px);line-height:1.3;cursor:text}
.sf>svg{flex:none;width:var(--ic);height:var(--ic)}
.sf .mag path{fill:none;stroke:var(--e-search-field-icon);stroke-width:2;stroke-linecap:round}
.sf .tx{flex:1;min-width:0;color:var(--e-search-field-placeholder);overflow-wrap:anywhere}
.sf.has .tx{color:var(--e-search-field-value)}
.sf .caret{display:none;width:2px;height:1.2em;margin-inline-start:1px;vertical-align:-.25em;background:var(--e-search-field-caret)}
.sf.focus .caret{display:inline-block}
.sf .clr{display:none}.sf .clr path{fill:var(--e-search-field-clear)}
.sf.focus.has .clr{display:block}
.sf kbd{flex:none;font:500 calc(var(--fs,17px)*.7)/1 var(--ui);padding:3px 6px;border-radius:6px;color:var(--e-search-field-shortcut);
box-shadow:inset 0 0 0 1px var(--e-search-field-shortcut)}
.sf.focus kbd,.sf.has kbd{display:none}
.sf.hover::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-search-field-value);opacity:.05}
.sf.focused{outline:2px solid var(--e-search-field-focus);outline-offset:2px}
.sf.dis{cursor:default;box-shadow:inset 0 0 0 1px var(--e-search-field-disabled)}
.sf.dis .tx,.sf.dis kbd{color:var(--e-search-field-disabled)}.sf.dis kbd{box-shadow:inset 0 0 0 1px var(--e-search-field-disabled)}
.sf.dis .mag path{stroke:var(--e-search-field-disabled)}
.sf-w .act{display:none;flex:none;font-size:var(--fs,17px);color:var(--e-search-field-action)}
/* iPad and iPhone (iOS 26): a capsule field with the magnifier, the placeholder and, with a hardware keyboard, ⌘K;
   while typing the clear button and Cancel show. */
.sf-w.p-apple .sf{--h:40px;--px:12px;--ic:20px}
.sf-w.p-apple:has(.sf.focus) .act{display:block}
/* Material 3: SearchBar, a 56 dp capsule with the search icon at the leading end; our 1 dp border. */
.sf-w.p-android .sf{--h:56px;--px:16px;--ic:24px;gap:16px}
.sf-w.p-android .sf kbd{display:none}
/* HarmonyOS: Search, a 40 vp capsule; the Search button at the trailing end once something is typed. */
.sf-w.p-harmony .sf{--h:40px;--px:12px;--ic:18px;font-size:calc(var(--fs,17px)*.94)}
.sf-w.p-harmony .sf kbd{display:none}
.sf-w.p-harmony .sf .act{font-size:inherit;font-weight:600;padding-inline-start:10px;box-shadow:-1px 0 0 var(--e-search-field-edge)}
[dir=rtl] .sf-w.p-harmony .sf .act{box-shadow:1px 0 0 var(--e-search-field-edge)}
.sf-w.p-harmony .sf.has .act{display:block}
"""

MAG = ('<svg class="mag" viewBox="0 0 24 24" aria-hidden="true"><path d="M11 5a6 6 0 1 0 0 12a6 6 0 1 0 0-12zM20 20l-4.6-4.6"/>'
       '</svg>')
CLEAR = ('<svg class="clr" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2a10 10 0 1 0 0 20a10 10 0 1 0 0-20z'
         'M8.6 7.2L12 10.6l3.4-3.4 1.4 1.4-3.4 3.4 3.4 3.4-1.4 1.4-3.4-3.4-3.4 3.4-1.4-1.4 3.4-3.4-3.4-3.4z" '
         'fill-rule="evenodd"/></svg>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    has = state in ("filled", "focused")
    dis = state == "disabled"
    cls = classes("sf", has and "has", state == "focused" and "focus focused", state == "hover" and "hover", dis and "dis")
    text = ar("oxidation", rtl) if has else ar("Search notes and handwriting", rtl)
    aria = f'role="searchbox" aria-label="{ar("Search notes and handwriting", rtl)}"'
    aria += ' aria-disabled="true"' if dis else ""
    inner_act = f'<span class="act" role="button">{ar("Search", rtl)}</span>' if platform == "harmony" else ""
    outer_act = f'<span class="act" role="button">{ar("Cancel", rtl)}</span>' if platform == "apple" else ""
    return (f'<div class="sf-w p-{platform}"><div class="{cls}" {aria} data-toggle="focus">{MAG}'
            f'<span class="tx">{text}<span class="caret"></span></span>{CLEAR}<kbd>⌘K</kbd>{inner_act}</div>{outer_act}</div>')
