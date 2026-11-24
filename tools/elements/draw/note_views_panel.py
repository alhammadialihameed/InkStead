# SPDX-License-Identifier: GPL-3.0-or-later
"""Note views panel: views of a note beside the page: tabs, key points, action items, Cornell sheet, mind map and more."""

from ._common import classes, esc

AR = {
    "Views": "طرق العرض",
    "More": "المزيد",
    "Close": "إغلاق",
    "Key points": "النقاط الرئيسية",
    "Action items": "المهام",
    "Cornell": "كورنيل",
    "Mind map": "خريطة ذهنية",
    "Add a view": "إضافة طريقة عرض",
    "The period depends only on the length.": "الزمن الدوري يعتمد على الطول فقط.",
    "Mass does not change the period.": "الكتلة لا تغيّر الزمن الدوري.",
    "Small angles keep the formula true.": "الزوايا الصغيرة تُبقي القانون صحيحًا.",
    "On this device · local model · 10:42": "على هذا الجهاز · نموذج محلي · ١٠:٤٢",
    "Copy to notes": "نسخ إلى الملاحظات",
    "Bring the stopwatch to Thursday's lab": "إحضار ساعة الإيقاف إلى مختبر الخميس",
    "Plot T² against L": "رسم T² مقابل L",
    "Hand in Lab 4": "تسليم المختبر ٤",
    "Make task": "إنشاء مهمة",
    "from page 2": "من الصفحة ٢",
    "from the recording, 4:10": "من التسجيل، ٤:١٠",
    "What sets the period?": "ما الذي يحدد الزمن الدوري؟",
    "The length and g, not the mass.": "الطول و g، وليس الكتلة.",
    "When does it hold?": "متى يصح؟",
    "For small angles, under 15°.": "للزوايا الصغيرة، أقل من ١٥°.",
    "Summary": "الملخص",
    "A pendulum's period is set by its length.": "طول البندول هو ما يحدد زمنه الدوري.",
    "Pendulum": "البندول",
    "Length": "الطول",
    "Mass": "الكتلة",
    "Angle": "الزاوية",
    "The notes changed since this view was made.": "تغيّرت الملاحظات منذ إنشاء طريقة العرض هذه.",
    "Update": "تحديث",
    "Updating…": "جارٍ التحديث…",
    "Built in": "مدمجة",
    "Your views": "طرق العرض الخاصة بك",
    "Summary for exam": "ملخص للامتحان",
    "Compare": "مقارنة",
    "New view…": "طريقة عرض جديدة…",
    "New view": "طريقة عرض جديدة",
    "Name": "الاسم",
    "Formulas only": "القوانين فقط",
    "Instruction": "التعليمات",
    "Say what the view should show, in plain words.": "قل ما يجب أن تعرضه طريقة العرض، بكلمات بسيطة.",
    "Make view": "إنشاء طريقة العرض",
    "Cancel": "إلغاء",
    "Source": "المصدر",
}
TASK1 = "Bring the stopwatch to Thursday's lab"
CORNELL_SUM = "A pendulum's period is set by its length."


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


def num(s: str, rtl: bool) -> str:
    return s.translate(str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩")) if rtl else s


# From design/icons: check, plus, alert, more, close (24 by 24, stroke 1.75).
PATHS = {
    "check": "M5 12.5l4.5 4.5L19 7.5",
    "plus": "M12 5v14 M5 12h14",
    "alert": "M12 4l9 16H3z M12 10v4 M12 17h.01",
    "more": "M6 12h.01 M12 12h.01 M18 12h.01",
    "close": "M6 6l12 12 M18 6L6 18",
}


def icon(name: str) -> str:
    sw = ' stroke-width="2.5"' if name == "more" else ""
    return f'<svg class="nv-i" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"{sw}/></svg>'


CSS = """
.nv{position:relative;display:flex;flex-direction:column;width:100%;max-width:360px;min-width:0;flex:1 1 100%;contain:inline-size;min-height:340px;font-family:var(--ui);
background:var(--e-note-views-panel-pane);color:var(--e-note-views-panel-text);box-shadow:inset 1px 0 0 var(--e-note-views-panel-edge);
border-radius:0 var(--pr) var(--pr) 0}
[dir=rtl] .nv{box-shadow:inset -1px 0 0 var(--e-note-views-panel-edge);border-radius:var(--pr) 0 0 var(--pr)}
.nv .nv-i{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.nv .hd{display:flex;align-items:center;gap:2px;min-height:52px;padding:0 6px 0 16px}
[dir=rtl] .nv .hd{padding:0 16px 0 6px}
.nv .hd h3{flex:1;margin:0;font:var(--tw) var(--tfs)/1.2 var(--ui);color:var(--e-note-views-panel-title)}
.nv .ib{display:grid;place-items:center;width:40px;height:40px;border-radius:999px;color:var(--e-note-views-panel-title)}
.nv .tabs{display:flex;gap:6px;padding:2px 12px 10px;overflow-x:auto;scrollbar-width:none}
.nv .tab{position:relative;flex:none;display:inline-flex;align-items:center;min-height:var(--th);padding:0 12px;border-radius:var(--tr);
font:500 calc(var(--fs,17px)*.8)/1 var(--ui);color:var(--e-note-views-panel-tab);white-space:nowrap;cursor:pointer;transition:background .2s ease-out}
.nv .tab.on{background:var(--e-note-views-panel-tab-selected);color:var(--e-note-views-panel-tab-selected-label);font-weight:600;
box-shadow:inset 0 0 0 1.5px var(--e-note-views-panel-tab-mark)}
.nv .tab.focused{outline:2px solid var(--e-note-views-panel-focus);outline-offset:2px}
.nv .tab.add{padding:0 8px;color:var(--e-note-views-panel-title)}
.nv .body{flex:1;display:grid;align-content:start;gap:4px;padding:4px 12px 8px;box-shadow:inset 0 1px 0 var(--e-note-views-panel-rule)}
.nv .kp{display:flex;gap:10px;align-items:baseline;padding:8px 6px;border-radius:10px;font:400 calc(var(--fs,17px)*.88)/1.45 var(--ui)}
.nv .kp::before{content:"";flex:none;width:5px;height:5px;margin-top:.55em;align-self:flex-start;border-radius:50%;background:var(--e-note-views-panel-text)}
.nv .kp.hover,.nv .kp.pressed-row{background:var(--e-note-views-panel-highlight)}
.nv .src{display:inline-grid;place-items:center;min-width:20px;height:20px;padding:0 5px;margin-inline-start:4px;border-radius:999px;vertical-align:1px;
background:var(--e-note-views-panel-source-fill);color:var(--e-note-views-panel-source);font:700 calc(var(--fs,17px)*.66)/1 var(--ui);cursor:pointer}
.nv .src.pressed{background:var(--e-note-views-panel-highlight);transform:scale(.94)}
.nv .ft{display:flex;flex-wrap:wrap;align-items:center;gap:4px 12px;padding:10px 16px 14px;box-shadow:inset 0 1px 0 var(--e-note-views-panel-rule)}
.nv .ft .mt{flex:1 1 160px;font:400 calc(var(--fs,17px)*.72)/1.35 var(--ui);color:var(--e-note-views-panel-meta)}
.nv .ac{display:inline-flex;align-items:center;min-height:40px;font:600 calc(var(--fs,17px)*.8)/1.1 var(--ui);color:var(--e-note-views-panel-action);cursor:pointer}
.nv .ac.dis{color:var(--e-note-views-panel-disabled);cursor:default}
.nv .it{display:grid;grid-template-columns:auto minmax(0,1fr) auto;gap:4px 10px;align-items:start;padding:8px 6px}
.nv .bx{display:grid;place-items:center;width:22px;height:22px;margin-top:1px;border-radius:var(--bxr);box-shadow:inset 0 0 0 1.5px var(--e-note-views-panel-check-edge);
color:var(--e-note-views-panel-check-icon)}
.nv .bx .nv-i{width:16px;height:16px;stroke-width:2.6;opacity:0}
.nv .bx.on{background:var(--e-note-views-panel-check);box-shadow:none}.nv .bx.on .nv-i{opacity:1}
.nv .it .tx{display:grid;gap:2px;font:400 calc(var(--fs,17px)*.88)/1.4 var(--ui)}
.nv .it .tx small{font-size:calc(var(--fs,17px)*.7);color:var(--e-note-views-panel-meta)}
.nv .it.done .tx span{color:var(--e-note-views-panel-meta);text-decoration:line-through}
.nv .cn{display:grid;grid-template-columns:38% 1fr;font:400 calc(var(--fs,17px)*.8)/1.4 var(--ui);margin-top:4px}
.nv .cn > *{padding:8px;box-shadow:inset 0 -1px 0 var(--e-note-views-panel-rule)}
.nv .cn .cue{font-weight:600;box-shadow:inset 0 -1px 0 var(--e-note-views-panel-rule),inset -1px 0 0 var(--e-note-views-panel-rule)}
[dir=rtl] .nv .cn .cue{box-shadow:inset 0 -1px 0 var(--e-note-views-panel-rule),inset 1px 0 0 var(--e-note-views-panel-rule)}
.nv .cn .sum{grid-column:1/-1;box-shadow:none}
.nv .cn .sum small{display:block;font-size:calc(var(--fs,17px)*.66);font-weight:600;color:var(--e-note-views-panel-meta);text-transform:uppercase;letter-spacing:.04em}
.nv .mm{position:relative;height:200px;direction:ltr}
.nv .mm svg{position:absolute;inset:0;width:100%;height:100%}
.nv .mm svg path{fill:none;stroke:var(--e-note-views-panel-link);stroke-width:1.5}
.nv .mm .nd{position:absolute;transform:translate(-50%,-50%);padding:6px 10px;border-radius:10px;background:var(--e-note-views-panel-node);
box-shadow:inset 0 0 0 1px var(--e-note-views-panel-node-edge);font:500 calc(var(--fs,17px)*.76)/1.2 var(--ui);color:var(--e-note-views-panel-text);white-space:nowrap}
.nv .mm .nd.root{font-weight:700;padding:8px 12px}
.nv .stale{display:grid;grid-template-columns:auto minmax(0,1fr);gap:4px 10px;align-items:start;margin:4px 0 8px;padding:10px 12px;border-radius:12px;
background:var(--e-note-views-panel-stale);color:var(--e-note-views-panel-stale-text);font:400 calc(var(--fs,17px)*.8)/1.4 var(--ui)}
.nv .stale .nv-i{color:var(--e-note-views-panel-stale-icon)}
.nv .stale .ac{grid-column:2;min-height:32px}
.nv .row{display:flex;align-items:center;gap:10px;min-height:44px;padding:0 6px;border-radius:10px;font:400 calc(var(--fs,17px)*.88)/1.3 var(--ui)}
.nv .row .sp{flex:1}
.nv .row .ck{color:var(--e-note-views-panel-chosen)}
.nv .grp{padding:10px 6px 2px;font:600 calc(var(--fs,17px)*.7)/1.2 var(--ui);color:var(--e-note-views-panel-meta);text-transform:uppercase;letter-spacing:.04em}
.nv .fl{display:grid;gap:6px;padding:6px 4px}
.nv .fl label{font:600 calc(var(--fs,17px)*.76)/1.2 var(--ui);color:var(--e-note-views-panel-text)}
.nv .fl .in{min-height:44px;display:flex;align-items:center;padding:8px 12px;border-radius:var(--fr);background:var(--e-note-views-panel-field);
box-shadow:inset 0 0 0 1px var(--e-note-views-panel-field-edge);font:400 calc(var(--fs,17px)*.88)/1.35 var(--ui);color:var(--e-note-views-panel-text)}
.nv .fl .in.ph{color:var(--e-note-views-panel-placeholder);min-height:76px;align-items:flex-start}
.nv .pr{display:inline-flex;align-items:center;min-height:44px;padding:0 18px;border-radius:999px;background:var(--e-note-views-panel-primary);
color:var(--e-note-views-panel-primary-label);font:600 calc(var(--fs,17px)*.82)/1 var(--ui)}
.nv .btns{display:flex;justify-content:flex-end;align-items:center;gap:12px;padding:8px 4px}
/* iPad (inspector beside the page): 12 pt corners on the open side, capsule tabs 32 pt, rounded check boxes. */
.nv.p-apple{--pr:12px;--tfs:var(--fs,17px);--tw:600;--th:32px;--tr:999px;--bxr:999px;--fr:10px}
/* Android: our pane in the shape of Material's side sheet; filter chips with 8 dp corners; square check boxes, 2 dp corners. */
.nv.p-android{--pr:16px;--tfs:calc(var(--fs,17px)*1.29);--tw:400;--th:32px;--tr:8px;--bxr:2px;--fr:4px}
/* HarmonyOS: SideBarContainer side bar, 16 vp corners; capsule tabs; round HDS check boxes. */
.nv.p-harmony{--pr:16px;--tfs:calc(var(--fs,17px)*1.18);--tw:700;--th:32px;--tr:999px;--bxr:999px;--fr:12px}
"""


def tabs(state: str, rtl: bool) -> str:
    current = {"actions": 1, "cornell": 2, "mindmap": 3}.get(state, 0)
    out = []
    for i, name in enumerate(("Key points", "Action items", "Cornell", "Mind map")):
        on = i == current
        mods = [on and "on", state == "focused" and i == 1 and "focused"]
        tog = ' data-toggle="on"' if state == "keypoints" and i in (0, 1) else ""
        out.append(f'<span class="{classes("tab", *mods)}" role="tab" aria-selected="{str(on).lower()}"{tog}>{ar(name, rtl)}</span>')
    out.append(f'<span class="tab add" role="button" aria-label="{ar("Add a view", rtl)}">{icon("plus")}</span>')
    return f'<div class="tabs" role="tablist">{"".join(out)}</div>'


def src(n: int, rtl: bool, pressed: bool = False) -> str:
    return (f'<span class="{classes("src", pressed and "pressed")}" role="link" aria-label="{ar("Source", rtl)} {n}" data-press>'
            f'{num(str(n), rtl)}</span>')


def footer(rtl: bool, dis: bool = False) -> str:
    da = ' aria-disabled="true"' if dis else ""
    meta = ar("Updating…", rtl) if dis else ar("On this device · local model · 10:42", rtl)
    return (f'<div class="ft"><span class="mt">{meta}</span>'
            f'<span class="{classes("ac", dis and "dis")}" role="button"{da}>{ar("Copy to notes", rtl)}</span></div>')


def key_points(state: str, rtl: bool) -> str:
    rows = [("The period depends only on the length.", 1), ("Mass does not change the period.", 2),
            ("Small angles keep the formula true.", 3)]
    out = []
    for i, (t, n) in enumerate(rows):
        mods = [i == 0 and state == "hover" and "hover"]
        out.append(f'<div class="{classes("kp", *mods)}"><span>{ar(t, rtl)}{src(n, rtl, pressed=i == 0 and state == "pressed")}</span></div>')
    return "".join(out)


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    footer_html = footer(rtl)
    if state == "actions":
        items = [(TASK1, "from the recording, 4:10", False), ("Plot T² against L", "from page 2", False),
                 ("Hand in Lab 4", "from page 2", True)]
        body = "".join(
            f'<div class="{classes("it", done and "done")}"><span class="{classes("bx", done and "on")}" role="checkbox" '
            f'aria-checked="{str(done).lower()}">{icon("check")}</span><span class="tx"><span>{ar(t, rtl)}</span>'
            f'<small>{ar(s, rtl)}</small></span><span class="ac" role="button">{ar("Make task", rtl)}</span></div>'
            for t, s, done in items)
    elif state == "cornell":
        body = (f'<div class="cn"><span class="cue">{ar("What sets the period?", rtl)}</span><span>{ar("The length and g, not the mass.", rtl)}</span>'
                f'<span class="cue">{ar("When does it hold?", rtl)}</span><span>{ar("For small angles, under 15°.", rtl)}</span>'
                f'<span class="sum"><small>{ar("Summary", rtl)}</small>{ar(CORNELL_SUM, rtl)}</span></div>')
    elif state == "mindmap":
        nodes = [("Pendulum", 50, 50, "root"), ("Length", 20, 18, ""), ("Mass", 82, 22, ""), ("Angle", 50, 88, "")]
        body = ('<div class="mm" role="img"><svg viewBox="0 0 100 100" preserveAspectRatio="none" aria-hidden="true">'
                '<path d="M50 50L20 18 M50 50L82 22 M50 50L50 88"/></svg>' +
                "".join(f'<span class="{classes("nd", c)}" style="left:{x}%;top:{y}%">{ar(n, rtl)}</span>' for n, x, y, c in nodes) +
                "</div>")
    elif state == "stale":
        body = (f'<div class="stale" role="status">{icon("alert")}<span>{ar("The notes changed since this view was made.", rtl)}</span>'
                f'<span class="ac" role="button">{ar("Update", rtl)}</span></div>{key_points(state, rtl)}')
    elif state == "add":
        built = [("Key points", True), ("Action items", True), ("Cornell", True), ("Mind map", True), ("Compare", False)]
        body = (f'<div class="grp">{ar("Built in", rtl)}</div>' +
                "".join(f'<div class="row" role="menuitemcheckbox" aria-checked="{str(c).lower()}"><span>{ar(n, rtl)}</span>'
                        f'<span class="sp"></span>{"<span class=ck>" + icon("check") + "</span>" if c else ""}</div>' for n, c in built) +
                f'<div class="grp">{ar("Your views", rtl)}</div><div class="row" role="menuitemcheckbox" aria-checked="false">'
                f'{ar("Summary for exam", rtl)}</div><div class="row"><span class="ac" role="button">{ar("New view…", rtl)}</span></div>')
        footer_html = ""
    elif state == "new":
        body = (f'<div class="fl"><label>{ar("Name", rtl)}</label><span class="in" role="textbox">{ar("Formulas only", rtl)}</span></div>'
                f'<div class="fl"><label>{ar("Instruction", rtl)}</label><span class="in ph" role="textbox">'
                f'{ar("Say what the view should show, in plain words.", rtl)}</span></div>'
                f'<div class="btns"><span class="ac" role="button">{ar("Cancel", rtl)}</span>'
                f'<span class="pr" role="button">{ar("Make view", rtl)}</span></div>')
        footer_html = ""
    else:
        body = key_points(state, rtl)
        if state == "disabled":
            footer_html = footer(rtl, dis=True)
    title = "New view" if state == "new" else ("Add a view" if state == "add" else "Views")
    tab_row = "" if state in ("add", "new") else tabs(state, rtl)
    hd = (f'<div class="hd"><h3>{ar(title, rtl)}</h3><span class="ib" role="button" aria-label="{ar("More", rtl)}">{icon("more")}</span>'
          f'<span class="ib" role="button" aria-label="{ar("Close", rtl)}">{icon("close")}</span></div>')
    return (f'<aside class="{classes("nv", f"p-{platform}")}" aria-label="{ar("Views", rtl)}">{hd}{tab_row}'
            f'<div class="body" role="tabpanel">{body}</div>{footer_html}</aside>')

