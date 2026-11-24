# SPDX-License-Identifier: GPL-3.0-or-later
"""Format bar: the formatting buttons while typing a note (floating, Simple, keyboard bar, text styles)."""

from ._common import classes, esc

AR = {
    "Format": "التنسيق",
    "Heading": "عنوان",
    "Bold": "غامق",
    "Italic": "مائل",
    "List": "قائمة",
    "Checklist": "قائمة مهام",
    "Link": "رابط",
    "Callout": "تنبيه",
    "Code block": "كتلة شيفرة",
    "Text style": "نمط النص",
    "Photo": "صورة",
    "Handwriting": "خط اليد",
    "Text styles": "أنماط النص",
    "Title": "العنوان الرئيسي",
    "Subheading": "عنوان فرعي",
    "Body": "النص",
    "Quote": "اقتباس",
    "Monospaced": "ثابت العرض",
    "Underline": "تسطير",
    "Strikethrough": "يتوسطه خط",
    "Heading levels": "مستويات العناوين",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# From design/icons: text, image, pen, check. Drawn here (24 by 24, stroke 1.75): bold, italic, list, checklist, link,
# callout, code, underline, strike.
PATHS = {
    "bold": "M7 5h6a3.5 3.5 0 0 1 0 7H7z M7 12h7a3.5 3.5 0 0 1 0 7H7z",
    "italic": "M10 5h8 M6 19h8 M14 5l-4 14",
    "list": "M9 6h11 M9 12h11 M9 18h11 M4.5 6h.01 M4.5 12h.01 M4.5 18h.01",
    "checklist": "M4 5h6v6H4z M5.5 8l1.5 1.5L10 6 M13 8h7 M4 14h6v6H4z M13 17h7",
    "link": ("M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1 M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1"),
    "callout": "M4 5h16v11H9l-5 4z M8 9h8 M8 12h5",
    "code": "M8 7l-5 5 5 5 M16 7l5 5-5 5",
    "image": "M4 5h16v14H4z M4 16l5-5 4 4 2-2 5 5 M15.5 8.5a1.3 1.3 0 1 0 0 .01",
    "pen": "M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3",
    "underline": "M7 4.5v6a5 5 0 0 0 10 0v-6 M5.5 20h13",
    "strike": "M4.5 12h15 M16 7.5c-.6-1.8-2.2-3-4.3-3-2.5 0-4.2 1.4-4.2 3.3 0 4.6 9 2.6 9 7.9 0 2-1.9 3.6-4.6 3.6-2.3 0-4-1.1-4.6-3",
    "check": "M5 12.5l4.5 4.5L19 7.5",
}
FLIP = {"list", "checklist"}


def icon(name: str) -> str:
    flip = " flip" if name in FLIP else ""
    return f'<svg class="fb-i{flip}" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.fb-wrap{flex:1 1 100%;width:100%;min-width:0;contain:inline-size;overflow-x:auto;padding:6px 4px;display:grid;
justify-items:safe center;gap:8px}
.fb{display:inline-flex;align-items:center;gap:var(--gap);padding:var(--pad);background:var(--e-format-bar-bar);border-radius:var(--br);
box-shadow:inset 0 0 0 1px var(--e-format-bar-edge),0 6px 20px rgba(0,0,0,.14);font-family:var(--ui);color:var(--e-format-bar-tool);
transition:transform .12s ease-out,opacity .12s ease-out}
.fb.out{transform:translateY(16px);opacity:0}
.fb-x .fb-i{width:var(--icn);height:var(--icn);fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
[dir=rtl] .fb-x .fb-i.flip{transform:scaleX(-1)}
.fb-x .tl{position:relative;display:inline-grid;place-items:center;align-content:center;gap:2px;min-width:var(--t);height:var(--t);
padding:0 2px;border-radius:var(--tr);color:var(--e-format-bar-tool);flex:none;cursor:pointer;transition:background .12s,box-shadow .12s,transform .12s}
.fb-x .tl .tx{font:700 calc(var(--fs,17px)*1.05)/1 var(--ui)}
.fb-x .tl small{font:500 calc(var(--fs,17px)*.62)/1.1 var(--ui);color:var(--e-format-bar-label);white-space:nowrap}
.fb-x .tl.on{background:var(--e-format-bar-on-fill);color:var(--e-format-bar-on-tool);box-shadow:inset 0 0 0 1.5px var(--e-format-bar-on-edge)}
.fb-x .tl.on small{color:var(--e-format-bar-on-tool)}
.fb-x .tl.hover::after,.fb-x .tl.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-format-bar-tool);opacity:.08}
.fb-x .tl.pressed::after{opacity:.14}
.fb-x .tl.focused{outline:2px solid var(--e-format-bar-focus);outline-offset:2px}
.fb-x .tl.dis,.fb-x .tl.dis small{color:var(--e-format-bar-disabled);cursor:default}
.fb .sep{width:1px;height:24px;margin:0 3px;background:var(--e-format-bar-separator);flex:none}
.fb.simple{--t:56px}
.fb.simple .tl{min-width:60px}
/* The Aa panel: styles drawn as they look, the current one checked, then the four inline styles. */
.fb-pan{display:grid;width:100%;max-width:300px;padding:6px;background:var(--e-format-bar-bar);border-radius:var(--pr);
box-shadow:inset 0 0 0 1px var(--e-format-bar-edge),0 10px 30px rgba(0,0,0,.16);font-family:var(--ui);color:var(--e-format-bar-style)}
.fb-pan .hd{padding:6px 10px 4px;font:600 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-format-bar-style-quiet)}
.fb-pan .st{display:flex;align-items:center;gap:10px;min-height:44px;padding:0 10px;border-radius:10px}
.fb-pan .st .ck{width:20px;color:var(--e-format-bar-check);display:inline-flex}
.fb-pan .st .ck svg{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:2.4;stroke-linecap:round;stroke-linejoin:round;visibility:hidden}
.fb-pan .st.on .ck svg{visibility:visible}
.fb-pan .s1{font:700 calc(var(--fs,17px)*1.35)/1.2 var(--ui)}.fb-pan .s2{font:700 calc(var(--fs,17px)*1.12)/1.2 var(--ui)}
.fb-pan .s3{font:600 var(--fs,17px)/1.2 var(--ui)}.fb-pan .s4{font:400 var(--fs,17px)/1.2 var(--ui)}
.fb-pan .s5{font:italic 400 var(--fs,17px)/1.2 var(--ui);color:var(--e-format-bar-style-quiet);padding-inline-start:10px;
box-shadow:inset 3px 0 0 var(--e-format-bar-separator)}
[dir=rtl] .fb-pan .s5{box-shadow:inset -3px 0 0 var(--e-format-bar-separator)}
.fb-pan .s6{font:500 calc(var(--fs,17px)*.9)/1.2 var(--mono)}
.fb-pan .row{display:flex;gap:4px;padding:6px 4px 2px;border-top:1px solid var(--e-format-bar-separator);margin-top:4px}
.fb-pan .row .tl{flex:1}
/* Heading levels: a row over the bar. */
.fb.lv .tl{min-width:48px;font:600 calc(var(--fs,17px)*.88)/1 var(--ui)}
/* A hint of the keyboard under the phone bar: stage only. */
.fb-kb{width:100%;max-width:380px;display:grid;gap:6px;padding:8px 6px 10px;border-radius:14px;background:var(--c-surface-sunken)}
.fb-kb .ks{display:flex;gap:5px;justify-content:center}
.fb-kb .ks i{flex:1;max-width:30px;height:30px;border-radius:6px;background:var(--c-surface-raised);box-shadow:0 1px 0 var(--c-outline)}
/* iPad and iPhone (iOS 26): a Liquid Glass capsule, drawn as its solid fallback; 44 pt round tools. */
.fb.p-apple,.fb-pan.p-apple{--t:44px;--tr:999px;--br:999px;--pad:4px;--gap:2px;--icn:22px;--pr:18px}
.fb.p-apple.simple{--br:22px}
/* Material 3 Expressive: the floating toolbar, a 64 dp pill; 48 dp tools, selected toggles round to a square-ish shape. */
.fb.p-android,.fb-pan.p-android{--t:48px;--tr:999px;--br:999px;--pad:8px;--gap:2px;--icn:24px;--pr:16px}
.fb.p-android .tl.on{border-radius:14px}
.fb.p-android.simple{--br:28px}
/* HarmonyOS: a rounded bar of 40 vp tools with 8 vp corners; 16 vp bar corners. */
.fb.p-harmony,.fb-pan.p-harmony{--t:40px;--tr:10px;--br:16px;--pad:6px;--gap:4px;--icn:22px;--pr:16px}
"""

ADVANCED = ["heading", "bold", "italic", "sep", "list", "checklist", "sep", "link", "callout", "code"]
SIMPLE = ["aa", "bold", "list", "checklist", "link", "image", "pen"]
NAMES = {"heading": "Heading", "bold": "Bold", "italic": "Italic", "list": "List", "checklist": "Checklist", "link": "Link",
         "callout": "Callout", "code": "Code block", "aa": "Text style", "image": "Photo", "pen": "Handwriting"}
TOGGLES = {"bold", "italic", "list", "checklist"}

VARIANT_STATES = [
    ("v-simple", "Simple bar with words (iPad)"),
    ("v-keyboard", "Keyboard bar (iPhone), no hide key"),
    ("v-styles", "Text styles (Aa), Body checked"),
    ("v-heading", "Heading levels, H2 marked"),
]


def tool(name: str, rtl: bool, *extra, words=False, toggle=False) -> str:
    cls = classes("tl", *extra)
    label = ar(NAMES[name], rtl)
    attrs = f' role="button" aria-label="{label}"'
    if name in TOGGLES:
        attrs += f' aria-pressed="{str("on" in extra).lower()}"'
    if "dis" in extra:
        attrs += ' aria-disabled="true"'
    else:
        attrs += " data-press"
    if toggle:
        attrs += ' data-toggle="on"'
    if name == "heading":
        face = '<span class="tx">H</span>'
    elif name == "aa":
        face = f'<span class="tx">{"أ" if rtl else "Aa"}</span>'
    else:
        face = icon(name)
    small = f"<small>{label}</small>" if words else ""
    return f'<span class="{cls}"{attrs}>{face}{small}</span>'


def bar(platform: str, inner: str, extra: str = "", label: str = "Format", rtl: bool = False) -> str:
    return f'<div class="{classes("fb fb-x", f"p-{platform}", extra)}" role="toolbar" aria-label="{ar(label, rtl)}">{inner}</div>'


def advanced(platform: str, rtl: bool, state: str, motion: bool = True) -> str:
    out = []
    for name in ADVANCED:
        if name == "sep":
            out.append('<span class="sep"></span>')
            continue
        mods = []
        if name == "bold" and state == "bold-on":
            mods.append("on")
        if name == "italic":
            mods += [state == "hover" and "hover", state == "pressed" and "pressed"]
        if name == "heading" and state == "focused":
            mods.append("focused")
        if state == "disabled" and name in ("bold", "italic", "link", "callout", "heading"):
            mods.append("dis")
        out.append(tool(name, rtl, *mods, toggle=motion and name == "bold" and state == "rest"))
    return bar(platform, "".join(out), rtl=rtl)


def variant(state: str, platform: str, rtl: bool) -> str:
    if state == "v-simple":
        inner = "".join(tool(n, rtl, "on" if n == "checklist" else "", words=True) for n in SIMPLE)
        return f'<div class="fb-wrap">{bar(platform, inner, "simple", rtl=rtl)}</div>'
    if state == "v-keyboard":
        inner = "".join(tool(n, rtl, "on" if n == "bold" else "") for n in SIMPLE)
        keys = "".join('<div class="ks">' + "<i></i>" * n + "</div>" for n in (10, 9, 7))
        return f'<div class="fb-wrap">{bar(platform, inner, rtl=rtl)}<div class="fb-kb" aria-hidden="true">{keys}</div></div>'
    if state == "v-styles":
        styles = [("s1", "Title"), ("s2", "Heading"), ("s3", "Subheading"), ("s4", "Body"), ("s5", "Quote"), ("s6", "Monospaced")]
        rows = "".join(
            f'<div class="{classes("st", n == "Body" and "on")}" role="menuitemradio" aria-checked="{str(n == "Body").lower()}">'
            f'<span class="ck">{icon("check")}</span><span class="{c}">{ar(n, rtl)}</span></div>' for c, n in styles)
        inline = "".join(tool(n, rtl) for n in ("bold", "italic")) + \
            f'<span class="tl" role="button" aria-label="{ar("Underline", rtl)}">{icon("underline")}</span>' + \
            f'<span class="tl" role="button" aria-label="{ar("Strikethrough", rtl)}">{icon("strike")}</span>'
        return (f'<div class="fb-wrap"><div class="fb-pan fb-x p-{platform}" role="menu" aria-label="{ar("Text styles", rtl)}">'
                f'<div class="hd">{ar("Text styles", rtl)}</div>{rows}<div class="row">{inline}</div></div></div>')
    levels = [("Body", "Body"), ("H1", "H1"), ("H2", "H2"), ("H3", "H3"), ("H4", "H4")]
    row = "".join(f'<span class="{classes("tl", k == "H2" and "on")}" role="radio" aria-checked="{str(k == "H2").lower()}">'
                  f'{ar(v, rtl)}</span>' for k, v in levels)
    return (f'<div class="fb-wrap">{bar(platform, row, "lv", "Heading levels", rtl)}'
            f'{advanced(platform, rtl, "rest", motion=False)}</div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state.startswith("v-"):
        return variant(state, platform, rtl)
    return f'<div class="fb-wrap">{advanced(platform, rtl, state)}</div>'
