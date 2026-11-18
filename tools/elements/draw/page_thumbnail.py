# SPDX-License-Identifier: GPL-3.0-or-later
"""Page thumbnail: a page in the Pages panel, the page overview, Bookmarks and version previews."""

from ._common import classes, esc

AR = {
    "46": "٤٦", "47": "٤٧", "48": "٤٨", "45": "٤٥", "41": "٤١",
    "Page": "صفحة", "This page": "هذه الصفحة",
    "Lab 4: the pendulum": "المختبر ٤: البندول", "Lab 3: springs": "المختبر ٣: النوابض",
    "p. 47": "ص ٤٧", "p. 41": "ص ٤١",
    "Today 12:30": "اليوم ١٢:٣٠", "Yesterday": "أمس", "Oct 25": "٢٥ أكتوبر",
    "Page menu": "قائمة الصفحة",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.pth-row{display:flex;flex-wrap:wrap;gap:16px 14px;align-items:flex-start;padding:4px 2px}
.pth-row.ov{padding:14px;border-radius:14px;background:var(--c-surface-sunken)}
.pth{position:relative;display:grid;justify-items:center;gap:6px;cursor:pointer;font:500 calc(var(--fs,15px)*.8)/1.2 var(--ui);
color:var(--e-page-thumbnail-number);font-variant-numeric:tabular-nums}
.pth .pg{position:relative;display:block;width:76px;height:107px;overflow:hidden;background-color:var(--e-page-thumbnail-page);
background-image:repeating-linear-gradient(to bottom,transparent 0 8px,var(--e-page-thumbnail-line) 8px 9px);background-position:0 12px;
box-shadow:inset 0 0 0 1px var(--e-page-thumbnail-edge);transition:transform .2s var(--spring),box-shadow .2s var(--spring)}
.pth .pg svg.ink{position:absolute;inset:0;width:100%;height:100%}
.pth .pg::after{content:"";position:absolute;inset:0;background:var(--e-page-thumbnail-number);opacity:0;transition:opacity .12s}
.pth .rib{position:absolute;top:0;inset-inline-end:8px;width:10px;height:17px;background:var(--e-page-thumbnail-ribbon);
clip-path:polygon(0 0,100% 0,100% 100%,50% 74%,0 100%)}
.pth.cur{color:var(--e-page-thumbnail-number-current);font-weight:700}
.pth.cur .pg{box-shadow:inset 0 0 0 1px var(--e-page-thumbnail-edge),0 0 0 3px var(--e-page-thumbnail-ring)}
.pth .ck{position:absolute;bottom:-7px;inset-inline-end:-7px;width:22px;height:22px;border-radius:999px;display:grid;place-items:center;
background:var(--e-page-thumbnail-check-fill);color:var(--e-page-thumbnail-check);transform:scale(0);transition:transform .2s var(--spring)}
.pth .ck svg{width:14px;height:14px;fill:none;stroke:currentColor;stroke-width:3;stroke-linecap:round;stroke-linejoin:round}
.pth .pw{position:relative;display:block;width:max-content}
.pth.chosen .pg{box-shadow:inset 0 0 0 1px var(--e-page-thumbnail-edge),0 0 0 3px var(--e-page-thumbnail-ring)}
.pth.chosen .ck{transform:scale(1)}
.pth.focused .pg{outline:2px solid var(--e-page-thumbnail-focus);outline-offset:4px}
.pth.dis{cursor:default;color:var(--e-page-thumbnail-disabled)}
.pth.dis .pg{box-shadow:inset 0 0 0 1px var(--e-page-thumbnail-disabled)}
.pth .no{display:inline-flex;align-items:center;gap:2px}
.pth .chev{display:inline-grid;place-items:center;width:44px;height:28px;margin-inline-end:-14px;color:var(--e-page-thumbnail-chevron)}
.pth .chev svg{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.pth-bm{display:grid;gap:2px;width:100%;max-width:360px}
.pth-bm .row{display:flex;align-items:center;gap:12px;min-height:64px;padding:6px 8px}
.pth-bm .pth .pg{width:40px;height:57px}
.pth-bm .pth .rib{width:7px;height:12px;inset-inline-end:5px}
.pth-bm b{display:block;font:600 calc(var(--fs,15px)*1)/1.3 var(--ui);color:var(--e-page-thumbnail-title)}
.pth-bm small{font-size:calc(var(--fs,15px)*.85);color:var(--e-page-thumbnail-number);font-variant-numeric:tabular-nums}
/* iPad and iPhone: 4 pt page corners; holding lifts the page 1.03 with a shadow (our own, as the system's drag lift). */
.p-apple .pth .pg{border-radius:4px}
.p-apple .pth.pressed .pg{transform:scale(1.03);box-shadow:inset 0 0 0 1px var(--e-page-thumbnail-edge),0 8px 18px rgba(0,0,0,.2)}
.p-apple .pth.hover .pg::after{opacity:.05}
/* Material 3: 8 dp corners on the page, ripple state layer on hover and press; long press lifts it for the menu. */
.p-android .pth .pg{border-radius:8px}
.p-android .pth.hover .pg::after{opacity:.08}.p-android .pth.pressed .pg::after{opacity:.1}
.p-android .pth.pressed .pg{transform:scale(1.03)}
/* HarmonyOS: 8 vp corners; the system press effect darkens. */
.p-harmony .pth .pg{border-radius:8px}
.p-harmony .pth.hover .pg::after{opacity:.05}.p-harmony .pth.pressed .pg::after{opacity:.1}
.p-harmony .pth.pressed .pg{transform:scale(1.03)}
"""

INK = ('<svg class="ink" viewBox="0 0 120 170" aria-hidden="true"><path d="M18 34c10-6 22 6 32-2s18-4 26 2 18-6 26 0'
       'M18 58c14-4 20 4 34-1s22 3 30-2M18 82c8-3 16 3 26-1" fill="none" stroke="var(--e-page-thumbnail-ink)" '
       'stroke-width="3" stroke-linecap="round"/></svg>')
CHECK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'
CHEVRON = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 9.5l6 6 6-6"/></svg>'

VARIANT_STATES = [
    ("current", "Pages panel: the page you are on"),
    ("v-overview", "Page overview: choosing pages"),
    ("v-phone", "iPhone and phones: page menu chevron"),
    ("v-bookmarks", "Bookmarks"),
    ("v-versions", "Version previews"),
]


def thumb(num, rtl, *, cls="", rib=False, caption=None, chev=False, aria_extra="", data="", width=None) -> str:
    label = f'{tr("Page", rtl)} {tr(num, rtl)}'
    cap = caption if caption is not None else tr(num, rtl)
    chev_html = (f'<span class="chev" role="button" aria-label="{tr("Page menu", rtl)}">{CHEVRON}</span>' if chev else "")
    return (f'<span class="{classes("pth", cls)}" role="button" aria-label="{label}"{aria_extra}{data}>'
            f'<span class="pw"><span class="pg">{INK}{"<span class=rib></span>" if rib else ""}</span>'
            f'<span class="ck">{CHECK}</span></span><span class="no">{cap}{chev_html}</span></span>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = f"p-{platform}"
    if state == "v-overview":
        items = [("45", ""), ("46", "chosen"), ("47", "chosen"), ("48", "")]
        body = "".join(thumb(n, rtl, cls=c, rib=n == "46", aria_extra=f' aria-pressed="{str(bool(c)).lower()}"')
                       for n, c in items)
        return f'<div class="pth-row ov {p}" role="list">{body}</div>'
    if state == "v-phone":
        body = "".join(thumb(n, rtl, cls="cur" if n == "47" else "", rib=n == "46", chev=True) for n in ("46", "47", "48"))
        return f'<div class="pth-row {p}" role="list">{body}</div>'
    if state == "v-bookmarks":
        rows = [("Lab 4: the pendulum", "p. 47", "47"), ("Lab 3: springs", "p. 41", "41")]
        body = "".join(f'<div class="row" role="button">{thumb(n, rtl, rib=True, caption="")}<span><b>{tr(h, rtl)}</b>'
                       f'<small>{tr(pg, rtl)}</small></span></div>' for h, pg, n in rows)
        return f'<div class="pth-bm {p}" role="list">{body}</div>'
    if state == "v-versions":
        caps = ["Today 12:30", "Yesterday", "Oct 25"]
        body = "".join(thumb("47", rtl, cls="cur" if i == 0 else "", caption=tr(c, rtl)) for i, c in enumerate(caps))
        return f'<div class="pth-row {p}" role="list">{body}</div>'
    out = []
    for n in ("46", "47", "48"):
        target = n == "47"
        cls, extra, data, cap = "", "", "", None
        if target:
            cls = {"current": "cur", "chosen": "chosen", "hover": "hover", "pressed": "pressed",
                   "focused": "focused", "disabled": "dis"}.get(state, "")
            if state == "current":
                extra = ' aria-current="page"'
            if state == "chosen":
                extra = ' aria-pressed="true"'
            if state == "disabled":
                extra = ' aria-disabled="true"'
                cap = f'{tr(n, rtl)} · {tr("This page", rtl)}'
            if state == "rest":
                data = ' data-toggle="cur" data-press'
        out.append(thumb(n, rtl, cls=cls, rib=n == "46", caption=cap, aria_extra=extra, data=data))
    return f'<div class="pth-row {p}" role="list">{"".join(out)}</div>'
