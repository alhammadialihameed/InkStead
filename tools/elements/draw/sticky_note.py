# SPDX-License-Identifier: GPL-3.0-or-later
"""Sticky note: a paper note on the page that holds text, handwriting and a picture, and folds away."""

from ._common import classes, esc

AR = {
    "Measure L three times": "قِس L ثلاث مرات",
    "then take the mean.": "ثم خذ المتوسط.",
    "Fold": "طيّ",
    "Open": "فتح",
    "Sticky note": "ملاحظة لاصقة",
    "Answer from Ask": "إجابة من «اسأل»",
    "T grows with the square root of L, so 4 times longer gives 2 times the period.":
        "يزداد T مع الجذر التربيعي لـ L، فطول أكبر ٤ مرات يعطي زمنًا أطول مرتين.",
    "Yellow": "أصفر", "Green": "أخضر", "Pink": "وردي", "Blue": "أزرق",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


FOLD = '<svg class="sn-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 15l6-6 6 6"/></svg>'
OPEN = '<svg class="sn-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 9l6 6 6-6"/></svg>'

CSS = """
.sn-stage{position:relative;display:flex;flex-wrap:wrap;gap:22px;align-items:flex-start;width:100%;max-width:420px;padding:18px;
border-radius:12px;background:var(--c-page);box-shadow:inset 0 0 0 1px var(--c-outline);font-family:var(--ui)}
.sn{position:relative;width:calc(var(--pg,17px)*11);min-height:calc(var(--pg,17px)*11);padding:12px 12px 10px;border-radius:var(--r,3px);
background:var(--paper,var(--e-sticky-note-paper-yellow));color:var(--e-sticky-note-text);
box-shadow:0 1px 2px rgba(0,0,0,.14),0 6px 14px rgba(0,0,0,.12);transform:rotate(-1.2deg);display:grid;gap:6px;align-content:start;
transition:transform .3s var(--spring),min-height .3s var(--spring),width .3s var(--spring)}
.sn .tx{font:400 calc(var(--pg,17px)*.9)/1.35 "Literata",Georgia,serif;padding-inline-end:26px}
.sn .lbl{font:600 calc(var(--pg,17px)*.66)/1.2 var(--ui);letter-spacing:.02em}
.sn svg.hw{width:100%;height:34px}
.sn svg.hw path{fill:none;stroke:var(--c-ink-blue);stroke-width:1.6;stroke-linecap:round;stroke-linejoin:round}
.sn .pic{height:40px;border-radius:2px;background:linear-gradient(135deg,var(--c-ink-light-blue),var(--c-ink-green))}
.sn-fold{position:absolute;top:6px;inset-inline-end:6px;width:var(--fb,28px);height:var(--fb,28px);border-radius:999px;display:grid;place-items:center;
color:var(--e-sticky-note-fold);cursor:pointer}
.sn-fold.pressed{background:rgba(0,0,0,.08)}
.sn-i{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.sn.folded{width:calc(var(--pg,17px)*7);min-height:0;padding:8px 34px 8px 10px;transform:rotate(1deg)}
.sn.folded .more{display:none}
.sn.folded .tx{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;padding:0}
.sn.folded::after{content:"";position:absolute;bottom:0;inset-inline-end:0;width:12px;height:12px;
background:linear-gradient(135deg,rgba(0,0,0,.18) 50%,transparent 50%);border-start-start-radius:2px}
[dir=rtl] .sn.folded::after{background:linear-gradient(225deg,rgba(0,0,0,.18) 50%,transparent 50%)}
.sn.sel{outline:1.5px solid var(--e-sticky-note-handle);outline-offset:4px;box-shadow:0 0 0 7.5px var(--e-sticky-note-handle-ring),0 6px 14px rgba(0,0,0,.12)}
.sn.sel .h{position:absolute;width:10px;height:10px;border-radius:999px;background:var(--e-sticky-note-handle);
box-shadow:0 0 0 2px var(--e-sticky-note-handle-ring)}
.sn .h{display:none}.sn.sel .h{display:block}
.sn .h.a{top:-9px;inset-inline-start:-9px}.sn .h.b{top:-9px;inset-inline-end:-9px}
.sn .h.c{bottom:-9px;inset-inline-start:-9px}.sn .h.d{bottom:-9px;inset-inline-end:-9px}
.sn.focused{outline:2px solid var(--e-sticky-note-focus);outline-offset:4px;box-shadow:0 0 0 8px var(--e-sticky-note-handle-ring),0 6px 14px rgba(0,0,0,.12)}
.sn.dis .sn-fold{display:none}
.sn.green{--paper:var(--e-sticky-note-paper-green)}.sn.pink{--paper:var(--e-sticky-note-paper-pink)}
.sn.blue{--paper:var(--e-sticky-note-paper-blue)}
.sn-colors{display:flex;flex-wrap:wrap;gap:14px}
.sn-colors .sn{width:auto;min-height:0;padding:8px 10px;transform:none;font:600 calc(var(--fs,17px)*.76)/1.2 var(--ui)}
/* iPad and iPhone: 3 pt paper corners, fold button 28 pt in a 44 pt target. Android: 4 dp corners, a 40 dp icon
   button in a 48 dp target. HarmonyOS: 4 vp corners, a 32 vp icon button in a 48 vp target. */
.sn.p-apple{--r:3px;--fb:28px}.sn.p-android{--r:4px;--fb:34px}.sn.p-harmony{--r:4px;--fb:32px}
"""

HW = ('<svg class="hw more" viewBox="0 0 160 34" preserveAspectRatio="none" aria-hidden="true">'
      '<path d="M2 14c8-8 14 4 22-2s10 6 18 0 12-4 18 2 10-6 18-2 12 4 20-1"/><path d="M2 30c10-6 18 3 28-1s14 2 24-1"/></svg>')


def note(platform: str, rtl: bool, cls: str, toggle: bool = False) -> str:
    folded = "folded" in cls.split()
    dis = "dis" in cls.split()
    btn_cls = classes("sn-fold", "pressed" in cls.split() and "pressed")
    btn_label = ar("Open" if folded else "Fold", rtl)
    btn = (f'<span class="{btn_cls}" role="button" aria-label="{btn_label}"{" data-press" if toggle else ""}>'
           f'{OPEN if folded else FOLD}</span>')
    t = ' data-toggle="folded"' if toggle else ""
    aria = f'role="group" aria-label="{ar("Sticky note", rtl)}"' + (' aria-disabled="true"' if dis else "")
    body = (f'<span class="tx">{ar("Measure L three times", rtl)}<span class="more"> {ar("then take the mean.", rtl)}</span></span>'
            f'{HW}<span class="pic more"></span>')
    handles = '<span class="h a"></span><span class="h b"></span><span class="h c"></span><span class="h d"></span>'
    return f'<div class="{cls} p-{platform}" {aria}{t}>{body}{btn}{handles}</div>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "colors":
        chips = "".join(f'<span class="sn {c} p-{platform}">{ar(n, rtl)}</span>' for c, n in
                        (("", "Yellow"), ("green", "Green"), ("pink", "Pink"), ("blue", "Blue")))
        return f'<div class="sn-stage"><div class="sn-colors">{chips}</div></div>'
    if state == "answer":
        txt = ar("T grows with the square root of L, so 4 times longer gives 2 times the period.", rtl)
        return (f'<div class="sn-stage"><div class="sn blue p-{platform}" role="group" aria-label="{ar("Sticky note", rtl)}">'
                f'<span class="lbl">{ar("Answer from Ask", rtl)}</span><span class="tx">{txt}</span>'
                f'<span class="sn-fold" role="button" aria-label="{ar("Fold", rtl)}">{FOLD}</span></div></div>')
    cls = classes("sn", state == "folded" and "folded", state == "selected" and "sel", state == "focused" and "focused",
                  state == "disabled" and "dis", state == "pressed" and "pressed")
    return f'<div class="sn-stage">{note(platform, rtl, cls, toggle=state in ("open", "folded"))}</div>'


VARIANT_STATES = [("open", "Open: text, handwriting and a picture"), ("folded", "Folded to its first line"),
                  ("colors", "Paper colors"), ("answer", "With an answer in it")]
