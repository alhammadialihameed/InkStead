# SPDX-License-Identifier: GPL-3.0-or-later
"""Camera controls: the scan camera's bars, shutter, filter menu, last page with its count and the page outline."""

from ._common import classes, esc

AR = {
    "Cancel": "إلغاء",
    "Flash": "الفلاش",
    "Grid": "الشبكة",
    "Original": "الأصل",
    "Grayscale": "تدرّج رمادي",
    "Black and white": "أبيض وأسود",
    "Auto": "تلقائي",
    "Save": "حفظ",
    "Hold still: the page is found": "اثبت: وُجدت الصفحة",
    "Page 4 taken": "أُخذت الصفحة 4",
    "No page found. Turn on the flash or move closer.": "لم توجد صفحة. شغّل الفلاش أو اقترب.",
    "Take page": "التقاط صفحة",
    "4 pages, open review": "4 صفحات، فتح المراجعة",
    "Filter for new pages": "مرشّح الصفحات الجديدة",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.cc{position:relative;width:100%;max-width:330px;min-width:0;container-type:inline-size;border-radius:var(--r-dev);overflow:hidden;font-family:var(--ui);
background:var(--e-camera-controls-view);color:var(--e-camera-controls-label)}
.cc svg{fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.cc-bar{display:flex;align-items:center;gap:4px;padding:6px 8px;background:var(--e-camera-controls-bar)}
.cc-bar .sp{flex:1}
.cc-txt{font:500 calc(var(--fs,17px)*.9)/1.2 var(--ui);color:var(--e-camera-controls-label);min-height:var(--t);display:inline-flex;align-items:center;padding:0 6px;border-radius:999px;position:relative}
.cc-tool{width:var(--t);height:var(--t);border-radius:50%;display:inline-grid;place-items:center;position:relative;color:var(--e-camera-controls-label)}
.cc-tool svg{width:22px;height:22px}
.cc-tool.on{background:var(--e-camera-controls-tool-on);color:var(--e-camera-controls-tool-on-icon)}
.cc-chip{display:inline-flex;align-items:center;gap:4px;min-height:32px;padding:0 10px;border-radius:999px;position:relative;
font:500 calc(var(--fs,17px)*.8)/1 var(--ui);color:var(--e-camera-controls-label);box-shadow:inset 0 0 0 1px var(--e-camera-controls-thumb-edge)}
.cc-chip svg{width:14px;height:14px}
@container (max-width:300px){.cc-chip .nm,.cc-chip .cv{display:none}.cc-chip{padding:0 8px}}
.cc .hover::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-camera-controls-label);opacity:.1}
.cc-view{position:relative;height:190px}
.cc-view svg.pg{position:absolute;inset:0;width:100%;height:100%}
.cc-view .paper{fill:var(--e-camera-controls-paper)}
.cc-view .txl{stroke:var(--e-camera-controls-view);stroke-width:3}
.cc-view .ol{stroke:var(--e-camera-controls-outline);stroke-width:2.5;fill:none;transition:opacity .12s}
.cc-view .ol circle{fill:var(--e-camera-controls-outline);stroke:none}
.cc.nopage .cc-view .ol{opacity:0}
.cc-menu{position:absolute;top:50px;inset-inline-start:50%;width:190px;margin-inline-start:-95px;padding:4px;border-radius:14px;
background:var(--e-camera-controls-menu);box-shadow:inset 0 0 0 1px var(--e-camera-controls-menu-edge),0 8px 24px rgba(0,0,0,.28);z-index:2}
.cc-menu .mi{display:flex;align-items:center;gap:10px;min-height:40px;padding:0 10px;font-size:calc(var(--fs,17px)*.88);color:var(--e-camera-controls-label)}
.cc-menu .mi svg{width:18px;height:18px;color:var(--e-camera-controls-check)}
.cc-menu .mi .ck{width:18px;display:inline-grid}
.cc-menu .gl{padding:6px 10px 4px;font-size:calc(var(--fs,17px)*.7);color:var(--e-camera-controls-line)}
.cc-foot{display:grid;gap:8px;padding:8px 12px 12px;background:var(--e-camera-controls-bar)}
.cc-line{display:flex;align-items:center;justify-content:center;gap:6px;text-align:center;min-height:20px;
font-size:calc(var(--fs,17px)*.78);line-height:1.3;color:var(--e-camera-controls-line);transition:opacity .2s}
.cc-line svg{width:16px;height:16px}
.cc.nopage .cc-line{color:var(--e-camera-controls-warning)}
.cc-row{display:grid;grid-template-columns:1fr auto 1fr;align-items:center}
.cc-thumb{justify-self:start;position:relative;width:40px;height:54px;border-radius:6px;background:var(--e-camera-controls-paper);
box-shadow:inset 0 0 0 1.5px var(--e-camera-controls-thumb-edge);transition:opacity .3s var(--spring),transform .3s var(--spring)}
.cc-thumb::before{content:"";position:absolute;inset:12px 8px auto 8px;height:18px;
background:repeating-linear-gradient(to bottom,var(--e-camera-controls-view) 0 2px,transparent 2px 6px)}
.cc-thumb i{position:absolute;top:-7px;inset-inline-end:-9px;min-width:22px;height:22px;padding:0 6px;border-radius:11px;display:grid;place-items:center;
font:700 12px/1 var(--ui);font-style:normal;background:var(--e-camera-controls-count-fill);color:var(--e-camera-controls-count-label)}
.cc-shutter{justify-self:center;position:relative;width:var(--sh);height:var(--sh);border-radius:50%;
box-shadow:inset 0 0 0 var(--ring) var(--e-camera-controls-shutter);display:grid;place-items:center;transition:transform .12s ease-out}
.cc-shutter::before{content:"";width:calc(var(--sh) - var(--ring)*2 - var(--gap)*2);height:calc(var(--sh) - var(--ring)*2 - var(--gap)*2);
border-radius:50%;background:var(--e-camera-controls-shutter);transition:transform .12s ease-out}
.cc-shutter.pressed::before{transform:scale(.86)}
.cc-shutter.focused{outline:2px solid var(--e-camera-controls-focus);outline-offset:2px}
.cc-shutter.dis{box-shadow:inset 0 0 0 var(--ring) var(--e-camera-controls-disabled)}
.cc-shutter.dis::before{background:var(--e-camera-controls-disabled)}
.cc-save{justify-self:end;display:inline-flex;align-items:center;min-height:40px;padding:0 18px;border-radius:999px;
font:600 calc(var(--fs,17px)*.88)/1 var(--ui);background:var(--e-camera-controls-save-fill);color:var(--e-camera-controls-save-label);
transition:opacity .3s var(--spring)}
.cc:not(.taken) .cc-thumb{opacity:0;transform:scale(.6)}
.cc:not(.taken) .cc-save{opacity:0}
/* iPad and iPhone: Cancel in words, 36 pt round tools, a 66 pt shutter with a white ring; Save is a capsule. */
.cc.p-apple{--r-dev:16px;--t:36px;--sh:66px;--ring:4px;--gap:3px}
/* Material 3: Close icon, 40 dp icon buttons in 48 dp targets, a 72 dp shutter, the filter as an outlined assist chip (8 dp corners). */
.cc.p-android{--r-dev:20px;--t:40px;--sh:72px;--ring:4px;--gap:4px}
.cc.p-android .cc-chip{border-radius:8px}
/* HarmonyOS: Close icon, 40 vp tools, a 64 vp shutter with a thin ring. */
.cc.p-harmony{--r-dev:24px;--t:40px;--sh:64px;--ring:3px;--gap:4px}
"""

I = {
    "close": '<path d="M6 6l12 12 M18 6L6 18"/>',
    # Drawn here (not in design/icons): flash, grid, filter, auto, check.
    "flash": '<path d="M13 3L5.5 13.5H11L10 21l7.5-10.5H12z"/>',
    "grid": '<path d="M4 4h16v16H4z M9.33 4v16 M14.67 4v16 M4 9.33h16 M4 14.67h16"/>',
    "filter": '<path d="M12 4a8 8 0 1 0 0 16a8 8 0 1 0 0-16z M12 4v16 M12 4a8 8 0 0 1 0 16"/>',
    "auto": '<path d="M4 8V4h4 M16 4h4v4 M20 16v4h-4 M8 20H4v-4 M9 15l3-7 3 7 M10 13h4"/>',
    "check": '<path d="M5 12.5l4.5 4.5L19 7.5" stroke-width="2.2"/>',
    "alert": '<path d="M12 4l9 16H3z M12 10v4 M12 17h.01"/>',
    "chev": '<path d="M6 9.5l6 6 6-6"/>',
}


def ic(name: str) -> str:
    return f'<svg viewBox="0 0 24 24" aria-hidden="true">{I[name]}</svg>'


VARIANT_STATES = [
    ("open", "Shutter and page outline"),
    ("filter-menu", "Filter menu"),
    ("taken", "Last page with count"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    taken = state in ("taken", "flash-on", "filter-menu", "hover", "shutter-pressed", "shutter-focused", "no-page")
    nopage = state == "no-page"
    root = classes("cc", f"p-{platform}", taken and "taken", nopage and "nopage")
    flash = state == "flash-on"
    if platform == "apple":
        cancel = f'<span class="cc-txt" role="button">{tr("Cancel", rtl)}</span>'
    else:
        cancel = f'<span class="cc-tool" role="button" aria-label="{tr("Cancel", rtl)}">{ic("close")}</span>'
    filt = tr("Grayscale" if state == "filter-menu" else "Original", rtl)
    top = (f'<div class="cc-bar">{cancel}<span class="sp"></span>'
           f'<span class="{classes("cc-tool", flash and "on")}" role="switch" aria-checked="{str(flash).lower()}" '
           f'aria-label="{tr("Flash", rtl)}">{ic("flash")}</span>'
           f'<span class="cc-tool" role="switch" aria-checked="false" aria-label="{tr("Grid", rtl)}">{ic("grid")}</span>'
           f'<span class="{classes("cc-chip", state == "hover" and "hover")}" role="button" '
           f'aria-label="{tr("Filter for new pages", rtl)}: {filt}">{ic("filter")}<span class="nm">{filt}</span>'
           f'<span class="cv">{ic("chev")}</span></span>'
           f'<span class="sp"></span><span class="cc-tool on" role="switch" aria-checked="true" '
           f'aria-label="{tr("Auto", rtl)}">{ic("auto")}</span></div>')
    view = ('<div class="cc-view"><svg class="pg" viewBox="0 0 330 190" preserveAspectRatio="none" aria-hidden="true">'
            '<polygon class="paper" points="92,24 246,34 258,170 78,164"/>'
            '<path class="txl" d="M106 52l120 7 M106 66l124 7 M105 80l100 6 M104 98l126 7 M103 112l112 6 M102 126l122 7"/>'
            '<g class="ol"><polygon points="92,24 246,34 258,170 78,164"/><circle cx="92" cy="24" r="4"/>'
            '<circle cx="246" cy="34" r="4"/><circle cx="258" cy="170" r="4"/><circle cx="78" cy="164" r="4"/></g></svg></div>')
    menu = ""
    if state == "filter-menu":
        rows = "".join(
            f'<div class="mi" role="menuitemradio" aria-checked="{str(n == "Grayscale").lower()}"><span class="ck">'
            f'{ic("check") if n == "Grayscale" else ""}</span>{tr(n, rtl)}</div>'
            for n in ("Original", "Grayscale", "Black and white"))
        menu = f'<div class="cc-menu" role="menu"><div class="gl">{tr("Filter for new pages", rtl)}</div>{rows}</div>'
    if nopage:
        line = f'{ic("alert")}{tr("No page found. Turn on the flash or move closer.", rtl)}'
    elif taken:
        line = tr("Page 4 taken", rtl)
    else:
        line = tr("Hold still: the page is found", rtl)
    shutter = classes("cc-shutter", state == "shutter-pressed" and "pressed", state == "shutter-focused" and "focused",
                      nopage and "dis")
    dis = ' aria-disabled="true"' if nopage else ""
    foot = (f'<div class="cc-foot"><div class="cc-line">{line}</div><div class="cc-row">'
            f'<span class="cc-thumb" role="button" aria-label="{tr("4 pages, open review", rtl)}"><i>4</i></span>'
            f'<span class="{shutter}" role="button" aria-label="{tr("Take page", rtl)}"{dis} data-press></span>'
            f'<span class="cc-save" role="button">{tr("Save", rtl)}</span></div></div>')
    return f'<div class="{root}" data-toggle="taken">{top}{view}{menu}{foot}</div>'
