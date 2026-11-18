# SPDX-License-Identifier: GPL-3.0-or-later
"""Banner: a message inside a screen, under the title bar, that stays until it is read or resolved."""

from ._common import classes, esc

AR = {
    "Couldn’t open “Lab 4.pdf”.": "تعذّر فتح “Lab 4.pdf”.",
    "The file is damaged. Restore yesterday’s version or import it again.":
        "الملف تالف. استعد نسخة الأمس أو استورده من جديد.",
    "Restore": "استعادة",
    "Storage is almost full.": "التخزين ممتلئ تقريبًا.",
    "200 MB left on this iPad.": "بقي ٢٠٠ ميغابايت على هذا الآيباد.",
    "Manage": "إدارة",
    "Imported 42 notebooks.": "تم استيراد ٤٢ دفترًا.",
    "3 files were skipped.": "تم تخطي ٣ ملفات.",
    "See report": "عرض التقرير",
    "Pick up where you left off.": "تابع من حيث توقفت.",
    "“Physics” on your iPhone, a minute ago.": "“الفيزياء” على الآيفون، قبل دقيقة.",
    "Open": "فتح",
    "Sara’s iPad wants to join.": "آيباد سارة يطلب الانضمام.",
    "Check that it shows 482 913.": "تأكد من أنه يعرض 482 913.",
    "Decline": "رفض",
    "Let in": "سماح",
    "This library is read-only.": "هذه المكتبة للقراءة فقط.",
    "You can read and export. Changes can’t be saved here.": "يمكنك القراءة والتصدير. لا يمكن حفظ التغييرات هنا.",
    "Close": "إغلاق",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.bn-wrap{width:100%;max-width:540px}
.bn{position:relative;display:grid;grid-template-columns:auto 1fr;align-items:start;gap:12px;padding:var(--pad);border-radius:var(--r);
background:var(--bn-fill);box-shadow:inset 0 0 0 1px var(--e-banner-edge);font-size:var(--fs,15px);line-height:1.35;
color:var(--e-banner-message);transition:transform .2s ease-out,opacity .2s ease-out}
.bn-wrap.out .bn{transform:translateY(-14px);opacity:0}
.bn.danger{--bn-fill:var(--e-banner-danger-container)}.bn.warning{--bn-fill:var(--e-banner-warning-container)}
.bn.success{--bn-fill:var(--e-banner-success-container)}.bn.quiet{--bn-fill:var(--e-banner-quiet-container)}
.bn .ic{width:calc(var(--fs,15px)*1.47);height:calc(var(--fs,15px)*1.47);fill:none;stroke:currentColor;
stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.bn.danger .ic{color:var(--e-banner-danger-icon)}.bn.warning .ic{color:var(--e-banner-warning-icon)}
.bn.success .ic{color:var(--e-banner-success-icon)}.bn.quiet .ic{color:var(--e-banner-quiet-icon)}
.bn .body{display:flex;flex-wrap:wrap;align-items:center;gap:4px 12px;min-width:0}
.bn .tx{flex:1 1 calc(var(--fs,15px)*12);min-width:0}
.bn.has-x{padding-inline-end:44px}
.bn .tt{font-weight:600;color:var(--e-banner-title)}
.bn .acts{display:flex;flex-wrap:wrap;gap:4px;align-items:center;margin-inline-start:auto}
.bn .ac{position:relative;display:inline-flex;align-items:center;min-height:36px;padding:0 10px;border-radius:999px;
font-weight:600;white-space:nowrap;cursor:pointer;color:var(--e-banner-action)}
.bn .ac::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:0}
.bn.quiet .ac{color:var(--e-banner-quiet-action)}
.bn .ac.hover::after{opacity:.08}.bn .ac.pressed::after{opacity:.14}
.bn .ac.focused{outline:2px solid var(--e-banner-focus);outline-offset:2px}
.bn .ac.dis{color:var(--e-banner-action-disabled);cursor:default}
.bn .x{position:absolute;top:6px;inset-inline-end:6px;display:grid;place-items:center;width:36px;height:36px;border-radius:999px;
color:var(--e-banner-close);cursor:pointer}
.bn .x svg{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round}
/* iPad and iPhone: an inset card under the title bar, 16 pt corners; the action is underlined text at the trailing end. */
.bn.p-apple{--pad:12px 16px;--r:16px}
.bn.p-apple:not(.quiet) .ac{text-decoration:underline;text-underline-offset:3px}
.bn.p-apple .ac.pressed{transform:scale(.97)}
/* Material 3: the banner pattern, 12 dp corners, 14 sp text; text buttons in a row at the trailing end under the text. */
.bn.p-android{--pad:14px 12px 8px 16px;--r:12px;font-size:calc(var(--fs,15px)*.94)}
.bn.p-android .acts{flex-basis:100%;justify-content:flex-end;margin-inline-start:0}
.bn.p-android .ac{min-height:40px;padding:0 12px;font-weight:500}
/* HarmonyOS: an inset card, 16 vp corners, 14 fp text; text buttons at the trailing end. */
.bn.p-harmony{--pad:12px 12px 12px 16px;--r:16px;font-size:calc(var(--fs,15px)*.94)}
.bn.p-harmony:not(.quiet) .ac{text-decoration:underline;text-underline-offset:3px}
.bn.p-harmony .ac{font-weight:500}
"""

ICONS = {
    # alert-circle is not in design/icons yet: drawn here, 24 by 24, stroke 1.75.
    "danger": '<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5v5.5M12 16.4h.01"/>',
    "warning": '<path d="M12 4l9 16H3z M12 10v4 M12 17h.01"/>',
    "success": '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
    "notebook": '<path d="M6 3.5h11.5a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1H6z M9 3.5v17 M12 8h3.5"/>',
    # person is not in design/icons yet: drawn here as in the Tag chip.
    "person": '<circle cx="12" cy="8.5" r="3.5"/><path d="M5 19.5c1.2-3.6 3.8-5.5 7-5.5s5.8 1.9 7 5.5"/>',
    "lock": '<path d="M6.5 10.5h11v9h-11z M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5"/>',
}
CLOSE = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12 M18 6L6 18"/></svg>'

# variant -> (container class, icon, title, message, actions, close)
CONTENT = {
    "danger": ("danger", "danger", "Couldn’t open “Lab 4.pdf”.",
               "The file is damaged. Restore yesterday’s version or import it again.", ["Restore"], True),
    "warning": ("warning", "warning", "Storage is almost full.", "200 MB left on this iPad.", ["Manage"], True),
    "success": ("success", "success", "Imported 42 notebooks.", "3 files were skipped.", ["See report"], True),
    "quiet": ("quiet", "notebook", "Pick up where you left off.", "“Physics” on your iPhone, a minute ago.", ["Open"], True),
    "join": ("quiet", "person", "Sara’s iPad wants to join.", "Check that it shows 482 913.", ["Decline", "Let in"], False),
    "stays": ("quiet", "lock", "This library is read-only.", "You can read and export. Changes can’t be saved here.", [], False),
}

VARIANT_STATES = [
    ("danger", "Danger"), ("warning", "Warning"), ("success", "Success"),
    ("quiet", "Quiet: handoff"), ("join", "Quiet: join request"), ("stays", "A banner that stays"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    variant = {"hover": "danger", "pressed": "danger", "focused": "danger", "disabled": "join"}.get(state, state)
    kind, icon, title, message, actions, close = CONTENT[variant]
    role = "alert" if kind == "danger" else "status"
    acts = []
    for i, a in enumerate(actions):
        last = i == len(actions) - 1
        cls = classes("ac", last and state == "hover" and "hover", last and state == "pressed" and "pressed",
                      last and state == "focused" and "focused", last and state == "disabled" and "dis")
        dis = ' aria-disabled="true"' if "dis" in cls.split() else ""
        press = " data-press" if last else ""
        acts.append(f'<span class="{cls}" role="button"{dis}{press}>{ar(a, rtl)}</span>')
    acts_html = f'<div class="acts">{"".join(acts)}</div>' if acts else ""
    x = (f'<span class="x" role="button" aria-label="{ar("Close", rtl)}">{CLOSE}</span>' if close else "")
    return (f'<div class="bn-wrap" data-toggle="out"><div class="{classes("bn", kind, f"p-{platform}", close and "has-x")}" role="{role}">'
            f'<svg class="ic" viewBox="0 0 24 24" aria-hidden="true">{ICONS[icon]}</svg>'
            f'<div class="body"><div class="tx"><span class="tt">{ar(title, rtl)}</span> {ar(message, rtl)}</div>{acts_html}</div>'
            f'{x}</div></div>')
