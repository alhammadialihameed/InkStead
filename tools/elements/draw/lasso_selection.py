# SPDX-License-Identifier: GPL-3.0-or-later
"""Lasso selection: the dashed outline, handles, rotate knob and count on the page; transform box, object frame and
the corner radius handles (M12)."""

from ._common import classes, esc

AR = {
    "14 strokes": "١٤ خطًا",
    "Selection": "التحديد",
    "Resize": "تغيير الحجم",
    "Rotate": "تدوير",
    "Locked, left out": "مقفل، خارج التحديد",
    "120 × 48 mm": "١٢٠ × ٤٨ مم",
    "30°": "٣٠°",
    "Image": "صورة",
    "Radius 6 mm": "نصف القطر ٦ مم",
    "Corner radius": "نصف قطر الزاوية",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# The page and the ink on it are the stage: the page token and the stored ink-black, the same in every theme.
# Every mark of the selection is lasso over a page-colored halo, so it reads on a white page and on a tinted page.
CSS = """
.lss{position:relative;display:grid;justify-items:center;gap:14px;width:100%;max-width:440px;padding:34px 20px 18px;
border-radius:12px;background:var(--c-page);font-size:var(--fs,15px)}
.lss .ink{fill:none;stroke:var(--c-ink-black);stroke-width:2.2;stroke-linecap:round;stroke-linejoin:round}
.lss .ink.blue{stroke:var(--c-ink-blue)}
.lss-box{position:relative;padding:8px 10px;transition:transform .3s var(--spring),opacity .2s ease-out}
.lss-box>svg{display:block;width:170px;height:60px}
.lss-box.sel{outline:1.5px dashed var(--e-lasso-selection-line);box-shadow:0 0 0 1.5px var(--e-lasso-selection-halo)}
.lss-box.solid{outline-style:solid}
.lss-box.out{opacity:0}
.lss-h{position:absolute;width:var(--hs);height:var(--hs);margin:calc(var(--hs)/-2) 0 0 calc(var(--hs)/-2);border-radius:var(--hr);
background:var(--e-lasso-selection-handle);box-shadow:inset 0 0 0 1.5px var(--e-lasso-selection-handle-edge),0 1px 3px rgba(0,0,0,.18);
transition:transform .15s ease-out}
.lss-h.act{background:var(--e-lasso-selection-handle-active);box-shadow:0 0 0 1.5px var(--e-lasso-selection-halo),0 1px 3px rgba(0,0,0,.18)}
.lss-h.hov{transform:scale(1.35)}
.lss-h.foc{box-shadow:inset 0 0 0 1.5px var(--e-lasso-selection-handle-edge),0 0 0 2px var(--e-lasso-selection-halo),
0 0 0 4px var(--e-lasso-selection-focus)}
.lss-h.dia{border-radius:2px;transform:rotate(45deg);--hs:11px}
.lss-rot{position:absolute;left:50%;top:-26px;width:1.5px;height:18px;margin-left:-.75px;background:var(--e-lasso-selection-line);
box-shadow:0 0 0 1px var(--e-lasso-selection-halo)}
.lss-rot::before{content:"";position:absolute;top:-12px;left:50%;width:14px;height:14px;margin-left:-7px;border-radius:999px;
background:var(--e-lasso-selection-handle);box-shadow:inset 0 0 0 1.5px var(--e-lasso-selection-handle-edge)}
.lss-chip{display:inline-flex;align-items:center;gap:6px;min-height:26px;padding:3px 11px;border-radius:var(--cr);white-space:nowrap;
background:var(--e-lasso-selection-chip);color:var(--e-lasso-selection-chip-label);font:600 calc(var(--fs,15px)*.84)/1.2 var(--ui);
font-variant-numeric:tabular-nums;box-shadow:0 0 0 1.5px var(--e-lasso-selection-halo)}
.lss-chip svg{width:15px;height:15px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.lss-path{display:block;width:230px;height:110px;overflow:visible}
.lss-path .halo{fill:none;stroke:var(--e-lasso-selection-halo);stroke-width:4;stroke-linecap:round}
.lss-path .line{fill:none;stroke:var(--e-lasso-selection-line);stroke-width:1.75;stroke-dasharray:6 4;stroke-linecap:round}
.lss-path .tip{fill:var(--e-lasso-selection-line);stroke:var(--e-lasso-selection-halo);stroke-width:1.5}
.lss-row{display:flex;gap:18px;align-items:center;justify-content:center;flex-wrap:wrap}
.lss-obj{position:relative;width:150px;height:92px;outline:1.5px solid var(--e-lasso-selection-line);
box-shadow:0 0 0 1.5px var(--e-lasso-selection-halo)}
.lss-obj .pic{position:absolute;inset:0;background:linear-gradient(160deg,var(--c-hl-yellow) 0 40%,var(--c-ink-light-blue) 40% 100%)}
.lss-obj .pic::after{content:"";position:absolute;left:18%;bottom:0;width:46%;height:56%;background:var(--c-ink-green);
clip-path:polygon(0 100%,50% 0,100% 100%)}
.lss-lk{position:relative;width:92px;height:64px;border-radius:8px;background:var(--c-hl-pink)}
.lss-lk .lss-chip{position:absolute;top:-12px;inset-inline-end:-12px;min-height:24px;padding:3px 7px}
.lss-tb{transform:rotate(-6deg)}
.lss-rect{position:relative;width:150px;height:84px;border:2.2px solid var(--c-ink-black);border-radius:10px}
.lss-rect .lss-h{--hs:11px}
/* iPad and iPhone: round handles 10 pt (44 pt touch area), capsule chips. */
.lss.p-apple{--hs:10px;--hr:999px;--cr:999px}
/* Android: 12 dp handles, 8 dp chip corners as Material 3 chips. */
.lss.p-android{--hs:12px;--hr:999px;--cr:8px}
/* HarmonyOS: rounded square handles, capsule chips as HDS tags. */
.lss.p-harmony{--hs:11px;--hr:3px;--cr:999px}
"""

INK = ('<path class="ink" d="M6 40c8-20 14-22 16-8s6 16 12 0 10-18 14-2 8 14 14 0 M74 38c4-12 10-14 12-2s-10 12-6 2 '
       'M98 44V18 M91 26h14 M112 40c6-16 12-16 14-4s6 9 10-4 6-7 10 4 M150 22c4 6 8 10 14 12"/>')
SCRIBBLE = f'<svg viewBox="0 0 170 60" aria-hidden="true">{INK}</svg>'

LOCK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6.5 10.5h11v9h-11z M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5"/></svg>'

POS = [(0, 0), (50, 0), (100, 0), (100, 50), (100, 100), (50, 100), (0, 100), (0, 50)]


def handles(state: str, rtl: bool, corners_only: bool = False) -> str:
    out = []
    for i, (x, y) in enumerate(POS):
        if corners_only and i % 2:
            continue
        cls = classes("lss-h", state == "pressed" and i == 4 and "act", state == "hover" and i == 4 and "hov",
                      state == "focused" and i == 4 and "foc")
        out.append(f'<span class="{cls}" style="left:{x}%;top:{y}%" role="slider" aria-label="{ar("Resize", rtl)}"></span>')
    return "".join(out)


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    wrap = classes("lss", f"p-{platform}")
    if state == "rest":
        # The lasso closing: the outline follows the pen, the tip is where the pen is.
        path = "M40 92C8 84 4 40 30 22S120 4 170 14s58 40 40 66-70 26-104 22"
        return (f'<div class="{wrap}"><svg class="lss-path" viewBox="0 0 230 110" aria-label="{ar("Selection", rtl)}">'
                f'<g transform="translate(30 25)">{INK}</g>'
                f'<path class="halo" d="{path}"/><path class="line" d="{path}"/><circle class="tip" cx="106" cy="102" r="4"/>'
                f'</svg></div>')
    if state == "v-object":
        return (f'<div class="{wrap}"><div class="lss-obj" role="img" aria-label="{ar("Image", rtl)}"><span class="pic"></span>'
                f'{handles("rest", rtl, corners_only=True)}</div><span class="lss-chip">{ar("Image", rtl)}</span></div>')
    if state == "v-box":
        return (f'<div class="{wrap}"><div class="lss-box sel solid lss-tb">{SCRIBBLE}{handles("rest", rtl)}'
                f'<span class="lss-rot"></span></div><span class="lss-chip">{ar("30°", rtl)}</span></div>')
    if state == "v-corners":
        corner = "".join(f'<span class="lss-h dia" style="left:{x}%;top:{y}%" role="slider" '
                         f'aria-label="{ar("Corner radius", rtl)}"></span>'
                         for x, y in ((9, 15), (91, 15), (91, 85), (9, 85)))
        return (f'<div class="{wrap}"><div class="lss-box sel solid"><div class="lss-rect">{corner}</div>'
                f'{handles("rest", rtl)}</div><span class="lss-chip">{ar("Radius 6 mm", rtl)}</span></div>')
    if state == "disabled":
        return (f'<div class="{wrap}"><div class="lss-row"><div class="lss-box sel">{SCRIBBLE}{handles("rest", rtl)}</div>'
                f'<div class="lss-lk" role="img" aria-label="{ar("Locked, left out", rtl)}" aria-disabled="true">'
                f'<span class="lss-chip">{LOCK}</span></div></div>'
                f'<span class="lss-chip">{ar("14 strokes", rtl)}</span></div>')
    chip = ar("120 × 48 mm", rtl) if state == "pressed" else ar("14 strokes", rtl)
    box = classes("lss-box", "sel", state == "pressed" and "solid")
    toggle = ' data-toggle="out"' if state == "selected" else ""
    return (f'<div class="{wrap}"><div class="{box}" role="group" aria-label="{ar("14 strokes", rtl)}"{toggle} data-press>'
            f'{SCRIBBLE}{handles(state, rtl)}<span class="lss-rot" role="slider" aria-label="{ar("Rotate", rtl)}"></span>'
            f'</div><span class="lss-chip" role="status">{chip}</span></div>')


VARIANT_STATES = [
    ("rest", "Lasso outline while drawing"),
    ("selected", "Selection with handles and count"),
    ("v-box", "Transform box, rotating"),
    ("v-object", "Selected object frame: image"),
    ("v-corners", "Corner radius handles (M12)"),
]
