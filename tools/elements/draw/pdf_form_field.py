# SPDX-License-Identifier: GPL-3.0-or-later
"""PDF form field: text, check box and radio fields of a PDF form, edged in lasso while Highlight fields is on."""

from ._common import classes, esc

AR = {
    "Sign in another app": "وقّع في تطبيق آخر",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CHECK = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5" fill="none" stroke="currentColor" '
         'stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/></svg>')

# The form is content: the PDF page (the page token on the stage), its labels and the typed value in the form's own
# black (#1a1a1a). The PDF never mirrors, so the form stays left to right in Arabic; only our words are Arabic.

CSS = """
.pff-page{display:grid;gap:9px;width:100%;max-width:330px;padding:16px 18px;border-radius:6px;background:var(--c-page);color:#1a1a1a;
font:400 13px/1.3 Georgia,"Times New Roman",serif;box-shadow:0 1px 3px rgba(0,0,0,.14)}
.pff-page h4{margin:0 0 2px;font:700 14px/1.2 Georgia,serif}
.pff-page label{display:block;font-size:12px;margin-bottom:3px}
.pff-f{position:relative;display:flex;align-items:center;height:30px;padding:0 8px;border-radius:3px;
font:400 14px/1 Helvetica,Arial,sans-serif;color:#1a1a1a;box-shadow:inset 0 0 0 1px var(--e-pdf-form-field-edge);cursor:text;
transition:box-shadow .12s ease-out}
.pff-page.off .pff-f{box-shadow:inset 0 -1px 0 #1a1a1a;border-radius:0}
.pff-page.off .pff-b{box-shadow:inset 0 0 0 1px #1a1a1a}
.pff-f.hover{box-shadow:inset 0 0 0 1.5px var(--e-pdf-form-field-edge)}
.pff-f.focused{box-shadow:inset 0 0 0 2px var(--e-pdf-form-field-focus);outline:2px solid var(--e-pdf-form-field-focus);outline-offset:2px}
.pff-f .caret{display:inline-block;width:var(--cw);height:17px;margin-inline-start:1px;background:var(--e-pdf-form-field-caret)}
.pff-f.sig{height:40px;box-shadow:none;background-image:none;outline:1.5px dashed var(--e-pdf-form-field-disabled);outline-offset:-1px;
font:italic 500 calc(var(--fs,17px)*.76)/1.2 var(--ui);color:var(--e-pdf-form-field-disabled);cursor:default}
.pff-row{display:flex;flex-wrap:wrap;align-items:center;gap:8px 14px;font-size:13px}
.pff-c{display:inline-flex;align-items:center;gap:8px;min-height:var(--t);cursor:pointer}
.pff-b{display:grid;place-items:center;width:16px;height:16px;flex:none;color:var(--e-pdf-form-field-mark);
box-shadow:inset 0 0 0 1px var(--e-pdf-form-field-edge);transition:transform .12s ease-out}
.pff-b.box{border-radius:2px}.pff-b.rad{border-radius:50%}
.pff-b svg{width:12px;height:12px;visibility:hidden}
.pff-b.rad i{width:8px;height:8px;border-radius:50%;background:var(--e-pdf-form-field-mark);visibility:hidden}
.pff-b.on svg,.pff-b.on i{visibility:visible}
.pff-b.pressed{transform:scale(.88)}
/* The field shapes are the PDF's on every platform; only the editing differs. iPad and iPhone: PDFKit's editor,
   a 2 pt caret, 44 pt targets around small boxes. */
.pff-page.p-apple{--cw:2px;--t:44px}
/* Android: our BasicTextField over the page, a 2 dp cursor, 48 dp targets. */
.pff-page.p-android{--cw:2px;--t:48px}
/* HarmonyOS: our TextInput over the page, a 1.5 vp caret, 48 vp targets. */
.pff-page.p-harmony{--cw:1.5px;--t:48px}
"""

VARIANT_STATES = [("v-off", "Highlight fields off: the fields as the PDF draws them")]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    on = state == "selected"
    name_cls = classes("pff-f", state == "hover" and "hover", state == "focused" and "focused")
    value = "Sam de Vries" if state in ("selected", "focused", "disabled") else ""
    caret = '<span class="caret"></span>' if state == "focused" else ""
    box = classes("pff-b", "box", on and "on", state == "pressed" and "pressed")
    tog = ' data-toggle="on"' if state == "rest" else ""
    rad_b = classes("pff-b", "rad", on and "on")
    sig = ""
    if state == "disabled":
        sig = (f'<div><label>Signature</label><span class="pff-f sig" role="textbox" aria-disabled="true" '
               f'aria-label="Signature">{ar("Sign in another app", rtl)}</span></div>')
    page_cls = classes("pff-page", f"p-{platform}", state == "v-off" and "off")
    return (f'<div class="{page_cls}" dir="ltr" lang="en"><h4>Lab safety · sign-off</h4>'
            f'<div><label>Name</label><span class="{name_cls}" role="textbox" aria-label="Name">{esc(value)}{caret}</span></div>'
            f'<div><label>Student number</label><span class="pff-f" role="textbox" aria-label="Student number"></span></div>'
            f'<span class="pff-c" role="checkbox" aria-checked="{str(on).lower()}" data-press><span class="{box}"{tog}>{CHECK}</span>'
            f'I took part in all labs</span>'
            f'<div class="pff-row" role="radiogroup" aria-label="Group">Group '
            f'<span class="pff-c" role="radio" aria-checked="false"><span class="pff-b rad"><i></i></span>A</span>'
            f'<span class="pff-c" role="radio" aria-checked="{str(on).lower()}"><span class="{rad_b}"><i></i></span>B</span></div>'
            f'{sig}</div>')
