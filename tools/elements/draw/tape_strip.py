# SPDX-License-Identifier: GPL-3.0-or-later
"""Tape strip: masking tape that covers words on the page; a tap peels it to check yourself."""

from ._common import classes, esc

AR = {
    "Mitochondria": "الميتوكوندريا",
    "make": "تصنع",
    "ATP": "ATP",
    "in the cell": "في الخلية",
    "Tape 1, covered": "شريط ١، مغطّى",
    "Tape 1, peeled": "شريط ١، مكشوف",
    "Heart": "القلب",
}
DIGITS = {"1": "١", "2": "٢", "3": "٣"}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


def num(n: str, rtl: bool) -> str:
    return DIGITS.get(n, n) if rtl else n


CSS = """
.tp-page{position:relative;width:100%;max-width:360px;padding:22px 18px 18px;border-radius:12px;background-color:var(--c-page);
background-image:linear-gradient(to bottom,transparent calc(100% - 1px),var(--c-template-line) calc(100% - 1px));
background-size:100% calc(var(--pg,17px)*2.53);background-position:0 calc(22px - var(--pg,17px)*.35);
box-shadow:inset 0 0 0 1px var(--c-outline);font:400 calc(var(--pg,17px)*1.15)/2.2 "Literata",Georgia,serif;color:var(--c-ink-black)}
.tp-line{display:flex;flex-wrap:wrap;column-gap:.4em;align-items:center}
.tp{position:relative;display:inline-block;padding:0 .25em;border-radius:2px;line-height:1.5;cursor:pointer;
transition:transform .3s var(--spring),box-shadow .3s var(--spring)}
.tp .w{position:relative;z-index:1;transition:opacity .2s ease-out}
.tp::before{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-tape-strip-fill);z-index:2;
transition:opacity .3s var(--spring)}
.tp .n{position:absolute;z-index:3;top:-.55em;inset-inline-start:-.55em;min-width:1.25em;height:1.25em;padding:0 .3em;border-radius:999px;
display:grid;place-items:center;background:var(--e-tape-strip-number-plate);color:var(--e-tape-strip-number);
font:600 min(calc(var(--fs,17px)*.62),15.8px)/1 var(--ui)}
.tp.peeled::before{opacity:0}
.tp.peeled{box-shadow:inset 0 0 0 1.5px transparent;outline:1.5px dashed var(--e-tape-strip-peeled-edge);outline-offset:0}
.tp.hover{transform:translateY(-1px);box-shadow:0 2px 6px rgba(0,0,0,.18)}
.tp.pressed{transform:translateY(-2px) scale(1.02);box-shadow:0 4px 10px rgba(0,0,0,.22)}
.tp.focused{box-shadow:0 0 0 2px var(--c-page),0 0 0 4px var(--e-tape-strip-focus)}
.tp.dis{cursor:default}
.tp-pic{position:relative;width:100%;max-width:300px;aspect-ratio:4/3;border-radius:6px;overflow:hidden;background:var(--c-hl-blue)}
.tp-pic svg{position:absolute;inset:0;width:100%;height:100%}
.tp-pic svg path{fill:none;stroke:var(--c-ink-black);stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.tp-oc{position:absolute;display:grid;place-items:center;border-radius:4px;background:var(--e-tape-strip-cover);
color:var(--e-tape-strip-cover-number);font:700 calc(var(--pg,17px)*.82)/1 var(--ui)}
.tp-wrap{display:grid;gap:12px;width:100%;justify-items:start}
/* Tape is page content and looks the same on every platform; only the number's font follows the system UI font. */
"""


def strip(n: str, word: str, rtl: bool, cls: str, toggle: bool = False) -> str:
    peeled = "peeled" in cls.split()
    label = ar("Tape 1, peeled" if peeled else "Tape 1, covered", rtl) if n == "1" else f"Tape {n}"
    t = ' data-toggle="peeled" data-press' if toggle else ""
    aria = f'role="button" aria-pressed="{str(peeled).lower()}" aria-label="{label}"'
    if "dis" in cls.split():
        aria += ' aria-disabled="true"'
    return f'<span class="{cls}" {aria}{t}><span class="w">{word}</span><span class="n">{num(n, rtl)}</span></span>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "occlusion":
        covers = [("1", "8%", "10%", "34%", "16%"), ("2", "58%", "40%", "34%", "16%"), ("3", "14%", "70%", "34%", "16%")]
        oc = "".join(f'<span class="tp-oc" style="inset-inline-start:{x};top:{y};width:{w};height:{h}">{num(n, rtl)}</span>'
                     for n, x, y, w, h in covers)
        return (f'<div class="tp-wrap"><div class="tp-pic" role="img" aria-label="{ar("Heart", rtl)}">'
                '<svg viewBox="0 0 300 225" aria-hidden="true"><path d="M150 200C70 150 40 110 60 70s70-30 90 10c20-40 70-50 90-10s-10 80-90 130z"/>'
                '<path d="M110 40L60 40 M190 105L245 105 M120 170L60 170"/></svg>'
                f'{oc}</div></div>')
    s1 = classes("tp", state in ("peeled",) and "peeled", state == "hover" and "hover", state == "pressed" and "pressed",
                 state == "focused" and "focused", state == "disabled" and "dis")
    s2 = classes("tp", state == "peeled" and "peeled", state == "disabled" and "dis")
    first = strip("1", ar("Mitochondria", rtl), rtl, s1, toggle=True)
    second = strip("2", ar("ATP", rtl), rtl, s2)
    return (f'<div class="tp-page"><div class="tp-line">{first}<span>{ar("make", rtl)}</span>{second}'
            f'<span>{ar("in the cell", rtl)}</span></div></div>')


VARIANT_STATES = [("rest", "Covered"), ("peeled", "Peeled: dashed and numbered"), ("occlusion", "Occlusion on a picture")]
