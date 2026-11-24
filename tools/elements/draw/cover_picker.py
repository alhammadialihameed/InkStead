# SPDX-License-Identifier: GPL-3.0-or-later
"""Cover picker: choosing a notebook's cover from colors, patterns, built-in covers or a photo."""

from ._common import classes, esc

AR = {
    "Organic chemistry": "الكيمياء العضوية",
    "Colors": "الألوان",
    "Patterns": "النقوش",
    "Built-in covers": "أغلفة جاهزة",
    "Photo": "صورة",
    "Own photo": "صورة من عندك",
    "Change photo": "تغيير الصورة",
    "Blue": "أزرق",
    "Red": "أحمر",
    "Amber": "كهرماني",
    "Graphite": "رصاصي",
    "Slate": "أردوازي",
    "Linen": "كتان",
    "Kraft": "ورق كرافت",
    "Dots": "نقاط",
    "Grid": "مربعات",
    "Classic": "كلاسيكي",
    "Field notes": "ملاحظات ميدانية",
    "Ruled": "مسطّر",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.cp{width:100%;max-width:360px;display:grid;gap:10px;font-family:var(--ui)}
.cp svg{fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.cp .pv{display:flex;align-items:center;gap:12px}
.cp .pv .cv{width:54px;cursor:default}
.cp .pv b{font:600 var(--fs,17px)/1.3 var(--ui);color:var(--e-cover-picker-title)}
.cp .lb{font:600 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-cover-picker-label);margin-top:4px}
.cp .gr{display:grid;grid-template-columns:repeat(auto-fill,48px);gap:12px}
.cp .cv{position:relative;width:48px;aspect-ratio:3/4;cursor:pointer;background-color:var(--e-cover-picker-page);
box-shadow:inset 0 0 0 1px var(--e-cover-picker-edge);transition:transform .15s var(--spring),outline-color .12s,box-shadow .15s}
.cp .cv.solid::before{content:"";position:absolute;inset-block:0;inset-inline-start:0;width:6px;border-radius:inherit;
box-shadow:inset 6px 0 0 rgba(0,0,0,.22)}
.cp .k1{background:var(--e-cover-picker-color-1)}.cp .k2{background:var(--e-cover-picker-color-2)}
.cp .k3{background:var(--e-cover-picker-color-3)}.cp .k4{background:var(--e-cover-picker-color-4)}
.cp .k5{background:var(--e-cover-picker-color-5)}
.cp .cv.linen{background-image:repeating-linear-gradient(0deg,var(--e-cover-picker-line) 0 1px,transparent 1px 3px),
repeating-linear-gradient(90deg,var(--e-cover-picker-line) 0 1px,transparent 1px 3px)}
.cp .cv.kraft{background:var(--e-cover-picker-kraft)}
.cp .cv.dots{background-image:radial-gradient(var(--e-cover-picker-line) 1.1px,transparent 1.4px);background-size:8px 8px;background-position:4px 4px}
.cp .cv.grid{background-image:linear-gradient(var(--e-cover-picker-line) 1px,transparent 1px),linear-gradient(90deg,var(--e-cover-picker-line) 1px,transparent 1px);background-size:8px 8px}
.cp .cv .band{position:absolute;inset-inline:10px 5px;top:22%;height:14px;border-radius:2px;background:var(--e-cover-picker-band)}
.cp .cv .band.lo{top:auto;bottom:12%;height:6px}
.cp .cv.ruled{background-image:repeating-linear-gradient(to bottom,transparent 0 6px,var(--e-cover-picker-line) 6px 7px)}
.cp .cv.photo{background:var(--e-cover-picker-photo-fill);display:grid;place-items:center;color:var(--e-cover-picker-photo-icon)}
.cp .cv.photo svg{width:24px;height:24px}
.cp .cv.pic{overflow:hidden;background:var(--e-cover-picker-color-1)}
.cp .cv.pic::after{content:"";position:absolute;inset:auto -20% -10% -20%;height:55%;border-radius:50% 50% 0 0;background:var(--e-cover-picker-color-4)}
.cp .ck{position:absolute;top:-7px;inset-inline-end:-7px;width:22px;height:22px;border-radius:50%;display:none;place-items:center;z-index:1;
background:var(--e-cover-picker-ring);color:var(--e-cover-picker-check);box-shadow:0 0 0 2px var(--e-cover-picker-gap)}
.cp .ck svg{width:14px;height:14px;stroke-width:3}
.cp .cv.sel{outline:2.5px solid var(--e-cover-picker-ring);outline-offset:2px}
.cp .cv.sel .ck{display:grid}
.cp .cv.hover{transform:translateY(-2px);box-shadow:inset 0 0 0 1px var(--e-cover-picker-edge),0 6px 14px rgba(0,0,0,.18)}
.cp .cv.pressed{transform:scale(.94)}
.cp .cv.focused{outline:2px solid var(--e-cover-picker-focus);outline-offset:2px}
.cp.dis .lb{color:var(--e-cover-picker-disabled)}
.cp.dis .cv{cursor:default;box-shadow:inset 0 0 0 1px var(--e-cover-picker-disabled)}
.cp.dis .cv.sel{outline-color:var(--e-cover-picker-disabled)}
.cp.dis .ck{background:var(--e-cover-picker-disabled);color:var(--e-cover-picker-gap)}
.cp.dis .cv.photo{color:var(--e-cover-picker-disabled)}
/* iPad and iPhone: 8 pt corners, the check badge at the top trailing corner. */
.cp.p-apple .cv{border-radius:8px}
/* Material 3: 12 dp corners; the check sits in the middle of the chosen cover, in its badge. */
.cp.p-android .cv{border-radius:12px}
.cp.p-android .ck{top:50%;inset-inline-end:50%;margin-top:-11px;margin-inline-end:-11px}
.cp.p-android .gr{gap:12px 16px;grid-template-columns:repeat(auto-fill,48px)}
/* HarmonyOS: 10 vp corners, the tick at the bottom end. */
.cp.p-harmony .cv{border-radius:10px}
.cp.p-harmony .ck{top:auto;bottom:-7px}
"""

CHECK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'
IMAGE = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 5h16v14H4z M4 16l5-5 4 4 2-2 5 5 M15.5 8.5a1.3 1.3 0 1 0 0 .01"/></svg>'

COLORS = [("k1", "Blue"), ("k2", "Red"), ("k3", "Amber"), ("k4", "Graphite"), ("k5", "Slate")]


def cover(cls: str, name: str, rtl: bool, extra: str = "", attrs: str = "", sel: bool = False) -> str:
    return (f'<span class="{classes("cv", cls, sel and "sel")}" role="radio" aria-checked="{str(sel).lower()}" '
            f'aria-label="{tr(name, rtl)}"{attrs}>{extra}<span class="ck">{CHECK}</span></span>')


def picker(state: str, platform: str, rtl: bool) -> str:
    chosen = 1 if state == "selected" else 0
    mod = {"hover": "hover", "pressed": "pressed", "focused": "focused"}.get(state, "")
    colors = []
    for i, (k, name) in enumerate(COLORS):
        cls = classes("solid", k, i == 1 and mod)
        attrs = ' data-toggle="sel"' if i < 2 else ""
        attrs += " data-press" if i == 1 else ""
        colors.append(cover(cls, name, rtl, attrs=attrs, sel=i == chosen))
    colors.append(f'<span class="cv photo" role="button" aria-label="{tr("Own photo", rtl)}">{IMAGE}</span>')
    patterns = [cover("linen", "Linen", rtl), cover("kraft", "Kraft", rtl), cover("dots", "Dots", rtl),
                cover("grid", "Grid", rtl)]
    built = [cover("solid k1", "Classic", rtl, '<span class="band"></span>'),
             cover("solid k3", "Field notes", rtl, '<span class="band"></span><span class="band lo"></span>'),
             cover("ruled", "Ruled", rtl, '<span class="band"></span>')]
    pk = COLORS[chosen][0]
    preview = (f'<div class="pv" aria-hidden="true"><span class="cv solid {pk}"></span>'
               f'<b>{tr("Organic chemistry", rtl)}</b></div>')
    dis = state == "disabled"
    return (f'<div class="{classes("cp", f"p-{platform}", dis and "dis")}"{" aria-disabled=true" if dis else ""}>{preview}'
            f'<div class="lb">{tr("Colors", rtl)}</div><div class="gr" role="radiogroup">{"".join(colors)}</div>'
            f'<div class="lb">{tr("Patterns", rtl)}</div><div class="gr" role="radiogroup">{"".join(patterns)}</div>'
            f'<div class="lb">{tr("Built-in covers", rtl)}</div><div class="gr" role="radiogroup">{"".join(built)}</div></div>')


def photo(platform: str, rtl: bool) -> str:
    preview = (f'<div class="pv" aria-hidden="true"><span class="cv pic"></span>'
               f'<b>{tr("Organic chemistry", rtl)}</b></div>')
    tiles = [cover("pic", "Own photo", rtl, sel=True),
             f'<span class="cv photo" role="button" aria-label="{tr("Change photo", rtl)}">{IMAGE}</span>']
    return (f'<div class="cp p-{platform}">{preview}<div class="lb">{tr("Photo", rtl)}</div>'
            f'<div class="gr" role="radiogroup">{"".join(tiles)}</div></div>')


VARIANT_STATES = [
    ("rest", "Colors, patterns and built-in covers"),
    ("v-photo", "A photo of your own"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "v-photo":
        return photo(platform, rtl)
    return picker(state, platform, rtl)
