# SPDX-License-Identifier: GPL-3.0-or-later
"""Recovery code: twelve numbered words, and typing two of them back."""

from ._common import classes, esc

AR = {
    "Your recovery code": "رمز الاسترداد",
    "Anyone with these twelve words can open your library. Keep them somewhere other than this device.":
        "من يملك هذه الكلمات الاثنتي عشرة يمكنه فتح مكتبتك. احفظها في مكان غير هذا الجهاز.",
    "Copy": "نسخ",
    "Save as file": "حفظ كملف",
    "I saved it": "حفظته",
    "Copied. Paste it somewhere safe, then clear the clipboard.": "نُسخ. الصقه في مكان آمن، ثم امسح الحافظة.",
    "Type two words back": "اكتب كلمتين",
    "So we know your copy is right.": "لنتأكد من أن نسختك صحيحة.",
    "Word 4": "الكلمة 4",
    "Word 9": "الكلمة 9",
    "Not word 9. Check your copy.": "ليست الكلمة 9. راجع نسختك.",
    "Check": "تحقق",
    "Skip": "تخطٍّ",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.rc{width:100%;max-width:380px;min-width:0;display:grid;gap:12px;font-family:var(--ui);color:var(--e-recovery-code-text)}
.rc svg.i{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.rc-swap{display:grid}.rc-swap>*{grid-area:1/1;transition:opacity .2s ease-out}
.rc-swap .chk{opacity:0;visibility:hidden}
.rc-swap.check .wv{opacity:0;visibility:hidden}.rc-swap.check .chk{opacity:1;visibility:visible}
.rc .wv,.rc .chk{display:grid;gap:12px;align-content:start}
.rc h4{margin:0;font:600 calc(var(--fs,17px)*1.06)/1.3 var(--ui)}
.rc p{margin:0;font-size:calc(var(--fs,17px)*.82);line-height:1.4;color:var(--e-recovery-code-muted)}
.rc-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(calc(var(--fs,17px)*6.2),1fr));gap:6px;direction:ltr}
[dir=rtl] .rc-grid{direction:rtl}
.rc-grid span{display:flex;align-items:center;gap:6px;min-height:36px;padding:0 8px;border-radius:var(--r-box);
background:var(--e-recovery-code-word-fill);font:600 calc(var(--fs,17px)*.8)/1 var(--mono);color:var(--e-recovery-code-word)}
.rc-grid span b{font-weight:600;direction:ltr;unicode-bidi:isolate}
.rc-grid i{font:500 calc(var(--fs,17px)*.68)/1 var(--ui);font-style:normal;color:var(--e-recovery-code-number);min-width:14px;
font-variant-numeric:tabular-nums}
.rc-warn{display:flex;gap:8px;padding:10px 12px;border-radius:var(--r-box);background:var(--e-recovery-code-warning-fill);
font-size:calc(var(--fs,17px)*.8);line-height:1.4;color:var(--e-recovery-code-text)}
.rc-warn svg.i{color:var(--e-recovery-code-warning-icon)}
.rc-row{display:flex;flex-wrap:wrap;gap:8px;align-items:center}
.rc-row .sp{flex:1}
.rc-b{display:inline-flex;align-items:center;justify-content:center;gap:6px;min-height:var(--bh);padding:0 16px;border-radius:999px;
font:600 calc(var(--fs,17px)*.82)/1.2 var(--ui);background:var(--e-recovery-code-action-fill);color:var(--e-recovery-code-action-label);
box-shadow:inset 0 0 0 1px var(--e-recovery-code-action-edge);transition:transform .12s ease-out}
.rc-b.pressed{transform:scale(.97)}
.rc-b.pri{background:var(--e-recovery-code-primary-fill);color:var(--e-recovery-code-primary-label);box-shadow:none}
.rc-b.quiet{background:none;box-shadow:none;color:var(--e-recovery-code-link)}
.rc-b.dis{background:var(--e-recovery-code-disabled-fill);color:var(--e-recovery-code-disabled);box-shadow:none}
.rc-done{display:flex;gap:6px;align-items:center;font-size:calc(var(--fs,17px)*.8);line-height:1.35}
.rc-done svg.i{color:var(--e-recovery-code-done)}
.rc-f{display:grid;gap:4px}
.rc-f label{font:600 calc(var(--fs,17px)*.8)/1.3 var(--ui)}
.rc-f .in{min-height:44px;display:flex;align-items:center;padding:0 12px;border-radius:var(--r-box);font:500 var(--fs,17px)/1.2 var(--mono);
background:var(--e-recovery-code-field-fill);box-shadow:inset 0 0 0 1px var(--e-recovery-code-field-edge);color:var(--e-recovery-code-text)}
.rc-f.foc .in{box-shadow:inset 0 0 0 2px var(--e-recovery-code-field-focus)}
.rc-f.err .in{box-shadow:inset 0 0 0 2px var(--e-recovery-code-error)}
.rc-f .er{display:flex;gap:6px;align-items:center;font-size:calc(var(--fs,17px)*.76);color:var(--e-recovery-code-error)}
.rc-f .er svg.i{width:16px;height:16px}
.rc-f .cur{display:inline-block;width:2px;height:1.1em;background:var(--e-recovery-code-field-focus);margin-inline-start:1px}
/* iPad and iPhone: 10 pt boxes, 44 pt capsules. */
.rc.p-apple{--r-box:10px;--bh:44px}
/* Material 3: outlined text fields with 4 dp corners, 40 dp buttons. */
.rc.p-android{--r-box:8px;--bh:40px}
.rc.p-android .rc-f .in{border-radius:4px}
/* HarmonyOS: 12 vp boxes, 40 vp capsules. */
.rc.p-harmony{--r-box:12px;--bh:40px}
"""

WORDS = ["harbor", "violet", "seven", "canvas", "lemon", "drift", "orbit", "maple", "quiet", "anchor", "ember", "tidal"]
I = {
    "alert": '<path d="M12 4l9 16H3z M12 10v4 M12 17h.01"/>',
    "check": '<path d="M5 12.5l4.5 4.5L19 7.5" stroke-width="2.2"/>',
    # Drawn here (not in design/icons): copy, file.
    "copy": '<path d="M8.5 8.5h11v11h-11z M15.5 8.5v-4h-11v11h4"/>',
    "file": '<path d="M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9.5 13.5h5 M9.5 16.5h5"/>',
}


def ic(name: str) -> str:
    return f'<svg class="i" viewBox="0 0 24 24" aria-hidden="true">{I[name]}</svg>'


VARIANT_STATES = [("words", "Twelve numbered words"), ("check", "Type two back")]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    grid = "".join(f'<span role="listitem"><i>{i + 1}</i><b>{w}</b></span>' for i, w in enumerate(WORDS))
    pressed = state == "pressed"
    done = (f'<div class="rc-done">{ic("check")}{tr("Copied. Paste it somewhere safe, then clear the clipboard.", rtl)}</div>'
            if state == "copied" else "")
    words = (f'<div class="wv"><h4>{tr("Your recovery code", rtl)}</h4><div class="rc-grid" role="list">{grid}</div>'
             f'<div class="rc-warn">{ic("alert")}<span>'
             f'{tr("Anyone with these twelve words can open your library. Keep them somewhere other than this device.", rtl)}'
             f'</span></div>{done}<div class="rc-row"><span class="{classes("rc-b", pressed and "pressed")}" role="button" data-press>'
             f'{ic("copy")}{tr("Copy", rtl)}</span><span class="rc-b" role="button">{ic("file")}{tr("Save as file", rtl)}</span>'
             f'<span class="sp"></span><span class="rc-b pri" role="button">{tr("I saved it", rtl)}</span></div></div>')
    foc, wrong, dis = state == "focused", state == "wrong", state == "disabled"
    w4 = "canvas" if state in ("wrong", "focused") else ""
    w9 = "quite" if wrong else ""
    cur = '<span class="cur"></span>' if foc else ""
    err = (f'<span class="er">{ic("alert")}{tr("Not word 9. Check your copy.", rtl)}</span>' if wrong else "")
    chk_cls = classes("rc-b", "pri" if not dis else "dis")
    aria = ' aria-disabled="true"' if dis else ""
    check = (f'<div class="chk"><h4>{tr("Type two words back", rtl)}</h4><p>{tr("So we know your copy is right.", rtl)}</p>'
             f'<div class="rc-f"><label>{tr("Word 4", rtl)}</label><span class="in" role="textbox">{w4}</span></div>'
             f'<div class="{classes("rc-f", foc and "foc", wrong and "err")}"><label>{tr("Word 9", rtl)}</label>'
             f'<span class="in" role="textbox">{w9}{cur}</span>{err}</div>'
             f'<div class="rc-row"><span class="rc-b quiet" role="button">{tr("Skip", rtl)}</span><span class="sp"></span>'
             f'<span class="{chk_cls}" role="button"{aria}>{tr("Check", rtl)}</span></div></div>')
    on_check = state in ("check", "focused", "wrong", "disabled")
    swap = classes("rc-swap", on_check and "check")
    return f'<div class="{classes("rc", f"p-{platform}")}"><div class="{swap}" data-toggle="check">{words}{check}</div></div>'
