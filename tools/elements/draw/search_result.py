# SPDX-License-Identifier: GPL-3.0-or-later
"""Search result: one item's card with its hits, typed, handwritten or spoken."""

from ._common import classes, esc

AR = {
    "Physics lab": "مختبر الفيزياء",
    "Notebook · Physics · 2 hits": "دفتر · الفيزياء · نتيجتان",
    "Summary.md": "Summary.md",
    "Note · Physics · 1 hit": "ملاحظة · الفيزياء · نتيجة واحدة",
    "Page 48": "الصفحة ٤٨",
    "Handwriting": "خط اليد",
    "Recording 2 · 12:04": "التسجيل ٢ · ١٢:٠٤",
    "Not on this device": "ليس على هذا الجهاز",
    "Play from 12:02": "تشغيل من ١٢:٠٢",
    "Pause": "إيقاف مؤقت",
    "Line 14": "السطر ١٤",
}

INK = {
    False: ("T = 1.79 s, so the ", "period", " is"),
    True: ("ت = ١٫٧٩ ث، إذن ", "الزمن الدوري", " قريب"),
}
SPOKEN = {
    False: ("…so the ", "period", " is about two seconds…"),
    True: ("…إذن ", "الزمن الدوري", " نحو ثانيتين…"),
}
TYPED = {
    False: ("For small angles the ", "period", " does not depend on the swing."),
    True: ("في الزوايا الصغيرة لا يعتمد ", "الزمن الدوري", " على سعة التأرجح."),
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.sr{position:relative;display:grid;gap:10px;width:100%;max-width:400px;padding:12px;cursor:pointer;
background:var(--e-search-result-card);box-shadow:inset 0 0 0 1px var(--e-search-result-card-edge),0 1px 2px rgba(0,0,0,.06);
transition:transform .12s ease-out}
.sr::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-search-result-title);opacity:0;transition:opacity .12s;pointer-events:none}
.sr.hover::after{opacity:.05}.sr.pressed::after{opacity:.09}
.sr.focused{outline:2px solid var(--e-search-result-focus);outline-offset:2px}
.sr-hd{display:flex;align-items:flex-start;gap:10px;min-width:0}
.sr-hd svg{flex:none;width:22px;height:22px;margin-top:1px;fill:none;stroke:var(--e-search-result-kind-icon);stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.sr-hd span{display:grid;gap:1px;min-width:0}
.sr-tt{font:600 var(--fs,17px)/1.3 var(--ui);color:var(--e-search-result-title)}
.sr-mt{font:400 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-search-result-meta)}
.sr-hit{display:grid;gap:6px;padding:10px 12px;background:var(--e-search-result-hit)}
.sr-top{display:flex;flex-wrap:wrap;align-items:center;gap:6px 10px}
.sr-pl{font:500 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-search-result-place);font-variant-numeric:tabular-nums}
.sr-lb{display:inline-flex;align-items:center;gap:4px;padding:1px 8px 1px 6px;font:600 calc(var(--fs,17px)*.7)/1.4 var(--ui);
color:var(--e-search-result-label);box-shadow:inset 0 0 0 1px var(--e-search-result-label-edge)}
.sr-lb svg{width:14px;height:14px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.sr-sn{font:400 calc(var(--fs,17px)*.88)/1.4 var(--ui);color:var(--e-search-result-snippet)}
.sr mark{background:var(--e-search-result-match-fill);color:var(--e-search-result-match);font-weight:700;padding:0 3px;border-radius:4px}
.sr-ink{padding:8px 10px;border-radius:6px;background:var(--e-search-result-ink-page);color:var(--e-search-result-ink);
font:400 calc(var(--fs,17px)*1.1)/1.35 "Bradley Hand","Segoe Print","Noto Sans Arabic",cursive}
.sr-ink b{font-weight:400;background:var(--e-search-result-match-fill);padding:0 4px;border-radius:999px;
box-shadow:0 0 0 2px var(--e-search-result-ink-ring)}
.sr-sp{display:flex;gap:10px;align-items:flex-start}
.sr-sp>span:last-child{display:grid;gap:4px;min-width:0;flex:1}
.sr-play{flex:none;display:grid;place-items:center;width:32px;height:32px;border-radius:999px;background:var(--e-search-result-play);
color:var(--e-search-result-play-icon);transition:transform .2s var(--spring)}
.sr-play svg{width:16px;height:16px;fill:currentColor}
.sr-play .pa{display:none}
.sr-pr{height:3px;border-radius:2px;background:var(--e-search-result-progress-track);overflow:hidden;display:none}
.sr-pr i{display:block;height:100%;width:0;background:var(--e-search-result-progress);transition:width 2s linear}
.sr-play.playing .pl{display:none}.sr-play.playing .pa{display:block}
.sr-sp.playing .sr-pr{display:block}.sr-sp.playing .sr-pr i{width:38%}
.sr-play.dis{background:none;box-shadow:inset 0 0 0 1.5px var(--e-search-result-disabled);color:var(--e-search-result-disabled)}
/* iOS: a card in the results grid, 16 pt corners; hits in 10 pt sunken boxes. Pressing scales the card to 0.98. */
.sr.p-apple{border-radius:16px}.sr.p-apple .sr-hit{border-radius:10px}.sr.p-apple .sr-lb{border-radius:999px}
.sr.p-apple.pressed{transform:scale(.98)}
/* Material 3: an outlined card with 12 dp corners, title 16 sp, the label as a small assist chip (8 dp), ripple state layer. */
.sr.p-android{border-radius:12px}.sr.p-android .sr-hit{border-radius:8px}.sr.p-android .sr-lb{border-radius:8px}
.sr.p-android .sr-tt{font-size:calc(var(--fs,17px)*.94);font-weight:500}
.sr.p-android .sr-play{width:40px;height:40px}
/* HarmonyOS: a card with 16 vp corners in the list; press effect darkens. */
.sr.p-harmony{border-radius:16px}.sr.p-harmony .sr-hit{border-radius:12px}.sr.p-harmony .sr-lb{border-radius:999px}
.sr.p-harmony .sr-tt{font-size:calc(var(--fs,17px)*.94);font-weight:500}
"""

NOTEBOOK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 3.5h11.5a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1H6z M9 3.5v17 M12 8h3.5"/></svg>'
NOTE = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 12h6 M9 15h6 M9 18h3"/></svg>'
PEN = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3"/></svg>'
PLAY = ('<svg class="pl" viewBox="0 0 24 24" aria-hidden="true"><path d="M8 5.5v13l10.5-6.5z"/></svg>'
        '<svg class="pa" viewBox="0 0 24 24" aria-hidden="true"><path d="M7 5h3.5v14H7zM13.5 5H17v14h-3.5z"/></svg>')

VARIANT_STATES = [
    ("v-typed", "Typed text"),
    ("v-hand", "Handwriting, with its label"),
    ("v-spoken", "A spoken word that plays"),
]


def _hand(rtl: bool) -> str:
    a, w, b = INK[rtl]
    return (f'<div class="sr-hit"><span class="sr-top"><span class="sr-pl">{tr("Page 48", rtl)}</span>'
            f'<span class="sr-lb">{PEN}{tr("Handwriting", rtl)}</span></span>'
            f'<span class="sr-ink">{esc(a)}<b>{esc(w)}</b>{esc(b)}</span></div>')


def _spoken(rtl: bool, playing=False, dis=False, toggle=True) -> str:
    a, w, b = SPOKEN[rtl]
    play = classes("sr-play", playing and "playing", dis and "dis")
    label = tr("Pause", rtl) if playing else tr("Play from 12:02", rtl)
    aria = f'role="button" aria-label="{label}"' + (' aria-disabled="true"' if dis else "")
    data = ' data-toggle="playing"' if toggle and not dis else ""
    place = tr("Not on this device", rtl) if dis else tr("Recording 2 · 12:04", rtl)
    return (f'<div class="{classes("sr-hit sr-sp", playing and "playing")}"{data}><span class="{play}" {aria}{data}>{PLAY}</span>'
            f'<span><span class="sr-pl">{place}</span><span class="sr-sn">{esc(a)}<mark>{esc(w)}</mark>{esc(b)}</span>'
            f'<span class="sr-pr"><i></i></span></span></div>')


def _typed(rtl: bool) -> str:
    a, w, b = TYPED[rtl]
    return (f'<div class="sr-hit"><span class="sr-pl">{tr("Line 14", rtl)}</span>'
            f'<span class="sr-sn">{esc(a)}<mark>{esc(w)}</mark>{esc(b)}</span></div>')


def _card(platform: str, rtl: bool, head: str, hits: str, cls: str = "", press: bool = True) -> str:
    data = " data-press" if press else ""
    return f'<div class="{classes("sr", f"p-{platform}", cls)}" role="link"{data}>{head}{hits}</div>'


def _head(rtl: bool, typed=False) -> str:
    if typed:
        return (f'<div class="sr-hd">{NOTE}<span><span class="sr-tt">{tr("Summary.md", rtl)}</span>'
                f'<span class="sr-mt">{tr("Note · Physics · 1 hit", rtl)}</span></span></div>')
    return (f'<div class="sr-hd">{NOTEBOOK}<span><span class="sr-tt">{tr("Physics lab", rtl)}</span>'
            f'<span class="sr-mt">{tr("Notebook · Physics · 2 hits", rtl)}</span></span></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = platform
    if state == "v-typed":
        return _card(p, rtl, _head(rtl, typed=True), _typed(rtl))
    if state == "v-hand":
        return _card(p, rtl, _head(rtl), _hand(rtl))
    if state == "v-spoken":
        return _card(p, rtl, _head(rtl), _spoken(rtl))
    cls = classes(state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused")
    hits = _hand(rtl) + _spoken(rtl, playing=state == "playing", dis=state == "disabled")
    return _card(p, rtl, _head(rtl), hits, cls)
