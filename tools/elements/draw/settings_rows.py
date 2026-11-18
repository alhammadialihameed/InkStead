# SPDX-License-Identifier: GPL-3.0-or-later
"""Settings rows: a group of settings with its header, values, switches, a choice list and Restore defaults."""

from ._common import classes, esc

AR = {
    "Privacy": "الخصوصية",
    "This device only": "هذا الجهاز فقط",
    "Follows you": "يتبعك",
    "App lock": "قفل التطبيق",
    "Lock after": "القفل بعد",
    "Immediately": "فورًا",
    "After 1 minute": "بعد دقيقة",
    "After 5 minutes": "بعد 5 دقائق",
    "Turn on App lock first": "شغّل قفل التطبيق أولًا",
    "Crash reports": "تقارير الأعطال",
    "Ask each time": "السؤال كل مرة",
    "Restore Privacy defaults": "استعادة الإعدادات الافتراضية للخصوصية",
    "General": "عام",
    "Language": "اللغة",
    "English": "الإنجليزية",
    "Open at startup": "الفتح عند البدء",
    "Last note": "آخر ملاحظة",
    "Show tips": "إظهار النصائح",
    "Monthly or yearly": "شهري أو سنوي",
    "Monthly": "شهري",
    "Yearly": "سنوي",
    "Price from the store": "السعر من المتجر",
    "Changes at the next renewal.": "يتغير عند التجديد التالي.",
    "Audio and AI": "الصوت والذكاء الاصطناعي",
    "AI features": "ميزات الذكاء الاصطناعي",
    "Off by default. Recognition of handwriting, text and speech keeps working.":
        "متوقفة افتراضيًا. يبقى التعرف على الكتابة اليدوية والنص والكلام يعمل.",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.st{width:100%;max-width:420px;display:grid;gap:6px;font-family:var(--ui)}
.st svg{fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.st-h{display:flex;align-items:baseline;gap:8px;padding:8px 16px 2px;font:600 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-settings-rows-header)}
.st-h .nm{flex:1;min-width:0}
.st-h .wh{display:inline-flex;align-items:center;gap:4px;font-weight:500;color:var(--e-settings-rows-where);text-transform:none;letter-spacing:0}
.st-h .wh svg{width:calc(var(--fs,17px)*.94);height:calc(var(--fs,17px)*.94)}
.st-g{display:grid;background:var(--e-settings-rows-group);overflow:hidden}
.st-f{padding:0 16px 6px;font-size:calc(var(--fs,17px)*.76);line-height:1.35;color:var(--e-settings-rows-hint)}
.sr{position:relative;display:flex;align-items:center;gap:12px;min-height:44px;padding:6px 16px;cursor:pointer;
font-size:var(--fs,17px);line-height:1.3;color:var(--e-settings-rows-title);transition:background .12s ease-out}
.sr + .sr::before{content:"";position:absolute;top:0;inset-inline:var(--div,16px) 0;height:1px;background:var(--e-settings-rows-divider)}
.sr .tl{width:calc(var(--fs,17px)*1.7);height:calc(var(--fs,17px)*1.7);flex:none;display:grid;place-items:center;
background:var(--e-settings-rows-tile);color:var(--e-settings-rows-tile-symbol)}
.sr .tl svg{width:66%;height:66%;stroke-width:2}
.sr .tx{flex:1;min-width:0}
.sr .tx small{display:block;font-size:calc(var(--fs,17px)*.76);line-height:1.35;color:var(--e-settings-rows-hint)}
.sr .vl{color:var(--e-settings-rows-value);text-align:end;min-width:0}
.sr .ch{width:calc(var(--fs,17px)*.94);height:calc(var(--fs,17px)*.94);color:var(--e-settings-rows-chevron)}
[dir=rtl] .sr .ch{transform:scaleX(-1)}
.sr .ck{width:calc(var(--fs,17px)*1.2);height:calc(var(--fs,17px)*1.2);color:var(--e-settings-rows-check);stroke-width:2.4;visibility:hidden}
.sr.sel .ck{visibility:visible}
.sr .rd{display:none;width:20px;height:20px;border-radius:50%;flex:none;box-shadow:inset 0 0 0 2px var(--e-settings-rows-radio)}
.sr.sel .rd{box-shadow:inset 0 0 0 2px var(--e-settings-rows-check),inset 0 0 0 5px var(--e-settings-rows-group),inset 0 0 0 10px var(--e-settings-rows-check)}
.sr.act{color:var(--e-settings-rows-action);font-weight:500}
.sr.hover,.sr.pressed{background:var(--e-settings-rows-pressed)}
.sr.hover::before,.sr.hover + .sr::before,.sr.pressed::before,.sr.pressed + .sr::before{display:none}
.sr.focused{outline:2px solid var(--e-settings-rows-focus);outline-offset:-4px;border-radius:inherit}
.sr.dis{color:var(--e-settings-rows-disabled);cursor:default}
.sr.dis .vl,.sr.dis .ch,.sr.dis .tx small{color:var(--e-settings-rows-disabled)}
.sr.dis .tl{background:var(--e-settings-rows-disabled);color:var(--e-settings-rows-group)}
/* The switch at the trailing end: the Switch element, drawn here in this element's own tokens. */
.st .sw{position:relative;flex:none;width:var(--w);height:var(--h);border-radius:999px;background:var(--e-settings-rows-switch-off);
box-shadow:inset 0 0 0 1.5px var(--e-settings-rows-switch-edge);transition:background .3s var(--spring)}
.st .sw i{position:absolute;top:50%;inset-inline-start:var(--p);width:var(--k);height:var(--k);border-radius:50%;transform:translateY(-50%);
background:var(--e-settings-rows-switch-edge);transition:inset-inline-start .3s var(--spring),background .3s var(--spring)}
.st .sw.on{background:var(--e-settings-rows-switch-on);box-shadow:none}
.st .sw.on i{inset-inline-start:calc(var(--w) - var(--ko,var(--k)) - var(--p2,var(--p)));width:var(--ko,var(--k));height:var(--ko,var(--k));
background:var(--e-settings-rows-switch-knob)}
.st .sw.dis{box-shadow:inset 0 0 0 1.5px var(--e-settings-rows-disabled)}.st .sw.dis i{background:var(--e-settings-rows-disabled)}
/* iPad and iPhone: an inset grouped list, 12 pt corners, 29 pt icon tiles with 7 pt corners, check at the end of the chosen row. */
.st.p-apple .st-g{border-radius:12px}
.st.p-apple .st-h .nm{text-transform:uppercase;letter-spacing:.03em}
.st.p-apple .tl{border-radius:7px}
.st.p-apple .sr{--div:calc(28px + var(--fs,17px)*1.7)}
.st.p-apple .sr.ntl{--div:16px}
.st.p-apple .sw{--w:51px;--h:31px;--k:27px;--p:2px}
.st.p-apple .sw i{box-shadow:0 2px 4px rgba(0,0,0,.18)}
/* Material 3 Expressive: rows as their own rounded containers with 2 dp gaps, 20 dp outer corners; round icon containers;
   a leading radio button in a choice list; 56 dp rows; no chevrons: the value is the trailing text. */
.st.p-android .st-g{background:none;gap:2px}
.st.p-android .sr{background:var(--e-settings-rows-group);border-radius:4px;min-height:56px;gap:16px}
.st.p-android .sr:first-child{border-top-left-radius:20px;border-top-right-radius:20px}
.st.p-android .sr:last-child{border-bottom-left-radius:20px;border-bottom-right-radius:20px}
.st.p-android .sr + .sr::before{display:none}
.st.p-android .sr.hover,.st.p-android .sr.pressed{background:var(--e-settings-rows-pressed)}
.st.p-android .tl{border-radius:50%}
.st.p-android .ch{display:none}
.st.p-android .ck{display:none}.st.p-android .rd{display:block;order:-1}
.st.p-android .sw{--w:52px;--h:32px;--k:16px;--ko:24px;--p:8px;--p2:4px;box-shadow:inset 0 0 0 2px var(--e-settings-rows-switch-edge)}
.st.p-android .sw.on{box-shadow:none}
/* HarmonyOS: a card list with 20 vp corners, 56 vp rows, squircle icons, a radio at the end of a choice row. */
.st.p-harmony .st-g{border-radius:20px;padding:4px 0}
.st.p-harmony .sr{min-height:56px;--div:calc(28px + var(--fs,17px)*1.7)}
.st.p-harmony .sr.ntl{--div:16px}
.st.p-harmony .tl{border-radius:9px}
.st.p-harmony .ck{display:none}.st.p-harmony .rd{display:block}
.st.p-harmony .sw{--w:40px;--h:24px;--k:20px;--p:2px}
"""

I = {
    "lock": '<path d="M6.5 10.5h11v9h-11z M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5"/>',
    "alert": '<path d="M12 4l9 16H3z M12 10v4 M12 17h.01"/>',
    "folder": '<path d="M3.5 6.5a1 1 0 0 1 1-1H9l2 2h8.5a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1h-15a1 1 0 0 1-1-1z"/>',
    "synced": '<path d="M7 18.5h10a4 4 0 0 0 .6-8 6 6 0 0 0-11.4 1.6A3.3 3.3 0 0 0 7 18.5z M9.5 14.2l2 2 3.5-3.5"/>',
    "check": '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
    # chevron-down from design/icons, turned to point forward.
    "chevron": '<path d="M9.5 6l6 6-6 6"/>',
    # Drawn here (not in design/icons): clock, globe, device, sparkle, lightbulb.
    "clock": '<path d="M12 3.5a8.5 8.5 0 1 0 0 17a8.5 8.5 0 1 0 0-17z M12 7.5V12l3 2"/>',
    "globe": '<path d="M12 3.5a8.5 8.5 0 1 0 0 17a8.5 8.5 0 1 0 0-17z M3.5 12h17 M12 3.5c2.5 2.6 2.5 14.4 0 17 M12 3.5c-2.5 2.6-2.5 14.4 0 17"/>',
    "device": '<path d="M6.5 3.5h11a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1h-11a1 1 0 0 1-1-1v-15a1 1 0 0 1 1-1z M10.5 17.5h3"/>',
    "sparkle": '<path d="M12 3.5l1.9 5.1 5.1 1.9-5.1 1.9-1.9 5.1-1.9-5.1L5 10.5l5.1-1.9z M18 16l.8 2.2 2.2.8-2.2.8L18 22l-.8-2.2-2.2-.8 2.2-.8z"/>',
    "bulb": '<path d="M9 17.5h6 M10 20.5h4 M12 3.5a6 6 0 0 0-3.5 10.9V15.5h7v-1.1A6 6 0 0 0 12 3.5z"/>',
}


def svg(name: str, cls: str = "") -> str:
    c = f' class="{cls}"' if cls else ""
    return f'<svg{c} viewBox="0 0 24 24" aria-hidden="true">{I[name]}</svg>'


def tile(name: str) -> str:
    return f'<span class="tl" aria-hidden="true">{svg(name)}</span>'


def switch(on: bool, dis: bool = False, label: str = "") -> str:
    cls = classes("sw", on and "on", dis and "dis")
    return (f'<span class="{cls}" role="switch" aria-checked="{str(on).lower()}" aria-label="{label}"'
            f'{" aria-disabled=true" if dis else ""}><i></i></span>')


def header(name: str, where: str, rtl: bool) -> str:
    icon = svg("synced") if where == "Follows you" else svg("device")
    return (f'<div class="st-h"><span class="nm">{tr(name, rtl)}</span>'
            f'<span class="wh">{icon}{tr(where, rtl)}</span></div>')


def group(platform: str, *parts: str) -> str:
    return f'<div class="st p-{platform}">{"".join(parts)}</div>'


def privacy(state: str, platform: str, rtl: bool) -> str:
    mod = {"hover": "hover", "pressed": "pressed", "focused": "focused", "disabled": "dis"}.get(state, "")
    dis = state == "disabled"
    lock_after = (f'<div class="{classes("sr", mod)}" role="button"{" aria-disabled=true" if dis else ""} data-press>'
                  f'{tile("clock")}<span class="tx">{tr("Lock after", rtl)}'
                  f'{"<small>" + tr("Turn on App lock first", rtl) + "</small>" if dis else ""}</span>'
                  f'<span class="vl">{tr("Immediately", rtl)}</span>{svg("chevron", "ch")}</div>')
    rows = (f'<div class="sr">{tile("lock")}<span class="tx">{tr("App lock", rtl)}</span>'
            f'{switch(not dis, label=tr("App lock", rtl))}</div>'
            f'{lock_after}'
            f'<div class="sr">{tile("alert")}<span class="tx">{tr("Crash reports", rtl)}</span>'
            f'<span class="vl">{tr("Ask each time", rtl)}</span>{svg("chevron", "ch")}</div>')
    restore = f'<div class="sr act ntl" role="button">{tr("Restore Privacy defaults", rtl)}</div>'
    return group(platform, header("Privacy", "This device only", rtl), f'<div class="st-g">{rows}</div>',
                 f'<div class="st-g">{restore}</div>')


def choice(rows: list, platform: str, rtl: bool, toggle: bool = False) -> str:
    out = []
    for i, (name, hint, sel) in enumerate(rows):
        data = ' data-toggle="sel"' if toggle and i < 2 else ""
        small = f"<small>{tr(hint, rtl)}</small>" if hint else ""
        out.append(f'<div class="{classes("sr", "ntl", sel and "sel")}" role="radio" aria-checked="{str(sel).lower()}"'
                   f'{data} data-press><span class="rd" aria-hidden="true"></span><span class="tx">{tr(name, rtl)}{small}</span>'
                   f'{svg("check", "ck")}</div>')
    return f'<div class="st-g" role="radiogroup">{"".join(out)}</div>'


def lock_choice(platform: str, rtl: bool) -> str:
    rows = [("Immediately", "", True), ("After 1 minute", "", False), ("After 5 minutes", "", False)]
    return group(platform, header("Lock after", "This device only", rtl), choice(rows, platform, rtl, toggle=True))


def general(platform: str, rtl: bool) -> str:
    rows = (f'<div class="sr">{tile("globe")}<span class="tx">{tr("Language", rtl)}</span>'
            f'<span class="vl">{tr("English", rtl)}</span>{svg("chevron", "ch")}</div>'
            f'<div class="sr">{tile("folder")}<span class="tx">{tr("Open at startup", rtl)}</span>'
            f'<span class="vl">{tr("Last note", rtl)}</span>{svg("chevron", "ch")}</div>'
            f'<div class="sr">{tile("bulb")}<span class="tx">{tr("Show tips", rtl)}</span>'
            f'{switch(True, label=tr("Show tips", rtl))}</div>')
    return group(platform, header("General", "Follows you", rtl), f'<div class="st-g">{rows}</div>')


def billing(platform: str, rtl: bool) -> str:
    rows = [("Monthly", "Price from the store", False), ("Yearly", "Price from the store", True)]
    return group(platform, header("Monthly or yearly", "Follows you", rtl), choice(rows, platform, rtl),
                 f'<div class="st-f">{tr("Changes at the next renewal.", rtl)}</div>')


def ai(platform: str, rtl: bool) -> str:
    row = (f'<div class="sr">{tile("sparkle")}<span class="tx">{tr("AI features", rtl)}<small>'
           f'{tr("Off by default. Recognition of handwriting, text and speech keeps working.", rtl)}</small></span>'
           f'{switch(False, label=tr("AI features", rtl))}</div>')
    return group(platform, header("Audio and AI", "Follows you", rtl), f'<div class="st-g">{row}</div>')


VARIANT_STATES = [
    ("v-general", "Value with chevron, switch row, Follows you"),
    ("rest", "This device only, Restore defaults"),
    ("selected", "Choice list with a check"),
    ("v-billing", "Billing period: Monthly or yearly"),
    ("v-ai", "AI master switch row (M12)"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "selected":
        return lock_choice(platform, rtl)
    if state == "v-general":
        return general(platform, rtl)
    if state == "v-billing":
        return billing(platform, rtl)
    if state == "v-ai":
        return ai(platform, rtl)
    return privacy(state, platform, rtl)
