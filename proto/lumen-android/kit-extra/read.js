// SPDX-License-Identifier: GPL-3.0-or-later
// Shared pieces for the Android "Ink and Read" screen boards (Notebook, Markdown, PDF, ePub, Study, Voice, Knowledge,
// Whiteboard, Scan, Math, Slides). Owned by the Ink and Read boards; the shared kit (kit/) is read only from here.
// What lives here: the device scaffold (phone 412 x 915, tablet 1280 x 800, tablet portrait 800 x 1280), board writing
// and canvas entries, the screen-state and font-size props, and the Android-only flows these areas need:
// predictive back, the system document picker (SAF), the Android share sheet, runtime permission dialogs,
// Ctrl keyboard shortcuts and right-click menus for ChromeOS and keyboards.
'use strict';
const fs = require('fs');
const path = require('path');
const P = require('../kit/paths');
const T = require('../kit/tokens');
const S = require('../kit/shell');
const { artboard, write } = require('../kit/page');
const L = require(P.LUMEN_KIT + '/i18n');
const B = require(P.LUMEN_KIT + '/brand');
const { apple } = require('./apple');

// ---------- strings: English ¦ Dutch ¦ Arabic, merged into the shared table in memory ----------
function loadStrings() {
  const tab = L.table();
  for (const f of fs.readdirSync(__dirname).filter((x) => /^read.*\.txt$/.test(x)).sort()) {
    for (const line of fs.readFileSync(path.join(__dirname, f), 'utf8').split('\n')) {
      if (!line.trim() || line.startsWith('#')) continue;
      const [en, nl, ar] = line.split(' ¦ ').map((s) => (s || '').trim());
      if (!en) continue;
      const arx = ar && /^[^\p{L}]*[A-Za-z]/u.test(ar) ? '‏' + ar : ar;
      tab.set(en, [en, nl || '', arx || '']);
    }
  }
}
loadStrings();

// ---------- devices ----------
const DEV = {
  phone: { id: 'phone', w: 412, h: 915, file: 'Phone', label: 'Phone', wc: 'compact' },
  tablet: { id: 'tablet', w: 1280, h: 800, file: 'Tablet', label: 'Tablet', wc: 'expanded' },
  tabletP: { id: 'tabletP', w: 800, h: 1280, file: 'Tablet', suffix: '-Portrait', label: 'Tablet portrait', wc: 'medium' },
};
const h = (n) => `{{ ${n} }}`;
const when = (hole, inner, ph = false) => `<sc-if value="{{ ${hole} }}" hint-placeholder-val="{{ ${ph} }}">${inner}</sc-if>`;
const each = (hole, as, inner, n = 3) => `<sc-for list="{{ ${hole} }}" as="${as}" hint-placeholder-count="${n}">${inner}</sc-for>`;

// Top-level navigation by width class: bar under 600 dp (Today first), rail 600-839, permanent 296 dp drawer from 840.
const PLACE_HANDLERS = { today: 'navToday', notes: 'navNotes', study: 'navStudy', tasks: 'navTasks', voice: 'navVoice' };
function nav(dev, active) {
  if (dev === 'phone') return `<div class="rd-nb">${S.navBar({ active, handlers: PLACE_HANDLERS })}</div>`;
  if (dev === 'tabletP') return `<div class="rd-rail">${S.navRail({ active, handlers: PLACE_HANDLERS, onMenu: 'openDrawer' })}</div>
${when('drawerOn', `<div class="m-scrim m-a-fade" onClick="{{ closeDrawer }}"></div><div class="m-a-fade rd-drw-modal">${S.drawer({ active: active === 'voice' ? 'voice' : active, modal: true, onClose: 'closeDrawer' })}</div>`)}`;
  return `<div class="rd-drw">${S.drawer({ active: active === 'voice' ? 'voice' : active })}</div>`;
}
// Inset of the content area for a top-level place on each device.
// Phone: the navigation bar is 80 dp over a 20 dp gesture area, so content ends 100 dp above the bottom edge.
const NAV_INSET = { phone: 'inset-block:32px 100px;inset-inline:0', tablet: 'inset-block:32px 0;inset-inline:296px 0', tabletP: 'inset-block:32px 0;inset-inline:96px 0' };

// ---------- overlays ----------
// A sheet: bottom sheet on a phone, modal side sheet from medium width (M3 adaptive). Wrap in when().
function sheet(dev, o) {
  if (dev === 'phone') return S.bottomSheet(Object.assign({}, o, { style: 'max-height:86%;overflow:auto' + (o.style ? ';' + o.style : '') }));
  return S.sideSheet(Object.assign({}, o, { style: 'width:' + (o.w || 400) + 'px;overflow:auto' + (o.style ? ';' + o.style : '') }));
}
// A centred dialog with its scrim.
const modal = (o) => `<div class="m-scrim m-a-fade"${o.onDismiss ? ` onClick="{{ ${o.onDismiss} }}"` : ''}></div><div class="rd-center">${S.dialog(o)}</div>`;
// Snackbar: a replaced message steps back behind the new one (kit/motion.js .mo-prev) and the text swaps in place.
const snack = (bottom = 96) => when('toastPrevOn', S.snackbar({ text: '{{ toastPrev }}', cls: 'mo-prev', style: `position:absolute;inset-inline:16px;bottom:${bottom}px;z-index:59` })) + when('toastOn', S.snackbar({ text: '<span data-roll="swap">{{ toast }}</span>', cls: 'm-a-rise', style: `position:absolute;inset-inline:16px;bottom:${bottom}px;z-index:60` }));

// Empty, loading, error, offline and permission states share one layout: icon, title, text, actions.
function stateView(o) {
  return `<div class="rd-state" role="status">${o.loading ? S.loading(56, { contained: true }) : `<span class="rd-state-ic">${S.ms(o.icon || 'info', 32)}</span>`}
<div class="m-titleL">${o.title}</div>${o.text ? `<p class="m-bodyM m-v">${o.text}</p>` : ''}${o.actions ? `<div class="rd-state-acts">${o.actions.map((a) => S.btn(a.label, a)).join('')}</div>` : ''}</div>`;
}
const offlineBanner = (text) => `<div class="m-banner rd-offline" role="status">${S.ms('cloud_off', 22)}<span style="flex:1">${text || 'You are offline. Changes stay on this device and sync when you are back online.'}</span></div>`;

// Runtime permission dialog (Android 14+ system look): the app icon, the question, then the choices stacked.
function permDialog(kind) {
  const K = {
    mic: { icon: 'mic', q: 'Allow Inkstead to record audio?', opts: ['While using the app', 'Only this time', 'Don’t allow'] },
    cam: { icon: 'photo_camera', q: 'Allow Inkstead to take pictures and record video?', opts: ['While using the app', 'Only this time', 'Don’t allow'] },
    notif: { icon: 'notifications', q: 'Allow Inkstead to send you notifications?', opts: ['Allow', 'Don’t allow'] },
  }[kind];
  const hs = ['permAllow', K.opts.length === 3 ? 'permOnce' : 'permDeny', 'permDeny'];
  return `<div class="m-scrim m-a-fade"></div><div class="rd-center"><div class="rd-perm m-a-pop" role="alertdialog" aria-label="${K.q}">
<span class="rd-perm-ic">${S.ms(K.icon, 26)}</span><div class="rd-perm-q"><span class="no-tr" translate="no">Inkstead</span>: <span>${K.q}</span></div>
${K.opts.map((t, i) => `<button class="rd-perm-b" onClick="{{ ${hs[i]} }}">${t}</button>`).join('')}</div></div>`;
}
// The in-app explanation shown before the system dialog, and again after a refusal (then with Open app settings).
function permRationale(o) {
  return stateView({ icon: o.icon, title: o.title, text: o.text, actions: o.denied
    ? [{ label: 'Open app settings', icon: 'settings', onClick: 'openAppSettings' }, { label: 'Not now', kind: 'text', onClick: o.onCancel || 'permCancel' }]
    : [{ label: 'Continue', onClick: o.onAsk || 'permAsk' }, { label: 'Not now', kind: 'text', onClick: o.onCancel || 'permCancel' }] });
}

// The system document picker (Storage Access Framework), drawn as the Files picker the system shows:
// mode 'open' = ACTION_OPEN_DOCUMENT with a MIME filter, 'create' = ACTION_CREATE_DOCUMENT (export), 'tree' = folder.
const PICK_FILES = {
  pdf: [['picture_as_pdf', 'Ch. 4 — Entropy.pdf', '2.4 MB · 8 Dec'], ['picture_as_pdf', 'Lab safety rules.pdf', '310 kB · 2 Dec'], ['picture_as_pdf', 'Problem set 7.pdf', '96 kB · 1 Dec']],
  audio: [['audio_file', 'Seminar 12 Dec.m4a', '38 MB · 12 Dec'], ['audio_file', 'Office hours.aac', '6.1 MB · 4 Dec'], ['audio_file', 'Voice memo 031.m4a', '1.2 MB · 1 Dec']],
  epub: [['menu_book', 'Walden.epub', '1.1 MB · 30 Nov'], ['menu_book', 'Middlemarch.epub', '2.9 MB · 21 Nov']],
  folder: [['folder', 'Inkstead', 'Library folder'], ['folder', 'Documents', '42 items'], ['folder', 'Download', '17 items']],
};
function docPicker(dev, o) {
  const create = o.mode === 'create', tree = o.mode === 'tree';
  const files = PICK_FILES[o.kind || 'pdf'] || PICK_FILES.pdf;
  const roots = [['schedule', 'Recent'], ['download', 'Downloads'], ['smartphone', 'Internal storage'], ['sd_card', 'SD card'], ['folder_special', 'Inkstead']];
  const side = dev === 'phone' ? '' : `<nav class="rd-pk-roots">${roots.map(([i, t], k) => `<div class="rd-pk-root${k === (create ? 4 : 1) ? ' on' : ''}">${S.ms(i, 22)}<span>${t}</span></div>`).join('')}</nav>`;
  const rows = files.map(([i, t, m], k) => `<button class="rd-pk-row" onClick="{{ ${o.onPick || 'pickDone'} }}"><span class="rd-pk-th">${S.ms(i, 26)}</span><span class="t"><b class="no-tr" translate="no">${t}</b><small class="no-tr" translate="no">${m}</small></span></button>`).join('');
  const foot = create ? `<div class="rd-pk-foot"><div class="rd-pk-name"><span class="m-labelM m-v">File name</span><b class="no-tr" translate="no">${o.fileName || 'Lecture 14 — Thermodynamics.pdf'}</b></div>${S.btn('Save', { onClick: o.onPick || 'pickDone' })}</div>`
    : tree ? `<div class="rd-pk-foot"><span style="flex:1"></span>${S.btn('Use this folder', { onClick: o.onPick || 'pickDone' })}</div>` : '';
  return `<div class="rd-pk m-a-rise" role="dialog" aria-label="${create ? 'Save to' : tree ? 'Choose a folder' : 'Open from'}">
<div class="rd-pk-bar">${S.ib('close', 'Cancel', { onClick: o.onCancel || 'pickCancel' })}<b>${create ? 'Save to' : tree ? 'Choose a folder' : 'Open from'}</b><span style="flex:1"></span>${S.ib('search', 'Search')}${S.ib('more_vert', 'More')}</div>
<div class="rd-pk-main">${side}<div class="rd-pk-list"><div class="rd-pk-crumb">${S.ms('folder', 18)}<span>${create ? 'Inkstead' : 'Downloads'}</span>${S.ico('chevron_right', 18)}<span class="m-v">${o.filter || 'PDF files'}</span></div>${rows}</div></div>${foot}</div>`;
}

// The Android share sheet (system): content preview, Copy and Nearby targets as plain app tiles (no store services).
function shareSheet(o) {
  const apps = [['mail', 'Email'], ['sms', 'Messages'], ['folder', 'Files'], ['bluetooth', 'Bluetooth'], ['print', 'Print'], ['note_add', 'Inkstead']];
  return `<div class="m-scrim m-a-fade" onClick="{{ ${o.onDismiss || 'closeShare'} }}"></div><div class="rd-share m-a-rise" role="dialog" aria-label="Share">
<div class="handle"></div><div class="rd-sh-prev"><span class="rd-sh-th">${S.ms(o.icon || 'description', 26)}</span><span class="t"><b class="no-tr" translate="no">${o.title}</b><small>${o.sub}</small></span>${S.btn('Copy', { kind: 'tonal', size: 's', icon: 'content_copy', onClick: o.onCopy || 'shareCopy' })}</div>
<div class="rd-sh-apps">${apps.map(([i, t]) => `<button class="rd-sh-app" onClick="{{ ${o.onApp || 'shareApp'} }}"><span>${S.ms(i, 26)}</span><small>${t}</small></button>`).join('')}</div></div>`;
}

// Predictive back: while the back gesture is held, the screen shrinks and the previous screen shows behind it.
function predictiveBack(prevTitle, prevInner) {
  return when('backPeek', `<div class="rd-pb-prev">${prevInner || `<div class="rd-pb-ghost">${S.ms('arrow_back', 22)}<b>${prevTitle}</b></div>`}</div>
<div class="rd-pb-hint m-a-fade">${S.ico('arrow_back', 20)}<span>Release to go back to</span> <b>${prevTitle}</b>${S.btn('Cancel', { kind: 'text', size: 's', onClick: 'backCancel' })}${S.btn('Go back', { kind: 'tonal', size: 's', onClick: 'backCommit' })}</div>`);
}

// Keyboard shortcuts (Ctrl + / on ChromeOS and with a keyboard): the system shortcut helper, grouped.
function shortcuts(groups) {
  return `<div class="m-scrim m-a-fade" onClick="{{ closeKbd }}"></div><div class="rd-center"><div class="rd-kbd m-a-pop" role="dialog" aria-label="Keyboard shortcuts">
<div class="rd-kbd-hd">${S.ms('keyboard', 24)}<b>Keyboard shortcuts</b><span style="flex:1"></span>${S.ib('close', 'Close', { onClick: 'closeKbd' })}</div>
<div class="rd-kbd-cols">${groups.map(([g, rows]) => `<section><h3>${g}</h3>${rows.map(([t, k]) => `<div class="rd-kbd-row"><span>${t}</span><span class="rd-keys no-tr" translate="no" dir="ltr">${k.split('+').map((x) => `<kbd>${x}</kbd>`).join('')}</span></div>`).join('')}</section>`).join('')}</div></div></div>`;
}
// A right-click (or long-press) menu at a fixed spot.
const ctxMenu = (items, style) => when('ctxOn', `<div class="rd-ctx-scrim" onClick="{{ closeCtx }}"></div>${S.menu(items, { cls: 'm-a-pop rd-ctx', style })}`);

// ---------- props and logic ----------
const FS = { 'Default': '100', 'Large (130%)': '130', 'Largest (200%)': '200' };
function props(states) {
  const p = { fontSize: { editor: 'enum', options: Object.keys(FS), default: 'Default' } };
  if (states) p.screen = { editor: 'enum', options: states, default: states[0] };
  return p;
}

// Navigation, overlays, toasts and the Android flows. Written as a real class so Node checks the syntax.
class RdNav {
  get rdState() { return this.state.st || this.props.screen || ''; }
  go(scr, extra) { return () => { const s = this.state; this.setState(Object.assign({ scr, ov: null, ctx: false, hist: (s.hist || []).concat([s.scr]).slice(-12) }, extra || {})); }; }
  swap(scr, extra) { return () => this.setState(Object.assign({ scr, ov: null }, extra || {})); }
  back() { return () => { const hh = (this.state.hist || []).slice(); const scr = hh.pop() || this.state.home || 'home'; this.setState({ scr, hist: hh, ov: null, backPeek: false }); }; }
  open(ov, extra) { return () => this.setState(Object.assign({ ov, ctx: false }, extra || {})); }
  close(extra) { return () => this.setState(Object.assign({ ov: null }, extra || {})); }
  setSt(st) { return () => this.setState({ st, ov: null }); }
  toastShow(text) { clearTimeout(this._toastT); const prev = this.state.toast; if (prev && prev !== text) { clearTimeout(this._tpT); this._tpT = setTimeout(() => this.setState({ toastPrev: null }), 440); } this.setState({ toast: text, toastPrev: prev && prev !== text ? prev : null }); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
  toastH(text, extra) { return () => { this.setState(Object.assign({ ov: null, ctx: false, pick: null, share: false }, extra || {})); this.toastShow(text); }; }
  is(list, cur) { const o = {}; list.forEach((k) => { o[k] = k === cur; }); return o; }
  cls(list, cur) { const o = {}; list.forEach((k) => { o[k] = k === cur ? 'on' : ''; }); return o; }
  rdVals() {
    const s = this.state; const fsMap = { 'Default': '100', 'Large (130%)': '130', 'Largest (200%)': '200' };
    const perm = s.perm || null;
    return {
      fsAttr: fsMap[this.props.fontSize] || '100', stAttr: String(this.rdState).toLowerCase().replace(/[^a-z]+/g, '-'),
      toastOn: !!s.toast, toast: s.toast || '', toastPrevOn: !!(s.toastPrev && s.toast), toastPrev: s.toastPrev || '',
      ovIs: this.is(this.OVS || [], s.ov), scrIs: this.is(this.SCRS || [], s.scr),
      backPeek: !!s.backPeek, backOff: !s.backPeek, backAttr: s.backPeek ? 'peek' : '', peekBack: () => this.setState({ backPeek: true, ov: null }),
      backCancel: () => this.setState({ backPeek: false }), backCommit: () => { this.setState({ backPeek: false }); this.toastShow(this.BACK_TO ? 'Back to ' + this.BACK_TO : 'Back'); },
      pickOn: !!s.pick, pickOpen: s.pick === 'open', pickCreate: s.pick === 'create', pickTree: s.pick === 'tree',
      pickCancel: () => this.setState({ pick: null }),
      shareOn: !!s.share, openShare: () => this.setState({ share: true, ov: null, ctx: false }), closeShare: () => this.setState({ share: false }),
      shareCopy: () => { this.setState({ share: false }); this.toastShow('Copied'); }, shareApp: () => { this.setState({ share: false }); this.toastShow('Shared'); },
      permOn: !!perm, permMic: perm === 'mic', permCam: perm === 'cam', permNotif: perm === 'notif',
      permAllow: () => { const k = this.state.perm; this.setState({ perm: null, granted: Object.assign({}, this.state.granted, { [k]: true }), denied: Object.assign({}, this.state.denied, { [k]: false }) }); if (this.onGrant) this.onGrant(k); },
      permOnce: () => { const k = this.state.perm; this.setState({ perm: null, granted: Object.assign({}, this.state.granted, { [k]: true }) }); if (this.onGrant) this.onGrant(k); },
      permDeny: () => { const k = this.state.perm; this.setState({ perm: null, denied: Object.assign({}, this.state.denied, { [k]: true }) }); },
      openAppSettings: () => this.toastShow('Opens Android Settings › Apps › Inkstead › Permissions'),
      kbdOn: !!s.kbd, openKbd: () => this.setState({ kbd: true, ov: null }), closeKbd: () => this.setState({ kbd: false }),
      ctxOn: !!s.ctx, openCtx: (e) => { if (e && e.preventDefault) e.preventDefault(); this.setState({ ctx: true }); }, closeCtx: () => this.setState({ ctx: false }),
      drawerOn: !!s.drawer, openDrawer: () => this.setState({ drawer: true }), closeDrawer: () => this.setState({ drawer: false }),
      navToday: () => this.toastShow('Today opens here'), navNotes: () => this.toastShow('Notes opens here'), navStudy: () => this.toastShow('Study opens here'),
      navTasks: () => this.toastShow('Tasks opens here'), navVoice: () => this.toastShow('Voice opens here'),
      closeOv: () => this.setState({ ov: null }),
    };
  }
}
const classSrc = (cls) => cls.toString().replace(/^class\s+\w+\s*\{/, '').replace(/\}\s*$/, '');
const NAV_LOGIC = classSrc(RdNav);

// ---------- CSS ----------
const CSS = `
.rd{position:absolute;inset:0;background:var(--m-s);color:var(--m-on);overflow:hidden}
.rd .m-tab .tt span span,.rd .m-tab .tt b span{display:inline}
.rd .m-tab,.rd .m-tabs,.rd .m-lab{flex-shrink:0}
.rd-scr{position:absolute;inset:0;background:var(--m-s);transition:transform .25s cubic-bezier(.2,0,0,1),border-radius .25s}
.rd[data-back=peek] .rd-scr{transform:translateX(calc(var(--dir,1) * 28px)) scale(.9);border-radius:32px;overflow:hidden;box-shadow:0 20px 60px rgba(10,14,30,.35)}
.lm[dir=rtl] .rd{--dir:-1}
.rd-pb-prev{position:absolute;inset:0;background:var(--m-s2)}
.rd-pb-ghost{display:flex;align-items:center;gap:10px;padding:48px 24px;font-weight:500;font-size:20px;line-height:26px;color:var(--m-onv)}
.rd-pb-hint{position:absolute;inset-inline:16px;bottom:28px;z-index:70;display:flex;align-items:center;gap:8px;flex-wrap:wrap;padding:10px 14px;border-radius:16px;background:var(--m-inv);color:var(--m-oninv)}
.rd-pb-hint .m-btn.text{color:var(--m-invp)}
.rd-nb{position:absolute;inset-inline:0;bottom:0;padding-bottom:20px;background:var(--m-cd);z-index:20}
.rd-nb .m-nb{background:var(--m-cd)}
/* Top-level places (Study, Voice, Knowledge) sit on the Lumen grouped canvas, like the Places boards. */
.rd:is([data-area=Study],[data-area=Voice],[data-area=Knowledge]){--m-bar:var(--m-cv)}
.rd:is([data-area=Study],[data-area=Voice],[data-area=Knowledge]) .rd-scr{background:var(--m-cv)}
.rd-rail{position:absolute;top:32px;bottom:0;inset-inline-start:0;display:flex;z-index:20}
.rd-drw{position:absolute;top:32px;bottom:0;inset-inline-start:0;display:flex;z-index:20}
.rd-drw-modal{position:absolute;top:0;bottom:0;inset-inline-start:0;display:flex;z-index:41}
.rd-center{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;padding:24px;z-index:45;pointer-events:none}
.rd-center>*{pointer-events:auto;max-width:100%}
.rd .m-scrim{z-index:40}.rd .m-bs,.rd .m-ss{z-index:41}
.rd-state{position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:12px;padding:32px;text-align:center;z-index:5;background:var(--m-s)}
.rd-state p{max-width:420px;margin:0}
.rd-state-ic{display:flex;width:72px;height:72px;border-radius:24px;align-items:center;justify-content:center;background:var(--m-pc);color:var(--m-onpc)}
.rd-state-acts{display:flex;gap:8px;flex-wrap:wrap;justify-content:center;margin-top:8px}
.rd-offline{position:absolute;inset-inline:12px;z-index:25}
.rd-perm{width:312px;border-radius:28px;background:var(--m-s3);padding:24px 16px 16px;display:flex;flex-direction:column;align-items:center;gap:8px;text-align:center;box-shadow:0 12px 40px rgba(0,0,0,.25)}
.rd-perm-ic{display:flex;width:44px;height:44px;border-radius:50%;align-items:center;justify-content:center;background:var(--m-pc);color:var(--m-onpc)}
.rd-perm-q{font-weight:400;font-size:20px;line-height:27px;margin:6px 8px 12px}
.rd-perm-b{width:100%;min-height:48px;border:0;border-radius:24px;background:var(--m-s1, var(--m-s2));color:var(--m-p);font-weight:500;font-size:15px;line-height:20px;cursor:pointer;padding:8px 12px}
.rd-pk{position:absolute;inset:0;z-index:50;background:var(--m-s);display:flex;flex-direction:column}
.rd-pk-bar{display:flex;align-items:center;gap:4px;padding:36px 8px 4px}
.rd-pk-bar b{font-weight:400;font-size:22px;line-height:28px;margin-inline-start:8px}
.rd-pk-main{flex:1;display:flex;min-height:0}
.rd-pk-roots{width:256px;padding:8px 12px;display:flex;flex-direction:column;gap:2px;border-inline-end:1px solid var(--m-olv)}
.rd-pk-root{display:flex;align-items:center;gap:12px;min-height:48px;padding:0 16px;border-radius:24px;font-weight:500;font-size:14px;line-height:20px}
.rd-pk-root.on{background:var(--m-sc2, var(--m-pc));color:var(--m-onpc)}
.rd-pk-list{flex:1;padding:8px 16px;overflow:auto}
.rd-pk-crumb{display:flex;align-items:center;gap:6px;padding:8px 4px 12px;font-weight:500;font-size:14px;line-height:20px}
.rd-pk-row{display:flex;align-items:center;gap:14px;width:100%;min-height:64px;padding:8px;border:0;background:none;color:inherit;text-align:start;border-radius:16px;cursor:pointer}
.rd-pk-row:hover{background:color-mix(in srgb,var(--m-on) 6%,transparent)}
.rd-pk-row .t{display:flex;flex-direction:column;min-width:0}.rd-pk-row b{font-weight:500;font-size:16px;line-height:22px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.rd-pk-row small{font-weight:400;font-size:13px;line-height:18px;color:var(--m-onv)}
.rd-pk-th{display:flex;width:44px;height:44px;border-radius:12px;align-items:center;justify-content:center;background:var(--m-s3);color:var(--m-p)}
.rd-pk-foot{display:flex;align-items:center;gap:12px;padding:12px 16px 28px;border-top:1px solid var(--m-olv)}
.rd-pk-name{flex:1;display:flex;flex-direction:column;padding:8px 14px;border-radius:12px;border:1px solid var(--m-ol);min-width:0}
.rd-pk-name b{font-weight:400;font-size:16px;line-height:22px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.rd-share{position:absolute;inset-inline:0;bottom:0;z-index:41;background:var(--m-s1, var(--m-s2));border-radius:28px 28px 0 0;padding:8px 16px 32px;max-width:640px;margin-inline:auto}
.rd-share .handle{width:32px;height:4px;border-radius:2px;background:var(--m-onv);opacity:.4;margin:6px auto 14px}
.rd-sh-prev{display:flex;align-items:center;gap:12px;padding:8px;border-radius:16px;background:var(--m-s3)}
.rd-sh-prev .t{flex:1;min-width:0;display:flex;flex-direction:column}.rd-sh-prev b{font-weight:500;font-size:15px;line-height:20px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.rd-sh-prev small{font-weight:400;font-size:13px;line-height:18px;color:var(--m-onv)}
.rd-sh-th{display:flex;width:48px;height:48px;border-radius:12px;align-items:center;justify-content:center;background:var(--m-pc);color:var(--m-onpc);flex:none}
.rd-sh-apps{display:grid;grid-template-columns:repeat(auto-fill,minmax(72px,1fr));gap:12px 8px;margin-top:18px}
.rd-sh-app{display:flex;flex-direction:column;align-items:center;gap:6px;border:0;background:none;color:inherit;cursor:pointer;padding:4px}
.rd-sh-app>span{display:flex;width:52px;height:52px;border-radius:16px;align-items:center;justify-content:center;background:var(--m-s4);color:var(--m-on)}
.rd-sh-app small{font-weight:400;font-size:12px;line-height:16px;text-align:center}
.rd-kbd{width:720px;max-height:90%;overflow:auto;border-radius:28px;background:var(--m-s3);padding:16px 24px 24px}
.rd-kbd-hd{display:flex;align-items:center;gap:12px;margin-bottom:8px}.rd-kbd-hd b{font-weight:400;font-size:22px;line-height:28px}
.rd-kbd-cols{display:grid;grid-template-columns:repeat(auto-fit,minmax(200px,1fr));gap:8px 24px}
.rd-kbd h3{font-weight:500;font-size:14px;line-height:20px;color:var(--m-p);margin:12px 0 6px}
.rd-kbd-row{display:flex;align-items:center;gap:8px;min-height:36px;font-weight:400;font-size:14px;line-height:20px}.rd-kbd-row>span:first-child{flex:1}
.rd-keys{display:flex;gap:4px}.rd-keys kbd{font-weight:500;font-size:12px;line-height:16px;padding:3px 7px;border-radius:6px;background:var(--m-s5, var(--m-s4));border:1px solid var(--m-olv)}
.rd-ctx-scrim{position:absolute;inset:0;z-index:44}
.rd .rd-ctx{position:absolute;z-index:45}
.rd-mono{font-family:ui-monospace,monospace}
/* tablet hover (mouse, trackpad): rows and buttons show the M3 hover layer */
.rd .m-li:hover,.rd .rd-row:hover{background:color-mix(in srgb,var(--m-on) 6%,transparent)}
/* font size (Android font scale): text grows, layout reflows */
.rd[data-fs="130"] .m-bodyM,.rd[data-fs="130"] .m-li .t,.rd[data-fs="130"] .m-btn span,.rd[data-fs="130"] .m-chip span,.rd[data-fs="130"] .rd-fs{font-size:18px;line-height:24px}
.rd[data-fs="130"] .m-titleM,.rd[data-fs="130"] .m-titleS{font-size:21px;line-height:27px}.rd[data-fs="130"] .m-titleL{font-size:28px;line-height:34px}
.rd[data-fs="130"] .m-li small,.rd[data-fs="130"] .m-bodyS,.rd[data-fs="130"] .m-labelM,.rd[data-fs="130"] .m-labelS{font-size:16px;line-height:21px}
.rd[data-fs="130"] .m-tab .tt b{font-size:24px;line-height:30px}.rd[data-fs="130"] .m-nbi span{font-size:15px}
.rd[data-fs="200"] .m-bodyM,.rd[data-fs="200"] .m-li .t,.rd[data-fs="200"] .m-btn span,.rd[data-fs="200"] .m-chip span,.rd[data-fs="200"] .rd-fs{font-size:26px;line-height:33px}
.rd[data-fs="200"] .m-titleM,.rd[data-fs="200"] .m-titleS{font-size:30px;line-height:37px}.rd[data-fs="200"] .m-titleL{font-size:36px;line-height:44px}
.rd[data-fs="200"] .m-li small,.rd[data-fs="200"] .m-bodyS,.rd[data-fs="200"] .m-labelM,.rd[data-fs="200"] .m-labelS{font-size:22px;line-height:28px}
.rd[data-fs="200"] .m-tab .tt b{font-size:28px;line-height:34px}.rd[data-fs="200"] .m-nbi span{font-size:18px}
.rd[data-fs="200"] .m-li{min-height:72px;height:auto;padding-block:10px}.rd[data-fs="130"] .m-li{height:auto;padding-block:8px}
.rd[data-fs="200"] .m-li .t,.rd[data-fs="130"] .m-li .t{white-space:normal}
/* e-ink: no motion, no shadow on our own layers, 56 dp targets */
.lm[data-eink=on] .rd-scr,.lm[data-eink=on] .rd-pk,.lm[data-eink=on] .rd-share{transition:none;box-shadow:none}
.lm[data-eink=on] .rd-perm,.lm[data-eink=on] .rd-kbd,.lm[data-eink=on] .rd-share{border:2px solid #000}
.lm[data-eink=on] .rd .m-ib{min-width:56px;min-height:56px}
`;

// ---------- board output ----------
const CANVAS = path.join(P.OUT, 'canvas-read.json');
const COVER = path.join(P.OUT, 'coverage-read.json');
const AREAS = ['Notebook', 'Markdown', 'PDF', 'ePub', 'Study', 'Voice', 'Knowledge', 'Whiteboard', 'Scan', 'Math', 'Slides'];
function fileName(dev, area) { const d = DEV[dev]; return `${d.file}-${area}${d.suffix || ''}.dc.html`; }

// board({ dev, area, body, logic, state, states, extraCss, ink, tray, back })
// body is the screen; it is wrapped in .rd (font size, screen state) and .rd-scr (moves away on predictive back).
function board(o) {
  const d = DEV[o.dev];
  const back = o.back ? predictiveBack(o.back) : '';
  const body = `<div class="rd" data-fs="{{ fsAttr }}" data-st="{{ stAttr }}" data-back="{{ backAttr }}" data-dev="${o.dev}" data-area="${o.area}">${back}<div class="rd-scr">${o.body}</div>
${o.overlays || ''}
${when('pickOn', `${when('pickOpen', docPicker(o.dev, Object.assign({ mode: 'open' }, o.picker || {})))}${when('pickCreate', docPicker(o.dev, Object.assign({}, o.picker || {}, o.pickerCreate || {}, { mode: 'create' })))}${when('pickTree', docPicker(o.dev, Object.assign({ mode: 'tree', kind: 'folder', filter: 'Folders' })))}`)}
${when('shareOn', shareSheet(o.share || { title: o.area, sub: 'Inkstead' }))}
${when('permOn', `${when('permMic', permDialog('mic'))}${when('permCam', permDialog('cam'))}${when('permNotif', permDialog('notif'))}`)}
${o.dev === 'phone' ? '' : when('kbdOn', shortcuts(o.keys || []))}
${snack(o.dev === 'phone' ? (o.snackBottom || 100) : (o.snackBottomT || 32))}</div>`;
  const logic = NAV_LOGIC + '\n' + (o.logic || '');
  const html = artboard({ title: `Lumen Android · ${d.label} · ${o.area}`, w: d.w, h: d.h, body, logic, ink: o.ink, tray: o.tray,
    state: Object.assign({ scr: null, ov: null, hist: [], toast: null }, o.state || {}), props: Object.assign(props(o.states), o.props || {}),
    extraCss: CSS + (o.extraCss || '') });
  const file = fileName(o.dev, o.area);
  const r = write(path.join(P.PROJECT, file), html, { force: o.force });
  // Canvas entry: page "Android phone" or "Android tablet", one column per area, portrait under its landscape twin.
  let c = {}; try { c = JSON.parse(fs.readFileSync(CANVAS, 'utf8')); } catch (e) { c = {}; }
  c.boards = c.boards || {};
  const col = AREAS.indexOf(o.area); const page = o.dev === 'phone' ? 'android-phone' : 'android-tablet';
  const x = o.dev === 'phone' ? col * (412 + 80) : col * (1280 + 80);
  const y = o.dev === 'tabletP' ? 800 + 120 : 0;
  c.pages = [{ id: 'android-phone', name: 'Android phone' }, { id: 'android-tablet', name: 'Android tablet' }];
  c.owner = 'Agent 2 (Ink and Read): entries for out/project/canvas.json; Agent 1 merges.';
  c.boards[file] = { x, y: o.dev === 'phone' ? 0 : y, w: d.w, h: d.h, page, title: o.area + (o.dev === 'tabletP' ? ' · portrait' : ''), is_interactive: true };
  fs.writeFileSync(CANVAS, JSON.stringify(c, null, 2));
  return r;
}

// Coverage rows: { capability, core, device, board, state, how }. Each area file calls cover(area, rows) once.
function cover(area, rows) {
  let all = {}; try { all = JSON.parse(fs.readFileSync(COVER, 'utf8')); } catch (e) { all = {}; }
  if (Array.isArray(all)) all = {};
  all[area] = rows;
  fs.writeFileSync(COVER, JSON.stringify(all, null, 1));
}

module.exports = { DEV, h, when, each, nav, NAV_INSET, sheet, modal, snack, stateView, offlineBanner, permDialog, permRationale, docPicker,
  shareSheet, predictiveBack, shortcuts, ctxMenu, props, RdNav, classSrc, NAV_LOGIC, CSS, board, cover, fileName, AREAS, apple, S, T, B, P, L };
