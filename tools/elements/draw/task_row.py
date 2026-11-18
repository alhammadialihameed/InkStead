# SPDX-License-Identifier: GPL-3.0-or-later
"""Task row: a task in Tasks, Today, todo.txt and a checklist, with its checkbox, text, date, priority and tags."""

from ._common import classes, esc

AR = {
    "Hand in the lab report": "تسليم تقرير المختبر",
    "Fri 21 Nov": "الجمعة ٢١ نوفمبر", "Tomorrow": "غدًا",
    "Overdue · yesterday": "متأخرة · أمس",
    "Done today": "أُنجزت اليوم",
    "Read as: Buy graph paper": "قُرئت: شراء ورق رسم بياني",
    "Physics lab, page 3": "مختبر الفيزياء، الصفحة ٣",
    "Shared by Sara · view only": "مشاركة من سارة · للعرض فقط",
    "Read chapter 4": "قراءة الفصل ٤",
    "Stopwatch": "ساعة إيقاف", "Spare batteries": "بطاريات احتياطية", "Lab goggles": "نظارات المختبر",
    "Line 3": "السطر ٣",
    "Drag to reorder": "اسحب لإعادة الترتيب",
}
INK = {False: "Buy graph paper", True: "شراء ورق رسم بياني"}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


I = 'viewBox="0 0 24 24" aria-hidden="true"'
CHECK = f'<svg {I}><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'
ALERT = f'<svg {I}><path d="M12 4l9 16H3z M12 10v4 M12 17h.01"/></svg>'
# Drawn here (not in design/icons): calendar, flag, drag handle.
CAL = f'<svg {I}><path d="M4.5 6h15v13.5h-15z M4.5 10h15 M8.5 3.5v4 M15.5 3.5v4"/></svg>'
FLAG = f'<svg {I}><path d="M6 20.5v-16 M6 4.5h11l-2.5 4 2.5 4H6"/></svg>'
GRIP = (f'<svg {I}><path d="M9 6h.01 M15 6h.01 M9 12h.01 M15 12h.01 M9 18h.01 M15 18h.01" stroke-width="3"/></svg>')

CSS = """
.tr{width:100%;max-width:440px;display:grid}
.tr svg{fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.tr-row{position:relative;display:flex;align-items:flex-start;gap:12px;padding:10px 4px 10px 6px;min-height:var(--rh)}
.tr-row+.tr-row{box-shadow:inset 0 1px 0 var(--e-task-row-divider)}
.tr-row::after{content:"";position:absolute;inset:0;border-radius:10px;background:var(--e-task-row-title);opacity:0;transition:opacity .12s;pointer-events:none}
.tr-row.hover::after{opacity:.05}.tr-row.pressed::after{opacity:.09}
.tr-box{position:relative;flex:none;width:22px;height:22px;margin-top:1px;border-radius:var(--br);display:grid;place-items:center;
box-shadow:inset 0 0 0 1.5px var(--e-task-row-box-edge);color:var(--e-task-row-check);cursor:pointer;transition:background .2s}
.tr-box::before{content:"";position:absolute;inset:-11px}
.tr-box svg{width:16px;height:16px;stroke-width:2.6;opacity:0;transform:scale(.6);transition:opacity .15s,transform .2s var(--spring)}
.tr-row.done .tr-box{background:var(--e-task-row-box-on);box-shadow:none}
.tr-row.done .tr-box svg{opacity:1;transform:none}
.tr-box.focused{outline:2px solid var(--e-task-row-focus);outline-offset:2px}
.tr-tx{flex:1;min-width:0;display:grid;gap:4px}
.tr-t{font:400 var(--fs,17px)/1.3 var(--ui);color:var(--e-task-row-title);text-decoration-color:var(--e-task-row-title-done)}
.tr-row.done .tr-t{color:var(--e-task-row-title-done);text-decoration-line:line-through}
.tr-meta{display:flex;flex-wrap:wrap;align-items:center;gap:2px 12px;font:400 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-task-row-meta)}
.tr-meta span{display:inline-flex;align-items:center;gap:4px}
.tr-meta svg{width:1.15em;height:1.15em}
.tr-meta .od{color:var(--e-task-row-overdue);font-weight:600}
.tr-meta .pr{color:var(--e-task-row-priority);font-weight:600}
.tr-meta .tg{color:var(--e-task-row-tag);font-weight:500;direction:ltr;unicode-bidi:isolate}
.tr-ink{justify-self:start;padding:2px 10px;border-radius:6px;background:var(--e-task-row-ink-paper);
font:400 calc(var(--fs,17px)*1.2)/1.3 "Bradley Hand","Segoe Print","Noto Sans Arabic",cursive;color:var(--e-task-row-ink)}
.tr-read{font:400 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-task-row-meta)}
.tr-line{display:flex;gap:10px;align-items:flex-start;padding:8px 10px;border-radius:8px;background:var(--e-task-row-line-fill);direction:ltr;text-align:left;
font:500 calc(var(--fs,17px)*.76)/1.45 var(--mono);color:var(--e-task-row-title);word-break:break-word}
.tr-line .n{flex:none;color:var(--e-task-row-meta)}
.tr-line .pj{color:var(--e-task-row-tag)}
.tr-grip{flex:none;width:28px;height:28px;margin-top:-3px;display:grid;place-items:center;color:var(--e-task-row-handle);cursor:grab}
.tr-grip svg{width:22px;height:22px}
.tr-row.sub{padding-inline-start:40px}
.tr-row.dis .tr-box{box-shadow:inset 0 0 0 1.5px var(--e-task-row-disabled);cursor:default}
.tr-row.dis .tr-t,.tr-row.dis .tr-meta,.tr-row.dis .tr-meta span{color:var(--e-task-row-disabled)}
/* iPad and iPhone: a round checkmark circle is the system's Reminders look, but tasks keep our square box (InkCheckboxStyle,
   #236) with 6 pt corners; rows 44 pt; the done check springs in. */
.tr.p-apple{--br:6px;--rh:44px}
/* Material 3: the Checkbox's 2 dp corners and 18 dp box inside a 48 dp target; ripple on the row. */
.tr.p-android{--br:2px;--rh:48px}.tr.p-android .tr-box{width:18px;height:18px;margin:2px}
/* HarmonyOS: the HDS Checkbox is round (CheckBoxShape.CIRCLE); rows 48 vp. */
.tr.p-harmony{--br:999px;--rh:48px}
"""


def _box(rtl, done=False, focused=False, dis=False):
    aria = f'role="checkbox" aria-checked="{str(done).lower()}"' + (' aria-disabled="true"' if dis else "")
    return f'<span class="{classes("tr-box", focused and "focused")}" {aria} data-press>{CHECK}</span>'


def _row(inner, cls="", toggle=False, box=""):
    data = ' data-toggle="done"' if toggle else ""
    return f'<div class="{classes("tr-row", cls)}"{data}>{box}<span class="tr-tx">{inner}</span></div>'


def _typed(rtl, cls="", focused=False, toggle=False, overdue=False):
    done = "done" in cls
    dis = "dis" in cls
    if overdue:
        when = f'<span class="od">{ALERT}{ar("Overdue · yesterday", rtl)}</span>'
    elif done:
        when = f'<span>{ar("Done today", rtl)}</span>'
    else:
        when = f'<span>{CAL}{ar("Fri 21 Nov", rtl)}</span>'
    meta = (f'{when}<span class="pr">{FLAG}A</span><span class="tg">+physics</span><span class="tg">@lab</span>')
    if dis:
        meta = f'<span>{ar("Shared by Sara · view only", rtl)}</span>'
    inner = f'<span class="tr-t">{ar("Hand in the lab report", rtl)}</span><span class="tr-meta">{meta}</span>'
    return _row(inner, cls, toggle, _box(rtl, done, focused, dis))


def _hand(rtl):
    inner = (f'<span class="tr-ink">{esc(INK[rtl])}</span><span class="tr-read">{ar("Read as: Buy graph paper", rtl)}</span>'
             f'<span class="tr-meta"><span>{CAL}{ar("Tomorrow", rtl)}</span><span>{ar("Physics lab, page 3", rtl)}</span></span>')
    return _row(inner, box=_box(rtl))


def _todo(rtl):
    line = ('<span class="n">3</span><span>(A) 2026-11-17 Call the lab about goggles <span class="pj">+chem</span> '
            '<span class="pj">@phone</span> due:2026-11-20</span>')
    inner = f'<span class="tr-line">{line}</span>'
    return _row(inner, box=_box(rtl))


def _check_row(rtl, text, sub=False):
    grip = f'<span class="tr-grip" role="button" aria-label="{ar("Drag to reorder", rtl)}">{GRIP}</span>'
    return (f'<div class="{classes("tr-row", sub and "sub")}">{_box(rtl)}<span class="tr-tx">'
            f'<span class="tr-t">{ar(text, rtl)}</span></span>{grip}</div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = f"p-{platform}"
    if state == "hand":
        rows = _hand(rtl)
    elif state == "todotxt":
        rows = _todo(rtl)
    elif state == "overdue":
        rows = _typed(rtl, overdue=True)
    elif state == "checklist":
        rows = _check_row(rtl, "Stopwatch") + _check_row(rtl, "Spare batteries", sub=True) + _check_row(rtl, "Lab goggles")
    else:
        cls = {"done": "done", "hover": "hover", "pressed": "pressed", "disabled": "dis"}.get(state, "")
        rows = _typed(rtl, cls, focused=state == "focused", toggle=state == "rest")
    return f'<div class="{classes("tr", p)}" role="list">{rows}</div>'
