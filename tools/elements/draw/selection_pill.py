# SPDX-License-Identifier: GPL-3.0-or-later
"""Selection pill: the selected item's soft blue fill with its 1.5 pt accent edge, sliding between items."""

from ._common import classes, esc

AR = {"All": "الكل", "Notebooks": "الدفاتر", "PDFs": "ملفات PDF", "Read": "قراءة", "Annotate": "تعليق",
      "Soft": "ناعم", "Natural": "طبيعي", "Firm": "ثابت", "Physics": "الفيزياء", "Journal": "اليوميات"}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.sp{position:relative;display:flex;gap:4px;font-size:var(--fs,15px);flex-wrap:wrap}
.sp .it{position:relative;display:inline-flex;align-items:center;justify-content:center;min-height:36px;padding:0 14px;
border-radius:999px;color:var(--e-selection-pill-label);font-weight:500;white-space:nowrap;cursor:pointer;
transition:color 420ms cubic-bezier(.22,1,.36,1),background-color 420ms cubic-bezier(.22,1,.36,1),box-shadow 420ms cubic-bezier(.22,1,.36,1)}
.sp .it.on{background:var(--e-selection-pill-fill);box-shadow:inset 0 0 0 1.5px var(--e-selection-pill-edge);
color:var(--e-selection-pill-label-selected);font-weight:600}
.sp .it.hover::after,.sp .it.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:.08}
.sp .it.pressed::after{opacity:.14}
.sp .it.focused{outline:2px solid var(--e-selection-pill-focus);outline-offset:2px}
.sp.disabled .it{color:var(--e-selection-pill-disabled)}
.sp.disabled .it.on{background:transparent;box-shadow:inset 0 0 0 1.5px var(--e-selection-pill-disabled);color:var(--e-selection-pill-disabled)}
.sp.row{flex-direction:column;align-items:stretch;width:200px}
.sp.row .it{justify-content:flex-start;border-radius:12px;min-height:40px}
/* The motion stage swaps which item is on: the fill and edge cross with the standard timing. */
.sp.moved .it.a{background:transparent;box-shadow:none;color:var(--e-selection-pill-label);font-weight:500}
.sp.moved .it.b{background:var(--e-selection-pill-fill);box-shadow:inset 0 0 0 1.5px var(--e-selection-pill-edge);
color:var(--e-selection-pill-label-selected);font-weight:600}
.sp.p-android .it{min-height:40px;border-radius:20px}
.sp.p-android.row .it{border-radius:28px;min-height:48px}
"""

VARIANT_STATES = [("segment", "Segment"), ("chip", "Chip"), ("row", "Row")]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    variant = state if state in ("segment", "row") else "chip"
    items = {"segment": ["Soft", "Natural", "Firm"], "chip": ["All", "Notebooks", "PDFs"],
             "row": ["Journal", "Physics", "Notebooks"]}[variant]
    selected = state not in ("rest",)
    out = []
    for i, label in enumerate(items):
        on = selected and i == 1
        cls = classes("it", on and "on", i == 1 and "a", i == 2 and "b", i == 2 and state == "hover" and "hover",
                      i == 2 and state == "pressed" and "pressed", i == 2 and state == "focused" and "focused")
        sel = ' aria-selected="true"' if on else ""
        out.append(f'<span class="{cls}" role="tab"{sel} data-press>{ar(label, rtl)}</span>')
    return (f'<div class="{classes("sp", f"p-{platform}", variant == "row" and "row", state == "disabled" and "disabled")}" '
            f'role="tablist" data-toggle="moved">{"".join(out)}</div>')
