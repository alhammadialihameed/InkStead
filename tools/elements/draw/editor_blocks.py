# SPDX-License-Identifier: GPL-3.0-or-later
"""Editor blocks: the blocks of a typed Markdown note."""

from ._common import classes, esc

AR = {
    "Pendulum": "البندول",
    "See": "انظر",
    "Lab 3: springs": "المختبر ٣: النوابض",
    "for the same method.": "للطريقة نفسها.",
    "Tip": "نصيحة",
    "Note": "ملاحظة",
    "Warning": "تحذير",
    "Danger": "خطر",
    "Measure each length three times.": "قِس كل طول ثلاث مرات.",
    "Lengths are from the pivot to the middle of the bob.": "الأطوال من المحور إلى منتصف الثقل.",
    "Keep the angle under 15°.": "أبقِ الزاوية تحت ١٥°.",
    "Don't let the string touch the stand.": "لا تدع الخيط يلمس الحامل.",
    "The period does not depend on the mass.": "الزمن الدوري لا يعتمد على الكتلة.",
    "Plot T² against L": "ارسم T² مقابل L",
    "Time ten swings": "قِس زمن عشر تأرجحات",
    "Copy": "نسخ",
    "Copy code": "نسخ الشيفرة",
    "Read-only: this file can't be changed here": "للقراءة فقط: لا يمكن تغيير هذا الملف هنا",
    "Lab 5: damping": "المختبر ٥: التخامد",
    "Edit here": "تحرير هنا",
    "We repeat the method with a shorter string.": "نعيد الطريقة بخيط أقصر.",
    "Photo · 320 × 200 pt": "صورة · ٣٢٠ × ٢٠٠ نقطة",
    "Handwriting block · Physics lab, p. 48": "كتلة خط اليد · مختبر الفيزياء، ص ٤٨",
    "Measure": "القياس",
    "Plot": "الرسم",
    "Fit": "المطابقة",
    "Can't draw this formula: a bracket is missing.": "لا يمكن رسم هذه الصيغة: ينقص قوس.",
    "Resize": "تغيير الحجم",
}

CANT_DRAW = "Can't draw this formula: a bracket is missing."
READ_ONLY = "Read-only: this file can't be changed here"


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# From design/icons: note, image, pen, check. Drawn here (24 by 24, stroke 1.75): info, bulb, alert, stop, copy.
PATHS = {
    "info": "M12 3.5a8.5 8.5 0 1 1 0 17 8.5 8.5 0 0 1 0-17z M12 11v5.5 M12 7.8h.01",
    "tip": "M9 17.5h6 M10 20.5h4 M12 3.5a6 6 0 0 1 3.5 10.9c-.6.5-1 1.2-1 2v.6h-5v-.6c0-.8-.4-1.5-1-2A6 6 0 0 1 12 3.5z",
    "warning": "M12 4l9 16H3z M12 10v4 M12 17h.01",
    "danger": "M8.3 3.5h7.4l5 5v7.4l-5 5H8.3l-5-5V8.5z M12 8v5 M12 16.2h.01",
    "copy": "M8.5 8.5h11v11h-11z M15.5 8.5v-4h-11v11h4",
    "check": "M5 12.5l4.5 4.5L19 7.5",
    "note": "M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 12h6 M9 15h6 M9 18h3",
    "pen": "M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3",
}


def icon(name: str, cls: str = "eb-i") -> str:
    return f'<svg class="{cls}" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.eb{display:grid;gap:12px;width:100%;max-width:440px;font-family:var(--ui);font-size:var(--fs,17px);line-height:1.45;
color:var(--e-editor-blocks-body)}
.eb .eb-i{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.eb h4{margin:0;font:700 calc(var(--fs,17px)*1.35)/1.2 var(--ui);color:var(--e-editor-blocks-heading)}
.eb p{margin:0}
.eb .wl{color:var(--e-editor-blocks-link);font-weight:600;text-decoration:underline;text-underline-offset:3px;
text-decoration-thickness:1px;border-radius:4px;cursor:pointer}
.eb .wl{position:relative}
.eb .wl.hover{text-decoration-thickness:2px}
.eb .wl.hover::after{content:"";position:absolute;inset:-2px -4px;border-radius:6px;background:currentColor;opacity:.1}
.eb .co{display:flex;gap:10px;align-items:flex-start;padding:10px 12px;border-radius:var(--r)}
.eb .co b{display:block;font-weight:600}
.eb .co .eb-i{margin-top:2px}
.eb .co.note{background:var(--e-editor-blocks-note-fill);color:var(--e-editor-blocks-note-text)}
.eb .co.note .eb-i{color:var(--e-editor-blocks-note-icon)}
.eb .co.tip{background:var(--e-editor-blocks-tip-fill);color:var(--e-editor-blocks-callout-text)}
.eb .co.tip .eb-i{color:var(--e-editor-blocks-tip-icon)}
.eb .co.warning{background:var(--e-editor-blocks-warning-fill);color:var(--e-editor-blocks-callout-text)}
.eb .co.warning .eb-i{color:var(--e-editor-blocks-warning-icon)}
.eb .co.danger{background:var(--e-editor-blocks-danger-fill);color:var(--e-editor-blocks-callout-text)}
.eb .co.danger .eb-i{color:var(--e-editor-blocks-danger-icon)}
.eb .qt{padding-inline-start:12px;box-shadow:inset 3px 0 0 var(--e-editor-blocks-quote-bar);color:var(--e-editor-blocks-quote-text)}
[dir=rtl] .eb .qt{box-shadow:inset -3px 0 0 var(--e-editor-blocks-quote-bar)}
.eb .tk{display:flex;gap:10px;align-items:flex-start;position:relative}
.eb .tk .box{position:relative;flex:none;width:1.1em;height:1.1em;margin-top:.17em;border-radius:5px;display:grid;place-items:center;
box-shadow:inset 0 0 0 1.5px var(--e-editor-blocks-box);color:var(--e-editor-blocks-check);cursor:pointer;
transition:background .3s var(--spring),box-shadow .3s var(--spring)}
.eb .tk .box svg{width:80%;height:80%;fill:none;stroke:currentColor;stroke-width:2.6;stroke-linecap:round;stroke-linejoin:round;opacity:0;
transition:opacity .12s}
.eb .tk .tx{background:linear-gradient(currentColor,currentColor) no-repeat 0 55%/0 1.5px;transition:background-size .3s ease-out,color .3s}
[dir=rtl] .eb .tk .tx{background-position:100% 55%}
.eb .tk.on .box{background:var(--e-editor-blocks-box-on);box-shadow:none}
.eb .tk.on .box svg{opacity:1}
.eb .tk.on .tx{color:var(--e-editor-blocks-done-text);background-size:100% 1.5px}
.eb .tk.focused .box{outline:2px solid var(--e-editor-blocks-focus);outline-offset:2px}
.eb .tk.dis .box{box-shadow:inset 0 0 0 1.5px var(--e-editor-blocks-disabled);cursor:default}
.eb .tk.dis.on .box{background:var(--e-editor-blocks-disabled);box-shadow:none;color:var(--e-editor-blocks-check-disabled)}
.eb .cd{border-radius:var(--r);background:var(--e-editor-blocks-code-fill);overflow:hidden;transition:box-shadow .12s}
.eb .cd .hd{display:flex;align-items:center;gap:8px;padding:4px 4px 0 12px;font:500 calc(var(--fs,17px)*.72)/1.3 var(--ui);
color:var(--e-editor-blocks-code-meta)}
[dir=rtl] .eb .cd .hd{padding:4px 12px 0 4px}
.eb .cd .cp{margin-inline-start:auto;display:inline-flex;align-items:center;gap:4px;min-height:36px;padding:0 10px;border-radius:999px;
font:600 calc(var(--fs,17px)*.82)/1 var(--ui);color:var(--e-editor-blocks-copy);cursor:pointer;transition:transform .12s ease-out}
.eb .cd .cp .eb-i{width:16px;height:16px}
.eb .cd .cp.pressed{transform:scale(.94)}
.eb .cd .cp{position:relative}
.eb .cd .cp.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:.12}
.eb .cd .cp.dis{color:var(--e-editor-blocks-disabled);cursor:default}
.eb .cd pre{margin:0;padding:4px 12px 10px;font:500 calc(var(--fs,17px)*.8)/1.55 var(--mono);color:var(--e-editor-blocks-code);
white-space:pre;overflow-x:auto;direction:ltr;text-align:left}
.eb .cd pre i{font-style:normal;color:var(--e-editor-blocks-code-meta);display:inline-block;width:1.6em;user-select:none}
.eb .cd.active{box-shadow:inset 0 0 0 2px var(--e-editor-blocks-active-edge)}
.eb .cd .caret{display:inline-block;width:2px;height:1.1em;vertical-align:-3px;background:var(--e-editor-blocks-active-edge)}
.eb .ro{font-size:calc(var(--fs,17px)*.76);color:var(--e-editor-blocks-label)}
.eb .em{border-radius:var(--r);padding:10px 12px;box-shadow:inset 0 0 0 1px var(--e-editor-blocks-embed-edge);display:grid;gap:4px}
.eb .em .hd{display:flex;align-items:center;gap:8px;font-weight:600;color:var(--e-editor-blocks-embed-title)}
.eb .em .hd span{flex:1}
.eb .em .hd u{font-size:calc(var(--fs,17px)*.82);color:var(--e-editor-blocks-link);text-decoration:none;font-weight:600}
.eb .fig{display:grid;gap:6px;justify-items:start}
.eb .fig .lb{display:flex;align-items:center;gap:6px;font-size:calc(var(--fs,17px)*.76);color:var(--e-editor-blocks-label)}
.eb .fig .lb .eb-i{width:16px;height:16px}
.eb .ph{position:relative;width:240px;max-width:100%;aspect-ratio:8/5;border-radius:8px;
background:linear-gradient(160deg,var(--e-editor-blocks-photo-a),var(--e-editor-blocks-photo-b));overflow:visible}
.eb .ph svg.hill{position:absolute;inset:0;width:100%;height:100%;border-radius:8px}
.eb .ph .pi{position:absolute;left:50%;top:50%;width:32px;height:32px;margin:-16px 0 0 -16px;fill:none;
stroke:var(--e-editor-blocks-label);stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.eb .sel{box-shadow:0 0 0 2px var(--e-editor-blocks-active-edge)}
.eb .hdl{position:absolute;inset-inline-end:-9px;bottom:-9px;width:18px;height:18px;border-radius:50%;
background:var(--e-editor-blocks-handle);box-shadow:0 0 0 2px var(--e-editor-blocks-handle-ring)}
.eb .ink{position:relative;width:100%;max-width:300px;height:96px;border-radius:8px;background-color:var(--e-editor-blocks-ink-page);
background-image:repeating-linear-gradient(to bottom,transparent 0 31px,var(--e-editor-blocks-ink-lines) 31px 32px);
color:var(--e-editor-blocks-ink);display:grid;place-items:center}
.eb .ink .w{font:400 calc(var(--fs,17px)*1.6)/1 "Bradley Hand","Segoe Print","Noto Sans Arabic",cursive}
.eb .ink.sel{box-shadow:none;outline:2px dashed var(--e-editor-blocks-active-edge);outline-offset:2px}
.eb .dg{display:flex;align-items:center;gap:6px;flex-wrap:wrap}
.eb .dg .nd{padding:6px 12px;border-radius:8px;background:var(--e-editor-blocks-node);color:var(--e-editor-blocks-node-text);
box-shadow:inset 0 0 0 1.5px var(--e-editor-blocks-node-edge);font-size:calc(var(--fs,17px)*.82);font-weight:500}
.eb .dg .ar{width:24px;height:12px;color:var(--e-editor-blocks-arrow)}
[dir=rtl] .eb .dg .ar{transform:scaleX(-1)}
.eb .fx{font:italic 400 calc(var(--fs,17px)*1.2)/1.3 "Latin Modern Math","STIX Two Math","Cambria Math",Georgia,serif;
color:var(--e-editor-blocks-formula);direction:ltr;text-align:center}
.eb .fx sup{font-size:.65em}
.eb .fe{display:grid;gap:2px;color:var(--e-editor-blocks-error);font-size:calc(var(--fs,17px)*.82)}
.eb .fe code{font:500 1em/1.4 var(--mono);direction:ltr;text-align:left}
.eb .fe span{display:flex;gap:6px;align-items:center}
.eb .fe .eb-i{width:16px;height:16px}
/* iPad and iPhone: SF text, callouts and code with 10 pt corners. */
.eb.p-apple{--r:10px}
/* Material 3: Roboto, 12 dp medium shape for callouts and code, heading 24 sp regular-bold. */
.eb.p-android{--r:12px}
.eb.p-android h4{font-weight:600}
.eb.p-android .cd .cp{min-height:40px}
/* HarmonyOS: HarmonyOS Sans, 12 vp corners; Copy as a text button. */
.eb.p-harmony{--r:12px}
.eb.p-harmony h4{font-weight:700}
"""

HILL = ('<svg class="hill" viewBox="0 0 240 150" preserveAspectRatio="none" aria-hidden="true">'
        '<path d="M0 150V100l60-40 50 30 50-50 80 70v40z" fill="var(--e-editor-blocks-photo-b)"/>'
        '<path d="M0 150v-20l80-30 70 25 90-20v45z" fill="var(--e-editor-blocks-photo-a)"/></svg>')
INK = {False: "T ≈ 1.79 s", True: "ت ≈ ١٫٧٩ ث"}
PHOTO = ('<svg class="pi" viewBox="0 0 24 24" aria-hidden="true"><path d="M4 5h16v14H4z M4 16l5-5 4 4 2-2 5 5 '
         'M15.5 8.5a1.3 1.3 0 1 0 0 .01"/></svg>')
ARROW = ('<svg class="ar" viewBox="0 0 24 12" aria-hidden="true"><path d="M1 6h20M16 1.5L21 6l-5 4.5" fill="none" '
         'stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"/></svg>')

VARIANT_STATES = [
    ("v-callouts", "Callouts: Note, Tip, Warning, Danger"),
    ("v-code", "Code with Copy"),
    ("v-embed", "Embed and photo with resize"),
    ("v-ink", "Handwriting block, selected"),
    ("v-diagram", "Diagram"),
    ("v-formula", "Formula, and one that can't be drawn"),
]


def callout(kind: str, title: str, text: str, rtl: bool) -> str:
    ic = {"note": "info", "tip": "tip", "warning": "warning", "danger": "danger"}[kind]
    return (f'<div class="co {kind}" role="note">{icon(ic)}<span><b>{ar(title, rtl)}</b>{ar(text, rtl)}</span></div>')


def task(text: str, rtl: bool, on=False, focused=False, dis=False, toggle=False) -> str:
    cls = classes("tk", on and "on", focused and "focused", dis and "dis")
    aria = f'role="checkbox" aria-checked="{str(on).lower()}" aria-label="{ar(text, rtl)}"'
    aria += ' aria-disabled="true"' if dis else ""
    data = ' data-toggle="on"' if toggle else ""
    return (f'<div class="{cls}"{data}><span class="box" {aria}{" data-press" if toggle else ""}>'
            f'<svg viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS["check"]}"/></svg></span>'
            f'<span class="tx">{ar(text, rtl)}</span></div>')


def code(rtl: bool, pressed=False, active=False, dis=False) -> str:
    cp = classes("cp", pressed and "pressed", dis and "dis")
    caret = '<span class="caret"></span>' if active else ""
    aria = f'role="button" aria-label="{ar("Copy code", rtl)}"' + (' aria-disabled="true"' if dis else "")
    return (f'<div class="{classes("cd", active and "active")}"><div class="hd"><span>Python</span>'
            f'<span class="{cp}" {aria}{"" if dis else " data-press"}>{icon("copy")}{ar("Copy", rtl)}</span></div>'
            f'<pre><i>1</i>from math import pi, sqrt\n<i>2</i>T = 2 * pi * sqrt(L / g){caret}</pre></div>')


def para(rtl: bool, hover=False) -> str:
    wl = classes("wl", hover and "hover")
    return f'<p>{ar("See", rtl)} <span class="{wl}" role="link">{ar("Lab 3: springs", rtl)}</span> {ar("for the same method.", rtl)}</p>'


def note(platform: str, inner: str) -> str:
    return f'<div class="{classes("eb", f"p-{platform}")}">{inner}</div>'


def variant(state: str, platform: str, rtl: bool) -> str:
    if state == "v-callouts":
        return note(platform, callout("note", "Note", "Lengths are from the pivot to the middle of the bob.", rtl) +
                    callout("tip", "Tip", "Measure each length three times.", rtl) +
                    callout("warning", "Warning", "Keep the angle under 15°.", rtl) +
                    callout("danger", "Danger", "Don't let the string touch the stand.", rtl))
    if state == "v-code":
        return note(platform, code(rtl))
    if state == "v-embed":
        embed = (f'<div class="em"><span class="hd">{icon("note")}<span>{ar("Lab 5: damping", rtl)}</span>'
                 f'<u role="button">{ar("Edit here", rtl)}</u></span><span>{ar("We repeat the method with a shorter string.", rtl)}</span></div>')
        photo = (f'<div class="fig"><div class="ph sel" role="img" aria-label="{ar("Photo · 320 × 200 pt", rtl)}">{HILL}{PHOTO}'
                 f'<span class="hdl" role="button" aria-label="{ar("Resize", rtl)}"></span></div>'
                 f'<span class="lb">{ar("Photo · 320 × 200 pt", rtl)}</span></div>')
        return note(platform, embed + photo)
    if state == "v-ink":
        return note(platform, _ink(rtl, selected=True))
    if state == "v-diagram":
        nodes = ARROW.join(f'<span class="nd">{ar(n, rtl)}</span>' for n in ("Measure", "Plot", "Fit"))
        return note(platform, f'<div class="dg" role="img" aria-label="Measure, then Plot, then Fit">{nodes}</div>')
    formula = '<div class="fx">T = 2π √(<i>L</i> / <i>g</i>)</div>'
    err = (f'<div class="fe"><code>\\frac{{1}}{{2</code><span>{icon("danger")}'
           f'{ar(CANT_DRAW, rtl)}</span></div>')
    return note(platform, formula + err)


def _ink(rtl: bool, selected=False) -> str:
    sel = " sel" if selected else ""
    handle = f'<span class="hdl" role="button" aria-label="{ar("Resize", rtl)}"></span>' if selected else ""
    return (f'<div class="fig"><div class="ink{sel}" role="img" aria-label="{ar("Handwriting block · Physics lab, p. 48", rtl)}">'
            f'<span class="w">{esc(INK[rtl])}</span>{handle}</div><span class="lb">{icon("pen")}{ar("Handwriting block · Physics lab, p. 48", rtl)}</span></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state.startswith("v-"):
        return variant(state, platform, rtl)
    dis = state == "disabled"
    parts = [f'<h4 role="heading" aria-level="1">{ar("Pendulum", rtl)}</h4>', para(rtl, hover=state == "hover")]
    if dis:
        parts.append(f'<span class="ro">{ar(READ_ONLY, rtl)}</span>')
    else:
        parts.append(callout("tip", "Tip", "Measure each length three times.", rtl))
    parts.append(f'<div class="qt">{ar("The period does not depend on the mass.", rtl)}</div>')
    parts.append(task("Plot T² against L", rtl, on=state == "done", focused=state == "focused", dis=dis,
                      toggle=state in ("rest", "done")))
    parts.append(task("Time ten swings", rtl, on=True, dis=dis))
    parts.append(code(rtl, pressed=state == "pressed", active=state == "editing", dis=dis))
    if state == "editing":
        parts.append(_ink(rtl, selected=True))
    return note(platform, "".join(parts))
