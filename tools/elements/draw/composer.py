# SPDX-License-Identifier: GPL-3.0-or-later
"""Composer: the chat field whose microphone becomes Send, the hold-to-record row, and the quick-add bar."""

from ._common import classes, esc

AR = {
    "Ask about your notes": "اسأل عن ملاحظاتك",
    "What is g in lab 4?": "ما قيمة g في المختبر 4؟",
    "Dictate": "إملاء",
    "Send": "إرسال",
    "Record a voice note": "تسجيل ملاحظة صوتية",
    "Slide up to lock": "اسحب لأعلى للقفل",
    "Locked": "مقفل",
    "Lock": "قفل",
    "Cancel": "إلغاء",
    "0:07": "0:07",
    "Download a model to ask": "نزّل نموذجًا لتسأل",
    "Add to todo.txt": "أضف إلى todo.txt",
    "Add": "إضافة",
    "Message yourself": "اكتب لنفسك",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.cmp-wrap{position:relative;width:100%;max-width:380px;padding-top:4px}
.cmp{position:relative;display:flex;align-items:center;gap:6px;min-height:calc(var(--fs,17px)*2.6);padding:4px 4px 4px 14px;
background:var(--e-composer-field);box-shadow:inset 0 0 0 1px var(--e-composer-edge);font:400 var(--fs,17px)/1.3 var(--ui)}
[dir=rtl] .cmp{padding:4px 14px 4px 4px}
.cmp svg{fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round;width:55%;height:55%}
.cmp .ph,.cmp .vl{flex:1;min-width:0}
.cmp .ph{color:var(--e-composer-placeholder)}
.cmp .vl{color:var(--e-composer-value);display:none}
.cmp .bt{position:relative;flex:none;width:calc(var(--fs,17px)*2.1);height:calc(var(--fs,17px)*2.1);border-radius:999px;
display:grid;place-items:center;transition:opacity .12s ease-out,transform .12s ease-out}
.cmp .bt::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:0}
.cmp .mic{color:var(--e-composer-mic)}
.cmp .snd{display:none;background:var(--e-composer-send-fill);color:var(--e-composer-send-icon)}
.cmp.typed .ph,.cmp.typed .mic{display:none}
.cmp.typed .vl{display:block}.cmp.typed .snd{display:grid}
.cmp .bt.hover::after{opacity:.1}
.cmp .bt.pressed{transform:scale(.92)}
.cmp.focused{outline:2px solid var(--e-composer-focus);outline-offset:2px}
.cmp.dis{box-shadow:inset 0 0 0 1px var(--e-composer-disabled)}
.cmp.dis .ph,.cmp.dis .mic{color:var(--e-composer-disabled)}
.cmp .add{color:var(--e-composer-add)}
.cmp .addt{flex:none;padding:0 12px;font-weight:600;color:var(--e-composer-add)}
/* The hold-to-record row: it replaces the field while the microphone is held. */
.cmp .rec{display:flex;align-items:center;gap:10px;flex:1;min-width:0}
.cmp .rec .dot{width:10px;height:10px;border-radius:999px;background:var(--e-composer-record-dot);flex:none}
.cmp .rec .tm{color:var(--e-composer-time);font-variant-numeric:tabular-nums;font-weight:600}
.cmp .rec .hn{color:var(--e-composer-hint);font-size:calc(var(--fs,17px)*.82);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.cmp .rec .cn{color:var(--e-composer-cancel);font-weight:600;margin-inline-start:auto;padding:0 8px}
.cmp .big{flex:none;width:calc(var(--fs,17px)*3.3);height:calc(var(--fs,17px)*3.3);margin:calc(var(--fs,17px)*-.7) -2px;border-radius:999px;
display:grid;place-items:center;background:var(--e-composer-record-fill);color:var(--e-composer-record-icon);position:relative}
.cmp-lock{position:absolute;inset-inline-end:calc(var(--fs,17px)*.75);top:0;display:grid;justify-items:center;gap:2px;
padding:8px 6px;border-radius:999px;background:var(--e-composer-lock-fill);box-shadow:inset 0 0 0 1px var(--e-composer-lock-edge);
color:var(--e-composer-lock-icon)}
.cmp-lock svg{width:calc(var(--fs,17px)*1.15);height:calc(var(--fs,17px)*1.15);fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.cmp-lock.on{color:var(--e-composer-lock-on);box-shadow:inset 0 0 0 1.5px var(--e-composer-lock-on)}
.cmp-wrap.held{padding-top:calc(var(--fs,17px)*5.4)}
/* iOS: capsule field, the send button an accent circle with an up arrow, as in Messages. */
.cmp.p-apple{border-radius:calc(var(--fs,17px)*1.3)}
/* Material 3: 28 dp corners (extra large), a filled icon button for Send. */
.cmp.p-android{border-radius:28px}
.cmp.p-android .bt{width:calc(var(--fs,17px)*2.35);height:calc(var(--fs,17px)*2.35)}
/* HarmonyOS: capsule 40 vp field, round buttons. */
.cmp.p-harmony{border-radius:999px}
"""

MIC = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3.5a2.5 2.5 0 0 1 2.5 2.5v5.5a2.5 2.5 0 0 1-5 0V6'
       'A2.5 2.5 0 0 1 12 3.5z M6.5 11.5a5.5 5.5 0 0 0 11 0 M12 17v3.5"/></svg>')
UP = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 19V5.5M6.5 11L12 5.5 17.5 11"/></svg>'
PLANE = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4.5 12L19.5 5l-4 14-3.5-6z M12 13l7.5-8"/></svg>'
PLUS = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14 M5 12h14"/></svg>'
LOCK = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6.5 10.5h11v9h-11z M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5"/></svg>')
OPEN = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6.5 10.5h11v9h-11z M8.5 10.5V8a3.5 3.5 0 0 1 6.8-1.2"/></svg>')
CHEV_UP = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 14l5-5 5 5"/></svg>'

VARIANT_STATES = [
    ("empty", "Chat field, empty"),
    ("typed", "Chat field, with text"),
    ("recording", "Hold to record, with Lock"),
    ("locked", "Recording locked"),
    ("v-quick", "Quick-add bar"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = f"p-{platform}"
    send_icon = UP if platform == "apple" else PLANE
    if state == "v-quick":
        return (f'<div class="cmp-wrap"><div class="cmp {p}"><span class="bt add" aria-hidden="true">{PLUS}</span>'
                f'<span class="ph">{tr("Add to todo.txt", rtl)}</span>'
                f'<span class="addt" role="button">{tr("Add", rtl)}</span></div></div>')
    if state in ("recording", "locked"):
        locked = state == "locked"
        lock = (f'<span class="{classes("cmp-lock", locked and "on")}" role="button" aria-label="{tr("Lock", rtl)}">'
                f'{LOCK if locked else OPEN}{"" if locked else CHEV_UP}</span>')
        tail = (f'<span class="cn" role="button">{tr("Cancel", rtl)}</span>'
                f'<span class="bt snd" style="display:grid" role="button" aria-label="{tr("Send", rtl)}">{send_icon}</span>'
                if locked else
                f'<span class="hn">{tr("Slide up to lock", rtl)}</span>'
                f'<span class="big" aria-label="{tr("Record a voice note", rtl)}" data-press>{MIC}</span>')
        return (f'<div class="cmp-wrap held">{lock}<div class="cmp {p}"><span class="rec"><span class="dot"></span>'
                f'<span class="tm">{tr("0:07", rtl)}</span>{tail}</span></div></div>')
    typed = state in ("typed", "pressed")
    dis = state == "disabled"
    ph = tr("Download a model to ask", rtl) if dis else tr("Ask about your notes", rtl)
    cls = classes("cmp", p, typed and "typed", state == "focused" and "focused", dis and "dis")
    mic_cls = classes("bt", "mic", state == "hover" and "hover")
    snd_cls = classes("bt", "snd", state == "pressed" and "pressed")
    aria_dis = ' aria-disabled="true"' if dis else ""
    return (f'<div class="cmp-wrap"><div class="{cls}" data-toggle="typed">'
            f'<span class="ph" role="textbox" aria-placeholder="{ph}"{aria_dis}>{ph}</span>'
            f'<span class="vl">{tr("What is g in lab 4?", rtl)}</span>'
            f'<span class="{mic_cls}" role="button" aria-label="{tr("Dictate", rtl)}"{aria_dis}>{MIC}</span>'
            f'<span class="{snd_cls}" role="button" aria-label="{tr("Send", rtl)}" data-press>{send_icon}</span>'
            f'</div></div>')
