# SPDX-License-Identifier: GPL-3.0-or-later
"""Crop handles: the four corners of a scanned page, and the crop frame of an image."""

from ._common import classes, esc

AR = {
    "Edges found": "وُجدت الحواف",
    "Crop set by hand": "القص مضبوط يدويًا",
    "No page edges found. Drag the corners instead.": "لم توجد حواف للصفحة. اسحب الزوايا بدلًا من ذلك.",
    "Find edges": "إيجاد الحواف",
    "Whole photo": "الصورة كاملة",
    "Done": "تم",
    "Free": "حر",
    "Square": "مربع",
    "Rotate": "تدوير",
    "Top left corner": "الزاوية العلوية اليسرى",
    "Top right corner": "الزاوية العلوية اليمنى",
    "Bottom right corner": "الزاوية السفلية اليمنى",
    "Bottom left corner": "الزاوية السفلية اليسرى",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.ch{width:100%;max-width:330px;min-width:0;display:grid;gap:10px;font-family:var(--ui)}
.ch svg.i{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.ch-ph{position:relative;height:200px;border-radius:var(--r-ph);overflow:visible}
.ch-ph svg.art{position:absolute;inset:0;width:100%;height:100%;border-radius:var(--r-ph)}
.ch-ph .desk{fill:var(--e-crop-handles-desk)}
.ch-ph .paper{fill:var(--e-crop-handles-photo)}
.ch-ph .txl{stroke:var(--e-crop-handles-desk);stroke-width:3;fill:none}
.ch-ph .edge{fill:none;stroke:var(--e-crop-handles-edge);stroke-width:2;transition:all .3s var(--spring)}
.ch-ph .grid{stroke:var(--e-crop-handles-grid);stroke-width:1;fill:none}
.ch-ph .shade{fill:var(--c-scrim)}
/* Corner handles of a scan: a page-colored dot with a lasso ring; the one being dragged fills. */
.ch-ph .e2{opacity:0}.ch-ph.whole .e1{opacity:0}.ch-ph.whole .e2{opacity:1}
.ch-h{position:absolute;left:var(--x);top:var(--y);width:var(--hs);height:var(--hs);margin:calc(var(--hs)/-2) 0 0 calc(var(--hs)/-2);border-radius:50%;
background:var(--e-crop-handles-handle-fill);box-shadow:inset 0 0 0 2px var(--e-crop-handles-handle),0 1px 3px rgba(0,0,0,.25);
transition:left .3s var(--spring),top .3s var(--spring),width .2s,height .2s,margin .2s}
.ch-ph.whole .ch-h{left:var(--wx);top:var(--wy)}
.ch-h.hover{--hs:calc(var(--hs0) + 6px)}
.ch-h.act{--hs:calc(var(--hs0) + 6px);background:var(--e-crop-handles-handle)}
.ch-h.focused{outline:2px solid var(--e-crop-handles-handle-focus);outline-offset:2px}
.ch-loupe{position:absolute;width:76px;height:76px;border-radius:50%;overflow:hidden;background:var(--e-crop-handles-photo);
box-shadow:inset 0 0 0 2px var(--e-crop-handles-handle),0 4px 12px rgba(0,0,0,.25)}
.ch-loupe svg{width:100%;height:100%}
.ch-loupe .txl{stroke:var(--e-crop-handles-desk);stroke-width:5;fill:none}
.ch-loupe .desk{fill:var(--e-crop-handles-desk)}
.ch-loupe .edge{stroke:var(--e-crop-handles-edge);stroke-width:3;fill:none}
.ch-loupe .cross{stroke:var(--e-crop-handles-handle);stroke-width:2}
/* Image crop: L-shaped corner brackets and short bars on the edges, in the edge color. */
.ch-br{position:absolute;width:22px;height:22px;border:0 solid var(--e-crop-handles-handle)}
.ch-br.tl{border-width:4px 0 0 4px}.ch-br.tr{border-width:4px 4px 0 0}.ch-br.bl{border-width:0 0 4px 4px}.ch-br.br{border-width:0 4px 4px 0}
.ch-mid{position:absolute;background:var(--e-crop-handles-handle);border-radius:2px}
.ch-line{display:flex;gap:6px;align-items:center;justify-content:center;text-align:center;min-height:22px;
font-size:calc(var(--fs,17px)*.82);line-height:1.3;color:var(--e-crop-handles-line)}
.ch-line.warn{color:var(--e-crop-handles-warning)}
.ch-acts{display:flex;flex-wrap:wrap;align-items:center;gap:6px}
.ch-acts .sp{flex:1}
.ch-q{display:inline-flex;align-items:center;gap:6px;min-height:40px;padding:0 10px;border-radius:999px;
font:600 calc(var(--fs,17px)*.82)/1.2 var(--ui);color:var(--e-crop-handles-action)}
.ch-q.dis{color:var(--e-crop-handles-disabled)}
.ch-done{display:inline-flex;align-items:center;min-height:40px;padding:0 18px;border-radius:999px;
font:600 calc(var(--fs,17px)*.82)/1 var(--ui);background:var(--e-crop-handles-done-fill);color:var(--e-crop-handles-done-label)}
.ch-rat{display:inline-flex;align-items:center;min-height:36px;padding:0 12px;border-radius:var(--r-chip);
font:500 calc(var(--fs,17px)*.8)/1 var(--ui);color:var(--e-crop-handles-ratio)}
.ch-rat.sel{background:var(--e-crop-handles-ratio-fill);color:var(--e-crop-handles-ratio-label);
box-shadow:inset 0 0 0 1.5px var(--e-crop-handles-ratio-edge);font-weight:600}
.ch-rat.focused{outline:2px solid var(--e-crop-handles-focus);outline-offset:2px}
.ch-ico{width:40px;height:40px;display:inline-grid;place-items:center;color:var(--e-crop-handles-ratio)}
.ch-ico svg.i{width:22px;height:22px}
/* iPad and iPhone: 22 pt corner handles, 12 pt photo corners, capsule buttons. */
.ch.p-apple{--hs0:22px;--hs:22px;--r-ph:12px;--r-chip:999px}
/* Material 3: 24 dp handles, 16 dp photo corners, ratio chips as filter chips with 8 dp corners. */
.ch.p-android{--hs0:24px;--hs:24px;--r-ph:16px;--r-chip:8px}
/* HarmonyOS: 22 vp handles, 16 vp corners, capsule chips. */
.ch.p-harmony{--hs0:22px;--hs:22px;--r-ph:16px;--r-chip:999px}
"""

ROTATE = '<svg class="i" viewBox="0 0 24 24" aria-hidden="true"><path d="M4.5 12a7.5 7.5 0 1 0 2.2-5.3 M4.5 4.5v4h4"/></svg>'
ALERT = '<svg class="i" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 4l9 16H3z M12 10v4 M12 17h.01"/></svg>'

VARIANT_STATES = [("scan", "Crop a scan"), ("image", "Crop an image")]

# Corners of the found page, in % of the photo box (left, top).
FOUND = [(24, 12), (77, 15), (80, 88), (20, 85)]
WHOLE = [(4, 5), (96, 5), (96, 95), (4, 95)]
NAMES = ["Top left corner", "Top right corner", "Bottom right corner", "Bottom left corner"]


def scan(state: str, platform: str, rtl: bool) -> str:
    pts = WHOLE if state == "no-edges" else FOUND
    if state == "dragging":
        pts = [(18, 8)] + pts[1:]
    poly = " ".join(f"{x * 3.3:.0f},{y * 2:.0f}" for x, y in pts)
    whole = " ".join(f"{x * 3.3:.0f},{y * 2:.0f}" for x, y in WHOLE)
    art = ('<svg class="art" viewBox="0 0 330 200" preserveAspectRatio="none" aria-hidden="true">'
           '<rect class="desk" width="330" height="200"/><rect class="paper" x="13" y="10" width="304" height="180"/>'
           '<path class="txl" d="M100 52h140 M98 70h150 M96 88h120 M94 110h156 M92 128h130 M90 146h150"/>'
           f'<polygon class="edge e1" points="{poly}"/><polygon class="edge e2" points="{whole}"/></svg>')
    hs = []
    for i, ((x, y), n) in enumerate(zip(pts, NAMES)):
        cls = classes("ch-h", state == "hover" and i == 2 and "hover", state == "dragging" and i == 0 and "act",
                      state == "focused" and i == 1 and "focused")
        wx, wy = WHOLE[i]
        hs.append(f'<span class="{cls}" style="--x:{x}%;--y:{y}%;--wx:{wx}%;--wy:{wy}%" role="button" '
                  f'aria-label="{tr(n, rtl)}"></span>')
    loupe = ""
    if state == "dragging":
        loupe = ('<span class="ch-loupe" style="left:34%;top:-4%" aria-hidden="true"><svg viewBox="0 0 76 76">'
                 '<rect class="desk" width="76" height="22"/><rect class="desk" width="18" height="76"/>'
                 '<path class="txl" d="M48 54h40 M44 70h40"/><path class="edge" d="M20 24L80 30 M20 24L16 80"/>'
                 '<path class="cross" d="M38 30v16 M30 38h16"/></svg></span>')
    if state == "no-edges":
        line = f'<div class="ch-line warn">{ALERT}{tr("No page edges found. Drag the corners instead.", rtl)}</div>'
    elif state == "dragging":
        line = f'<div class="ch-line">{tr("Crop set by hand", rtl)}</div>'
    else:
        line = f'<div class="ch-line">{tr("Edges found", rtl)}</div>'
    find_dis = state == "no-edges"
    q = classes("ch-q", find_dis and "dis")
    aria = ' aria-disabled="true"' if find_dis else ""
    acts = (f'<div class="ch-acts"><span class="{q}" role="button"{aria}>{tr("Find edges", rtl)}</span>'
            f'<span class="{q}" role="button"{aria}>{tr("Whole photo", rtl)}</span>'
            f'<span class="sp"></span><span class="ch-done" role="button">{tr("Done", rtl)}</span></div>')
    return f'<div class="ch-ph" data-toggle="whole">{art}{"".join(hs)}{loupe}</div>{line}{acts}'


def image(state: str, platform: str, rtl: bool) -> str:
    art = ('<svg class="art" viewBox="0 0 330 200" preserveAspectRatio="none" aria-hidden="true">'
           '<rect class="paper" width="330" height="200"/>'
           '<path class="desk" d="M0 150l70-50 60 40 70-70 130 90v40H0z"/><circle class="desk" cx="250" cy="50" r="18"/>'
           '<path class="shade" d="M0 0h330v200H0z M75 10v180h180V10z" fill-rule="evenodd"/>'
           '<rect class="edge" x="75" y="10" width="180" height="180"/>'
           '<path class="grid" d="M135 10v180 M195 10v180 M75 70h180 M75 130h180"/></svg>')
    br = ('<span class="ch-br tl" style="left:calc(22.7% - 4px);top:1px"></span>'
          '<span class="ch-br tr" style="left:calc(77.3% - 18px);top:1px"></span>'
          '<span class="ch-br bl" style="left:calc(22.7% - 4px);top:calc(95% - 18px)"></span>'
          '<span class="ch-br br" style="left:calc(77.3% - 18px);top:calc(95% - 18px)"></span>'
          '<span class="ch-mid" style="left:calc(50% - 12px);top:1px;width:24px;height:4px"></span>'
          '<span class="ch-mid" style="left:calc(50% - 12px);top:calc(95% - 4px);width:24px;height:4px"></span>'
          '<span class="ch-mid" style="left:calc(22.7% - 4px);top:calc(50% - 12px);width:4px;height:24px"></span>'
          '<span class="ch-mid" style="left:calc(77.3%);top:calc(50% - 12px);width:4px;height:24px"></span>')
    rats = []
    for n in ("Free", "Square", "4:3", "16:9"):
        sel = n == "Square"
        rats.append(f'<span class="{classes("ch-rat", sel and "sel", state == "ratio-focused" and n == "4:3" and "focused")}" '
                    f'role="radio" aria-checked="{str(sel).lower()}">{tr(n, rtl)}</span>')
    acts = (f'<div class="ch-acts">{"".join(rats)}<span class="sp"></span><span class="ch-ico" role="button" '
            f'aria-label="{tr("Rotate", rtl)}">{ROTATE}</span><span class="ch-done" role="button">{tr("Done", rtl)}</span></div>')
    return f'<div class="ch-ph">{art}{br}</div>{acts}'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    body = image(state, platform, rtl) if state in ("image", "ratio-focused") else scan(state, platform, rtl)
    return f'<div class="{classes("ch", f"p-{platform}")}">{body}</div>'
