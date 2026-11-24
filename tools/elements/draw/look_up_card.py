# SPDX-License-Identifier: GPL-3.0-or-later
"""Look up card: the meaning of selected words, a footnote, or (M12) a translation, in a card by the words."""

from ._common import classes, esc

AR = {
    "Look up": "بحث عن المعنى",
    "angular frequency": "التردد الزاوي",
    "noun, physics": "اسم، فيزياء",
    "How fast something turns or swings, as an angle per second. One full cycle is 2π radians, so ω = 2πf.":
        "مدى سرعة دوران الشيء أو تأرجحه، مقيسةً بزاوية في الثانية. الدورة الكاملة ٢π راديان، لذا ω = ٢πf.",
    "Search this book": "البحث في هذا الكتاب",
    "My notes": "ملاحظاتي",
    "Search the web": "البحث في الويب",
    "The dictionary works offline. The web asks first.": "القاموس يعمل دون اتصال. الويب يسأل أولًا.",
    "You're offline. The dictionary still works.": "أنت غير متصل. القاموس ما زال يعمل.",
    "Footnote 3": "الحاشية ٣",
    "Galileo timed a swinging lamp against his pulse in 1602; he describes it in Two New Sciences (1638).":
        "قاس غاليليو تأرجح مصباح بنبضه عام ١٦٠٢، ويصف ذلك في كتابه «علمان جديدان» (١٦٣٨).",
    "Copy": "نسخ",
    "Close": "إغلاق",
    "English → Arabic": "الإنجليزية ← العربية",
    "Change language": "تغيير اللغة",
    "Machine translation. It may not be exact.": "ترجمة آلية، وقد لا تكون دقيقة.",
    "Translation": "الترجمة",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


def num(n: str, rtl: bool) -> str:
    return n.translate(str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩")) if rtl else n


# From design/icons: search, note, close. Drawn here: globe and copy (24 by 24, stroke 1.75).
PATHS = {
    "search": "M10.5 4.5a6 6 0 1 1 0 12 6 6 0 0 1 0-12z M15 15l5 5",
    "note": "M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 12h6 M9 15h6 M9 18h3",
    "web": "M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18z M3 12h18 M12 3c3 3 3 15 0 18 M12 3c-3 3-3 15 0 18",
    "copy": "M8.5 8.5h11v11h-11z M15.5 8.5V4.5h-11v11h4",
    "close": "M6 6l12 12 M18 6L6 18",
}


def icon(name: str) -> str:
    return f'<svg class="luc-i" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


ARABIC_TRANSLATION = "التردد الزاوي هو مدى سرعة الدوران، فيكون الزمن الدوري T = 2π/ω."

CSS = """
.luc-page{display:grid;grid-template-columns:minmax(0,1fr);justify-items:center;gap:10px;width:100%;min-width:0;flex:1 1 100%;
contain:inline-size;padding:14px 12px 16px;border-radius:10px;background:var(--c-page)}
.luc-page .txt{max-width:340px;margin:0;font:400 15px/1.55 Georgia,"Times New Roman",serif;color:#1a1a1a}
.luc-page .txt .sx{background:color-mix(in srgb,var(--c-lasso) 22%,transparent);border-radius:2px}
.luc-page .txt sup{color:#1a1a1a;font-weight:700}
.luc{display:grid;gap:10px;width:100%;max-width:340px;padding:var(--pad);border-radius:var(--r);font-family:var(--ui);
background:var(--e-look-up-card-card);box-shadow:inset 0 0 0 1px var(--e-look-up-card-edge),0 10px 30px rgba(0,0,0,.18);
color:var(--e-look-up-card-text);transform-origin:50% 0;transition:transform .12s ease-out,opacity .12s ease-out}
.luc.out{transform:scale(.94);opacity:0}
.luc .hd{display:flex;align-items:baseline;flex-wrap:wrap;gap:4px 8px}
.luc .hd b{font:600 calc(var(--fs,17px)*1.1)/1.25 var(--ui);color:var(--e-look-up-card-word)}
.luc .hd small,.luc .mu{font-size:calc(var(--fs,17px)*.76);line-height:1.35;color:var(--e-look-up-card-meta)}
.luc .hd .x{margin-inline-start:auto;display:grid;place-items:center;width:var(--t);height:var(--t);margin-block:-8px;border-radius:999px;
color:var(--e-look-up-card-action);cursor:pointer}
.luc p{margin:0;font:400 calc(var(--fs,17px)*.9)/1.5 Georgia,"Times New Roman",serif}
.luc p.arb{font-family:"IBM Plex Sans Arabic",var(--ui);text-align:right}
.luc .acts{display:flex;flex-wrap:wrap;gap:8px}
.luc .ac{display:inline-flex;align-items:center;gap:6px;min-height:var(--t);padding:0 12px;border-radius:var(--br);
font:600 calc(var(--fs,17px)*.82)/1.2 var(--ui);color:var(--e-look-up-card-action);
box-shadow:inset 0 0 0 1px var(--e-look-up-card-action-edge);cursor:pointer;transition:transform .12s ease-out}
.luc .ac small{font-weight:500;color:var(--e-look-up-card-meta)}
.luc .ac.hover,.luc .ac.pressed{background:var(--e-look-up-card-highlight)}
.luc .ac.pressed{transform:scale(.97)}
.luc .ac.focused{outline:2px solid var(--e-look-up-card-focus);outline-offset:2px}
.luc .ac.dis{color:var(--e-look-up-card-disabled);box-shadow:inset 0 0 0 1px var(--e-look-up-card-disabled);cursor:default}
.luc .lk{display:inline-flex;align-items:center;min-height:var(--t);padding:0 8px;font:600 calc(var(--fs,17px)*.82)/1.2 var(--ui);
color:var(--e-look-up-card-link);cursor:pointer}
.luc .luc-i{width:18px;height:18px;flex:none;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.luc .hd .x .luc-i{width:20px;height:20px}
/* iPad and iPhone (iOS 26): a popover by the words (Liquid Glass, solid fallback drawn), 24 pt corners, capsule buttons. */
.luc.p-apple{--pad:16px;--r:24px;--t:44px;--br:999px}
/* Android: our card in a Popup, 16 dp corners, Material 3 outlined buttons 40 dp (48 dp targets). */
.luc.p-android{--pad:16px;--r:16px;--t:40px;--br:999px}
/* HarmonyOS: bindPopup with our builder, 20 vp corners, capsule buttons 40 vp. */
.luc.p-harmony{--pad:16px;--r:20px;--t:40px;--br:999px}
"""

VARIANT_STATES = [("v-footnote", "Footnote"), ("v-translate", "Translation into Arabic (M12)")]

TEXT = ("which has the same form as the mass on a spring. The <span class=\"sx\">angular frequency</span> is ω = √(g/L), "
        "so the period is T = 2π√(L/g).")
TEXT_FOOT = "Galileo noticed the second fact in 1602, timing a swinging lamp against his own pulse.<sup>3</sup>"


def action(name: str, label: str, rtl: bool, count: str = "", *mods: str, press: bool = False) -> str:
    attrs = 'role="button"' + (' aria-disabled="true"' if "dis" in mods else "") + (" data-press" if press else "")
    c = f' <small>{num(count, rtl)}</small>' if count else ""
    return f'<span class="{classes("ac", *mods)}" {attrs}>{icon(name)}{ar(label, rtl)}{c}</span>'


def card(platform: str, inner: str, label: str, toggle: bool = False) -> str:
    tog = ' data-toggle="out"' if toggle else ""
    return f'<div class="{classes("luc", f"p-{platform}")}" role="dialog" aria-label="{label}"{tog}>{inner}</div>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "v-footnote":
        inner = (f'<div class="hd"><b>{ar("Footnote 3", rtl)}</b><span class="x" role="button" aria-label="{ar("Close", rtl)}">'
                 f'{icon("close")}</span></div>'
                 f'<p>{ar("Galileo timed a swinging lamp against his pulse in 1602; he describes it in Two New Sciences (1638).", rtl)}</p>'
                 f'<div class="acts">{action("copy", "Copy", rtl)}</div>')
        return (f'<div class="luc-page"><p class="txt" dir="ltr" lang="en">{TEXT_FOOT}</p>'
                f'{card(platform, inner, ar("Footnote 3", rtl))}</div>')
    if state == "v-translate":
        inner = (f'<div class="hd"><b>{ar("English → Arabic", rtl)}</b></div>'
                 f'<p class="arb" dir="rtl" lang="ar">{ARABIC_TRANSLATION}</p>'
                 f'<div class="acts">{action("copy", "Copy", rtl)}<span class="lk" role="button">{ar("Change language", rtl)}</span></div>'
                 f'<span class="mu">{ar("Machine translation. It may not be exact.", rtl)}</span>')
        return (f'<div class="luc-page"><p class="txt" dir="ltr" lang="en">{TEXT}</p>'
                f'{card(platform, inner, ar("Translation", rtl))}</div>')
    first = [state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused"]
    off = state == "disabled"
    note = "You're offline. The dictionary still works." if off else "The dictionary works offline. The web asks first."
    inner = (f'<div class="hd"><b dir="ltr" lang="en">angular frequency</b><small>{ar("noun, physics", rtl)}</small></div>'
             f'<p>{ar("How fast something turns or swings, as an angle per second. One full cycle is 2π radians, so ω = 2πf.", rtl)}</p>'
             f'<div class="acts">{action("search", "Search this book", rtl, "6", *first, press=True)}'
             f'{action("note", "My notes", rtl, "2")}{action("web", "Search the web", rtl, "", off and "dis")}</div>'
             f'<span class="mu">{ar(note, rtl)}</span>')
    return (f'<div class="luc-page"><p class="txt" dir="ltr" lang="en">{TEXT}</p>'
            f'{card(platform, inner, ar("Look up", rtl), toggle=state == "rest")}</div>')
