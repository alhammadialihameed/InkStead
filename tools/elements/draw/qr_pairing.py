# SPDX-License-Identifier: GPL-3.0-or-later
"""QR pairing: the code with its countdown ring, the six words, the six digits and the camera frame."""

from ._common import classes, esc

AR = {
    "Works for 4:12": "صالح لمدة 4:12",
    "Can't scan?": "لا يمكنك المسح؟",
    "Show the QR code": "إظهار رمز QR",
    "Type these words on the other tablet": "اكتب هذه الكلمات على الجهاز اللوحي الآخر",
    "Galaxy Tab wants to join": "Galaxy Tab يريد الانضمام",
    "Add it only if the other tablet shows the same six digits.": "أضِفه فقط إذا أظهر الجهاز اللوحي الآخر الأرقام الستة نفسها.",
    "Point the camera at the code on your other tablet": "وجّه الكاميرا إلى الرمز على جهازك اللوحي الآخر",
    "Code read": "قُرئ الرمز",
    "This code is no longer valid.": "لم يعد هذا الرمز صالحًا.",
    "Show a new code": "إظهار رمز جديد",
    "Pairing code": "رمز الاقتران",
    "Time left": "الوقت المتبقي",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.qp{width:100%;max-width:320px;min-width:0;display:grid;justify-items:center;gap:12px;font-family:var(--ui);color:var(--e-qr-pairing-text)}
.qp svg.i{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.qp-swap{display:grid;justify-items:center}
.qp-swap>*{grid-area:1/1;transition:opacity .2s ease-out}
.qp-swap .wordsv{opacity:0;visibility:hidden}
.qp-swap.words .codev{opacity:0;visibility:hidden}.qp-swap.words .wordsv{opacity:1;visibility:visible}
.qp-card{padding:12px;border-radius:var(--r-card);background:var(--e-qr-pairing-card);box-shadow:inset 0 0 0 1px var(--e-qr-pairing-card-edge)}
.qp-card svg{width:150px;height:150px;display:block}
.qp-card .m{fill:var(--e-qr-pairing-code)}
.qp-card.exp .m{fill:var(--e-qr-pairing-faded)}
.qp .mk{fill:var(--e-qr-pairing-card)}
.qp .mk2{fill:none;stroke:var(--e-qr-pairing-code);stroke-width:.35;stroke-linecap:round;stroke-linejoin:round}
.qp-card.exp .mk2{stroke:var(--e-qr-pairing-faded)}
.qp-time{display:inline-flex;align-items:center;gap:8px;font:500 calc(var(--fs,17px)*.82)/1.2 var(--ui);color:var(--e-qr-pairing-time);
font-variant-numeric:tabular-nums}
.qp-time svg{width:24px;height:24px;transform:rotate(-90deg)}
.qp-time circle{fill:none;stroke-width:3}
.qp-time .tk{stroke:var(--e-qr-pairing-ring-track)}.qp-time .rg{stroke:var(--e-qr-pairing-ring);stroke-linecap:round}
.qp-time.exp{color:var(--e-qr-pairing-disabled)}
.qp-link{display:inline-flex;align-items:center;min-height:40px;padding:0 10px;border-radius:999px;
font:600 calc(var(--fs,17px)*.82)/1.2 var(--ui);color:var(--e-qr-pairing-link)}
.qp-link.focused{outline:2px solid var(--e-qr-pairing-focus);outline-offset:2px}
.qp-cap{font-size:calc(var(--fs,17px)*.82);line-height:1.35;text-align:center;color:var(--e-qr-pairing-time);max-width:280px}
.qp-words{display:grid;grid-template-columns:repeat(auto-fill,minmax(calc(var(--fs,17px)*6.4),1fr));gap:8px;width:250px;max-width:100%}
.qp-words span{display:flex;align-items:center;gap:8px;min-height:40px;padding:0 10px;border-radius:var(--r-box);
background:var(--e-qr-pairing-word-fill);font:600 calc(var(--fs,17px)*.88)/1 var(--mono);color:var(--e-qr-pairing-text);direction:ltr}
.qp-words i{font:500 calc(var(--fs,17px)*.7)/1 var(--ui);font-style:normal;color:var(--e-qr-pairing-number);min-width:12px}
.qp-ttl{font:600 calc(var(--fs,17px)*1)/1.3 var(--ui);text-align:center}
.qp-digits{display:flex;gap:6px;direction:ltr}
.qp-digits span{width:calc(var(--fs,17px)*2.1);height:calc(var(--fs,17px)*2.7);border-radius:var(--r-box);display:grid;place-items:center;
font:600 calc(var(--fs,17px)*1.3)/1 var(--mono);box-shadow:inset 0 0 0 1.5px var(--e-qr-pairing-digit-edge);color:var(--e-qr-pairing-text)}
.qp-digits span:nth-child(3){margin-inline-end:10px}
.qp-cam{position:relative;width:220px;height:180px;border-radius:var(--r-card);background:var(--e-qr-pairing-camera);overflow:hidden}
.qp-cam .ghost{position:absolute;left:62px;top:42px;width:96px;height:96px;border-radius:8px;background:var(--e-qr-pairing-card)}
.qp-cam .ghost svg{width:80px;height:80px;margin:8px}
.qp-cam .ghost .m{fill:var(--e-qr-pairing-code)}
.qp-cam b{position:absolute;width:30px;height:30px;border:0 solid var(--e-qr-pairing-corner);transition:border-color .2s}
.qp-cam b.a{left:40px;top:20px;border-width:4px 0 0 4px;border-start-start-radius:10px}
.qp-cam b.b{right:40px;top:20px;border-width:4px 4px 0 0;border-start-end-radius:10px}
.qp-cam b.c{left:40px;bottom:20px;border-width:0 0 4px 4px;border-end-start-radius:10px}
.qp-cam b.d{right:40px;bottom:20px;border-width:0 4px 4px 0;border-end-end-radius:10px}
.qp-cam.read b{border-color:var(--e-qr-pairing-corner-read)}
.qp-ok{display:inline-flex;align-items:center;gap:6px;font:600 calc(var(--fs,17px)*.88)/1.2 var(--ui)}
.qp-ok svg.i{color:var(--e-qr-pairing-read-icon)}
/* iPad and iPhone: 16 pt card corners, 10 pt boxes. */
.qp.p-apple{--r-card:16px;--r-box:10px}
/* Material 3: 16 dp card (an outlined card), 12 dp boxes as outlined text fields. */
.qp.p-android{--r-card:16px;--r-box:12px}
/* HarmonyOS: 20 vp card, 12 vp boxes. */
.qp.p-harmony{--r-card:20px;--r-box:12px}
"""


def _qr() -> str:
    """A 21 by 21 code: three finder squares and fixed modules (a drawing, not a real code)."""
    n, seed, cells = 21, 7, []
    for y in range(n):
        for x in range(n):
            inf = False
            for fx, fy in ((0, 0), (14, 0), (0, 14)):
                if fx <= x < fx + 7 and fy <= y < fy + 7:
                    dx, dy = x - fx, y - fy
                    on = dx in (0, 6) or dy in (0, 6) or (2 <= dx <= 4 and 2 <= dy <= 4)
                    inf = True
                    break
            if not inf:
                if (x in (7,) and y < 8) or (y == 7 and x < 8) or (x == 13 and y < 8) or (y == 7 and x > 12) or (x == 7 and y > 12):
                    continue
                if 8 <= x <= 12 and 8 <= y <= 12:
                    continue
                seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
                on = (seed >> 16) & 1
            if on:
                cells.append(f"M{x} {y}h1v1h-1z")
    mark = ('<rect class="mk" x="8" y="8" width="5" height="5" rx="1"/>'
            '<path class="mk2" d="M11.6 9.2a.6.6 0 0 1 .8.8L10 12.4l-1 .25.25-1z"/>')
    return f'<path class="m" d="{"".join(cells)}"/>{mark}'


QR = _qr()
WORDS = ["harbor", "violet", "seven", "canvas", "lemon", "drift"]
CHECK = '<svg class="i" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5" stroke-width="2.2"/></svg>'


def ring(frac: float, exp: bool = False) -> str:
    c = 2 * 3.1416 * 9
    return (f'<svg viewBox="0 0 24 24" aria-hidden="true"><circle class="tk" cx="12" cy="12" r="9"/>'
            f'<circle class="rg" cx="12" cy="12" r="9" stroke-dasharray="{c * frac:.1f} {c:.1f}"/></svg>')


VARIANT_STATES = [
    ("code", "Code with countdown ring"), ("words", "Six words"), ("digits", "Six digits"), ("camera", "Camera frame"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    root = classes("qp", f"p-{platform}")
    if state in ("code", "words", "focused"):
        words = "".join(f"<span><i>{i + 1}</i>{w}</span>" for i, w in enumerate(WORDS))
        swap = classes("qp-swap", state == "words" and "words")
        link_cls = classes("qp-link", state == "focused" and "focused")
        link = tr("Show the QR code" if state == "words" else "Can't scan?", rtl)
        body = (f'<div class="{swap}" data-toggle="words">'
                f'<div class="codev qp-card" role="img" aria-label="{tr("Pairing code", rtl)}">'
                f'<svg viewBox="-.5 -.5 22 22" shape-rendering="crispEdges" aria-hidden="true">{QR}</svg></div>'
                f'<div class="wordsv qp-words" role="list">{words}</div></div>'
                f'<span class="qp-time" role="timer" aria-label="{tr("Time left", rtl)}">{ring(0.84)}{tr("Works for 4:12", rtl)}</span>'
                f'<span class="{link_cls}" role="button">{link}</span>')
    elif state == "expired":
        body = (f'<div class="qp-card exp" role="img" aria-label="{tr("Pairing code", rtl)}">'
                f'<svg viewBox="-.5 -.5 22 22" shape-rendering="crispEdges" aria-hidden="true">{QR}</svg></div>'
                f'<span class="qp-time exp">{ring(0)}0:00</span>'
                f'<span class="qp-cap">{tr("This code is no longer valid.", rtl)}</span>'
                f'<span class="qp-link" role="button">{tr("Show a new code", rtl)}</span>')
    elif state == "digits":
        digits = "".join(f"<span>{d}</span>" for d in "482913")
        body = (f'<div class="qp-ttl">{tr("Galaxy Tab wants to join", rtl)}</div>'
                f'<div class="qp-digits" role="text" aria-label="4 8 2 9 1 3">{digits}</div>'
                f'<span class="qp-cap">{tr("Add it only if the other tablet shows the same six digits.", rtl)}</span>')
    else:
        read = state == "read"
        cam = classes("qp-cam", read and "read")
        ok = f'<span class="qp-ok">{CHECK}{tr("Code read", rtl)}</span>' if read else \
            f'<span class="qp-cap">{tr("Point the camera at the code on your other tablet", rtl)}</span>'
        body = (f'<div class="{cam}" role="img"><span class="ghost"><svg viewBox="-.5 -.5 22 22" shape-rendering="crispEdges">'
                f'{QR}</svg></span><b class="a"></b><b class="b"></b><b class="c"></b><b class="d"></b></div>{ok}')
    return f'<div class="{root}">{body}</div>'
