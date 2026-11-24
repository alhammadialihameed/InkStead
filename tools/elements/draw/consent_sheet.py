# SPDX-License-Identifier: GPL-3.0-or-later
"""Consent sheet: asks once before something leaves the device or starts for the first time, in plain points."""

from ._common import classes, esc

AR = {
    "Record while you write": "سجّل أثناء الكتابة",
    "Audio stays on this device.": "يبقى الصوت على هذا الجهاز.",
    "Each stroke links to the moment you wrote it.": "يرتبط كل خط باللحظة التي كتبته فيها.",
    "Let the people you record know first.": "أخبِر من تسجّل لهم أولًا.",
    "You can change this in Settings › Audio.": "يمكنك تغيير هذا من الإعدادات › الصوت.",
    "Not now": "ليس الآن",
    "Record": "تسجيل",
    "Send to your engine?": "إرسال إلى محرّكك؟",
    "This text goes to your engine. Nothing leaves the device unless you choose Send.":
        "يُرسل هذا النص إلى محرّكك. لا يغادر شيء الجهاز ما لم تختر إرسال.",
    "4 private items stay on this device and are left out.": "تبقى ٤ عناصر خاصة على هذا الجهاز ولا تُرسل.",
    "Your provider may charge for these tokens.": "قد يحاسبك مزوّدك على هذه الرموز.",
    "Show the text": "عرض النص",
    "Do it locally": "نفّذه محليًا",
    "Send": "إرسال",
    "Cancel": "إلغاء",
    "Inkstead quit unexpectedly": "أُغلق Inkstead فجأة",
    "A crash report helps fix it. It holds the app version, the device model and where the app stopped: no notes, no names.":
        "يساعد تقرير الأعطال في إصلاحه. يحوي إصدار التطبيق وطراز الجهاز وموضع التوقف: بلا ملاحظات ولا أسماء.",
    "View the report": "عرض التقرير",
    "Always send from now on": "أرسل دائمًا من الآن",
    "Turn on AI features?": "تشغيل ميزات الذكاء الاصطناعي؟",
    "It runs here, on this device.": "تعمل هنا، على هذا الجهاز.",
    "One download, over Wi-Fi.": "تنزيل واحد، عبر Wi-Fi.",
    "Off again any time in Settings.": "يمكن إيقافها في أي وقت من الإعدادات.",
    "Use my own server or key": "استخدام خادمي أو مفتاحي",
    "Turn on and download": "تشغيل وتنزيل",
    "Turn off AI features?": "إيقاف ميزات الذكاء الاصطناعي؟",
    "Summaries, Ask and smart notes go away.": "تختفي الملخصات واسأل والملاحظات الذكية.",
    "What they made stays in your notes.": "يبقى ما صنعته في ملاحظاتك.",
    "Also remove the model, to free space": "إزالة النموذج أيضًا لتوفير مساحة",
    "Turn off": "إيقاف",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# lock-shield, pen, mic, note and alert from design/icons; send, tablet, download, power and sparkle drawn here
# (missing from design/icons), 24 by 24, stroke 1.75.
ICON = {
    "lock-shield": ('<path d="M12 3.25l7 2.75v5.5c0 4.2-2.9 7.6-7 9.25-4.1-1.65-7-5.05-7-9.25V6z M9.5 12h5v4h-5z '
                    'M10.5 12v-1.25a1.5 1.5 0 0 1 3 0V12"/>'),
    "pen": '<path d="M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3"/>',
    "mic": ('<path d="M12 3.5a2.5 2.5 0 0 1 2.5 2.5v5.5a2.5 2.5 0 0 1-5 0V6A2.5 2.5 0 0 1 12 3.5z M6.5 11.5a5.5 5.5 0 0 0 11 0 '
            'M12 17v3.5"/>'),
    "note": '<path d="M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 12h6 M9 15h6 M9 18h3"/>',
    "alert": '<path d="M12 4l9 16H3z M12 10v4 M12 17h.01"/>',
    "send": '<path d="M7 17L17 7 M9 7h8v8"/>',
    "tablet": '<path d="M6 3.5h12v17H6z M11 17.5h2"/>',
    "download": '<path d="M12 4v11 M7.5 10.5L12 15l4.5-4.5 M5 19.5h14"/>',
    "power": '<path d="M12 4v7 M7.5 6.8a7 7 0 1 0 9 0"/>',
    "sparkle": '<path d="M12 4l1.8 5.2L19 11l-5.2 1.8L12 18l-1.8-5.2L5 11l5.2-1.8z"/>',
}


def icon(name: str) -> str:
    return f'<svg class="ic" viewBox="0 0 24 24" aria-hidden="true">{ICON[name]}</svg>'


CHECK = '<svg class="ck" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'

CSS = """
.cns-scrim{display:grid;align-items:end;justify-items:center;width:100%;min-height:300px;padding:28px 10px 0;border-radius:10px;
background:var(--c-scrim);overflow:hidden;transition:background .3s ease-out}
.cns-scrim.out{background:transparent}
.cns{display:grid;gap:14px;width:100%;max-width:var(--w);padding:var(--pad);border-radius:var(--r) var(--r) 0 0;
background:var(--e-consent-sheet-container);box-shadow:0 -8px 30px rgba(0,0,0,.18);transition:transform .3s cubic-bezier(.2,.9,.3,1)}
.cns-scrim.out .cns{transform:translateY(105%)}
.cns .gr{width:var(--gw);height:var(--gh);border-radius:999px;background:var(--e-consent-sheet-grabber);justify-self:center;margin-bottom:2px}
.cns .tt{margin:0;font:var(--tw) var(--tfs)/1.25 var(--ui);color:var(--e-consent-sheet-title);text-align:var(--talign)}
.cns .pts{list-style:none;margin:0;padding:0;display:grid;gap:12px}
.cns .pts li{display:flex;gap:12px;align-items:flex-start;font-size:calc(var(--fs,17px)*.94);line-height:1.4;color:var(--e-consent-sheet-text)}
.cns .ic{width:calc(var(--fs,17px)*1.35);height:calc(var(--fs,17px)*1.35);flex:none;fill:none;stroke:var(--e-consent-sheet-point-icon);
stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.cns .body{margin:0;font-size:calc(var(--fs,17px)*.94);line-height:1.4;color:var(--e-consent-sheet-text)}
.cns .lnk{font:600 calc(var(--fs,17px)*.94)/1.3 var(--ui);color:var(--e-consent-sheet-action);justify-self:start;min-height:32px;
display:inline-flex;align-items:center}
.cns .sm{margin:0;font-size:calc(var(--fs,17px)*.76);line-height:1.35;color:var(--e-consent-sheet-small)}
.cns .tick{display:flex;gap:12px;align-items:center;min-height:44px;font-size:calc(var(--fs,17px)*.94);color:var(--e-consent-sheet-text)}
.cns .box{width:22px;height:22px;flex:none;border-radius:var(--br);display:grid;place-items:center;
box-shadow:inset 0 0 0 1.75px var(--e-consent-sheet-tick-edge);transition:background .2s ease-out}
.cns .box .ck{width:16px;height:16px;fill:none;stroke:var(--e-consent-sheet-tick-check);stroke-width:2.6;stroke-linecap:round;
stroke-linejoin:round;opacity:0}
.cns .tick.on .box{background:var(--e-consent-sheet-tick-fill);box-shadow:none}
.cns .tick.on .box .ck{opacity:1}
.cns .acts{display:flex;flex-direction:var(--adir);flex-wrap:wrap;gap:8px;justify-content:var(--justify);margin-top:4px}
.cns .a{position:relative;display:inline-flex;align-items:center;justify-content:center;min-height:var(--ah);padding:0 var(--apx);
border-radius:999px;font:600 var(--afs)/1.2 var(--ui);color:var(--e-consent-sheet-action);cursor:pointer;text-align:center}
.cns .a.pri{background:var(--e-consent-sheet-primary-fill);color:var(--e-consent-sheet-primary-text)}
.cns .a.dgr{background:var(--e-consent-sheet-danger-fill);color:var(--e-consent-sheet-danger-text)}
.cns .a.hover::after,.cns .a.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:.1}
.cns .a.pressed::after{opacity:.18}
.cns .a.pressed{transform:scale(var(--press))}
.cns .a.focused{outline:2px solid var(--e-consent-sheet-focus);outline-offset:2px}
.cns .a.dis{background:var(--e-consent-sheet-disabled-fill);color:var(--e-consent-sheet-disabled-text);cursor:default}
/* iPad and iPhone: a sheet with 28 pt corners and the grabber; the title leads; one full-width capsule for the main action
   and the other actions as plain buttons under it (iOS 26). */
.cns.p-apple{--w:440px;--pad:8px 22px 22px;--r:28px;--gw:36px;--gh:5px;--tw:700;--tfs:calc(var(--fs,17px)*1.3);--talign:start;
--adir:column;--justify:stretch;--ah:50px;--apx:16px;--afs:var(--fs,17px);--press:.97;--br:6px}
.cns.p-apple .acts .pri,.cns.p-apple .acts .dgr{order:-1}
.cns.p-apple .acts .out{order:1}
.cns.p-apple .acts .a:not(.pri):not(.dgr){min-height:44px}
/* Material 3: ModalBottomSheet, 28 dp top corners, the 32 by 4 drag handle, headline small title, the buttons at the end
   (text buttons, then a filled button last). */
.cns.p-android{--w:460px;--pad:12px 24px 20px;--r:28px;--gw:32px;--gh:4px;--tw:400;--tfs:calc(var(--fs,17px)*1.4);--talign:start;
--adir:row;--justify:flex-end;--ah:40px;--apx:16px;--afs:calc(var(--fs,17px)*.82);--press:1;--br:2px}
/* HarmonyOS: bindSheet, 32 vp top corners, the drag bar, a centred bold title, two capsule buttons side by side. */
.cns.p-harmony{--w:440px;--pad:8px 16px 20px;--r:32px;--gw:32px;--gh:4px;--tw:700;--tfs:calc(var(--fs,17px)*1.18);--talign:center;
--adir:row;--justify:stretch;--ah:40px;--apx:12px;--afs:var(--fs,17px);--press:.95;--br:4px}
.cns.p-harmony .acts .a{flex:1 1 0;min-width:fit-content}
"""

# variant -> title, points [(icon, text)], body, link, (tick label, on), small print, actions [(label, kind)]
VARIANTS = {
    "record": ("Record while you write",
               [("lock-shield", "Audio stays on this device."), ("pen", "Each stroke links to the moment you wrote it."),
                ("mic", "Let the people you record know first.")],
               None, None, None, "You can change this in Settings › Audio.",
               [("Not now", "out"), ("Record", "pri")]),
    "engine": ("Send to your engine?",
               [("send", "This text goes to your engine. Nothing leaves the device unless you choose Send."),
                ("lock-shield", "4 private items stay on this device and are left out."),
                ("alert", "Your provider may charge for these tokens.")],
               None, "Show the text", None, None,
               [("Cancel", "out"), ("Do it locally", "other"), ("Send", "pri")]),
    "crash": ("Inkstead quit unexpectedly", [],
              "A crash report helps fix it. It holds the app version, the device model and where the app stopped: "
              "no notes, no names.", "View the report", ("Always send from now on", False), None,
              [("Not now", "out"), ("Send", "pri")]),
    "ai-on": ("Turn on AI features?",
              [("tablet", "It runs here, on this device."), ("download", "One download, over Wi-Fi."),
               ("power", "Off again any time in Settings.")],
              None, None, None, None,
              [("Use my own server or key", "other"), ("Turn on and download", "pri")]),
    "ai-off": ("Turn off AI features?",
               [("sparkle", "Summaries, Ask and smart notes go away."), ("note", "What they made stays in your notes.")],
               None, None, ("Also remove the model, to free space", True), None,
               [("Cancel", "out"), ("Turn off", "dgr")]),
}

VARIANT_STATES = [
    ("rest", "First recording notice"),
    ("v-engine", "Send to your engine?"),
    ("v-crash", "Crash report prompt"),
    ("v-ai-on", "Turn on AI features? (M12)"),
    ("ticked", "Turn off AI features? (M12)"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    variant = state[2:] if state.startswith("v-") else "ai-off" if state == "ticked" else "record"
    title, points, body, link, tick, small, actions = VARIANTS[variant]
    parts = [f'<div class="gr" aria-hidden="true"></div><p class="tt">{ar(title, rtl)}</p>']
    if points:
        parts.append('<ul class="pts">' + "".join(f"<li>{icon(i)}<span>{ar(t, rtl)}</span></li>" for i, t in points) + "</ul>")
    if body:
        parts.append(f'<p class="body">{ar(body, rtl)}</p>')
    if link:
        parts.append(f'<span class="lnk" role="button">{ar(link, rtl)}</span>')
    if tick:
        label, on = tick
        parts.append(f'<div class="{classes("tick", on and "on")}" role="checkbox" aria-checked="{str(on).lower()}" data-toggle="on">'
                     f'<span class="box">{CHECK}</span><span>{ar(label, rtl)}</span></div>')
    if small:
        parts.append(f'<p class="sm">{ar(small, rtl)}</p>')
    acts = []
    for label, kind in actions:
        main = kind in ("pri", "dgr") and variant == "record"
        cls = classes("a", kind, main and state == "hover" and "hover",
                      main and state == "pressed" and "pressed", main and state == "focused" and "focused",
                      main and state == "disabled" and "dis")
        extra = ' aria-disabled="true"' if main and state == "disabled" else ""
        press = " data-press" if kind in ("pri", "dgr") else ""
        acts.append(f'<span class="{cls}" role="button"{extra}{press}>{ar(label, rtl)}</span>')
    parts.append(f'<div class="acts">{"".join(acts)}</div>')
    toggle = "" if tick else ' data-toggle="out"'
    return (f'<div class="cns-scrim"{toggle}><div class="{classes("cns", f"p-{platform}")}" role="dialog" aria-modal="true" '
            f'aria-label="{ar(title, rtl)}">{"".join(parts)}</div></div>')
