# SPDX-License-Identifier: GPL-3.0-or-later
"""Dialog: the platform's alert in our colors, asking first before delete, clear or sign out."""

from ._common import classes, esc

AR = {
    "Delete this recording?": "حذف هذا التسجيل؟",
    "It goes to the trash for 30 days.": "ينتقل إلى سلة المهملات لمدة ٣٠ يومًا.",
    "Cancel": "إلغاء",
    "Delete": "حذف",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.dlg-scrim{display:grid;place-items:center;width:100%;min-height:240px;padding:20px 12px;border-radius:10px;
background:var(--c-scrim);transition:background .2s ease-out}
.dlg{display:grid;gap:var(--gap);width:100%;max-width:var(--w);padding:var(--pad);border-radius:var(--r);
background:var(--e-dialog-container);box-shadow:inset 0 0 0 1px var(--e-dialog-edge),0 12px 40px rgba(0,0,0,.24);text-align:start;
transition:transform .2s ease-out,opacity .2s ease-out}
.dlg-scrim.out{background:transparent}
.dlg-scrim.out .dlg{transform:scale(.94);opacity:0}
.dlg .tt{margin:0;font:600 var(--tfs)/1.25 var(--ui);color:var(--e-dialog-title)}
.dlg .ms{margin:0;font-size:var(--mfs);line-height:1.4;color:var(--e-dialog-message)}
.dlg .acts{display:flex;flex-wrap:wrap;gap:var(--agap);justify-content:var(--justify)}
.dlg .ac{position:relative;display:inline-flex;align-items:center;justify-content:center;min-height:var(--ah);padding:0 var(--apx);
border-radius:999px;font:600 var(--afs)/1.2 var(--ui);color:var(--e-dialog-action);cursor:pointer}
.dlg .ac.del{color:var(--e-dialog-danger)}
.dlg .ac.hover::after,.dlg .ac.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:.08}
.dlg .ac.pressed::after{opacity:.14}
.dlg .ac.focused{outline:2px solid var(--e-dialog-focus);outline-offset:2px}
.dlg .ac.dis{color:var(--e-dialog-action-disabled);cursor:default}
/* iPad and iPhone (iOS 26 alert): 32 pt corners, title and message at the leading edge, two capsule buttons side by
   side; Delete in danger. Our own alert view (the system alert's red and material can't be colored). */
.dlg.p-apple{--w:320px;--pad:22px;--r:32px;--gap:8px;--tfs:var(--fs,17px);--mfs:calc(var(--fs,17px)*.88);
--agap:10px;--justify:stretch;--ah:48px;--apx:16px;--afs:var(--fs,17px)}
.dlg.p-apple .acts{margin-top:12px}
.dlg.p-apple .ac{flex:1 1 7em;background:var(--e-dialog-button-fill)}
.dlg.p-apple .ac.cancel{font-weight:500}
/* Material 3: AlertDialog, 28 dp corners, title 24 sp, supporting text, text buttons at the trailing end. */
.dlg.p-android{--w:320px;--pad:24px;--r:28px;--gap:16px;--tfs:calc(var(--fs,17px)*1.4);--mfs:calc(var(--fs,17px)*.82);
--agap:8px;--justify:flex-end;--ah:40px;--apx:12px;--afs:calc(var(--fs,17px)*.82)}
.dlg.p-android .tt{font-weight:400}
.dlg.p-android .acts{margin-top:8px}
/* HarmonyOS: the HDS dialog, centred, 32 vp corners, at most 400 vp, two text buttons side by side. */
.dlg.p-harmony{--w:340px;--pad:24px 16px 16px;--r:32px;--gap:8px;--tfs:calc(var(--fs,17px)*1.18);--mfs:calc(var(--fs,17px)*.94);
--agap:8px;--justify:stretch;--ah:40px;--apx:12px;--afs:calc(var(--fs,17px)*.94)}
.dlg.p-harmony .tt,.dlg.p-harmony .ms{padding:0 8px}
.dlg.p-harmony .tt{font-weight:700}
.dlg.p-harmony .acts{margin-top:8px}
.dlg.p-harmony .ac{flex:1 1 7em}
"""


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    dis = state == "disabled"
    delete = classes("ac", "del", state == "hover" and "hover", state == "pressed" and "pressed",
                     state == "focused" and "focused", dis and "dis")
    dd = ' aria-disabled="true"' if dis else ""
    return (f'<div class="dlg-scrim" data-toggle="out"><div class="{classes("dlg", f"p-{platform}")}" role="alertdialog" '
            f'aria-label="{ar("Delete this recording?", rtl)}"><p class="tt">{ar("Delete this recording?", rtl)}</p>'
            f'<p class="ms">{ar("It goes to the trash for 30 days.", rtl)}</p><div class="acts">'
            f'<span class="ac cancel" role="button">{ar("Cancel", rtl)}</span>'
            f'<span class="{delete}" role="button"{dd} data-press>{ar("Delete", rtl)}</span></div></div></div>')
