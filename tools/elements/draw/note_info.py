# SPDX-License-Identifier: GPL-3.0-or-later
"""Note info: a note's properties as rows that edit in place, Add property with types, and the file's details."""

from ._common import classes, esc

AR = {
    "Properties": "الخصائص",
    "Tags": "الوسوم",
    "physics": "فيزياء",
    "lab": "مختبر",
    "Due": "الموعد",
    "Fri 14 Nov": "الجمعة ١٤ نوفمبر",
    "Reviewed": "رُوجعت",
    "Graded": "صُحّحت",
    "Source": "المصدر",
    "Lab 3: springs": "المختبر ٣: النوابض",
    "Add property": "إضافة خاصية",
    "Edit as YAML": "تحرير كـ YAML",
    "Name": "الاسم",
    "Partner": "الشريك",
    "For example, Partner": "مثلًا: الشريك",
    "Type": "النوع",
    "Text": "نص",
    "Words or a sentence": "كلمات أو جملة",
    "List": "قائمة",
    "Several values": "عدة قيم",
    "Number": "رقم",
    "A count or amount": "عدد أو كمية",
    "Checkbox": "مربع اختيار",
    "Yes or no": "نعم أو لا",
    "Date": "تاريخ",
    "A day": "يوم",
    "Date and time": "تاريخ ووقت",
    "A day and an hour": "يوم وساعة",
    "Cancel": "إلغاء",
    "Add": "إضافة",
    "Summary": "الملخص",
    "How the period of a simple pendulum depends on its length, measured three times for five lengths.":
        "كيف يعتمد الزمن الدوري للبندول البسيط على طوله، مقيسًا ثلاث مرات لخمسة أطوال.",
    "Details": "التفاصيل",
    "In Physics · made 3 Nov · edited today · 1,240 words": "في الفيزياء · أُنشئت ٣ نوفمبر · عُدّلت اليوم · ١٬٢٤٠ كلمة",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# From design/icons: text, check, plus. Drawn here (24 by 24, stroke 1.75): tag, calendar, box, link, list, number, clock.
PATHS = {
    "text": "M5 6.5v-2h14v2 M12 4.5v15 M9 19.5h6",
    "check": "M5 12.5l4.5 4.5L19 7.5",
    "plus": "M12 5v14 M5 12h14",
    "tag": "M3.5 12.5V4.5a1 1 0 0 1 1-1h8l8 8-9 9z M8 8h.01",
    "cal": "M4.5 6h15v14h-15z M4.5 10h15 M8.5 3.5v4 M15.5 3.5v4",
    "box": "M5 5h14v14H5z M8.5 12l2.5 2.5 4.5-5",
    "link": "M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1 M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1",
    "list": "M9 6h11 M9 12h11 M9 18h11 M4.5 6h.01 M4.5 12h.01 M4.5 18h.01",
    "number": "M9.5 4l-2 16 M16.5 4l-2 16 M5 9h15 M4 15h15",
    "clock": "M12 3.5a8.5 8.5 0 1 1 0 17 8.5 8.5 0 0 1 0-17z M12 7.5V12l3 2",
    "info": "M12 3.5a8.5 8.5 0 1 1 0 17 8.5 8.5 0 0 1 0-17z M12 11v5.5 M12 7.8h.01",
}


def icon(name: str) -> str:
    flip = " flip" if name == "list" else ""
    return f'<svg class="ni-i{flip}" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.ni{display:grid;width:100%;max-width:360px;font-family:var(--ui);color:var(--e-note-info-value)}
.ni .ni-i{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
[dir=rtl] .ni .ni-i.flip{transform:scaleX(-1)}
.ni .cap{padding:4px 8px 6px;font:600 calc(var(--fs,17px)*.72)/1.3 var(--ui);color:var(--e-note-info-key)}
.ni .pr{position:relative;display:grid;grid-template-columns:minmax(6.5em,38%) 1fr;align-items:center;gap:8px;min-height:var(--rh);
padding:4px 8px;border-radius:var(--ir);font-size:calc(var(--fs,17px)*.88);line-height:1.3;cursor:pointer}
.ni .pr+.pr::before{content:"";position:absolute;top:0;inset-inline:8px;height:1px;background:var(--e-note-info-divider)}
.ni .pr.hover,.ni .pr.pressed{background:var(--e-note-info-hover)}
.ni .pr.hover::before,.ni .pr.hover+.pr::before,.ni .pr.pressed::before,.ni .pr.pressed+.pr::before{display:none}
.ni .pr.pressed{transform:scale(.99)}
.ni .k{display:flex;align-items:center;gap:6px;color:var(--e-note-info-key);min-width:0}
.ni .k .ni-i{color:var(--e-note-info-key-icon)}
.ni .v{display:flex;flex-wrap:wrap;gap:6px;align-items:center;min-width:0;color:var(--e-note-info-value);border-radius:6px}
.ni .v.focused{outline:2px solid var(--e-note-info-focus);outline-offset:2px}
.ni .v.long{display:block}
.ni .tg{display:inline-flex;align-items:center;height:26px;padding:0 10px;border-radius:13px;font-size:calc(var(--fs,17px)*.76);
box-shadow:inset 0 0 0 1px var(--e-note-info-tag-edge);color:var(--e-note-info-value)}
.ni .bx{width:20px;height:20px;border-radius:5px;display:grid;place-items:center;box-shadow:inset 0 0 0 1.5px var(--e-note-info-box);
color:var(--e-note-info-check);transition:background .3s var(--spring),box-shadow .3s var(--spring)}
.ni .bx svg{width:15px;height:15px;fill:none;stroke:currentColor;stroke-width:2.8;stroke-linecap:round;stroke-linejoin:round;opacity:0}
.ni .bx.on{background:var(--e-note-info-box-on);box-shadow:none}
.ni .bx.on svg{opacity:1}
.ni .lk{color:var(--e-note-info-link);text-decoration:underline;text-underline-offset:3px;font-weight:600}
.ni .acts{display:flex;flex-wrap:wrap;gap:4px 16px;padding:4px 8px 2px}
.ni .ac{display:inline-flex;align-items:center;gap:6px;min-height:44px;font:600 calc(var(--fs,17px)*.88)/1.2 var(--ui);
color:var(--e-note-info-action);cursor:pointer}
.ni .ac.focused{outline:2px solid var(--e-note-info-focus);outline-offset:2px;border-radius:6px}
.ni .dt{padding:6px 8px;font-size:calc(var(--fs,17px)*.76);color:var(--e-note-info-detail);line-height:1.4}
.ni .fld{display:grid;gap:4px;padding:4px 8px 8px}
.ni .fld label{font:600 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-note-info-key)}
.ni .fld span{display:flex;align-items:center;min-height:40px;padding:0 10px;border-radius:var(--fr);background:var(--e-note-info-field);
box-shadow:inset 0 0 0 1px var(--e-note-info-field-edge);font-size:calc(var(--fs,17px)*.94);color:var(--e-note-info-value)}
.ni .fld span.ph{color:var(--e-note-info-placeholder)}
.ni .fld span i{display:inline-block;width:2px;height:1.1em;background:var(--e-note-info-action);margin-inline-end:2px}
.ni .ty{display:flex;align-items:center;gap:10px;min-height:var(--rh);padding:4px 8px;border-radius:var(--ir);cursor:pointer}
.ni .ty .ni-i{color:var(--e-note-info-key-icon)}
.ni .ty .nm{flex:1;display:grid;font-size:calc(var(--fs,17px)*.88);line-height:1.25}
.ni .ty .nm small{font-size:calc(var(--fs,17px)*.72);color:var(--e-note-info-detail)}
.ni .ty .ck{width:20px;color:var(--e-note-info-type-check);display:inline-flex}
.ni .ty .ck svg{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:2.4;stroke-linecap:round;stroke-linejoin:round;visibility:hidden}
.ni .ty.on .ck svg{visibility:visible}.ni .ty.on .nm{font-weight:600}
.ni .ty.dis,.ni .ty.dis .ni-i,.ni .ty.dis .nm small{color:var(--e-note-info-disabled);cursor:default}
.ni .ft{display:flex;justify-content:space-between;padding:4px 8px}
.ni .ft .ac.dis{color:var(--e-note-info-disabled);cursor:default}
/* iPad and iPhone: an inset grouped list in the inspector, 44 pt rows, 10 pt row corners. */
.ni.p-apple{--rh:44px;--ir:10px;--fr:10px}
/* Material 3: list items 56 dp, no row corners, dividers inset 16 dp; fields with 4 dp corners. */
.ni.p-android{--rh:52px;--ir:0;--fr:4px}
/* HarmonyOS: list items 48 vp with 12 vp corners; fields as capsules. */
.ni.p-harmony{--rh:48px;--ir:12px;--fr:20px}
"""

VARIANT_STATES = [
    ("v-add", "Add a property"),
    ("v-long", "Long values wrap"),
    ("v-details", "Details in words"),
]


def prop(icon_name: str, key: str, value: str, rtl: bool, *mods, vmods=(), label: str = "") -> str:
    aria = f' aria-label="{ar(label or key, rtl)}"'
    return (f'<div class="{classes("pr", *mods)}" role="button"{aria} data-press><span class="k">{icon(icon_name)}{ar(key, rtl)}</span>'
            f'<span class="{classes("v", *vmods)}">{value}</span></div>')


def box(on: bool, toggle: bool = False) -> str:
    data = ' data-toggle="on"' if toggle else ""
    return (f'<span class="{classes("bx", on and "on")}" role="checkbox" aria-checked="{str(on).lower()}"{data}>'
            f'<svg viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS["check"]}"/></svg></span>')


def wrap(platform: str, inner: str) -> str:
    return f'<div class="{classes("ni", f"p-{platform}")}">{inner}</div>'


def rows(rtl: bool, state: str) -> str:
    row1 = [state == "hover" and "hover", state == "pressed" and "pressed"]
    tags = "".join(f'<span class="tg">{ar(x, rtl)}</span>' for x in ("physics", "lab"))
    return (f'<div class="cap" role="heading" aria-level="3">{ar("Properties", rtl)}</div>'
            + prop("tag", "Tags", tags, rtl, *row1)
            + prop("cal", "Due", ar("Fri 14 Nov", rtl), rtl, vmods=("focused",) if state == "focused" else ())
            + prop("box", "Reviewed", box(True), rtl)
            + prop("box", "Graded", box(False, toggle=state == "rest"), rtl)
            + prop("link", "Source", f'<span class="lk">{ar("Lab 3: springs", rtl)}</span>', rtl))


def actions(rtl: bool) -> str:
    return (f'<div class="acts"><span class="ac" role="button">{icon("plus")}{ar("Add property", rtl)}</span>'
            f'<span class="ac" role="button">{ar("Edit as YAML", rtl)}</span></div>')


TYPES = [("text", "Text", "Words or a sentence"), ("list", "List", "Several values"), ("number", "Number", "A count or amount"),
         ("box", "Checkbox", "Yes or no"), ("cal", "Date", "A day"), ("clock", "Date and time", "A day and an hour")]


def add(platform: str, rtl: bool, chosen: bool, dis: bool) -> str:
    field = (f'<span class="ph"><i></i>{ar("For example, Partner", rtl)}</span>' if dis
             else f'<span>{ar("Partner", rtl)}</span>')
    types = "".join(
        f'<div class="{classes("ty", chosen and n == "Date" and "on", dis and "dis")}" role="radio" '
        f'aria-checked="{str(chosen and n == "Date").lower()}"{" aria-disabled=" + chr(34) + "true" + chr(34) if dis else ""}>'
        f'{icon(i)}<span class="nm">{ar(n, rtl)}<small>{ar(d, rtl)}</small></span>'
        f'<span class="ck"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS["check"]}"/></svg></span></div>'
        for i, n, d in TYPES)
    add_btn = classes("ac", (dis or not chosen) and "dis")
    foot = (f'<div class="ft"><span class="ac" role="button">{ar("Cancel", rtl)}</span>'
            f'<span class="{add_btn}" role="button">{ar("Add", rtl)}</span></div>')
    return wrap(platform, f'<div class="fld"><label>{ar("Name", rtl)}</label>{field}</div>'
                          f'<div class="cap">{ar("Type", rtl)}</div>{types}{foot}')


def variant(state: str, platform: str, rtl: bool) -> str:
    if state == "v-add":
        return add(platform, rtl, chosen=True, dis=False)
    if state == "v-long":
        long = ar("How the period of a simple pendulum depends on its length, measured three times for five lengths.", rtl)
        tags = "".join(f'<span class="tg">{ar(x, rtl)}</span>' for x in ("physics", "lab"))
        return wrap(platform, prop("text", "Summary", long, rtl, vmods=("long",)) + prop("tag", "Tags", tags, rtl))
    details = f'<div class="cap">{ar("Details", rtl)}</div><div class="dt">{ar("In Physics · made 3 Nov · edited today · 1,240 words", rtl)}</div>'
    return wrap(platform, details)


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state.startswith("v-"):
        return variant(state, platform, rtl)
    if state in ("chosen", "disabled"):
        return add(platform, rtl, chosen=state == "chosen", dis=state == "disabled")
    return wrap(platform, rows(rtl, state) + actions(rtl))
