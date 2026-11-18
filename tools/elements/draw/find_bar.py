# SPDX-License-Identifier: GPL-3.0-or-later
"""Find bar: finds words in the open notebook, note or PDF, with the count, Previous, Next and Done."""

from ._common import classes, esc

AR = {
    "pendulum": "البندول",
    "2 of 6": "٢ من ٦",
    "1 of 6": "١ من ٦",
    "1 of 3+": "١ من ٣+",
    "No matches": "لا نتائج",
    "Find in notebook": "البحث في الدفتر",
    "Previous match": "النتيجة السابقة",
    "Next match": "النتيجة التالية",
    "Done": "تم",
    "Close": "إغلاق",
    "Said": "قيل",
    "03:12": "٠٣:١٢",
    "14:40": "١٤:٤٠",
    "No matches in this notebook. Check the spelling or": "لا نتائج في هذا الدفتر. تحقق من الإملاء أو",
    "search all notes": "ابحث في كل الملاحظات",
    "Find in notebook…": "ابحث في الدفتر…",
    "pendulam": "البندوول",
    "swing": "التأرجح",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


PATHS = {
    "search": "M10.5 4.5a6 6 0 1 1 0 12 6 6 0 0 1 0-12z M15 15l5 5",
    "down": "M6 9.5l6 6 6-6",
    "up": "M6 14.5l6-6 6 6",
    "close": "M6 6l12 12 M18 6L6 18",
    # Not in design/icons: a play triangle, drawn here as a 24 by 24 line icon.
    "play": "M8 5.5v13l10-6.5z",
}


def ic(name: str) -> str:
    return f'<svg class="ic" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.fbw{width:100%;max-width:520px;overflow:hidden;border-radius:12px;font-size:var(--fs,17px)}
.fb{display:grid;background:var(--e-find-bar-fill);box-shadow:inset 0 -1px 0 var(--e-find-bar-edge);transition:transform .2s ease-out,opacity .2s ease-out}
.fb.shut{transform:translateY(-100%);opacity:0}
.fb svg.ic{flex:none;width:22px;height:22px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.fb .rw{display:flex;flex-wrap:wrap;align-items:center;gap:4px;padding:8px 8px 8px 12px;min-width:0}
.fb .fd{flex:1 1 11em;min-width:0;overflow:hidden;display:flex;align-items:center;gap:8px;min-height:var(--fh);padding:0 12px;border-radius:var(--fr);
background:var(--e-find-bar-field);color:var(--e-find-bar-icon)}
.fb .fd svg.ic{width:18px;height:18px}
.fb .fd .q{flex:1;min-width:3.5em;color:var(--e-find-bar-query);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.fb .fd .q::after{content:"";display:inline-block;width:2px;height:1.1em;margin-inline-start:1px;vertical-align:-.2em;background:var(--e-find-bar-query)}
.fb .fd .q.ph{color:var(--e-find-bar-placeholder)}
.fb .fd .q.ph::after{display:none}
.fb .fd .c{flex:none;font-size:.8em;font-variant-numeric:tabular-nums;color:var(--e-find-bar-count)}
.fb .st{position:relative;display:grid;margin-inline-start:auto;place-items:center;flex:none;width:var(--bt);height:var(--bt);border-radius:999px;color:var(--e-find-bar-step)}
.fb .st+.st{margin-inline-start:0}
.fb .st.off{color:var(--e-find-bar-disabled)}
.fb .st.hover::before,.fb .st.pressed::before{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:.08}
.fb .st.pressed::before{opacity:.14}
.fb .st.focused{outline:2px solid var(--e-find-bar-focus);outline-offset:2px}
.fb .dn{flex:none;display:inline-flex;align-items:center;min-height:44px;padding:0 10px;font-weight:600;color:var(--e-find-bar-done)}
.fb .dn.x{padding:0;width:var(--bt);justify-content:center;color:var(--e-find-bar-step);font-weight:400}
.fb .sp{display:flex;flex-wrap:wrap;align-items:center;gap:6px 14px;padding:0 12px 10px;font-size:.82em}
.fb .sp>span{color:var(--e-find-bar-spoken-label)}
.fb .sp b{display:inline-flex;align-items:center;gap:4px;min-height:32px;font-weight:600;font-variant-numeric:tabular-nums;color:var(--e-find-bar-spoken)}
.fb .sp svg.ic{width:16px;height:16px}
.fb .nm{padding:0 12px 10px;font-size:.82em;color:var(--e-find-bar-message)}
.fb .nm u{color:var(--e-find-bar-done);font-weight:600;text-underline-offset:3px}
/* iPad and iPhone: a 36 pt capsule field, chevron.up and chevron.down, Done in accent. */
.fbw.p-apple .fb{--fh:36px;--fr:999px;--bt:40px}
/* Android: a 56 dp bar, a full-round field, keyboard arrows as 48 dp IconButtons and a close button. */
.fbw.p-android .fb{--fh:44px;--fr:28px;--bt:44px}
.fbw.p-android .fb .rw{padding-block:6px}
/* HarmonyOS: a 40 vp capsule Search, chevrons and a close button. */
.fbw.p-harmony .fb{--fh:40px;--fr:999px;--bt:40px}
"""


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    none = state == "disabled"
    query = {"disabled": "pendulam", "note": "swing", "cleared": ""}.get(state, "pendulum")
    count = {"disabled": "No matches", "first": "1 of 6", "note": "1 of 3+", "cleared": ""}.get(state, "2 of 6")
    q = (f'<span class="q">{ar(query, rtl)}</span>' if query
         else f'<span class="q ph">{ar("Find in notebook…", rtl)}</span>')
    c = f'<span class="c">{ar(count, rtl)}</span>' if count else ""
    off_prev = state in ("first", "disabled", "cleared")
    off_next = state in ("disabled", "cleared")
    nxt = classes("st", off_next and "off", state == "hover" and "hover", state == "pressed" and "pressed",
                  state == "focused" and "focused")

    def step(cls, icon, label, off):
        d = ' aria-disabled="true"' if off else ""
        press = " data-press" if icon == "down" else ""
        return f'<span class="{cls}" role="button" aria-label="{ar(label, rtl)}"{d}{press}>{ic(icon)}</span>'

    done = (f'<span class="dn" role="button">{ar("Done", rtl)}</span>' if platform == "apple"
            else f'<span class="dn x" role="button" aria-label="{ar("Close", rtl)}">{ic("close")}</span>')
    row = (f'<div class="rw"><span class="fd" role="searchbox" aria-label="{ar("Find in notebook", rtl)}">{ic("search")}{q}{c}</span>'
           f'{step(classes("st", off_prev and "off"), "up", "Previous match", off_prev)}'
           f'{step(nxt, "down", "Next match", off_next)}{done}</div>')
    extra = ""
    if state == "spoken":
        extra = (f'<div class="sp"><span>{ar("Said", rtl)}</span><b role="button">{ic("play")}{ar("03:12", rtl)}</b>'
                 f'<b role="button">{ic("play")}{ar("14:40", rtl)}</b></div>')
    elif none:
        extra = (f'<div class="nm">{ar("No matches in this notebook. Check the spelling or", rtl)} '
                 f'<u role="link">{ar("search all notes", rtl)}</u>.</div>')
    return f'<div class="{classes("fbw", f"p-{platform}")}"><div class="fb" data-toggle="shut">{row}{extra}</div></div>'


VARIANT_STATES = [
    ("note", "In a note: still searching"),
    ("spoken", "With spoken matches"),
    ("disabled", "No matches"),
    ("cleared", "Field cleared"),
]
