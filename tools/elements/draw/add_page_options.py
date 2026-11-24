# SPDX-License-Identifier: GPL-3.0-or-later
"""Add page options: paper color, size, orientation, use for new pages and my templates in the Add page sheet."""

from ._common import classes, esc

AR = {
    "Paper color": "لون الورق", "Size": "الحجم", "Orientation": "الاتجاه", "My templates": "قوالبي",
    "White": "أبيض", "Dark": "داكن", "Letter": "Letter", "Endless": "بلا نهاية",
    "Portrait": "طولي", "Landscape": "عرضي",
    "Use for new pages": "استخدامه للصفحات الجديدة", "In this notebook": "في هذا الدفتر",
    "Lab report": "تقرير المختبر", "Week plan": "خطة الأسبوع", "Import": "استيراد",
    "Add page": "إضافة صفحة",
    "Lined, white, A4, portrait, after this page": "مسطر، أبيض، A4، طولي، بعد هذه الصفحة",
    "Lined, dark, A4, portrait, after this page": "مسطر، داكن، A4، طولي، بعد هذه الصفحة",
    "Lined, white, endless, after this page": "مسطر، أبيض، بلا نهاية، بعد هذه الصفحة",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.apo{display:grid;gap:14px;width:100%;max-width:360px;padding:4px 2px;font-size:var(--fs,15px);color:var(--e-add-page-options-text)}
.apo .lb{font:600 calc(var(--fs,15px)*.78)/1.3 var(--ui);letter-spacing:.04em;text-transform:uppercase;color:var(--e-add-page-options-label);margin-bottom:8px}
[dir=rtl] .apo .lb{letter-spacing:0}
.apo .sws{display:flex;gap:14px}
.apo .sw{position:relative;width:34px;height:34px;border-radius:999px;cursor:pointer;box-shadow:inset 0 0 0 1px var(--e-add-page-options-edge);
transition:box-shadow .2s var(--spring),transform .12s ease-out}
.apo .sw.white{background:var(--e-add-page-options-paper-white)}.apo .sw.dark{background:var(--e-add-page-options-paper-dark)}
.apo .sw.sel{box-shadow:inset 0 0 0 1px var(--e-add-page-options-edge),0 0 0 2px var(--c-surface-raised),0 0 0 4.5px var(--e-add-page-options-ring)}
.apo .sw::after{content:"";position:absolute;inset:-6px;border-radius:999px;background:var(--e-add-page-options-text);opacity:0;transition:opacity .12s}
.apo .sw.hover::after{opacity:.06}
.apo .sw.focused{outline:2px solid var(--e-add-page-options-focus);outline-offset:7px}
.apo .seg{display:flex;padding:3px;gap:2px;background:var(--e-add-page-options-track);flex-wrap:wrap}
.apo .seg span{flex:1 1 auto;display:inline-flex;align-items:center;justify-content:center;gap:6px;min-height:34px;padding:0 10px;
font:500 calc(var(--fs,15px)*.93)/1.2 var(--ui);color:var(--e-add-page-options-label);white-space:nowrap}
.apo .seg span.sel{background:var(--e-add-page-options-segment-fill);color:var(--e-add-page-options-text);font-weight:600;
box-shadow:inset 0 0 0 1px var(--e-add-page-options-edge)}
.apo .seg.dis span{color:var(--e-add-page-options-disabled)}
.apo .seg.dis span.sel{background:none;color:var(--e-add-page-options-disabled);box-shadow:inset 0 0 0 1px var(--e-add-page-options-disabled)}
.apo .seg svg{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linejoin:round;stroke-linecap:round}
.apo .seg svg.ck{display:none}.apo.p-android .seg span.sel svg.ck{display:block}.apo.p-android .seg span.sel svg:not(.ck){display:none}
.apo .rw{display:flex;align-items:center;gap:12px;min-height:44px}
.apo .rw .t{flex:1;min-width:0;line-height:1.3}.apo .rw small{display:block;font-size:.82em;color:var(--e-add-page-options-label)}
.apo .tg{position:relative;flex:none;width:51px;height:31px;border-radius:999px;background:var(--e-add-page-options-track);
box-shadow:inset 0 0 0 1.5px var(--e-add-page-options-edge)}
.apo .tg i{position:absolute;top:3px;inset-inline-start:3px;width:25px;height:25px;border-radius:999px;background:var(--e-add-page-options-edge);
transition:inset-inline-start .3s var(--spring)}
.apo .tg.on{background:var(--e-add-page-options-switch-on);box-shadow:none}
.apo .tg.on i{inset-inline-start:23px;background:var(--e-add-page-options-knob)}
.apo .tps{display:flex;gap:12px;align-items:flex-start}
.apo .tp{display:grid;justify-items:center;gap:5px;font:500 calc(var(--fs,15px)*.8)/1.2 var(--ui)}
.apo .tp i{display:block;width:44px;height:62px;background-color:var(--e-add-page-options-tile-page);
background-image:repeating-linear-gradient(to bottom,transparent 0 6px,var(--e-add-page-options-tile-line) 6px 7px);background-position:0 9px;
box-shadow:inset 0 0 0 1px var(--e-add-page-options-edge)}
.apo .tp.imp{color:var(--e-add-page-options-import);font-weight:600}
.apo .tp.imp i{background:none;display:grid;place-items:center;box-shadow:inset 0 0 0 1.5px var(--e-add-page-options-import)}
.apo .tp.imp svg{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round}
.apo .sum{font-size:.86em;color:var(--e-add-page-options-label)}
.apo .go{display:flex;align-items:center;justify-content:center;min-height:44px;padding:0 20px;font-weight:600;cursor:pointer;
background:var(--e-add-page-options-button);color:var(--e-add-page-options-button-label);transition:transform .12s ease-out;position:relative}
.apo .go::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-add-page-options-button-label);opacity:0}
/* iOS: rounded sections, 9 pt segment corners as UISegmentedControl, capsule button that scales to 0.97. */
.apo.p-apple .seg{border-radius:9px}.apo.p-apple .seg span{border-radius:7px}.apo.p-apple .go{border-radius:999px}
.apo.p-apple .tp i{border-radius:4px}.apo.p-apple .go.pressed{transform:scale(.97)}
/* Material 3: segmented buttons are a full-round outlined row; the switch is the M3 switch (drawn here in the same tokens). */
.apo.p-android .seg{border-radius:999px;padding:0;gap:0;background:none;box-shadow:inset 0 0 0 1px var(--e-add-page-options-edge)}
.apo.p-android .seg span{border-radius:0;min-height:40px}.apo.p-android .seg span:first-child{border-start-start-radius:999px;border-end-start-radius:999px}
.apo.p-android .seg span:last-child{border-start-end-radius:999px;border-end-end-radius:999px}
.apo.p-android .seg span.sel{background:var(--e-add-page-options-track);box-shadow:inset 0 0 0 1px var(--e-add-page-options-edge)}
.apo.p-android .tg{width:52px;height:32px}.apo.p-android .tg i{top:8px;inset-inline-start:8px;width:16px;height:16px}
.apo.p-android .tg.on i{top:4px;inset-inline-start:24px;width:24px;height:24px}
.apo.p-android .go{border-radius:999px;min-height:40px;font-weight:500}.apo.p-android .go.pressed::after{opacity:.1}
.apo.p-android .tp i{border-radius:6px}
/* HarmonyOS: capsule SegmentButton, 40 vp capsule button with the press effect. */
.apo.p-harmony .seg{border-radius:999px}.apo.p-harmony .seg span{border-radius:999px}
.apo.p-harmony .tg{width:40px;height:24px}.apo.p-harmony .tg i{top:2px;inset-inline-start:2px;width:20px;height:20px}
.apo.p-harmony .tg.on i{inset-inline-start:18px}
.apo.p-harmony .go{border-radius:999px;min-height:40px;font-weight:500}.apo.p-harmony .go.pressed::after{opacity:.1}
.apo.p-harmony .tp i{border-radius:6px}
"""

PORTRAIT = '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="7" y="4" width="10" height="16" rx="1.5"/></svg>'
LANDSCAPE = '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="4" y="7" width="16" height="10" rx="1.5"/></svg>'
CK = '<svg class="ck" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'
PLUS = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14 M5 12h14"/></svg>'


def seg(items, selected, rtl, *, dis=False, label="") -> str:
    out = "".join(f'<span class="{classes(i == selected and "sel")}" role="radio" aria-checked="{str(i == selected).lower()}">'
                  f'{CK if i == selected else ""}{icon}{tr(t, rtl)}</span>' for i, (t, icon) in enumerate(items))
    d = ' aria-disabled="true"' if dis else ""
    return f'<div class="{classes("seg", dis and "dis")}" role="radiogroup" aria-label="{tr(label, rtl)}"{d}>{out}</div>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    dark = state == "selected"
    endless = state == "disabled"
    target = {"hover": "hover", "focused": "focused"}.get(state, "")
    wt = ' data-toggle="sel"' if state == "rest" else ""
    white = f'<span class="sw white{" sel" if not dark else ""}" role="radio" aria-checked="{str(not dark).lower()}" aria-label="{tr("White", rtl)}"{wt}></span>'
    data = ' data-toggle="sel" data-press' if state == "rest" else ""
    darksw = (f'<span class="{classes("sw dark", dark and "sel", target)}" role="radio" aria-checked="{str(dark).lower()}" '
              f'aria-label="{tr("Dark", rtl)}"{data}></span>')
    sizes = seg([("A4", ""), ("Letter", ""), ("A5", ""), ("Endless", "")], 3 if endless else 0, rtl, label="Size")
    orient = seg([("Portrait", PORTRAIT), ("Landscape", LANDSCAPE)], 0, rtl, dis=endless, label="Orientation")
    on = dark
    tg = f'<span class="{classes("tg", on and "on")}" role="switch" aria-checked="{str(on).lower()}"><i></i></span>'
    summary = ("Lined, dark, A4, portrait, after this page" if dark else
               "Lined, white, endless, after this page" if endless else "Lined, white, A4, portrait, after this page")
    go = classes("go", state == "pressed" and "pressed")
    return (f'<div class="apo p-{platform}">'
            f'<div><div class="lb">{tr("Paper color", rtl)}</div><div class="sws" role="radiogroup">{white}{darksw}</div></div>'
            f'<div><div class="lb">{tr("Size", rtl)}</div>{sizes}</div>'
            f'<div><div class="lb">{tr("Orientation", rtl)}</div>{orient}</div>'
            f'<div class="rw"><span class="t">{tr("Use for new pages", rtl)}<small>{tr("In this notebook", rtl)}</small></span>{tg}</div>'
            f'<div><div class="lb">{tr("My templates", rtl)}</div><div class="tps">'
            f'<span class="tp" role="button"><i></i>{tr("Lab report", rtl)}</span><span class="tp" role="button"><i></i>{tr("Week plan", rtl)}</span>'
            f'<span class="tp imp" role="button"><i>{PLUS}</i>{tr("Import", rtl)}</span></div></div>'
            f'<div class="sum">{tr(summary, rtl)}</div>'
            f'<span class="{go}" role="button">{tr("Add page", rtl)}</span></div>')
