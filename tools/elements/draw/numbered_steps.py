# SPDX-License-Identifier: GPL-3.0-or-later
"""Numbered steps: steps that tick as they happen (joining a library, getting notes out of another app)."""

from ._common import classes, esc

AR = {
    "Pair with your other tablet": "اقتران بجهازك اللوحي الآخر",
    "On your other tablet, open Sync and devices and choose Add a device.":
        "على جهازك اللوحي الآخر، افتح المزامنة والأجهزة واختر إضافة جهاز.",
    "Point this camera at the code.": "وجّه هذه الكاميرا إلى الرمز.",
    "Check that both show the same six digits.": "تأكّد أن الجهازين يعرضان الأرقام الستة نفسها.",
    "Get your notes out of Goodnotes": "أخرِج ملاحظاتك من Goodnotes",
    "In Goodnotes, open the Documents tab and tap Select.": "في Goodnotes، افتح تبويب المستندات واضغط تحديد.",
    "Select the notebooks, then tap Export.": "حدّد الدفاتر، ثم اضغط تصدير.",
    "Choose Goodnotes format and save to Files.": "اختر صيغة Goodnotes واحفظ في الملفات.",
    "Done": "تم",
    "Now": "الآن",
}
DIGITS = {"1": "١", "2": "٢", "3": "٣"}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CHECK = '<svg class="ck" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'

CSS = """
.nst-wrap{width:100%;max-width:420px;display:grid;gap:12px}
.nst-wrap .h{font:600 var(--fs,17px)/1.25 var(--ui);color:var(--c-on-surface)}
.nst{list-style:none;margin:0;padding:0;display:grid}
.nst .st{position:relative;display:flex;align-items:flex-start;gap:var(--gap);padding-bottom:var(--sp)}
.nst .st:last-child{padding-bottom:0}
.nst .st:not(:last-child)::before{content:"";position:absolute;inset-inline-start:calc(var(--d)/2 - 1px);top:calc(var(--d) + 4px);
bottom:4px;width:2px;border-radius:1px;background:var(--e-numbered-steps-line);transition:background .3s ease-out}
.nst .dot{position:relative;flex:none;width:var(--d);height:var(--d);border-radius:999px;display:grid;place-items:center;
box-shadow:inset 0 0 0 var(--edge) var(--e-numbered-steps-todo-edge);color:var(--e-numbered-steps-todo-number);
font:600 calc(var(--fs,17px)*.8)/1 var(--ui);font-variant-numeric:tabular-nums;transition:background .3s ease-out,box-shadow .3s ease-out}
.nst .dot .ck{position:absolute;inset:0;margin:auto;width:62%;height:62%;fill:none;stroke:var(--e-numbered-steps-done-check);
stroke-width:2.6;stroke-linecap:round;stroke-linejoin:round;stroke-dasharray:24;stroke-dashoffset:24;transition:stroke-dashoffset .3s ease-out .1s}
.nst .dot .n{transition:opacity .15s}
.nst .tx{flex:1;min-width:0;padding-top:calc((var(--d) - var(--fs,17px)*1.35)/2);font-size:var(--tfs);line-height:1.35;
color:var(--e-numbered-steps-text)}
.nst .tx small{display:block;font-size:calc(var(--fs,17px)*.72);font-weight:600;color:var(--e-numbered-steps-current-number)}
.nst .tx small.d{color:var(--e-numbered-steps-text-done)}
/* Current: an accent ring and the number in accent; its words in semibold. */
.nst .st.cur .dot,.nst.tick .st.s3 .dot{box-shadow:inset 0 0 0 2px var(--e-numbered-steps-current-edge);color:var(--e-numbered-steps-current-number)}
.nst .st.cur .tx,.nst.tick .st.s3 .tx{font-weight:600}
/* Done: an accent fill with a check; its words step back. */
.nst .st.done .dot,.nst.tick .st.s2 .dot{background:var(--e-numbered-steps-done-fill);box-shadow:none}
.nst .st.done .dot .n,.nst.tick .st.s2 .dot .n{opacity:0}
.nst .st.done .dot .ck,.nst.tick .st.s2 .dot .ck{stroke-dashoffset:0}
.nst .st.done .tx,.nst.tick .st.s2 .tx{color:var(--e-numbered-steps-text-done);font-weight:400}
.nst .st.done::before,.nst.tick .st.s2::before{background:var(--e-numbered-steps-line-done)}
.nst.tick .st.s2 small,.nst .st.s3:not(.done):not(.cur) small{display:none}
.nst.tick .st.s3 small{display:block}
/* iPad and iPhone: 28 pt circles, 1.5 pt ring, body text. */
.nst.p-apple{--d:clamp(28px,calc(var(--fs,17px)*1.65),42px);--edge:1.5px;--gap:12px;--sp:16px;--tfs:var(--fs,17px)}
/* Material 3 (no stepper component): 24 dp circles, 2 dp ring, body large 16 sp. */
.nst.p-android{--d:clamp(24px,calc(var(--fs,17px)*1.41),36px);--edge:2px;--gap:16px;--sp:20px;--tfs:calc(var(--fs,17px)*.94)}
/* HarmonyOS: 24 vp circles, 1.5 vp ring, 16 fp text. */
.nst.p-harmony{--d:clamp(24px,calc(var(--fs,17px)*1.41),36px);--edge:1.5px;--gap:12px;--sp:16px;--tfs:calc(var(--fs,17px)*.94)}
"""

JOIN = ["On your other tablet, open Sync and devices and choose Add a device.", "Point this camera at the code.",
        "Check that both show the same six digits."]
IMPORT = ["In Goodnotes, open the Documents tab and tap Select.", "Select the notebooks, then tap Export.",
          "Choose Goodnotes format and save to Files."]

VARIANT_STATES = [
    ("middle", "Steps that tick: joining a library"),
    ("v-howto", "Instructions: getting notes out of another app"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    howto = state == "v-howto"
    steps, head = (IMPORT, "Get your notes out of Goodnotes") if howto else (JOIN, "Pair with your other tablet")
    done_upto = {"start": 0, "middle": 1, "done": 3}.get(state, 0)
    items = []
    for i, words in enumerate(steps, start=1):
        if howto:
            kind = "todo"
        elif i <= done_upto:
            kind = "done"
        elif i == done_upto + 1:
            kind = "cur"
        else:
            kind = "todo"
        num = DIGITS[str(i)] if rtl else str(i)
        tag = ""
        if not howto:
            now = f'<small>{ar("Now", rtl)}</small>'
            tag = (f'<small class="d">{ar("Done", rtl)}</small>' if kind == "done" else now if kind == "cur" or i == 3 else "")
        status = {"done": "done", "cur": "current"}.get(kind, "")
        aria = f' aria-current="step"' if kind == "cur" else ""
        label = f'{num}. {ar(words, rtl)}' + (f", {status}" if status else "")
        items.append(f'<li class="{classes("st", f"s{i}", kind != "todo" and kind)}"{aria} aria-label="{label}">'
                     f'<span class="dot"><span class="n">{num}</span>{CHECK}</span>'
                     f'<span class="tx">{tag}{ar(words, rtl)}</span></li>')
    toggle = "" if howto or state != "middle" else ' data-toggle="tick"'
    return (f'<div class="nst-wrap"><span class="h">{ar(head, rtl)}</span>'
            f'<ol class="{classes("nst", f"p-{platform}")}"{toggle}>{"".join(items)}</ol></div>')
