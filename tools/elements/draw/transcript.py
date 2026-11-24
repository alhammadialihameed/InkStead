# SPDX-License-Identifier: GPL-3.0-or-later
"""Transcript: a recording as passages with speaker and time, following playback, with search, progress and editing."""

from ._common import classes, esc

AR = {
    "Sam": "سام",
    "Noor": "نور",
    "Let's start with the simple pendulum.": "لنبدأ بالبندول البسيط.",
    "The period does not depend on the mass.": "الزمن الدوري لا يعتمد على الكتلة.",
    "But the length matters a lot.": "لكن الطول مهم جدًا.",
    "So we measure the length first.": "لذلك نقيس الطول أولًا.",
    "Still transcribing, 40 % ready": "لا يزال النسخ جاريًا، ٤٠٪ جاهز",
    "Nothing leaves the device. You can read what is ready.": "لا يغادر شيء الجهاز. يمكنك قراءة الجاهز.",
    "Stop transcribing": "إيقاف النسخ",
    "Save": "حفظ",
    "Cancel": "إلغاء",
    "Transcript": "النص المكتوب",
    "Moment": "لحظة",
}
# The word playing now and the search word, per language.
WORD = {"en": "depend", "ar": "يعتمد"}
FIND = {"en": "length", "ar": "الطول"}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


def num(s: str, rtl: bool) -> str:
    return s.translate(str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩")) if rtl else s


CSS = """
.trn{display:grid;gap:2px;width:100%;max-width:400px;padding:8px;border-radius:12px;font-family:var(--ui);color:var(--e-transcript-text)}
.trn .ps{position:relative;display:grid;gap:2px;padding:var(--pp);border-radius:var(--pr);cursor:pointer;transition:background .15s ease-out,box-shadow .15s ease-out}
.trn .ps .who{display:flex;align-items:center;gap:8px;font:600 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-transcript-speaker)}
.trn .ps time{font:500 calc(var(--fs,17px)*.72)/1.3 var(--ui);color:var(--e-transcript-time);font-variant-numeric:tabular-nums}
.trn .ps .tx{font:400 var(--fs,17px)/1.45 var(--ui);color:var(--e-transcript-text)}
.trn .ps .mk{display:inline-grid;place-items:center;min-width:18px;height:18px;padding:0 4px;border-radius:999px;
background:var(--e-transcript-mark);color:var(--e-transcript-mark-number);font:700 11px/1 var(--ui)}
.trn .ps.now{background:var(--e-transcript-current);box-shadow:inset 0 0 0 1.5px var(--e-transcript-current-edge)}
.trn .ps.now .who,.trn .ps.now time,.trn .ps.now .tx{color:var(--e-transcript-current-text)}
.trn .ps .wd{padding:0 2px;border-radius:4px;background:var(--e-transcript-word);color:var(--e-transcript-word-text)}
.trn .ps.hover,.trn .ps.pressed{background:var(--e-transcript-highlight)}
.trn .ps.pressed{transform:scale(.99)}
.trn .ps.focused{outline:2px solid var(--e-transcript-focus);outline-offset:2px}
.trn .ps mark{padding:0 1px;border-radius:2px;background:var(--e-transcript-match);color:var(--e-transcript-text);
box-shadow:inset 0 -2px 0 var(--e-transcript-match-line)}
.trn .ps mark.cur{outline:2px solid var(--e-transcript-match-ring);outline-offset:1px}
.trn .mk-card{display:grid;gap:8px;margin-top:6px;padding:12px 14px;border-radius:var(--cr);background:var(--e-transcript-card)}
.trn .mk-card b{font:600 calc(var(--fs,17px)*.88)/1.3 var(--ui);color:var(--e-transcript-card-text)}
.trn .mk-card small{font:400 calc(var(--fs,17px)*.76)/1.35 var(--ui);color:var(--e-transcript-card-detail)}
.trn .mk-card .bar{height:4px;border-radius:2px;direction:ltr;background:linear-gradient(to right,var(--e-transcript-progress) 40%,transparent 40%)}
[dir=rtl] .trn .mk-card .bar{direction:rtl;background:linear-gradient(to left,var(--e-transcript-progress) 40%,transparent 40%)}
.trn .mk-card .act{justify-self:start;min-height:36px;display:inline-flex;align-items:center;font:600 calc(var(--fs,17px)*.82)/1 var(--ui);
color:var(--e-transcript-card-action);cursor:pointer}
.trn .ed{display:grid;gap:8px;padding:var(--pp)}
.trn .ed .fd{min-height:72px;padding:10px 12px;border-radius:var(--fr);background:var(--e-transcript-field);
box-shadow:inset 0 0 0 2px var(--e-transcript-field-edge);font:400 var(--fs,17px)/1.45 var(--ui);color:var(--e-transcript-text)}
.trn .ed .fd i{display:inline-block;width:2px;height:1.1em;vertical-align:-3px;background:var(--e-transcript-field-edge)}
.trn .ed .bt{display:flex;gap:8px;justify-content:flex-end;flex-wrap:wrap}
.trn .ed .bt span{display:inline-flex;align-items:center;min-height:40px;padding:0 16px;border-radius:var(--br);font:600 calc(var(--fs,17px)*.82)/1 var(--ui);cursor:pointer}
.trn .ed .cn{color:var(--e-transcript-cancel)}
.trn .ed .sv{background:var(--e-transcript-save);color:var(--e-transcript-save-label)}
.trn .ed .sv.dis{background:var(--e-transcript-disabled-fill);color:var(--e-transcript-disabled);cursor:default}
/* iPad and iPhone: passages as plain rows in the inspector, 10 pt corners on the selection; Done-style text buttons. */
.trn.p-apple{--pp:8px 10px;--pr:10px;--cr:12px;--fr:10px;--br:999px}
/* Android: list items with 12 dp corners on the selected item; Material text field and buttons. */
.trn.p-android{--pp:10px 12px;--pr:12px;--cr:16px;--fr:4px;--br:999px}
/* HarmonyOS: list items with 12 vp corners; HDS capsule buttons. */
.trn.p-harmony{--pp:10px 12px;--pr:12px;--cr:16px;--fr:12px;--br:999px}
"""

PASSAGES = [
    ("Sam", "3:58", "Let's start with the simple pendulum.", None),
    ("Sam", "4:10", "The period does not depend on the mass.", 2),
    ("Noor", "4:21", "But the length matters a lot.", None),
]


def passage(who: str, t: str, text: str, mark, rtl: bool, *mods: str, word: bool = False, find: str = "") -> str:
    body = ar(text, rtl)
    if word:
        w = WORD["ar" if rtl else "en"]
        body = body.replace(w, f'<span class="wd">{w}</span>', 1)
    if find:
        w = FIND["ar" if rtl else "en"]
        body = body.replace(w, f'<mark class="{find}">{w}</mark>', 1)
    mk = f'<span class="mk" aria-label="{ar("Moment", rtl)} {mark}">{num(str(mark), rtl)}</span>' if mark else ""
    cur = ' aria-current="true"' if "now" in mods else ""
    tog = ' data-toggle="now"' if "toggle" in mods else ""
    mods = tuple(m for m in mods if m != "toggle")
    return (f'<div class="{classes("ps", *mods)}" role="button"{cur}{tog} data-press><span class="who">{ar(who, rtl)}'
            f'<time>{num(t, rtl)}</time>{mk}</span><span class="tx">{body}</span></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    rows = []
    if state == "search":
        rows = [passage("Sam", "4:10", "The period does not depend on the mass.", 2, rtl),
                passage("Noor", "4:21", "But the length matters a lot.", None, rtl, find="cur"),
                passage("Sam", "4:30", "So we measure the length first.", None, rtl, find="other")]
    elif state == "making":
        rows = [passage(*PASSAGES[0], rtl), passage(*PASSAGES[1], rtl),
                f'<div class="mk-card" role="status"><b>{ar("Still transcribing, 40 % ready", rtl)}</b>'
                f'<div class="bar" role="progressbar" aria-valuenow="40"></div>'
                f'<small>{ar("Nothing leaves the device. You can read what is ready.", rtl)}</small>'
                f'<span class="act" role="button">{ar("Stop transcribing", rtl)}</span></div>']
    elif state in ("edit", "disabled"):
        text = "" if state == "disabled" else ar("The period does not depend on the mass.", rtl)
        dis = state == "disabled"
        save = (f'<span class="{classes("sv", dis and "dis")}" role="button"{" aria-disabled=" + chr(34) + "true" + chr(34) if dis else ""}>'
                f'{ar("Save", rtl)}</span>')
        rows = [passage(*PASSAGES[0], rtl),
                f'<div class="ed"><span class="who" style="font:600 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-transcript-speaker)">'
                f'{ar("Sam", rtl)} · {num("4:10", rtl)}</span><div class="fd" role="textbox" aria-multiline="true">{text}<i></i></div>'
                f'<div class="bt"><span class="cn" role="button">{ar("Cancel", rtl)}</span>{save}</div></div>',
                passage(*PASSAGES[2], rtl)]
    else:
        for i, p in enumerate(PASSAGES):
            mods = []
            if i == 1:
                if state == "playing":
                    mods.append("now")
                mods += [state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused"]
                if state == "rest":
                    mods.append("toggle")
            rows.append(passage(*p, rtl, *[m for m in mods if m], word=(i == 1 and state == "playing")))
    return (f'<div class="{classes("trn", f"p-{platform}")}" role="list" aria-label="{ar("Transcript", rtl)}">'
            f'{"".join(rows)}</div>')
