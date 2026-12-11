// SPDX-License-Identifier: GPL-3.0-or-later
// Extras (Android): Trash (restore, delete forever, empty, 30 days), Tags (browse, rename, merge, colour, nested),
// app lock with the Android biometric prompt (fingerprint, face, PIN) and a quick note while locked, encrypted
// notebook unlock (wrong password, recovery code), backup and restore through the file picker, templates,
// what's new, help, crash prompt with safe mode.
'use strict';
const L = require('./lib');
const { SC, S, ms } = L;

const TRASH = [['menu_book', 'Lecture 9 — Waves', 'Physics 201 · 3 days ago · 27 days left'], ['description', 'Grocery list', 'Inbox · 12 days ago · 18 days left'], ['picture_as_pdf', 'Old syllabus.pdf', 'Physics 201 · 25 days ago · 5 days left']];
const TAGS = [['#exam', 23, '#E5484D', ['#exam/midterm', '#exam/final']], ['#physics', 41, '#E8772E', []], ['#idea', 12, '#E3AE2A', []], ['#thesis', 18, '#2F6FDB', ['#thesis/methods']], ['#recipe', 9, '#46A758', []]];

function build(dev) {
  const A = SC.area(dev, 'Extras'); A.home = 'home';
  const go = (id) => SC.go(A, id);
  // Grouped like the iPhone More screen: library items, security, help, then the prototype-only system screens.
  // Lumen colour per place, the same hues as the Apple More list (filled tile, white glyph).
  const XC = { trash: '#8B8D98', tags: '#E8772E', tpl: '#12A594', backup: '#A07553', lock: '#1B2547', enc: '#1B2547', new: '#1F5EFF', help: '#1F5EFF', crash: '#E5484D' };
  const row = ([icon, title, sub, id]) => ({ icon, iconBg: XC[id], iconC: '#fff', title, sub: sub || undefined, chevron: true, onClick: id === 'lock' ? A.x({ locked: true }) : id === 'crash' ? A.x({ dlg: 'crash' }) : id === 'enc' ? A.x({ dlg: 'enc', pw: 0 }) : go(id) });
  const home = `${S.list([['delete', 'Trash', '3 items · emptied after 30 days', 'trash'], ['sell', 'Tags', '12 tags', 'tags'], ['dashboard_customize', 'Templates', '18 templates', 'tpl'], ['backup', 'Backup and restore', 'Last backup Sunday', 'backup']].map(row))}
${SC.label('Security')}${S.list([['lock', 'App lock', 'Opens with your screen lock', 'lock'], ['enhanced_encryption', 'Open an encrypted notebook', 'Thesis journal', 'enc']].map(row))}
${SC.label('Help')}${S.list([['new_releases', 'What\'s new', 'Version 1.0', 'new'], ['help', 'Help and tips', '', 'help']].map(row))}
${SC.label('Prototype · system screens')}${S.list([['bug_report', 'Simulate: Inkstead closed unexpectedly', '', 'crash']].map(row))}`;
  const trash = `<sc-if value="{{ trashFull }}" hint-placeholder-val="{{ true }}">${S.list(TRASH.map(([icon, t, sub], i) => ({ icon, title: t, sub, on: 'TG.g' + i, trail: `${S.ib('restore_from_trash', 'Restore ' + t, { onClick: A.x({ ['tg' + i]: true, lastTg: i, $toast: 'Restored' }) })}${S.ib('delete_forever', 'Delete forever', { onClick: A.x({ dlg: 'forever' }) })}` })))}<div style="margin-top:14px">${S.btn('Empty trash…', { kind: 'tonal', icon: 'delete_sweep', onClick: A.x({ dlg: 'empty' }) })}</div></sc-if><sc-if value="{{ S.emptied }}" hint-placeholder-val="{{ false }}">${SC.emptyBlock({ icon: 'delete', tone: 'mute', title: 'Trash is empty', body: 'Deleted items stay here for 30 days.' })}</sc-if>`;
  const tags = S.list([].concat(...TAGS.map(([t, n, c, kids]) => [{ lead: `<span class="lead" style="background:color-mix(in srgb,${c} 18%,transparent)">${ms('sell', 20, { c })}</span>`, title: `<span class="no-tr" translate="no" dir="ltr">${t}</span>`, value: String(n), trail: S.ib('more_vert', 'Tag options', { onClick: A.x({ menu: 'tag' }) }) }].concat(kids.map((k) => ({ lead: '<span class="lead" style="background:none"></span>', title: `<span class="no-tr" translate="no" dir="ltr">${k}</span>`, value: '' }))))));
  const backup = `${S.list([{ icon: 'schedule', title: 'Automatic backup', sub: 'Every Sunday to Internal storage › Backups', toggle: true }, { icon: 'save', title: 'Back up now', sub: 'One .zip, encrypted with a password you choose', onClick: A.x({ dlg: 'bpw' }) }, { icon: 'settings_backup_restore', title: 'Restore from a backup…', sub: 'Pick the .zip in the file picker', onClick: A.x({ sheet: 'pickzip' }) }])}<p class="sc-foot" style="padding-inline:0">Android's own cloud backup leaves out your keys and the search index on purpose.</p>`;
  const tpl = `<div class="ex-tpl">${['Cornell', 'Lecture', 'Meeting', 'Weekly planner', 'Daily', 'Lab report', 'Recipe', 'Reading log'].map((t, i) => `<button class="ex-t" onClick="{{ ${A.x({ dlg: 'tprompt' })} }}"><span class="page paper-${['lined', 'lined', 'dotted', 'grid', 'dotted', 'grid', 'lined', 'lined'][i]}" style="--gap:12px"></span><small>${t}</small></button>`).join('')}</div>`;
  const whatsnew = S.list([['stylus', 'S Pen and USI pens', 'Pressure, tilt and the side button to erase'], ['chrome_reader_mode', 'E-ink mode', 'BOOX and other e-paper screens'], ['translate', 'Arabic and Dutch', 'Full interface and handwriting search'], ['devices', 'Sync without Google', 'Same Wi-Fi, your server or a synced folder']].map(([icon, title, sub]) => ({ icon, iconBg: '#1F5EFF', iconC: '#fff', title, sub })));
  const help = S.list([['gesture', 'Gestures', 'Two fingers scroll, pinch to zoom, four-finger tap fits'], ['keyboard', 'Keyboard shortcuts', 'Ctrl K, Ctrl N, Ctrl F and more'], ['accessibility_new', 'Using Inkstead with TalkBack'], ['mail', 'Contact us', 'Mail, no account needed']].map(([icon, title, sub]) => ({ icon, iconBg: '#E3AE2A', iconC: '#fff', title, sub, chevron: true })));
  const lockScreen = `<sc-if value="{{ S.locked }}" hint-placeholder-val="{{ false }}"><div class="ex-lock m-a-fade">${require(L.P.LUMEN_KIT + '/brand').appIcon('arch', 72)}<b class="m-headlineS">Inkstead is locked</b><span class="m-bodyM" style="opacity:.8">Unlock with your fingerprint, face or PIN</span>
${S.btn('Unlock', { icon: 'fingerprint', onClick: A.x({ dlg: 'bio' }) })}${S.btn('Quick note to Inbox', { kind: 'tonal', icon: 'bolt', onClick: A.x({ dlg: 'qn' }) })}<span class="m-bodyS" style="opacity:.7">A quick note goes to Inbox without unlocking. You cannot read other notes from here.</span></div></sc-if>`;
  const screens = SC.screens(A, [{ id: 'home', first: true, lead: S.ib('arrow_back', 'Back', { onClick: A.toast('Opens Library') }), title: 'More', body: home }, { id: 'trash', back: 'home', title: 'Trash', sub: 'Emptied after 30 days', body: trash }, { id: 'tags', back: 'home', title: 'Tags', body: tags }, { id: 'backup', back: 'home', title: 'Backup and restore', body: backup }, { id: 'tpl', back: 'home', title: 'Templates', body: tpl }, { id: 'new', back: 'home', title: 'What\'s new', body: whatsnew }, { id: 'help', back: 'home', title: 'Help and tips', body: help }]);
  const content = SC.stateSwitch(A, { normal: screens,
    empty: SC.emptyBlock({ icon: 'sell', tone: 'mute', title: 'No tags yet', body: 'Write #word in a note or notebook and it shows up here.' }),
    loading: SC.loadingBlock('Restoring backup'),
    error: SC.emptyBlock({ icon: 'error', tone: 'err', title: 'This backup is from a newer Inkstead', body: 'Update Inkstead to restore it. Nothing on this device changed.', actions: [{ label: 'Close', onClick: A.x({ st: 'normal' }) }] }),
    offline: SC.banner('cloud_off', 'Offline. Trash, tags and backups all work on this device.', { tone: 'mute' }),
    denied: SC.emptyBlock({ icon: 'fingerprint', tone: 'mute', title: 'No screen lock on this device', body: 'App lock uses your Android screen lock. Set a PIN, pattern or fingerprint first.', actions: [{ label: 'Open Android security settings', onClick: A.toast('Opens Android settings › Security') }] }) });
  const bio = `<sc-if value="{{ ${A.is('dlg', 'bio')} }}" hint-placeholder-val="{{ false }}"><div class="sc-ov sy-top"><div class="m-scrim m-a-fade" style="z-index:90"></div><div class="ex-bio m-a-rise" role="dialog" aria-label="Unlock Inkstead">${ms('fingerprint', 56, { c: 'var(--m-p)' })}<b class="m-titleL">Unlock Inkstead</b><span class="m-bodyM m-v">Touch the fingerprint sensor</span><div class="sc-row">${S.btn('Use PIN', { kind: 'text', onClick: A.x({ dlg: null, locked: false, $toast: 'Unlocked' }) })}${S.btn('Cancel', { kind: 'text', onClick: A.x({ dlg: null }) })}</div>${S.btn('Simulate: finger recognised', { kind: 'tonal', onClick: A.x({ dlg: null, locked: false, $toast: 'Unlocked' }) })}<p class="sy-cap">Android BiometricPrompt · BIOMETRIC_STRONG or device credential</p></div></div></sc-if>`;
  const overlay = `${lockScreen}${bio}
${SC.dialog(A, { key: 'qn', title: 'Quick note', body: '<textarea class="sc-in" style="height:120px;padding:12px 16px;resize:none" aria-label="Quick note">Ask Lena about the mount</textarea>', actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Save to Inbox', onClick: A.x({ dlg: null, $toast: 'Saved to Inbox' }) }] })}
${SC.dialog(A, { key: 'enc', icon: 'lock', title: 'Thesis journal is encrypted', body: `${SC.field('Library password', '•••••')}<sc-if value="{{ pwWrong }}" hint-placeholder-val="{{ false }}"><p class="m-bodyS m-err" style="margin:6px 0 0">That password is not right. 4 tries left before a short wait.</p></sc-if>`, actions: [{ label: 'Forgot password', onClick: A.x({ dlg: 'rec' }) }, { label: 'Wrong password', onClick: A.x({ pw: 1 }) }, { label: 'Unlock', onClick: A.x({ dlg: null, $toast: 'Opens Thesis journal' }) }] })}
${SC.dialog(A, { key: 'rec', title: 'Use your recovery code', body: `${SC.field('Recovery code', 'K7QM-2XPA-9DFE-R4T8-WN3C-6HJV')}<div style="height:10px"></div>${SC.field('New password', '••••••••••')}<p class="m-bodyS m-v">Strength: Good</p>`, actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Set new password', onClick: A.x({ dlg: null, $toast: 'New password set' }) }] })}
${SC.dialog(A, { key: 'empty', title: 'Empty trash?', text: '3 items are deleted for good. This cannot be undone.', actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Empty trash', onClick: A.x({ dlg: null, emptied: true, $toast: 'Trash emptied' }) }] })}
${SC.dialog(A, { key: 'forever', title: 'Delete forever?', text: 'This item cannot be restored afterwards.', actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Delete', onClick: A.x({ dlg: null, $toast: 'Deleted' }) }] })}
${SC.dialog(A, { key: 'bpw', title: 'Backup password', body: `${SC.field('Password', '••••••••••')}<div style="height:10px"></div>${SC.field('Repeat', '••••••••••')}`, actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Back up', onClick: A.x({ dlg: null, $toast: 'Backup saved to Internal storage › Backups' }) }] })}
${SC.dialog(A, { key: 'tprompt', title: 'Lecture', body: `${SC.field('Course', 'Physics 201')}<div style="height:10px"></div>${SC.field('Lecture number', '15')}`, actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Create', onClick: A.x({ dlg: null, $toast: 'Opens Lecture 15' }) }] })}
${SC.dialog(A, { key: 'crash', icon: 'bug_report', title: 'Inkstead closed unexpectedly', text: 'Your notes are saved. You can send a report: you will see every line before it goes. Safe mode starts without add-ons and custom fonts.', actions: [{ label: 'Not now', onClick: 'H.closeAll' }, { label: 'Start in safe mode', onClick: A.x({ dlg: null, $toast: 'Safe mode on' }) }, { label: 'Read and send', onClick: A.x({ dlg: null, $toast: 'Report sent' }) }] })}
${SC.menu(A, { key: 'tag', top: A.phone ? 260 : 240, end: 24, items: [{ label: 'Rename', icon: 'edit', onClick: A.x({ menu: null, $toast: 'Renamed' }) }, { label: 'Merge into…', icon: 'merge', onClick: A.x({ menu: null, $toast: 'Merged' }) }, { label: 'Colour', icon: 'palette', onClick: A.x({ menu: null }) }, { gap: true }, { label: 'Remove tag', icon: 'delete', danger: true, onClick: A.x({ menu: null, $toast: 'Tag removed' }) }] })}
${SC.SY.picker(A, { key: 'pickzip', mode: 'doc', title: 'Open from', path: ['Internal storage', 'Backups'], rootOn: 1, items: [{ name: 'Inkstead backup 2026-12-07.zip', sub: '212 MB · Sun', icon: 'folder_zip', pick: A.x({ sheet: null, st: 'loading', $seq: [[1800, { st: 'normal', $toast: 'Backup restored' }]] }) }, { name: 'Inkstead backup 2026-11-30.zip', sub: '208 MB', icon: 'folder_zip' }] })}`;
  const body = A.phone ? SC.frame(A, { active: 'none', overlay, raw: `<div class="sc-main" style="inset:32px 0 100px 0">${content}</div>` }) : SC.frame(A, { active: 'none', overlay, body: content });
  // Restore: the row folds away (ex-gone); Undo on the snackbar brings the last one back.
  const logic = `areaMore(s) { const TG = {}; [0, 1, 2].forEach((i) => { TG['g' + i] = s['tg' + i] ? 'ex-gone' : ''; }); return { TG, trashFull: !s.emptied, pwWrong: s.pw === 1 }; }
  onUndo() { const i = this.state.lastTg; if (i != null) this.setState({ ['tg' + i]: false, lastTg: null }); }`;
  const css = L.CSS + `
.m-li.ex-gone{animation:ex-gone 350ms cubic-bezier(.2,0,0,1) 120ms forwards;overflow:hidden}
@keyframes ex-gone{from{max-height:88px}to{max-height:0;min-height:0;padding-top:0;padding-bottom:0;opacity:0}}
.an[data-motion=reduced] .m-li.ex-gone,.an[data-eink=on] .m-li.ex-gone{animation:none;display:none}
.ex-tpl{display:grid;grid-template-columns:repeat(${A.phone ? 3 : 4},1fr);gap:12px}
.ex-t{display:flex;flex-direction:column;align-items:center;gap:6px}
.ex-t .page{display:block;width:100%;aspect-ratio:3/4;border-radius:8px;box-shadow:inset 0 0 0 1px var(--m-olv)}
.ex-t small{font-size:12px}
.ex-lock{position:absolute;inset:0;z-index:89;background:#101827;color:#fff;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:14px;padding:32px;text-align:center}
.ex-bio{position:absolute;inset-inline:0;bottom:0;z-index:91;background:var(--m-s1);border-radius:28px 28px 0 0;padding:28px 24px 32px;display:flex;flex-direction:column;align-items:center;gap:10px;max-width:560px;margin-inline:auto}`;
  return SC.build(A, { title: 'Extras', body, logic, css, state: { locked: false, emptied: false, pw: 0 } });
}

const coverage = L.cov('Extras', [
  ['Trash: restore, delete forever, empty, 30 days', 'library (trash)', 'Extras › Trash'],
  ['Tags: browse nested, rename, merge, colour, remove', 'tags', 'Extras › Tags › tag menu'],
  ['App lock with the Android biometric prompt and quick note while locked', 'platform (BiometricPrompt)', 'Extras › App lock → lock screen → Unlock / Quick note'],
  ['Unlock an encrypted notebook, wrong password, recovery code', 'crypto.notebook, crypto (vault)', 'Extras › Open an encrypted notebook'],
  ['Backup with a password and restore through the file picker', 'backup', 'Extras › Backup and restore'],
  ['Templates with prompts', 'templates', 'Extras › Templates → Lecture prompt'],
  ['What\'s new and help', 'onboarding', 'Extras › What\'s new, Help and tips'],
  ['Crash prompt with read-before-send and safe mode', 'diagnostics', 'Extras › Simulate crash'],
  ['Backup from a newer version', 'backup', 'Extras › state Error', 'error'],
  ['No screen lock set for app lock', 'platform (BiometricPrompt)', 'Extras › state No permission', 'denied'],
]);
module.exports = { build, coverage, portrait: false };
