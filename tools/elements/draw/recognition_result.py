# SPDX-License-Identifier: GPL-3.0-or-later
"""Recognition result: the text recognized from handwriting, with unsure words underlined and their alternatives."""

from ._common import classes, esc

AR = {
    "Recognized text": "النص المتعرَّف عليه",
    "Not sure about 1 word. Pick the right one.": "لست متأكدًا من كلمة واحدة. اختر الصحيحة.",
    "Copy": "نسخ",
    "Share": "مشاركة",
    "Replace with text box": "استبدال بمربع نص",
    "Insert into note": "إدراج في الملاحظة",
    "No text found": "لم يُعثر على نص",
    "Select handwriting, or check the recognition language in Settings.": "حدّد خطًا مكتوبًا باليد، أو تحقق من لغة التعرّف في الإعدادات.",
    "Alternatives": "البدائل",
    "not sure": "غير متأكد",
}
TEXT = {
    "en": ("The period depends on the ", "lenght", " of the string."),
    "ar": ("الزمن الدوري يعتمد على ", "طوول", " الخيط."),
}
ALTS = {"en": ["length", "lengths", "height"], "ar": ["طول", "طولا", "طوال"]}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# From design/icons: check, text (24 by 24, stroke 1.75).
CHECK = ('<svg class="rr-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>')
TEXT_ICON = ('<svg class="rr-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 6.5v-2h14v2 M12 4.5v15 M9 19.5h6"/></svg>')
CSS = """
.rr-page{display:grid;justify-items:center;gap:10px;width:100%;max-width:440px;padding:16px 10px 14px;border-radius:12px;background:var(--c-page)}
.rr-page .sel{padding:6px 10px;outline:1.5px dashed var(--c-lasso);border-radius:10px}
.rr-page .sel svg{display:block;width:210px;height:40px}
.rr-page .sel path{fill:none;stroke:#1a1a1a;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.rr{display:grid;gap:12px;width:100%;padding:var(--kp);border-radius:var(--kr);font-family:var(--ui);background:var(--e-recognition-result-card);
color:var(--e-recognition-result-text);box-shadow:inset 0 0 0 1px var(--e-recognition-result-edge),0 10px 30px rgba(0,0,0,.18);
transform-origin:top center;transition:opacity .2s ease-out,transform .2s ease-out}
.rr.out{opacity:0;transform:scale(.94)}
.rr .rr-i{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.rr .hd{display:flex;align-items:center;gap:8px;font:600 calc(var(--fs,17px)*.88)/1.25 var(--ui);color:var(--e-recognition-result-title)}
.rr .tx{font:400 var(--fs,17px)/1.5 var(--ui);color:var(--e-recognition-result-text)}
.rr .tx .un{text-decoration:underline wavy var(--e-recognition-result-unsure);text-decoration-thickness:2px;text-underline-offset:4px;
-webkit-text-decoration-skip:none;text-decoration-skip-ink:none}
.rr .tx .un b{font-weight:400;color:var(--e-recognition-result-text)}
.rr .tx .sw{transition:opacity .12s ease-out}
.rr .hint{font:400 calc(var(--fs,17px)*.76)/1.35 var(--ui);color:var(--e-recognition-result-hint)}
.rr .alts{display:flex;flex-wrap:wrap;gap:8px}
.rr .alt{position:relative;display:inline-flex;align-items:center;gap:6px;min-height:var(--chh);padding:0 14px;border-radius:var(--chr);
box-shadow:inset 0 0 0 1px var(--e-recognition-result-alt-edge);font:500 calc(var(--fs,17px)*.82)/1 var(--ui);
color:var(--e-recognition-result-alt-label);cursor:pointer}
.rr .alt.hover,.rr .alt.pressed{background:var(--e-recognition-result-highlight)}
.rr .alt.pressed{transform:scale(.96)}
.rr .alt.focused{outline:2px solid var(--e-recognition-result-focus);outline-offset:2px}
.rr .alt.on{padding-inline-start:10px;background:var(--e-recognition-result-picked);color:var(--e-recognition-result-picked-label);
box-shadow:inset 0 0 0 1.5px var(--e-recognition-result-picked-edge)}
.rr .alt .rr-i{display:none}.rr .alt.on .rr-i{display:block}
.rr .acts{display:flex;flex-wrap:wrap;align-items:center;gap:4px 14px}
.rr .acts .sp{flex:1}
.rr .ac{display:inline-flex;align-items:center;min-height:40px;font:600 calc(var(--fs,17px)*.82)/1.1 var(--ui);color:var(--e-recognition-result-action);cursor:pointer}
.rr .ins{display:inline-flex;align-items:center;min-height:44px;padding:0 18px;border-radius:var(--br);background:var(--e-recognition-result-insert);
color:var(--e-recognition-result-insert-label);font:600 calc(var(--fs,17px)*.82)/1.1 var(--ui);cursor:pointer}
.rr .ins.dis{background:var(--e-recognition-result-disabled-fill);color:var(--e-recognition-result-disabled);cursor:default}
.rr .ac.dis{color:var(--e-recognition-result-disabled);cursor:default}
.rr .none{font:600 var(--fs,17px)/1.3 var(--ui);color:var(--e-recognition-result-text)}
/* iPad and iPhone: a popover from the Edit bar with 20 pt corners (iPhone: a sheet); capsule chips; Liquid Glass with this fallback. */
.rr.p-apple{--kp:16px;--kr:20px;--chh:36px;--chr:999px;--br:999px}
/* Android: a 16 dp card; Material 3 filter chips, 8 dp corners, 32 dp tall (48 dp target); a filled button. */
.rr.p-android{--kp:16px;--kr:16px;--chh:32px;--chr:8px;--br:999px}
/* HarmonyOS: HDS popup shape, 20 vp corners; capsule chips 36 vp; capsule button. */
.rr.p-harmony{--kp:16px;--kr:20px;--chh:36px;--chr:999px;--br:999px}
"""

VARIANT_STATES = [("v-phone", "On iPhone: a sheet")]

SCRIBBLE = ('<svg viewBox="0 0 210 40" aria-hidden="true"><path d="M6 28c6-14 10-16 12-5s5 12 10 0 8-14 12-2 6 10 11 0 '
            'M60 26c4-9 9-10 10-2s-8 8-5 2 M82 30V12 M77 18h10 M98 28c5-12 10-12 12-3s5 7 9-3 5-5 9 3 '
            'M140 28c6-14 10-12 11-4s6 6 10-4 M168 30c4-12 8-12 10-2 4 6 8-4 6-6 M190 28h12"/></svg>')
DRAWING = ('<svg viewBox="0 0 210 40" aria-hidden="true"><path d="M20 34l30-26 30 26z M110 20a14 14 0 1 0 0 .1 '
           'M150 34c10-30 30-30 40 0"/></svg>')


def chips(state: str, rtl: bool) -> str:
    out = []
    for i, w in enumerate(ALTS["ar" if rtl else "en"]):
        on = state == "selected" and i == 0
        mods = [on and "on"]
        if i == 0 and state in ("hover", "pressed", "focused"):
            mods.append(state)
        tog = ' data-toggle="on"' if state == "rest" and i == 0 else ""
        out.append(f'<span class="{classes("alt", *mods)}" role="button" aria-pressed="{str(on).lower()}"{tog} data-press>'
                   f'{CHECK}{esc(w)}</span>')
    return f'<div class="alts" role="group" aria-label="{ar("Alternatives", rtl)}">{"".join(out)}</div>'


def card(state: str, platform: str, rtl: bool, phone: bool = False) -> str:
    hd = f'<div class="hd">{TEXT_ICON}<span>{ar("Recognized text", rtl)}</span></div>'
    if state == "disabled":
        body = (f'<div class="none">{ar("No text found", rtl)}</div>'
                f'<div class="hint">{ar("Select handwriting, or check the recognition language in Settings.", rtl)}</div>')
        acts = (f'<div class="acts"><span class="ac dis" role="button" aria-disabled="true">{ar("Copy", rtl)}</span><span class="sp"></span>'
                f'<span class="ins dis" role="button" aria-disabled="true">{ar("Insert into note", rtl)}</span></div>')
    else:
        a, w, b = TEXT["ar" if rtl else "en"]
        if state == "selected":
            word = f'<span class="sw">{esc(ALTS["ar" if rtl else "en"][0])}</span>'
        else:
            word = f'<span class="un" aria-label="{esc(w)}, {ar("not sure", rtl)}"><b>{esc(w)}</b></span>'
        body = (f'<div class="tx">{esc(a)}{word}{esc(b)}</div>'
                f'<div class="hint">{ar("Not sure about 1 word. Pick the right one.", rtl)}</div>{chips(state, rtl)}')
        acts = (f'<div class="acts"><span class="ac" role="button">{ar("Copy", rtl)}</span>'
                f'<span class="ac" role="button">{ar("Share", rtl)}</span>'
                f'<span class="ac" role="button">{ar("Replace with text box", rtl)}</span><span class="sp"></span>'
                f'<span class="ins" role="button">{ar("Insert into note", rtl)}</span></div>')
    style = ' style="border-end-start-radius:0;border-end-end-radius:0"' if phone else ""
    return (f'<div class="{classes("rr", f"p-{platform}")}" role="dialog" aria-label="{ar("Recognized text", rtl)}"{style}>'
            f'{hd}{body}{acts}</div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    phone = state == "v-phone"
    st = "rest" if phone else state
    ink = DRAWING if state == "disabled" else SCRIBBLE
    return (f'<div class="rr-page"><div class="sel">{ink}</div>{card(st if not phone else "rest", platform, rtl, phone)}</div>')
