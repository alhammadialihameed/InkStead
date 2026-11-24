# SPDX-License-Identifier: GPL-3.0-or-later
"""Author colors (proposal, #310): each person's text in a wash with an underline in their color, and the legend bar.

The person colors are not tokens yet. Person 1 stands in with success and success-container, person 2 with warning
and warning-container, until the owner approves person-1 … person-6 and their washes.
"""

from ._common import classes, esc

AR = {
    "Authors": "الكتّاب",
    "Sam": "سام",
    "Noor": "نور",
    "Plain: nobody known": "عادي: كاتب غير معروف",
    "Hide": "إخفاء",
    "Pendulum lab": "مختبر البندول",
    "The period grows with the length of the string.": "يطول زمن الدورة كلما طال الخيط.",
    "We timed ten swings and took the mean.": "قسنا زمن عشر تأرجحات وأخذنا المتوسط.",
    "Air drag is left out.": "أُهملت مقاومة الهواء.",
    "Noor Ali": "نور علي",
    "Wrote this · Can edit": "كتبت هذا · يمكنها التعديل",
    "Waiting for authors…": "بانتظار الكتّاب…",
    "S": "س",
    "N": "ن",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.ac{width:100%;max-width:400px;min-width:0;display:grid;gap:12px;font-family:var(--ui);color:var(--e-author-colors-text)}
.ac-bar{display:flex;align-items:center;gap:8px;flex-wrap:wrap;padding:6px 6px 6px 12px;border-radius:var(--r-bar);
background:var(--e-author-colors-legend);box-shadow:0 0 0 1px var(--e-author-colors-legend-edge)}
[dir=rtl] .ac-bar{padding:6px 12px 6px 6px}
.ac-bar .lbl{font:600 calc(var(--fs,17px)*.76)/1 var(--ui);color:var(--e-author-colors-label)}
.ac-who{display:inline-flex;align-items:center;gap:6px;min-height:36px;padding:0 10px 0 4px;border-radius:var(--r-chip);
background:var(--e-author-colors-chip);font-size:calc(var(--fs,17px)*.82);white-space:nowrap}
[dir=rtl] .ac-who{padding:0 4px 0 10px}
.ac-who .ln{width:18px;border-bottom:3px solid var(--pc)}
.ac-who.dis{color:var(--e-author-colors-disabled)}
.ac-who.dis .ln{border-bottom-color:var(--e-author-colors-disabled)}
.ac-who.dis .av{background:var(--e-author-colors-chip);color:var(--e-author-colors-disabled);box-shadow:inset 0 0 0 1.5px var(--e-author-colors-disabled)}
.ac-who.focused{outline:2px solid var(--e-author-colors-focus);outline-offset:2px}
.ac .av{width:24px;height:24px;border-radius:50%;display:inline-grid;place-items:center;font:700 11px/1 var(--ui);
background:var(--pw);color:var(--e-author-colors-avatar-label);box-shadow:inset 0 0 0 2px var(--pc)}
.ac-bar .unk{font-size:calc(var(--fs,17px)*.76);color:var(--e-author-colors-label)}
.ac-bar .sp{flex:1}
.ac-hide{display:inline-flex;align-items:center;min-height:36px;padding:0 10px;border-radius:999px;
font:600 calc(var(--fs,17px)*.82)/1 var(--ui);color:var(--e-author-colors-hide)}
.ac-note{position:relative;display:grid;gap:8px;padding:4px 4px 0}
.ac-note h5{margin:0;font:700 calc(var(--fs,17px)*1.2)/1.25 var(--ui)}
.ac-note p{margin:0;font-size:var(--fs,17px);line-height:1.75}
.ac .p1{--pc:var(--e-author-colors-p1-line);--pw:var(--e-author-colors-p1-wash)}
.ac .p2{--pc:var(--e-author-colors-p2-line);--pw:var(--e-author-colors-p2-wash)}
.ac-note .au{background:var(--pw);border-radius:3px;text-decoration-line:underline;text-decoration-color:var(--pc);
text-decoration-thickness:2px;text-underline-offset:5px;-webkit-box-decoration-break:clone;box-decoration-break:clone;
transition:text-decoration-thickness .15s}
.ac-note .au.hover{text-decoration-thickness:3px}
.ac-note .au.tap{text-decoration-thickness:4px;box-shadow:0 0 0 2px var(--pc)}
.ac.off .au{background:none;text-decoration-color:transparent;box-shadow:none}
.ac-pop{display:flex;align-items:center;gap:12px;width:max-content;max-width:100%;padding:12px 14px;border-radius:var(--r-pop);
background:var(--e-author-colors-pop);box-shadow:inset 0 0 0 1px var(--e-author-colors-pop-edge),0 8px 24px rgba(16,32,34,.16)}
.ac-pop .av{width:36px;height:36px;font-size:13px}
.ac-pop b{display:block;font-size:var(--fs,17px)}
.ac-pop small{display:block;font-size:calc(var(--fs,17px)*.78);color:var(--e-author-colors-label)}
.ac-pop .ln{display:block;width:30px;margin-top:4px;border-bottom:3px solid var(--pc)}
/* E-ink: no color, so person 2 gets a dashed line (proposal: solid, dashed, dotted, double, wavy, thick). */
.t-eink .ac .p2 .ln,.t-eink .ac-note .au.p2{border-bottom-style:dashed;text-decoration-style:dashed}
/* iPad and iPhone: the legend bar as a capsule under the title bar; a popover points at the tapped text. */
.ac.p-apple{--r-bar:22px;--r-chip:18px;--r-pop:14px}
/* Material 3: the legend on a sunken 16 dp bar with 8 dp chips (filter chips); a rich tooltip names the person. */
.ac.p-android{--r-bar:16px;--r-chip:8px;--r-pop:12px}
/* HarmonyOS: a 20 vp bar; the tapped run opens the "Who wrote what" side panel (proposal), drawn here as its first card. */
.ac.p-harmony{--r-bar:20px;--r-chip:18px;--r-pop:16px}
"""

VARIANT_STATES = [("on", "Text and legend"), ("tapped", "Who wrote this")]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    dis = state == "disabled"
    chips = ""
    aria = ' aria-disabled="true"' if dis else ""
    for p, ini, name in (("p1", "S", "Sam"), ("p2", "N", "Noor")):
        cls = classes("ac-who", p, dis and "dis", state == "focused" and p == "p1" and "focused")
        chips += (f'<span class="{cls}" role="button"{aria}><span class="av" aria-hidden="true">'
                  f'{tr(ini, rtl)}</span>{tr(name, rtl)}<span class="ln"></span></span>')
    unk = tr("Waiting for authors…" if dis else "Plain: nobody known", rtl)
    bar = (f'<div class="ac-bar" role="group" aria-label="{tr("Authors", rtl)}"><span class="lbl">{tr("Authors", rtl)}</span>'
           f'{chips}<span class="unk">{unk}</span><span class="sp"></span>'
           f'<span class="ac-hide" role="button">{tr("Hide", rtl)}</span></div>')
    r1 = classes("au", "p1", state == "hover" and "hover")
    r2 = classes("au", "p2", state == "tapped" and "tap")
    if dis:
        text = (f'{tr("The period grows with the length of the string.", rtl)} {tr("We timed ten swings and took the mean.", rtl)} '
                f'{tr("Air drag is left out.", rtl)}')
    else:
        text = (f'<span class="{r1}" role="button">{tr("The period grows with the length of the string.", rtl)}</span> '
                f'<span class="{r2}" role="button">{tr("We timed ten swings and took the mean.", rtl)}</span> '
                f'{tr("Air drag is left out.", rtl)}')
    note = f'<div class="ac-note"><h5>{tr("Pendulum lab", rtl)}</h5><p>{text}</p></div>'
    pop = ""
    if state == "tapped":
        pop = (f'<div class="ac-pop p2" role="dialog"><span class="av" aria-hidden="true">{tr("N", rtl)}</span>'
               f'<span><b>{tr("Noor Ali", rtl)}</b><small>{tr("Wrote this · Can edit", rtl)}</small><span class="ln"></span></span></div>')
    return f'<div class="{classes("ac", f"p-{platform}")}" data-toggle="off">{bar}{note}{pop}</div>'
