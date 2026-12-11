// SPDX-License-Identifier: GPL-3.0-or-later
// The library encryption password (core `encryption` + `vault/locked`), shared by Library, Settings and Extras.
// Matches the core:
// - ONE password per library (age + scrypt). No password per notebook.
// - Strength by zxcvbn, 0 to 4; set up, change and recover refuse anything under 2 ("Fair").
// - An optional recovery code (24 Crockford characters in groups of four), shown once: create, replace, remove,
//   recover with it and choose a new password.
// - Unlock with the password, or with the key the app keeps in the Keychain behind Face ID.
// - A locked notebook asks for Face ID, Touch ID or the device passcode (NotebookAccess Authenticate);
//   when the encrypted notes themselves are locked it first needs the password or the Face ID key (Unlock).
// - The first lock of a notebook or note, before a password exists, asks to set it up once, then continues.
// The sync recovery code (sync keys) and archive passphrases are separate things and never reuse this flow.
'use strict';
const L = require('./lib');
const { S, icon, btn } = L;

const CODE = 'K7Q2-9WXM-4TRP-H8NC-2LDA-6VBE';
const me = (A) => (A.ipad ? 'iPad' : 'iPhone');

// Password + repeat + strength meter. `old` adds the current password first (change password).
function pwFields(A, o = {}) {
  return `<div class="list {{ pwShake }}">${o.old ? `<div class="row"><input class="grow" type="password" placeholder="Current password" aria-label="Current password" onInput="{{ H.pwOld }}" style="font:400 17px Inter;height:44px"></div>` : ''}<div class="row"><input class="grow" type="password" placeholder="${o.old || o.recover ? 'New password' : 'Password'}" aria-label="New password" onInput="{{ H.pwA }}" style="font:400 17px Inter;height:44px"></div><div class="row"><input class="grow" type="password" placeholder="Repeat password" aria-label="Repeat password" onInput="{{ H.pwB }}" style="font:400 17px Inter;height:44px"></div></div>
<sc-if value="{{ pwOldBad }}" hint-placeholder-val="{{ false }}"><div class="pl-ban bad anim-rise" style="margin-top:10px">${icon('warning', 18, { color: 'var(--danger)' })}<span>That is not the current password.</span></div></sc-if>
<div style="display:flex;align-items:center;gap:10px;padding:12px 6px 0"><div class="pl-strength {{ pwCls }}" role="meter" aria-label="Password strength" aria-valuemin="0" aria-valuemax="4" aria-valuenow="{{ pwScore }}"><i></i><i></i><i></i><i></i></div><span class="t-footnote" style="font-weight:600;color:{{ pwColor }}">{{ pwLabel }}</span></div>
<div class="sec t-footnote" style="padding:6px 6px 0">{{ pwHint }}</div>`;
}

// The recovery code, shown once, with a "saved" switch before the sheet can finish.
function codeBlock(A, doneLabel, doneHole) {
  return `<div style="text-align:center;padding:4px 0 14px"><b style="font:700 19px Inter;display:block">Save your recovery code</b><span class="sec t-subhead">It opens your encrypted notes if you forget the password. It is shown only now.</span></div>
<div class="pl-card num" style="padding:18px;text-align:center;font:600 ${A.ipad ? 21 : 16}px/1.4 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:.06em">${CODE}</div>
<div style="display:flex;gap:10px;justify-content:center;margin-top:12px">${btn('Copy', { s: true, icon: 'copy', onClick: A.x({ $toast: 'Recovery code copied · clears from the clipboard in 60 s' }) })}${btn('Save to Files', { s: true, icon: 'download', onClick: A.x({ $toast: 'Saved as Inkstead recovery code.pdf' }) })}</div>
<div class="list" style="margin-top:16px"><label class="row" for="sw-pwSaved"><span class="row-main"><span class="row-title">I saved my recovery code</span><span class="row-sub">Keep it somewhere other than this ${me(A)}.</span></span><input id="sw-pwSaved" type="checkbox" class="switch" checked="{{ S.pwSaved }}" onChange="{{ ${A.h('t_pwSaved', { $toggle: 'pwSaved' })} }}"></label></div>
<div style="margin-top:16px">${btn(doneLabel, { kind: 'filled', wide: true, l: true, disabled: 'pwNotSaved', onClick: doneHole })}</div>`;
}

// Set up encryption (first time). Reached from Settings › Encryption and from the first "Lock notebook…" or
// "Encrypt…" when no password exists yet; then it continues with that lock.
function setupSheet(A) {
  const close = A.h('vClose', { sheet: null, pwStep: 'pw', pwFor: null });
  const body = `<sc-if value="{{ ${A.is('pwStep', 'pw')} }}" hint-placeholder-val="{{ true }}"><div class="anim-fade">
<div style="display:flex;gap:12px;align-items:center;padding:0 4px 14px"><span class="pl-ic" style="background:#1B2547;color:#fff">${icon('encrypted', 20)}</span><span class="sec t-subhead">{{ pwIntro }}</span></div>
${pwFields(A)}
<div class="list" style="margin-top:16px"><label class="row" for="sw-pwMakeCode"><span class="row-main"><span class="row-title">Make a recovery code</span><span class="row-sub" style="white-space:normal">Opens your encrypted notes if you forget the password.</span></span><input id="sw-pwMakeCode" type="checkbox" class="switch" checked="{{ S.pwMakeCode }}" onChange="{{ ${A.h('t_pwMakeCode', { $toggle: 'pwMakeCode' })} }}"></label>
<label class="row" for="sw-pwFace"><span class="row-main"><span class="row-title">Unlock with Face ID</span><span class="row-sub" style="white-space:normal">The key stays in the Keychain on this ${me(A)} only.</span></span><input id="sw-pwFace" type="checkbox" class="switch" checked="{{ S.pwFace }}" onChange="{{ ${A.h('t_pwFace', { $toggle: 'pwFace' })} }}"></label></div>
<div class="pl-ban warn" style="margin-top:16px">${icon('warning', 18, { color: 'var(--warn)' })}<span class="grow">If you forget this password, your encrypted notes can't be opened. Not by you, and not by us.</span></div>
<div style="margin-top:16px">${btn('Continue', { kind: 'filled', wide: true, l: true, disabled: 'pwNotOk', onClick: A.h('vNext', { $call: 'vaultNext' }) })}</div></div></sc-if>
<sc-if value="{{ ${A.is('pwStep', 'code')} }}" hint-placeholder-val="{{ false }}"><div class="anim-page">${codeBlock(A, '{{ pwDoneLabel }}', A.h('vDone', { $call: 'vaultDone' }))}</div></sc-if>`;
  return S.sheet({ device: A.device, title: 'Set up encryption', leading: { label: 'Cancel', onClick: close }, onDismiss: close, width: 520, detent: 'large', height: A.ipad ? 640 : undefined, body });
}

// Change password (needs the current one; the recovery code keeps working; notes are not encrypted again).
function changeSheet(A) {
  const close = A.h('vClose', { sheet: null, pwStep: 'pw', pwFor: null });
  const body = `<div class="sec t-subhead" style="padding:0 4px 12px">Your recovery code keeps working. Notes are not encrypted again, so this is quick.</div>${pwFields(A, { old: true })}<div class="list-foot">Prototype: the current password is “ink”.</div>
<div style="margin-top:14px">${btn('Change password', { kind: 'filled', wide: true, l: true, disabled: 'pwNotOk', onClick: A.h('vChange', { $call: 'vaultChange' }) })}</div>`;
  return S.sheet({ device: A.device, title: 'Change password', leading: { label: 'Cancel', onClick: close }, onDismiss: close, width: 520, detent: 'large', height: A.ipad ? 520 : undefined, body });
}

// Forgot the password: the recovery code unlocks and a new password is set.
function recoverBody(A, o = {}) {
  return `<div class="sec t-subhead" style="padding:0 4px 12px">Type your recovery code. Then choose a new password. Your notes stay as they are.</div>
<div class="list {{ recShake }}"><div class="row"><input class="grow num" placeholder="XXXX-XXXX-XXXX-XXXX-XXXX-XXXX" aria-label="Recovery code" onInput="{{ H.recIn }}" style="font:500 16px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:.04em;height:44px;text-transform:uppercase"></div></div>
<sc-if value="{{ recBad }}" hint-placeholder-val="{{ false }}"><div class="pl-ban bad anim-rise" style="margin-top:10px">${icon('warning', 18, { color: 'var(--danger)' })}<span>That recovery code does not open this library.</span></div></sc-if>
<div style="height:14px"></div>${pwFields(A, { recover: true })}<div class="list-foot">Prototype: any 24 letters and digits work as the code.</div>
<div style="margin-top:14px">${btn(o.label || 'Unlock and set new password', { kind: 'filled', wide: true, l: true, disabled: 'recNotOk', onClick: A.h('vRecover', { $call: 'vaultRecover' }) })}</div>`;
}
function recoverSheet(A) {
  const close = A.h('vClose', { sheet: null, pwStep: 'pw', pwFor: null });
  return S.sheet({ device: A.device, title: 'Forgot the password', leading: { label: 'Cancel', onClick: close }, onDismiss: close, width: 520, detent: 'large', height: A.ipad ? 600 : undefined, body: recoverBody(A) });
}
// New or first recovery code (replaces the old one at once).
function codeSheet(A) {
  const close = A.h('vClose', { sheet: null, pwStep: 'pw', pwFor: null });
  return S.sheet({ device: A.device, title: 'Recovery code', leading: { label: 'Cancel', onClick: close }, onDismiss: close, width: 520, detent: 'large', height: A.ipad ? 520 : undefined, body: codeBlock(A, 'Done', A.h('vCodeDone', { $call: 'vaultCodeDone' })) });
}

const STATE = { encSet: true, encCode: true, encFace: true, encOpen: true, encLock: '5', pwA: '', pwB: '', pwOld: '', pwStep: 'pw', pwMakeCode: true, pwFace: true, pwSaved: false, pwFor: null, pwOldBad: false, recV: '', recBad: false, locked: { labbook: true } };

// Class methods. `vaultLock(id, title)` is the hook other code calls after a password exists.
const LOGIC = `
  pwScore(pw) {
    if (!pw) return 0;
    if (/^(password|passw0rd|qwerty|letmein|welcome|iloveyou|admin|inkstead|123456)/i.test(pw) || /^(.)\\1+$/.test(pw)) return 0;
    const classes = [/[a-z]/, /[A-Z]/, /[0-9]/, /[^A-Za-z0-9]/].filter((r) => r.test(pw)).length;
    const words = pw.trim().split(/[\\s\\-_.]+/).filter((w) => w.length >= 3).length;
    const bits = pw.length * (classes >= 3 ? 3.4 : classes === 2 ? 2.7 : 2.1) + (words >= 4 ? 22 : words >= 3 ? 14 : words >= 2 ? 6 : 0);
    return bits < 18 ? 0 : bits < 28 ? 1 : bits < 42 ? 2 : bits < 60 ? 3 : 4;
  }
  vaultStart(forId, forTitle) { this.setState({ sheet: 'encSetup', pwStep: 'pw', pwA: '', pwB: '', pwSaved: false, pwMakeCode: true, pwFace: true, pwFor: forId ? { id: forId, title: forTitle } : null, alert: null, menu: null, ctx: null }); }
  vaultNext() { if (this.state.pwMakeCode) this.setState({ pwStep: 'code', pwSaved: false }); else this.vaultDone(); }
  vaultDone() {
    const f = this.state.pwFor; const patch = { sheet: null, pwStep: 'pw', pwFor: null, encSet: true, encOpen: true, encCode: !!this.state.pwMakeCode, encFace: !!this.state.pwFace, pwA: '', pwB: '' };
    if (f) { patch.locked = Object.assign({}, this.state.locked, { [f.id]: true }); this.setState(this.applyPatch(Object.assign(patch, { toastAct: '', toast: 'Set up · “' + f.title + '” is locked' }))); }
    else this.setState(this.applyPatch(Object.assign(patch, { toastAct: '', toast: 'Encryption is set up' })));
  }
  vaultLock(id, title, notebook) {
    if (!this.state.encSet) { this.vaultStart(id, title); return; }
    this.setState(this.applyPatch({ alert: null, locked: Object.assign({}, this.state.locked, { [id]: true }), toastAct: '', toast: notebook ? '“' + title + '” is locked' : '“' + title + '” is encrypted' }));
  }
  vaultUnlockItem(id, title) { const l = Object.assign({}, this.state.locked); delete l[id]; this.setState(this.applyPatch({ alert: null, locked: l, toastAct: '', toast: 'Face ID checked · “' + title + '” is plain files again' })); }
  vaultChange() { if ((this.state.pwOld || '').trim().toLowerCase() !== 'ink') { this.setState({ pwOldBad: true }); return; } this.setState(this.applyPatch({ sheet: null, pwOld: '', pwA: '', pwB: '', pwOldBad: false, encOpen: true, toastAct: '', toast: 'Password changed · the recovery code still works' })); }
  vaultRecover() { const c = (this.state.recV || '').replace(/[^0-9A-Za-z]/g, ''); if (c.length !== 24) { this.setState({ recBad: true }); return; } this.setState(this.applyPatch({ sheet: null, recV: '', recBad: false, pwA: '', pwB: '', encOpen: true, toastAct: '', toast: 'Unlocked with the recovery code · new password set' })); }
  vaultCodeDone() { this.setState(this.applyPatch({ sheet: null, encCode: true, toastAct: '', toast: 'New recovery code saved · the old one no longer works' })); }
  vaultVals(s, base) {
    base.H.pwA = (e) => this.setState({ pwA: e.target.value }); base.H.pwB = (e) => this.setState({ pwB: e.target.value });
    base.H.pwOld = (e) => this.setState({ pwOld: e.target.value, pwOldBad: false }); base.H.recIn = (e) => this.setState({ recV: e.target.value, recBad: false });
    const pw = s.pwA || ''; const score = this.pwScore(pw); const same = pw === (s.pwB || '');
    const lab = ['Very weak', 'Weak', 'Fair', 'Good', 'Strong'][score];
    const f = s.pwFor; const code = (s.recV || '').replace(/[^0-9A-Za-z]/g, '');
    return {
      pwScore: score, pwCls: 'n' + (pw ? Math.max(1, score) : 0), pwLabel: pw ? lab : 'Strength shows as you type', pwColor: score >= 3 ? 'var(--success)' : score === 2 ? 'var(--warn)' : pw ? 'var(--danger)' : 'var(--label3)',
      pwHint: pw && s.pwB && !same ? 'The two passwords are not the same.' : pw && score < 2 ? 'Needs at least Fair. Four unrelated words work well.' : 'Four unrelated words you can remember work well.',
      pwNotOk: !(score >= 2 && same), pwNotSaved: !s.pwSaved, pwShake: s.pwOldBad ? 'pl-shake' : '', pwOldBad: !!s.pwOldBad,
      pwIntro: f ? 'To lock “' + f.title + '”, first choose one password for this library. You do this once; after that a locked notebook opens with Face ID.' : 'One password for this library. It encrypts the notes, folders and notebooks you choose, and every locked notebook.',
      pwDoneLabel: f ? 'Set up and lock' : 'Done',
      recNotOk: !(code.length >= 24 && score >= 2 && same), recBad: !!s.recBad, recShake: s.recBad ? 'pl-shake' : '',
      encNotSet: !s.encSet, encIsSet: !!s.encSet, encNoCode: !s.encCode,
    };
  }`;

const CSS = `
.pl-strength{display:flex;gap:4px;width:120px}
.pl-strength>i{flex:1;height:5px;border-radius:3px;background:var(--fill3);transition:background-color 200ms}
.pl-strength.n1>i:nth-child(-n+1){background:var(--danger)}
.pl-strength.n2>i:nth-child(-n+2){background:var(--warn)}
.pl-strength.n3>i:nth-child(-n+3),.pl-strength.n4>i{background:var(--success)}
`;

module.exports = { CODE, pwFields, codeBlock, setupSheet, changeSheet, recoverSheet, recoverBody, codeSheet, STATE, LOGIC, CSS };
