# SPDX-License-Identifier: GPL-3.0-or-later
"""Edit bar: the labeled actions for a selection on the page: lasso bar, text selection bar, object bars, what was said."""

from ._common import classes, esc

AR = {
    "Cut": "قص",
    "Copy": "نسخ",
    "Color": "اللون",
    "Convert to text": "تحويل إلى نص",
    "More": "المزيد",
    "Highlight": "تظليل",
    "Underline": "تسطير",
    "Look up": "بحث عن المعنى",
    "Add to card": "إضافة إلى بطاقة",
    "Crop": "قص الصورة",
    "Replace": "استبدال",
    "Alt text": "نص بديل",
    "Lock": "قفل",
    "Said at 10:42": "قيل عند ١٠:٤٢",
    "Play this part": "تشغيل هذا الجزء",
    "Show in transcript": "إظهار في النص المكتوب",
    "Selection actions": "إجراءات التحديد",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# From design/icons: text, image, lock. Drawn here: scissors, copy, palette, highlighter mark, underline, book, crop,
# swap, alt text, play, transcript lines (24 by 24, stroke 1.75).
PATHS = {
    "cut": ("M6.5 4.5a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5z M6.5 14.5a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5z M8.6 8.4L19 17.5 "
            "M8.6 15.6L19 6.5"),
    "copy": "M8.5 8.5h11v11h-11z M15.5 8.5V4.5h-11v11h4",
    "color": ("M12 3.5a8.5 8.5 0 0 0 0 17c1.4 0 2-1 1.5-2.2-.5-1.3.3-2.3 1.7-2.3H17a3.5 3.5 0 0 0 3.5-3.5c0-5-3.8-9-8.5-9z "
              "M7.5 11h.01 M10 7h.01 M14.5 7h.01"),
    "text": "M5 6.5v-2h14v2 M12 4.5v15 M9 19.5h6",
    "more": "M6 12h.01 M12 12h.01 M18 12h.01",
    "highlight": "M8.5 13.5l7.3-9.2a1.4 1.4 0 0 1 2-.2l2.1 2.1a1.4 1.4 0 0 1-.2 2l-9.2 7.3z M8.5 13.5l-1 3.5 1.5 1.5 3.5-1 M4 21h16",
    "underline": "M7 4.5v6a5 5 0 0 0 10 0v-6 M5 20h14",
    "book": "M4 5.5a2 2 0 0 1 2-2h13v14H6a2 2 0 0 0-2 2z M4 19.5a2 2 0 0 0 2 2h13v-4",
    "card": "M3.5 6.5h17v11h-17z M7 10.5h6 M7 13.5h4",
    "crop": "M7 3v14h14 M3 7h14v14",
    "swap": "M4.5 8.5h13l-3.5-3.5 M19.5 15.5h-13l3.5 3.5",
    "alt": "M4 5h16v14H4z M7.5 15l2.5-6 2.5 6 M8.3 13h3.4 M15 9v6",
    "lock": "M6.5 10.5h11v9h-11z M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5",
    "play": "M8 5.5v13l10-6.5z",
    "lines": "M4.5 6.5h15 M4.5 10.5h15 M4.5 14.5h10 M4.5 18.5h7",
}


def icon(name: str) -> str:
    sw = ' stroke-width="2.5"' if name == "more" else ""
    return f'<svg class="edb-i" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"{sw}/></svg>'


# The page and its ink are content, not the element: the ink keeps its stored color in every theme (ink-black in
# design/tokens/ink.json, #1a1a1a), and the page is the page token on the stage.

CSS = """
.edb-page{--ink:#1a1a1a;position:relative;display:grid;grid-template-columns:minmax(0,1fr);justify-items:center;gap:14px;
width:100%;min-width:0;flex:1 1 100%;contain:inline-size;padding:16px 8px 14px;border-radius:10px;
background:var(--c-page)}
.edb-page .sel{padding:6px 10px;outline:1.5px dashed var(--c-lasso);border-radius:10px}
.edb-page .sel svg{display:block;width:150px;height:46px}
.edb-page .sel path{fill:none;stroke:var(--ink);stroke-width:2.2;stroke-linecap:round;stroke-linejoin:round}
.edb-page .txt{max-width:280px;font:400 15px/1.5 Georgia,serif;color:var(--ink)}
.edb-page .txt mark{background:none;color:inherit;box-shadow:inset 0 -1.2em 0 var(--c-template-line)}
.edb-stack{display:grid;grid-template-columns:minmax(0,1fr);justify-items:center;gap:6px;width:100%;max-width:400px}
.edb{position:relative;display:grid;grid-template-columns:repeat(auto-fit,minmax(var(--iw),1fr));gap:1px;width:100%;
max-width:var(--bw,400px);padding:var(--pad);
border-radius:var(--r);font-family:var(--ui);background:var(--e-edit-bar-bar);color:var(--e-edit-bar-label);
box-shadow:inset 0 0 0 1px var(--e-edit-bar-edge),0 8px 24px rgba(0,0,0,.18);transition:opacity .2s ease-out,transform .2s ease-out}
.edb.out{opacity:0;transform:translateY(6px)}
.edb .edb-i{width:22px;height:22px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.edb .it{position:relative;display:grid;justify-items:center;align-content:center;gap:3px;min-width:0;
min-height:var(--ih);padding:6px 6px;border-radius:var(--ir);font:500 var(--lfs)/1.15 var(--ui);text-align:center;cursor:pointer;
color:var(--e-edit-bar-label)}
.edb .it.hover,.edb .it.pressed{background:var(--e-edit-bar-highlight)}
.edb .it.pressed{transform:scale(.96)}
.edb .it.focused{outline:2px solid var(--e-edit-bar-focus);outline-offset:-2px}
.edb .it.open{background:var(--e-edit-bar-open);color:var(--e-edit-bar-open-label);box-shadow:inset 0 0 0 1.5px var(--e-edit-bar-open-edge)}
.edb .it.dis{color:var(--e-edit-bar-disabled);cursor:default}
.edb .dv{width:1px;margin:10px 2px;background:var(--e-edit-bar-divider)}
.edb .it + .it::before{content:"";position:absolute;inset-block:14px;inset-inline-start:-1px;width:1px;background:var(--e-edit-bar-divider)}
.edb .it.open::before,.edb .it.open + .it::before,.edb .it.hover::before,.edb .it.hover + .it::before,.edb .it.pressed::before,
.edb .it.pressed + .it::before{display:none}
.edb .said{display:flex;align-items:center;padding:0 10px;font:500 var(--lfs)/1.2 var(--ui);color:var(--e-edit-bar-meta)}
.edb.row{display:flex;flex-wrap:wrap;justify-content:center;width:auto}
.edb.row .it::before{display:none}
.edb.row .it{grid-auto-flow:column;gap:6px;min-height:40px;padding:0 10px}
/* iPad and iPhone (iOS 26): a bar above the tray, never over the selection (decision 23): icon over label, 16 pt
   corners; Liquid Glass with this solid fallback; raised surface over the page in every theme (decision 1). */
.edb.p-apple{--pad:4px;--r:18px;--iw:50px;--ih:56px;--ir:12px;--lfs:calc(var(--fs,17px)*.66)}
/* Android: the same bar in the shape of Material 3 Expressive's floating toolbar: 16 dp corners, 48 dp items. */
.edb.p-android{--pad:4px;--r:16px;--iw:50px;--ih:56px;--ir:12px;--lfs:calc(var(--fs,17px)*.7)}
/* HarmonyOS: 20 vp corners, items as in the HDS text selection menu, icon over label. */
.edb.p-harmony{--pad:4px;--r:20px;--iw:50px;--ih:56px;--ir:14px;--lfs:calc(var(--fs,17px)*.62)}
"""

VARIANT_STATES = [
    ("v-said", "What was said, under the lasso bar"),
    ("v-text", "Text selection bar (decision 30)"),
    ("v-image", "Object bar: image"),
]

SCRIBBLE = ('<svg viewBox="0 0 150 46" aria-hidden="true"><path d="M6 30c8-16 14-18 16-6s6 14 12 0 10-16 14-2 8 12 14 0 '
            'M70 28c4-10 10-12 12-2s-10 10-6 2 M92 32V12 M86 18h12 M106 30c6-14 12-14 14-4s6 8 10-4 6-6 10 4"/></svg>')


def item(name: str, label: str, rtl: bool, *mods: str, press: bool = False, toggle: str = "") -> str:
    attrs = 'role="button"'
    if "dis" in mods:
        attrs += ' aria-disabled="true"'
    if "open" in mods or toggle:
        attrs += f' aria-expanded="{str("open" in mods).lower()}"'
    if toggle:
        attrs += f' data-toggle="{toggle}"'
    if press:
        attrs += " data-press"
    return f'<span class="{classes("it", *mods)}" {attrs}>{icon(name)}<span>{ar(label, rtl)}</span></span>'


def bar(platform: str, inner: str, rtl: bool, *mods: str, toggle: bool = False) -> str:
    tog = ' data-toggle="out"' if toggle else ""
    return (f'<div class="{classes("edb", f"p-{platform}", *mods)}" role="toolbar" '
            f'aria-label="{ar("Selection actions", rtl)}"{tog}>{inner}</div>')


def lasso_bar(platform: str, rtl: bool, state: str = "rest") -> str:
    copy = [state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused"]
    inner = (item("cut", "Cut", rtl) + item("copy", "Copy", rtl, *copy, press=True) +
             item("color", "Color", rtl, state == "selected" and "open") +
             item("text", "Convert to text", rtl, state == "disabled" and "dis") +
             item("more", "More", rtl))
    return bar(platform, inner, rtl, toggle=state == "rest")


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "v-said":
        said = (f'<span class="said">{ar("Said at 10:42", rtl)}</span>' + item("play", "Play this part", rtl) +
                item("lines", "Show in transcript", rtl))
        return (f'<div class="edb-page"><div class="sel">{SCRIBBLE}</div><div class="edb-stack">{lasso_bar(platform, rtl)}'
                f'{bar(platform, said, rtl, "row")}</div></div>')
    if state == "v-text":
        inner = (item("highlight", "Highlight", rtl) + item("underline", "Underline", rtl) + item("copy", "Copy", rtl) +
                 item("book", "Look up", rtl) + item("card", "Add to card", rtl))
        text = ("The period of a <mark>pendulum depends on its length</mark>, not its mass." if not rtl else
                "زمن دورة <mark>البندول يعتمد على طوله</mark> لا على كتلته.")
        return f'<div class="edb-page"><p class="txt">{text}</p>{bar(platform, inner, rtl)}</div>'
    if state == "v-image":
        inner = (item("crop", "Crop", rtl) + item("swap", "Replace", rtl) + item("alt", "Alt text", rtl) +
                 item("lock", "Lock", rtl) + item("more", "More", rtl))
        return f'<div class="edb-page">{bar(platform, inner, rtl)}</div>'
    return f'<div class="edb-page"><div class="sel">{SCRIBBLE}</div>{lasso_bar(platform, rtl, state)}</div>'
