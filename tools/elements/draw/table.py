# SPDX-License-Identifier: GPL-3.0-or-later
"""Table: a table on the page to type into, with the selected cell and the buttons that add a row or a column."""

from ._common import classes, esc

AR = {
    "Length (m)": "الطول (m)", "10 swings (s)": "١٠ أرجحات (s)", "Period (s)": "الدورة (s)",
    "Add row": "إضافة صف", "Add column": "إضافة عمود", "Table": "جدول",
}

HEAD = ["Length (m)", "10 swings (s)", "Period (s)"]
ROWS = [["0.50", "14.2", "1.42"], ["0.65", "16.1", "1.61"], ["0.80", "17.9", "1.79"]]


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.tbl-pg{width:100%;max-width:460px;overflow-x:auto;padding:26px 34px 34px 18px;border-radius:10px;background:var(--c-page);box-shadow:0 0 0 1px var(--c-outline)}
[dir=rtl] .tbl-pg{padding:26px 22px 34px 34px}
.tbl-w{position:relative;display:inline-block}
.tbl{border-collapse:collapse;font:400 calc(var(--fs,17px)*.9)/1.3 var(--word);color:var(--e-table-text);font-variant-numeric:tabular-nums}
.tbl td,.tbl th{border:1px solid var(--e-table-line);padding:6px 10px;min-width:3.4em;height:2.3em;text-align:start;position:relative;vertical-align:middle}
.tbl th{font-weight:600;font-size:inherit;color:var(--e-table-text);white-space:normal;border-bottom-width:2px}
.tbl td.num{direction:ltr;text-align:end}
.tbl td.sel{outline:2px solid var(--e-table-selected);outline-offset:-1px}
.tbl .cur{display:inline-block;width:2px;height:1.15em;vertical-align:-.2em;background:var(--e-table-cursor);animation:tbl-blink 1s steps(1) infinite}
@keyframes tbl-blink{50%{opacity:0}}
.tbl-w .add{position:absolute;display:grid;place-items:center;width:26px;height:26px;border-radius:999px;cursor:pointer;
background:var(--e-table-add);color:var(--e-table-add-icon);box-shadow:0 2px 6px rgba(0,0,0,.18);transform:scale(0);transition:transform .2s var(--spring)}
.tbl-w .add svg{width:16px;height:16px;fill:none;stroke:currentColor;stroke-width:2.4;stroke-linecap:round}
.tbl-w .add.ac{top:50%;margin-top:-13px;inset-inline-end:-20px}
.tbl-w .add.ar{bottom:-20px;inset-inline-start:50%;margin-inline-start:-13px}
.tbl-w.edit .add,.tbl-w.hover .add{transform:scale(1)}
.tbl-w.pressed .add{transform:scale(1)}.tbl-w.pressed .add.ar{transform:scale(.9)}
.tbl-w.focused{outline:2px solid var(--e-table-focus);outline-offset:4px}
/* iPad and iPhone: square cells, the add buttons as 26 pt circles with 44 pt hit areas. */
.p-apple .tbl-w .add{width:26px;height:26px}
/* Android: the same table; 48 dp touch targets around the 26 dp add buttons. */
.p-android .tbl-w .add{border-radius:8px}
/* HarmonyOS: the same table; the add buttons as 26 vp circles. */
.p-harmony .tbl td,.p-harmony .tbl th{padding:8px 12px}
"""

PLUS = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14 M5 12h14"/></svg>'

VARIANT_STATES = [
    ("selected", "A cell selected, with add row and add column"),
    ("v-new", "A new table: the cursor in the first empty cell"),
    ("v-plain", "Header row off"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    wcls = {"hover": "hover", "pressed": "pressed", "selected": "edit", "v-new": "edit", "focused": "focused"}.get(state, "")
    header = state != "v-plain"
    rows = [["", "", ""]] if state == "v-new" else ROWS
    head = "<tr>" + "".join(f"<th scope=col>{tr(h, rtl)}</th>" for h in HEAD) + "</tr>" if header else ""
    body = []
    for i, r in enumerate(rows):
        cells = []
        for j, v in enumerate(r):
            sel = (state == "selected" and i == 1 and j == 2) or (state == "v-new" and i == 0 and j == 0)
            content = v + ('<span class="cur"></span>' if sel else "")
            cells.append(f'<td class="{classes("num", sel and "sel")}"{" aria-selected=true" if sel else ""}>{content}</td>')
        body.append("<tr>" + "".join(cells) + "</tr>")
    data = ' data-toggle="edit" data-press' if state == "rest" else ""
    adds = (f'<span class="add ac" role="button" aria-label="{tr("Add column", rtl)}">{PLUS}</span>'
            f'<span class="add ar" role="button" aria-label="{tr("Add row", rtl)}">{PLUS}</span>') if state != "disabled" else ""
    ro = ' aria-readonly="true"' if state == "disabled" else ""
    return (f'<div class="tbl-pg p-{platform}"><div class="{classes("tbl-w", wcls)}"{data}>'
            f'<table class="tbl" role="grid" aria-label="{tr("Table", rtl)}"{ro}>{head}{"".join(body)}</table>{adds}</div></div>')
