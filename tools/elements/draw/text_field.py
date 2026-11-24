# SPDX-License-Identifier: GPL-3.0-or-later
"""Text field: a labeled input for names, addresses, passwords and template fields."""

from ._common import classes, esc

AR = {
    "Server address": "عنوان الخادم",
    "sync.inkstead.org": "sync.inkstead.org",
    "sync example": "sync example",
    "e.g. sync.example.com": "مثال: sync.example.com",
    "The address of your own sync server.": "عنوان خادم المزامنة الخاص بك.",
    "Enter an address like sync.example.com, without spaces.": "أدخل عنوانًا مثل sync.example.com بلا مسافات.",
    "Password": "كلمة المرور",
    "Strong: 14 characters and a phrase.": "قوية: ١٤ حرفًا وعبارة.",
    "Course": "المقرر",
    "Optional": "اختياري",
    "e.g. Biology": "مثال: الأحياء",
    "Clear": "مسح",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.tf{display:grid;gap:6px;width:100%;max-width:380px;padding:12px 14px;border-radius:10px;background:var(--c-surface-raised);
font-size:var(--fs,17px)}
.tf .lb{font:600 calc(var(--fs,17px)*.88)/1.3 var(--ui);color:var(--e-text-field-label)}
.tf .lb small{font-weight:400;color:var(--e-text-field-hint);font-size:inherit;margin-inline-start:6px}
.tf .box{position:relative;display:flex;align-items:center;gap:8px;min-height:var(--h);padding:0 var(--px);
background:var(--e-text-field-fill);box-shadow:inset 0 0 0 var(--edge) var(--e-text-field-edge);cursor:text;
transition:box-shadow .12s ease-out}
.tf .in{flex:1;min-width:0;line-height:1.3;color:var(--e-text-field-value);overflow-wrap:anywhere}
.tf .in.ph{color:var(--e-text-field-placeholder)}
.tf .caret{display:none;width:2px;height:1.2em;margin-inline-start:1px;vertical-align:-.25em;background:var(--e-text-field-caret)}
.tf .clr,.tf .erri{display:none;flex:none;width:22px;height:22px;margin-inline-start:auto}
.tf .clr path{fill:var(--e-text-field-clear)}
.tf .erri path{fill:none;stroke:var(--e-text-field-error);stroke-width:2;stroke-linecap:round}
.tf .hint{display:flex;gap:6px;align-items:flex-start;font-size:calc(var(--fs,17px)*.76);line-height:1.35;color:var(--e-text-field-hint)}
.tf .hint svg{width:1.3em;height:1.3em;flex:none}
.tf .hint svg path{fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round}
.tf.focus .box{box-shadow:inset 0 0 0 var(--edge-f) var(--e-text-field-focus)}
.tf.focus .caret{display:inline-block}
.tf.focus.has .clr{display:block}
.tf.hover .box::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-text-field-value);opacity:.04}
.tf.err .box{box-shadow:inset 0 0 0 var(--edge-f) var(--e-text-field-error)}
.tf.err .erri{display:block}
.tf.err .hint{color:var(--e-text-field-error)}
.tf.dis .box{background:var(--e-text-field-fill-disabled);box-shadow:inset 0 0 0 var(--edge) var(--e-text-field-disabled);cursor:default}
.tf.dis .lb,.tf.dis .in,.tf.dis .hint{color:var(--e-text-field-disabled)}
.tf .str{display:grid;grid-template-columns:repeat(3,1fr);gap:4px}
.tf .str i{height:4px;border-radius:2px;background:var(--e-text-field-strength-track)}
.tf .str i:nth-child(1){background:var(--e-text-field-strength-weak)}
.tf.strong .str i{background:var(--e-text-field-strength-strong)}
.tf.fair .str i:nth-child(2){background:var(--e-text-field-strength-fair)}
/* iPad and iPhone: label above, a 44 pt field with 10 pt corners and a 1.5 pt edge, 2 pt when editing
   (a plain TextField inside our own field view); the clear button shows while editing. */
.tf.p-apple{--h:44px;--px:12px;--edge:1.5px;--edge-f:2px}
.tf.p-apple .box{border-radius:10px}
/* Material 3: OutlinedTextField, 56 dp, 4 dp corners, 1 dp outline, 2 dp when focused; the label sits inside when
   empty and floats into the outline when filled or focused; supporting text under it. */
.tf.p-android{--h:56px;--px:16px;--edge:1px;--edge-f:2px;padding-top:18px}
.tf.p-android .box{border-radius:4px}
.tf.p-android>.lb{display:none}
.tf.p-android .box .lb{position:absolute;inset-inline-start:12px;top:50%;transform:translateY(-50%);padding:0 4px;
font-weight:400;font-size:var(--fs,17px);color:var(--e-text-field-placeholder);background:var(--e-text-field-fill);
transition:top .15s ease-out,font-size .15s ease-out}
.tf.p-android.has .box .lb,.tf.p-android.focus .box .lb{top:0;font-size:calc(var(--fs,17px)*.72);color:var(--e-text-field-label)}
.tf.p-android:not(.has):not(.focus) .in.ph{visibility:hidden}
.tf.p-android.focus .box .lb{color:var(--e-text-field-focus)}
.tf.p-android.err .box .lb{color:var(--e-text-field-error)}
.tf.p-android.dis .box .lb{color:var(--e-text-field-disabled);background:var(--e-text-field-fill-disabled)}
.tf.p-android .hint{padding-inline-start:16px}
.tf .box>.lb{display:none}.tf.p-android .box>.lb{display:block}
/* HarmonyOS: TextInput with showUnderline: label above, no fill, a 1 vp underline, 2 vp while typing; the error
   text sits under the underline. */
.tf.p-harmony{--h:40px;--px:0px;--edge:1px;--edge-f:2px}
.tf.p-harmony .box{background:none;box-shadow:inset 0 calc(-1 * var(--edge)) 0 var(--e-text-field-edge)}
.tf.p-harmony.focus .box{box-shadow:inset 0 calc(-1 * var(--edge-f)) 0 var(--e-text-field-focus)}
.tf.p-harmony.err .box{box-shadow:inset 0 calc(-1 * var(--edge-f)) 0 var(--e-text-field-error)}
.tf.p-harmony.dis .box{background:none;box-shadow:inset 0 calc(-1 * var(--edge)) 0 var(--e-text-field-disabled)}
.tf.p-harmony .in{font-size:calc(var(--fs,17px)*.94)}
"""

CLEAR = ('<svg class="clr" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2a10 10 0 1 0 0 20a10 10 0 1 0 0-20z'
         'M8.6 7.2L12 10.6l3.4-3.4 1.4 1.4-3.4 3.4 3.4 3.4-1.4 1.4-3.4-3.4-3.4 3.4-1.4-1.4 3.4-3.4-3.4-3.4z" '
         'fill-rule="evenodd"/></svg>')
ALERT_PATH = "M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18zM12 7.5v6M12 16.6v.4"
ALERT = f'<svg viewBox="0 0 24 24" aria-hidden="true"><path d="{ALERT_PATH}"/></svg>'

VARIANT_STATES = [
    ("template", "Template field (optional)"),
    ("password", "Password with strength"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    label, hint = "Server address", "The address of your own sync server."
    value, placeholder = "sync.inkstead.org", "e.g. sync.example.com"
    extra_label = ""
    has = state in ("filled", "focused", "error", "disabled", "password", "hover")
    if state == "error":
        value = "sync example"
        hint = "Enter an address like sync.example.com, without spaces."
    if state == "password":
        label, value, hint = "Password", "••••••••••••••", "Strong: 14 characters and a phrase."
    if state == "template":
        label, placeholder, hint = "Course", "e.g. Biology", ""
        extra_label = f'<small>{ar("Optional", rtl)}</small>'
    cls = classes("tf", f"p-{platform}", has and "has", state == "focused" and "focus", state == "hover" and "hover",
                  state == "error" and "err", state == "disabled" and "dis", state == "password" and "strong")
    text = (f'<span class="in">{ar(value, rtl)}<span class="caret"></span></span>' if has
            else f'<span class="in ph">{ar(placeholder, rtl)}</span>')
    lab = f'<span class="lb">{ar(label, rtl)}{extra_label}</span>'
    lab_in = f'<span class="lb" aria-hidden="true">{ar(label, rtl)}</span>'
    aria = f'role="textbox" aria-label="{ar(label, rtl)}"'
    if state == "error":
        aria += ' aria-invalid="true"'
    if state == "disabled":
        aria += ' aria-disabled="true"'
    icon = ALERT if state == "error" else ""
    hint_html = f'<span class="hint">{icon}<span>{ar(hint, rtl)}</span></span>' if hint else ""
    meter = '<span class="str" aria-hidden="true"><i></i><i></i><i></i></span>' if state == "password" else ""
    return (f'<div class="{cls}" data-toggle="focus">{lab}<div class="box" {aria}>{lab_in}{text}'
            f'{CLEAR}<svg class="erri" viewBox="0 0 24 24" aria-hidden="true">'
            f'<path d="{ALERT_PATH}"/></svg></div>{meter}{hint_html}</div>')
