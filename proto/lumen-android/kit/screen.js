// SPDX-License-Identifier: GPL-3.0-or-later
// Lumen on Android: the app shell for screen boards (shared by Places and Ink and Read).
//
//   const SC = require('../../kit/screen');
//   const A = SC.area('phone' | 'tablet' | 'tabletP', 'Today');
//   SC.build(A, { title, body: SC.frame(A, {...}), state, logic, css });
//
// Devices: phone 412 x 915 (compact: navigation bar, Today first), tabletP 800 x 1280 (medium: rail, its menu
// button opens the modal drawer), tablet 1280 x 800 (expanded: permanent 296 dp drawer). Boards are drawn at
// real size; the board settings button in the status bar opens the same control row as the DS boards
// (theme, look, e-ink, contrast, motion, EN/NL/AR, device) plus text size and the screen state
// (normal, empty, loading, error, offline, permission denied).
//
// Handlers are registered patches, as in the Apple Places kit: A.h(name, patch) / A.x(patch) return a hole name.
// Patch keys: plain state keys; $toggle; $toast (snackbar); $seq [[ms, patch]]; $back (pop the stack);
// $push (push a screen); $inc; $call (a logic method). A.is(key, val) -> boolean hole; A.on(key, val) -> 'on' class hole.
'use strict';
const path = require('path');
const P = require('./paths');
const T = require('./tokens');
const S = require('./shell');
const { artboard, write } = require('./page');
const SY = require('./system');
const MO = require('./motion');

const DEV = {
  phone: { w: 412, ht: 915, wc: 'compact', name: 'Phone portrait', file: 'Phone' },
  tabletP: { w: 800, ht: 1280, wc: 'medium', name: 'Tablet portrait', file: 'Tablet', suffix: '-Portrait' },
  tablet: { w: 1280, ht: 800, wc: 'expanded', name: 'Tablet landscape', file: 'Tablet' },
};
const sane = (v) => String(v).replace(/[^A-Za-z0-9]/g, '_');

function area(dev, name) {
  if (!DEV[dev]) throw new Error('unknown device ' + dev);
  const patches = {}, flags = new Map(), cls = {};
  let auto = 0;
  const A = {
    ...DEV[dev], dev, name, phone: dev === 'phone', tab: dev === 'tablet', tabP: dev === 'tabletP', wide: dev !== 'phone',
    home: 'home',
    h(n, patch) {
      if (typeof n === 'object') { patch = n; n = 'a' + (auto++); }
      if (patches[n] && JSON.stringify(patches[n]) !== JSON.stringify(patch)) throw new Error('handler clash ' + n);
      patches[n] = patch; return 'H.' + n;
    },
    x(patch) { const js = JSON.stringify(patch); let hh = 5381; for (let i = 0; i < js.length; i++) hh = ((hh * 33) ^ js.charCodeAt(i)) >>> 0; return A.h('x' + hh.toString(36), patch); },
    is(key, val) { flags.set(key + '__' + sane(val), [key, val]); return 'F.' + key + '__' + sane(val); },
    on(key, val, c = 'on') { flags.set(key + '__' + sane(val), [key, val]); cls[key + '__' + sane(val)] = c; return 'O.' + key + '__' + sane(val); },
    toast(text) { return A.x({ $toast: text }); },
    patches, flags, cls,
  };
  return A;
}

function logic(A, more = '') {
  const fl = [...A.flags.values()];
  return `
  applyPatch(p) {
    const s = this.state, out = {};
    Object.keys(p).forEach((k) => {
      const v = p[k];
      if (k === '$toggle') [].concat(v).forEach((t) => { out[t] = !s[t]; });
      else if (k === '$toast') { out.toast = v; if (!('toastAct' in p)) out.toastAct = null; }
      else if (k === '$seq') { setTimeout(() => this.play(v.map(([ms, q]) => [ms, () => this.patchState(q)])), 0); }
      else if (k === '$back') { const st = (s.stack || []).slice(); out.view = st.pop() || '${A.home}'; out.stack = st; out.pback = false; out.pprev = s.pback ? null : s.view; out.pdir = 'back'; }
      else if (k === '$push') { out.stack = (s.stack || []).concat([s.view]); out.view = v; out.pprev = s.view; out.pdir = 'push'; }
      else if (k === '$inc') Object.keys(v).forEach((t) => { out[t] = (s[t] || 0) + v[t]; });
      else if (k === '$call') { setTimeout(() => this[v](), 0); }
      else out[k] = v;
    });
    // The view being replaced stays mounted while the new one moves in (kit/motion.js animates both).
    // Tablet panes: every change of view keeps the old one for the move too (push to a child, back to a parent, swap
    // between siblings picked in a list-detail list); kit/motion.js _moFlow pins it in place.
    ${A.phone ? '' : `if ('view' in out && !('pprev' in out) && out.view !== s.view && ${JSON.stringify(A._views || [])}.indexOf(s.view) >= 0) { const PA = ${JSON.stringify(A._parents || {})}; const up = (a, b) => { for (let x = PA[a]; x; x = PA[x]) if (x === b) return true; return false; }; out.pprev = s.view; out.pdir = up(s.view, out.view) ? 'back' : up(out.view, s.view) ? 'push' : 'swap'; }`}
    // Modal drawer (tablet portrait): it stays mounted while it slides back to the start edge.
    if ('drawer' in out && !out.drawer && s.drawer) { out.drawerOut = true; clearTimeout(this._drwT); this._drwT = setTimeout(() => this.setState({ drawerOut: false }), 240); }
    if (out.pprev) { clearTimeout(this._pprevT); this._pprevT = setTimeout(() => this.setState({ pprev: null }), 540); }
    if (out.toast) { clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2800);
      // Stacked snackbar: the one it replaces scales back behind it and fades (kit/motion.js).
      if (s.toast && s.toast !== out.toast) { out.toastPrev = s.toast; clearTimeout(this._toastPT); this._toastPT = setTimeout(() => this.setState({ toastPrev: null }), 420); } }
    return out;
  }
  undoLast() { if (this.onUndo) this.onUndo(); }
  patchState(p) { return this.applyPatch(p); }
  noop() {}
  hmap() {
    if (!this._H) {
      const P = ${JSON.stringify(A.patches)};
      this._H = {};
      Object.keys(P).forEach((k) => { this._H[k] = (e) => { if (e && e.stopPropagation) e.stopPropagation(); this.setState(this.applyPatch(P[k])); }; });
    }
    return this._H;
  }
  vals(b) {
    const s = this.state, F = {}, O = {}, CL = ${JSON.stringify(A.cls)};
    ${JSON.stringify(fl)}.forEach(([k, v]) => { const id = k + '__' + String(v).replace(/[^A-Za-z0-9]/g, '_'); F[id] = s[k] === v; O[id] = s[k] === v ? (CL[id] || 'on') : ''; });
    const base = { H: this.hmap(), F, O, S: s, toastOn: !!s.toast, toastText: s.toast || '', toastPrevOn: !!s.toastPrev && !!s.toast, toastPrevText: s.toastPrev || '',
      bigCls: s.big ? 'big' : '', bigOn: s.big ? 'on' : '', bigOff: s.big ? '' : 'on', pbackCls: s.pback ? 'sc-pback' : '',
      drawerShown: !!s.drawer || !!s.drawerOut, drawerOutCls: s.drawerOut && !s.drawer ? 'out' : '', anyMenu: !!s.menu, anySheet: !!s.sheet, anyDlg: !!s.dlg };
    base.toastAct = s.toastAct ? s.toastAct : (/^(Moved|Deleted|Restored|Removed|Trash emptied|Declined|Merged|Renamed|Task done|Done|Pinned|Unpinned|Duplicated|Archived|Stopped|Link stopped|.* removed|.* deleted|.* moved)/.test(s.toast || '') ? 'Undo' : '');
    base.toastHasAct = !!base.toastAct;
    const VIS = {}, UND = {}; ${JSON.stringify(A._views || [])}.forEach((id) => { const q = id.replace(/[^A-Za-z0-9]/g, '_'); VIS[q] = s.view === id || (s.pprev === id && s.view !== id); UND[q] = s.pprev === id && s.view !== id ? 'mo-oldv' + (s.pdir === 'back' ? ' back' : s.pdir === 'swap' ? ' swap' : '') : ''; });
    base.VIS = VIS; base.UND = UND;
    return Object.assign(base, this.more ? this.more(s, base) : {});
  }
  ${more}`;
}

// ---------------- navigation by width class ----------------
// Destinations the shell knows. key -> [label, icon]. Navigating away from the board's own area shows a
// snackbar naming where it would open (boards are separate files; links between them are not drawn).
const DEST = {
  today: ['Today', 'today'], notes: ['Notes', 'description'], study: ['Study', 'style'], tasks: ['Tasks', 'checklist'], voice: ['Voice', 'graphic_eq'],
  recent: ['Recent', 'history'], pinned: ['Pinned', 'push_pin'], search: ['Search', 'search'], settings: ['Settings', 'settings'], sync: ['Sync', 'cloud_done'],
};
function navHandler(A, key, o) {
  if (o.handlers && o.handlers[key]) return o.handlers[key];
  if (key === o.active) return A.x({ view: A.home, stack: [], menu: null, sheet: null, drawer: false });
  return A.x({ $toast: 'Opens ' + DEST[key][0], drawer: false });
}
function navBar(A, o) {
  return `<nav class="m-nb sc-nb" aria-label="Main">${T.places.map((p) => {
    const on = o.active === p.id;
    return `<button class="m-nbi${on ? ' on' : ''}" onClick="{{ ${navHandler(A, p.id, o)} }}"${on ? ' aria-current="page"' : ''}><i>${S.ms(p.icon, 24, { f: on })}</i><span>${p.label}</span>${p.badge ? `<span class="m-badge">${p.badge}</span>` : ''}</button>`;
  }).join('')}</nav>`;
}
function syncFoot(o) {
  const st = o.sync || 'ok';
  const m = { ok: ['cloud_done', 'Synced', 'Up to date · 3 devices', 'var(--m-ok)'], off: ['cloud_off', 'Offline', 'Changes wait on this device', 'var(--m-onv)'], err: ['sync_problem', 'Sync paused', 'Tap to see why', 'var(--m-err)'], run: ['sync', 'Syncing', '12 changes', 'var(--m-p)'] }[st];
  return m;
}
function navRail(A, o) {
  const [ic, , , c] = syncFoot(o);
  return `<nav class="m-rail sc-rail" aria-label="Main">${S.ib('menu', 'Open folders and more', { onClick: A.h('drawerOpen', { drawer: true }) })}${S.fab({ icon: 'edit', aria: 'New', onClick: o.onNew || A.x({ $toast: 'New note' }) })}
${T.places.map((p) => { const on = o.active === p.id; return `<button class="m-ri${on ? ' on' : ''}" onClick="{{ ${navHandler(A, p.id, o)} }}"${on ? ' aria-current="page"' : ''}><i>${S.ms(p.icon, 24, { f: on })}</i><span>${p.label}</span>${p.badge ? `<span class="m-badge">${p.badge}</span>` : ''}</button>`; }).join('')}
<span style="flex:1"></span>${S.ib(ic, 'Sync status', { c, onClick: navHandler(A, 'sync', o), on: o.active === 'sync' })}${S.ib('settings', 'Settings', { onClick: navHandler(A, 'settings', o), on: o.active === 'settings' })}<span style="height:16px"></span></nav>`;
}
const FOLDERS = [['physics', 'Physics 201', 14], ['thesis', 'Thesis', 9], ['journal', 'Journal', 31], ['studio', 'Studio sketches', 7], ['recipes', 'Recipes', 12]];
// Same rows as the design-system drawer (shell.js): Search lives in the search bar and Ctrl+K, so Tasks and
// Voice notes stay above the sync footer at 800 dp.
function drawer(A, o, modal) {
  const it = (key, n, badge) => { const [lab, ic] = DEST[key]; const on = key === o.active; return `<button class="m-di${on ? ' on' : ''}" onClick="{{ ${navHandler(A, key, o)} }}">${S.ms(ic, 24, { f: on })}<span class="lab">${key === 'voice' ? 'Voice notes' : key === 'notes' ? 'All notes' : lab}</span>${badge ? `<span class="m-badge sc-dbadge">${badge}</span>` : n != null ? `<span class="n">${n}</span>` : ''}</button>`; };
  const fold = ([k, n, c]) => `<button class="m-di${o.folder === k ? ' on' : ''}" onClick="{{ ${(o.onFolder && o.onFolder(k)) || A.x({ $toast: 'Opens ' + n, drawer: false })} }}">${S.folderIcon(k)}<span class="lab">${n}</span><span class="n">${c}</span></button>`;
  const [ic, t1, t2, c] = syncFoot(o);
  return `<nav class="m-drw sc-drw${modal ? ' modal mo-drwin' : ''}" aria-label="Library">
<div class="brand">${require(P.LUMEN_KIT + '/brand').appIcon('arch', 36)}<span style="flex:1">My library</span>${modal ? S.ib('close', 'Close', { onClick: A.h('drawerClose', { drawer: false }) }) : S.ib('menu_open', 'Collapse to rail', { onClick: A.x({ $toast: 'Drawer collapses to the rail' }) })}</div>
<div class="sc-dscroll">${it('today')}${it('recent')}${it('pinned', 6)}${it('notes', 48)}
<div class="m-dh">Folders</div>${FOLDERS.map(fold).join('')}
<div class="m-dh">More</div>${it('study', null, 23)}${it('tasks', 7)}${it('voice', 4)}</div>
<div class="m-dsync"><button class="sc-dsyncb${o.active === 'sync' ? ' on' : ''}" onClick="{{ ${navHandler(A, 'sync', o)} }}">${S.ms(ic, 24, { c })}<span style="flex:1"><b>${t1}</b><span class="s">${t2}</span></span></button>${S.ib('settings', 'Settings', { onClick: navHandler(A, 'settings', o), on: o.active === 'settings' })}</div></nav>`;
}

// ---------------- board settings (the DS control row, in a panel) ----------------
const STATES = [['normal', 'Normal'], ['empty', 'Empty'], ['loading', 'Loading'], ['error', 'Error'], ['offline', 'Offline'], ['denied', 'No permission']];
function boardSettings(A, o = {}) {
  const g = (items, label) => `<div class="m-cbg" role="group" aria-label="${label}">${items.map(([l, on, click]) => `<button class="m-btn tonal xs {{ ${on} }}" onClick="{{ ${click} }}">${l}</button>`).join('')}</div>`;
  const c = (l, on, click, icon) => `<button class="m-chip lead {{ ${on} }}" onClick="{{ ${click} }}">${S.ms(icon, 18)}<span>${l}</span></button>`;
  const states = (o.states || STATES.map((s) => s[0]));
  return `<button class="sc-bsb" onClick="{{ ${A.h('bsOpen', { $toggle: 'bs' })} }}" aria-label="Board settings">${S.ms('tune', 16)}</button>
<sc-if value="{{ S.bs }}" hint-placeholder-val="{{ false }}"><div class="sc-bsscrim" onClick="{{ ${A.h('bsClose', { bs: false })} }}"></div><div class="sc-bs m-a-fade" role="dialog" aria-label="Board settings" data-board-ui>
<div class="sc-bsh"><b>Board settings</b><span class="m-bodyS m-v">${A.name} · ${A.name === '' ? '' : DEV[A.dev].name} · <span class="num no-tr" translate="no" dir="ltr">${A.w} × ${A.ht} dp</span></span>${S.ib('close', 'Close', { onClick: 'H.bsClose' })}</div>
<div class="sc-bsrow">${g([['Light', 'thLight', 'setLight'], ['Dark', 'thDark', 'setDark'], ['Automatic', 'thAuto', 'setAuto']], 'Theme')}</div>
<div class="sc-bsrow">${g([['Lumen blue', 'lookLumen', 'setLumen'], ['Warm paper', 'lookWarm', 'setWarm'], ['Dynamic colour', 'lookDyn', 'setDyn']], 'Look')}</div>
<div class="sc-bsrow">${c('E-ink', 'einkCls', 'flipEink', 'chrome_reader_mode')}${c('More contrast', 'mcCls', 'flipMc', 'contrast')}${c('Reduce motion', 'rmCls', 'flipRm', 'animation')}</div>
<div class="sc-bsrow"><span class="no-tr" translate="no">${g([['EN', 'lgEN', 'setEN'], ['NL', 'lgNL', 'setNL'], ['AR', 'lgAR', 'setAR']], 'Language')}</span>${g([['Default text', 'bigOff', A.h('bigOff', { big: false })], ['Largest text', 'bigOn', A.h('bigOn', { big: true })]], 'Text size')}</div>
<div class="sc-bsl">State</div><div class="sc-bsrow">${states.map((k) => `<button class="m-chip {{ ${A.on('st', k)} }}" onClick="{{ ${A.x({ st: k, view: A.home, stack: [], sheet: null, menu: null, dlg: null, bs: false })} }}"><span>${STATES.find((s) => s[0] === k)[1]}</span></button>`).join('')}</div>
<div class="sc-bsl">Device</div><div class="sc-bsrow sc-bsdev">${S.ms(A.phone ? 'smartphone' : 'tablet', 18)}<span>${DEV[A.dev].name}</span><span class="m-v">${{ compact: 'Compact width', medium: 'Medium width', expanded: 'Expanded width' }[A.wc]}</span><span class="m-v">${A.phone ? 'Navigation bar' : A.tabP ? 'Navigation rail' : 'Permanent drawer'}</span></div>
</div></sc-if>`;
}

// ---------------- states ----------------
// Full-area placeholder: icon in a soft shape, title, text, actions (empty, error, permission).
function emptyBlock(o) {
  return `<div class="sc-empty${o.cls ? ' ' + o.cls : ''}" role="status"><span class="sc-eart${o.tone ? ' ' + o.tone : ''}">${S.ms(o.icon || 'description', 40)}</span><b class="m-titleL">${o.title}</b>${o.body ? `<p class="m-bodyM m-v">${o.body}</p>` : ''}${o.actions ? `<div class="sc-eacts">${o.actions.map((a, i) => S.btn(a.label, Object.assign({ kind: i ? 'text' : 'filled' }, a))).join('')}</div>` : ''}${o.foot ? `<p class="m-bodyS m-v" style="margin-top:6px">${o.foot}</p>` : ''}</div>`;
}
function loadingBlock(text) {
  return `<div class="sc-empty" role="status" aria-live="polite">${S.loading(56)}<b class="m-titleM">${text || 'Loading'}</b></div>`;
}
const banner = (icon, text, o = {}) => `<div class="sc-ban ${o.tone || 'info'}" role="status">${S.ms(icon, 22)}<span class="t">${text}</span>${o.action ? S.btn(o.action, { kind: 'text', onClick: o.onAction }) : ''}</div>`;
// stateSwitch(A, { normal, empty, loading, error, offline, denied }): one block per state; a missing state falls
// back to normal. offline: markup shown above the normal content (usually a banner).
function stateSwitch(A, o) {
  const keys = ['empty', 'loading', 'error', 'denied'];
  const others = keys.filter((k) => o[k]);
  const normalVisible = `normalShown`;
  A._normalKeys = [...new Set((A._normalKeys || []).concat(others))]; // computed in more(): true when st is none of the given special states
  return `${others.map((k) => `<sc-if value="{{ ${A.is('st', k)} }}" hint-placeholder-val="{{ false }}">${o[k]}</sc-if>`).join('')}
<sc-if value="{{ ${A.is('st', 'offline')} }}" hint-placeholder-val="{{ false }}">${o.offline || ''}</sc-if>
<sc-if value="{{ ${normalVisible} }}" hint-placeholder-val="{{ true }}">${o.normal}</sc-if>`;
}

// ---------------- frame ----------------
// frame(A, { active, body, bar, fab, overlay, sync, handlers, onFolder, folder, raw, mainStyle, noNav })
//   body: content of the scrolling main area. bar: markup above it (top app bar), fixed.
//   raw: replace the main area entirely (custom two-pane layouts).
function frame(A, o) {
  const navW = o.noNav ? 0 : A.tab ? 296 : A.tabP ? 96 : 0;
  const navBottom = A.phone && !o.noNav ? 80 : 0;
  const top = 32;
  const nav = A.phone ? (o.noNav ? '' : navBar(A, o)) : A.tabP ? navRail(A, o) : drawer(A, o, false);
  const navWrap = o.noNav ? '' : A.phone ? `<div class="sc-navb">${nav}</div>` : `<div class="sc-navs" style="width:${navW}px">${nav}</div>`;
  const main = o.raw || `<main class="sc-main sc-scroll" id="main" style="inset:${top + (o.barH || 0)}px 0 ${navBottom + (A.phone ? 20 : 0)}px ${navW}px;${o.mainStyle || ''}"><div class="sc-zoom {{ bigCls }}">${o.body}</div></main>`;
  // M3: content scrolls under the FAB, so the last row needs room to clear it (56 dp FAB + 16 dp gap + 16 dp).
  return `<div class="sc-root${o.fab ? ' sc-fabpad' : ''}" style="inset:0">
${S.statusBar(A.phone)}
${o.bar ? `<div class="sc-bar" style="inset:${top}px 0 auto ${navW}px">${o.bar}</div>` : ''}
${main}
${navWrap}
${o.fab || ''}
${A.tabP && !o.noNav ? `<sc-if value="{{ drawerShown }}" hint-placeholder-val="{{ false }}"><div class="sc-drwo {{ drawerOutCls }}"><div class="m-scrim m-a-fade" style="z-index:70" onClick="{{ H.drawerClose }}"></div><div class="sc-mdrw">${drawer(A, o, true)}</div></div></sc-if>` : ''}
${o.overlay || ''}
${snackHole(A, A.phone ? (o.noNav ? 36 : 116) : 24, navW)}
${A.phone ? '<div class="m-gh"></div>' : ''}
${boardSettings(A, o)}
</div>`;
}
// Real-size main area insets, for areas that lay out their own panes.
function insets(A, o = {}) {
  const navW = o.noNav ? 0 : A.tab ? 296 : A.tabP ? 96 : 0;
  return { top: 32 + (o.barH || 0), start: navW, bottom: A.phone && !o.noNav ? 100 : A.phone ? 20 : 0, w: A.w - navW };
}
function snackHole(A, bottom, start) {
  A.h('toastOff', { toast: null, $call: 'undoLast' });
  const pos = A.phone ? 'inset-inline:12px' : `inset-inline-start:${start + 24}px`;
  // Stacked snackbar (catalog pattern 3): at most two; the older one scales to 95 %, moves 8 dp behind and fades.
  return `<sc-if value="{{ toastPrevOn }}" hint-placeholder-val="{{ false }}"><div class="sc-snackw sc-snackprev" style="${pos};bottom:${bottom}px" aria-hidden="true">${S.snackbar({ text: '{{ toastPrevText }}' })}</div></sc-if><sc-if value="{{ toastOn }}" hint-placeholder-val="{{ false }}"><div class="sc-snackw m-a-rise" style="${pos};bottom:${bottom}px">${S.snackbar({ text: '<span class="mo-swap" data-roll="swap">{{ toastText }}</span>' }).replace('</div>', `<sc-if value="{{ toastHasAct }}" hint-placeholder-val="{{ false }}">${S.btn('{{ toastAct }}', { kind: 'text', onClick: 'H.toastOff', cls: 'sc-snacka' })}</sc-if></div>`)}</div></sc-if>`;
}

// ---------------- overlays ----------------
// sheet: bottom sheet on phones, side sheet on tablets. o: { key, title, body, actions:[{label,onClick,kind}], full }
function sheet(A, o) {
  const dismiss = o.onDismiss || A.h('closeAll', { menu: null, sheet: null, dlg: null });
  const acts = o.actions ? `<div class="sc-sacts">${o.actions.map((a) => S.btn(a.label, Object.assign({ kind: 'text' }, a))).join('')}</div>` : '';
  const inner = `<div class="sc-sbody sc-scroll">${o.body}</div>${acts}`;
  const m = A.phone
    ? S.bottomSheet({ title: o.title, body: inner, onDismiss: dismiss, trailing: o.trailing || '', style: `max-height:${o.full ? 860 : 760}px;display:flex;flex-direction:column;z-index:81` })
    : S.sideSheet({ title: o.title, body: inner, onDismiss: dismiss, style: `width:${o.width || 400}px;display:flex;flex-direction:column;z-index:81;top:${A.tab ? 0 : 0}px` });
  return `<sc-if value="{{ ${A.is('sheet', o.key)} }}" hint-placeholder-val="{{ false }}"><div class="sc-ov">${m.replace('class="m-scrim m-a-fade"', 'class="m-scrim m-a-fade" style="z-index:80"')}</div></sc-if>`;
}
// dialog: centred basic dialog. o: { key, title, text, body, icon, actions }
function dialog(A, o) {
  const dismiss = o.onDismiss || A.h('closeAll', { menu: null, sheet: null, dlg: null });
  return `<sc-if value="{{ ${A.is('dlg', o.key)} }}" hint-placeholder-val="{{ false }}"><div class="sc-ov"><div class="m-scrim m-a-fade" style="z-index:90" onClick="{{ ${dismiss} }}"></div><div class="sc-dlgw">${S.dialog(Object.assign({ cls: 'm-a-pop' }, o, { style: `max-width:${A.phone ? 360 : 480}px;${o.style || ''}` }))}</div></div></sc-if>`;
}
// menu: dropdown at a position (logical inset). o: { key, items, top, end | start }
function menu(A, o) {
  const pos = `top:${o.top}px;${o.start != null ? `inset-inline-start:${o.start}px` : `inset-inline-end:${o.end ?? 12}px`}`;
  return `<sc-if value="{{ ${A.is('menu', o.key)} }}" hint-placeholder-val="{{ false }}"><div class="sc-ov"><div style="position:absolute;inset:0;z-index:84" onClick="{{ ${A.h('closeAll', { menu: null, sheet: null, dlg: null })} }}"></div>${S.menu(o.items, { cls: 'm-a-pop', style: `position:absolute;z-index:85;${pos}` })}</div></sc-if>`;
}

// ---------------- screen stack ----------------
// screens(A, list): each { id, title, over, sub, body, back (parent id), actions, large, first, fab, wide (tablet-only body) }.
// Phone: root screens use the large top app bar inside the scroll; pushed screens a small bar with back,
// and the predictive back preview (the page scales toward 90 % and the edge shows the previous screen).
// Tablet: each screen is a branch of the content area with a headline and back arrow for children.
function screens(A, list) {
  const back = A.h('back', { $back: true, menu: null, sheet: null });
  const pback = A.h('pback', { pback: true, $seq: [[360, { $back: true }]] });
  return list.map((sc) => {
    const first = !!sc.first;
    const acts = (sc.actions || []).map((a) => S.ib(a.icon, a.label, a)).join('');
    if (A.phone) {
      const bar = sc.back
        ? `<div class="m-tab sc-sbar">${S.ib('arrow_back', 'Back', { onClick: back })}<div class="tt"><b>${sc.title}</b>${sc.sub ? `<span>${sc.sub}</span>` : ''}</div>${acts}</div>`
        : `<div class="m-tabL sc-lbar${sc.lead || acts ? '' : ' sc-lbar-n'}"><div class="row">${sc.lead || ''}<span style="flex:1"></span>${acts}</div>${sc.over ? `<div class="m-over" style="padding:0 16px">${sc.over}</div>` : ''}<h1>${sc.title}</h1>${sc.sub ? `<div class="sub">${sc.sub}</div>` : ''}</div>`;
      const parent = sc.back ? list.find((x) => x.id === sc.back) : null;
      const ghost = parent ? `<div class="sc-pbprev" aria-hidden="true"><div class="g">${S.ico('arrow_back', 24)}<span>${String(parent.title).replace(/<[^>]+>/g, '')}</span></div></div>` : '';
      A._views = [...new Set((A._views || []).concat([sc.id]))]; A.is('view', sc.id);
      return `<sc-if value="{{ VIS.${sane(sc.id)} }}" hint-placeholder-val="{{ ${first} }}">${ghost}<section class="sc-view${sc.back ? ' mo-axis {{ pbackCls }}' : ' m-a-fade'} {{ UND.${sane(sc.id)} }}">${sc.back ? bar : ''}<div class="sc-pscroll sc-scroll"><div class="sc-zoom {{ bigCls }}">${sc.back ? '' : bar}<div class="sc-pbody">${sc.body}</div></div></div>${sc.back ? `<button class="sc-edge" onClick="{{ ${pback} }}" aria-label="Back gesture (predictive back)"></button>` : ''}${sc.fab || ''}</section></sc-if>`;
    }
    const parent = list.find((x) => x.id === sc.back);
    const head = sc.noHead ? '' : `<div class="sc-thead">${parent ? S.ib('arrow_back', 'Back', { onClick: A.x({ view: parent.id, menu: null }) }) : ''}<div style="min-width:0;flex:1">${sc.over ? `<div class="m-over">${sc.over}</div>` : ''}<h1 class="m-headlineM">${sc.title}</h1>${sc.sub ? `<div class="m-bodyM m-v">${sc.sub}</div>` : ''}</div>${sc.right || acts}</div>`;
    // Tablet: the pane keeps the view being left for the move (VIS / UND, as the phone stack); kit/motion.js moves both.
    A._views = [...new Set((A._views || []).concat([sc.id]))]; A.is('view', sc.id); (A._parents = A._parents || {})[sc.id] = parent ? parent.id : null;
    return `<sc-if value="{{ VIS.${sane(sc.id)} }}" hint-placeholder-val="{{ ${first} }}"><div class="sc-tpage {{ UND.${sane(sc.id)} }}">${head}${sc.wideBody || sc.body}</div></sc-if>`;
  }).join('\n');
}
const go = (A, id) => (A.phone ? A.x({ $push: id, menu: null, sheet: null }) : A.x({ view: id, menu: null, sheet: null }));

// ---------------- small builders ----------------
const sec = (title, right = '', style = '') => `<div class="sc-sec"${style ? ` style="${style}"` : ''}><h2 class="m-titleL">${title}</h2>${right}</div>`;
const card = (inner, o = {}) => `<div class="m-card${o.hero ? ' hero' : ''}${o.out ? ' out' : ''}${o.glow ? ' glow' : ''}${o.cls ? ' ' + o.cls : ''}" style="${o.pad === false ? '' : 'padding:16px 18px;'}${o.style || ''}">${inner}</div>`;
const label = (t) => `<div class="sc-lab">${t}</div>`;
const foot = (t) => `<p class="sc-foot">${t}</p>`;
const aiTag = () => '<span class="m-ai">AI</span>';
const chips = (inner, style) => `<div class="m-chips sc-chips"${style ? ` style="${style}"` : ''}>${inner}</div>`;
const field = (label, value, o = {}) => `<label class="sc-field${o.cls ? ' ' + o.cls : ''}"><span class="lb">${label}</span><input class="sc-in" value="${value}" aria-label="${label}"${o.ph ? ` placeholder="${o.ph}"` : ''}${o.onInput ? ` onInput="{{ ${o.onInput} }}"` : ''}>${o.trail || ''}</label>`;
const radio = (title, sub, on, click, o = {}) => `<button class="sc-choice {{ ${on} }}" onClick="{{ ${click} }}">${o.icon ? `<span class="sc-cic"${o.bg ? ` style="background:${o.bg}"` : ''}>${S.ms(o.icon, 24, { c: o.c })}</span>` : ''}<span style="flex:1;min-width:0"><b class="m-titleM" style="display:block">${title}</b>${sub ? `<span class="m-bodyM m-v">${sub}</span>` : ''}</span><span class="sc-radio"></span></button>`;
const avatar = (initials, color, o = {}) => `<span class="sc-av" style="background:${color}">${initials}${o.online ? '<i></i>' : ''}</span>`;

// QR code from a seeded pattern with three finder squares (same drawing as the Apple kit).
function qr(seed = 7, size = 180) {
  const K = require(P.LUMEN_KIT + '/ink'); const r = K.rng(seed); const n = 25; let cells = '';
  const finder = (x, y) => (x < 7 && y < 7) || (x >= n - 7 && y < 7) || (x < 7 && y >= n - 7);
  const fcol = (x, y) => { const fx = x >= n - 7 ? x - (n - 7) : x, fy = y >= n - 7 ? y - (n - 7) : y; const ring = Math.max(Math.abs(fx - 3), Math.abs(fy - 3)); return ring === 3 || ring <= 1; };
  for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) { const on = finder(x, y) ? fcol(x, y) : (x === 7 || y === 7) ? false : r() > 0.52; cells += `<i style="background:${on ? '#0B0B0F' : 'transparent'}"></i>`; }
  return `<div class="sc-qr" style="width:${size}px;height:${size}px" aria-label="Pairing code as a QR code" role="img">${cells}</div>`;
}

const CSS = `
.sc-root{position:absolute}
.sc-scroll{overflow-y:auto;overflow-x:hidden;scrollbar-width:none}
.sc-scroll::-webkit-scrollbar{display:none}
/* Places sit on the Lumen grouped canvas; their bars take the same colour (--m-bar). */
.sc-main{position:absolute;background:var(--m-cv);--m-bar:var(--m-cv)}
.sc-bar{position:absolute;z-index:20;background:var(--m-cv);--m-bar:var(--m-cv)}
.sc-navb{position:absolute;inset:auto 0 0 0;padding-bottom:20px;background:var(--m-cd);z-index:30}
.sc-navb .m-nb{background:var(--m-cd)}
.sc-navs{position:absolute;top:32px;bottom:0;inset-inline-start:0;display:flex;z-index:30}
.sc-navs>nav{height:100%}
.sc-drw .sc-dscroll{flex:1;min-height:0;overflow-y:auto;scrollbar-width:none}
.sc-drw .sc-dbadge{height:20px;line-height:20px;min-width:24px;border-radius:10px;background:var(--m-p);color:var(--m-onp)}
.sc-drw .m-dsync{display:flex;align-items:center;gap:4px}
.sc-dsyncb{display:flex;align-items:center;gap:12px;flex:1;min-width:0;padding:8px 12px;border-radius:999px;text-align:start}
.sc-dsyncb.on{background:var(--m-sc)}
.sc-dsyncb b{display:block;font-weight:600;font-size:14px;line-height:20px}
.sc-dsyncb .s{display:block;font-size:12px;line-height:16px;color:var(--m-onv)}
.sc-mdrw{position:absolute;top:0;bottom:0;inset-inline-start:0;z-index:71;display:flex}
.sc-mdrw .m-drw{height:100%;border-start-end-radius:16px;border-end-end-radius:16px;box-shadow:0 8px 24px -6px rgba(0,0,0,.3)}
.sc-zoom.big{zoom:1.3}
.sc-ov{position:absolute;inset:0;z-index:80}
.sc-ov>.m-bs{z-index:81}
.sc-ov>.m-ss{z-index:81}
.sc-sbody{flex:1;min-height:0;padding:4px 24px 16px}
.sc-sacts{display:flex;justify-content:flex-end;gap:8px;padding:8px 16px 0;flex-wrap:wrap}
.sc-dlgw{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;padding:24px;z-index:91;pointer-events:none}
.sc-dlgw>*{pointer-events:auto}
.sc-snackw{position:absolute;z-index:95;display:flex}
.sc-snackw .m-snack{flex:1;max-width:560px}
.sc-snacka{color:var(--m-invp)}
.sc-bsb{position:absolute;top:4px;inset-inline-start:50%;margin-inline-start:-14px;width:28px;height:24px;border-radius:12px;background:color-mix(in srgb,var(--m-on) 8%,transparent);color:var(--m-onv);display:flex;align-items:center;justify-content:center;z-index:120}
.sc-bsscrim{position:absolute;inset:0;z-index:118}
.sc-bs{position:absolute;top:34px;inset-inline:12px;margin-inline:auto;max-width:420px;z-index:119;background:var(--m-s3);border-radius:24px;padding:12px 16px 16px;box-shadow:0 8px 28px -8px rgba(0,0,0,.4);display:flex;flex-direction:column;gap:8px}
.sc-bsh{display:flex;align-items:center;gap:8px;flex-wrap:wrap}
.sc-bsh b{font-weight:700;font-size:16px;line-height:24px}
.sc-bsh>span{flex:1;min-width:0}
.sc-bsrow{display:flex;flex-wrap:wrap;gap:6px;align-items:center}
.sc-bsl{font-weight:600;font-size:12px;line-height:16px;color:var(--m-onv);margin-top:4px}
.sc-bsdev{gap:10px;font-weight:500;font-size:13px;line-height:18px}
/* screens: the phone page is .sc-view, not .sc-page, because the shared Apple CSS keeps .sc-page (a scanned page) left to right in Arabic */
.sc-view{position:absolute;inset:0;display:flex;flex-direction:column;background:var(--m-cv);--m-bar:var(--m-cv);transform-origin:100% 50%}
.lm[dir=rtl] .sc-view{transform-origin:0 50%}
.sc-pscroll{flex:1;min-height:0}
.sc-pbody{padding:0 16px 24px}
.sc-fabpad .sc-pbody,.sc-fabpad .sc-main>.sc-zoom{padding-bottom:96px}
.sc-lbar{padding-bottom:12px}
/* No back arrow and no action: the empty 64 dp row would read as a gap, so the title sits directly under the status area. */
.sc-lbar-n .row{display:none}
.sc-lbar-n{padding-top:20px}
.sc-sbar{flex:none}
.sc-sbar .tt{flex:1;min-width:0}
.sc-sbar .tt>*{display:block;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.sc-edge{position:absolute;top:64px;bottom:0;inset-inline-start:0;width:16px;z-index:25}
.sc-edge::after{content:'';position:absolute;top:50%;inset-inline-start:3px;width:4px;height:48px;margin-top:-24px;border-radius:2px;background:var(--m-olv);opacity:.7}
.sc-pback{animation:sc-pback 360ms cubic-bezier(.2,0,0,1) both;border-radius:28px;box-shadow:0 12px 40px -8px rgba(0,0,0,.35)}
@keyframes sc-pback{0%{transform:translateX(var(--pb-x,0px)) scale(var(--pb-s,1))}55%{transform:translateX(24px) scale(.9)}100%{transform:translateX(110%) scale(.9);opacity:0}}
.lm[dir=rtl] .sc-pback{animation-name:sc-pbackr}
@keyframes sc-pbackr{0%{transform:translateX(var(--pb-x,0px)) scale(var(--pb-s,1))}55%{transform:translateX(-24px) scale(.9)}100%{transform:translateX(-110%) scale(.9);opacity:0}}
.sc-edge{cursor:grab;touch-action:none}
.sc-snackprev{z-index:94;pointer-events:none;animation:sc-snackprev 400ms cubic-bezier(.2,0,0,1) forwards}
@keyframes sc-snackprev{from{transform:none;opacity:1}to{transform:translateY(-8px) scale(.95);opacity:0}}
.an[data-motion=reduced] .sc-snackprev{animation:m-fade 150ms linear reverse forwards}
.an[data-motion=reduced] .sc-pback{animation-duration:1ms}
.sc-tpage{padding:24px 32px 48px}
/* tablet motion: the modal drawer slides in from the start edge and back out (standard / fade tokens, mirrored in RTL);
   list-detail rows change their selected fill with the fade token */
.an .sc-mdrw>.m-drw.mo-drwin{animation:sc-drwin 350ms cubic-bezier(.05,.7,.1,1) backwards}
@keyframes sc-drwin{from{transform:translateX(-100%)}}
.lm[dir=rtl] .sc-mdrw>.m-drw.mo-drwin{animation-name:sc-drwinr}
@keyframes sc-drwinr{from{transform:translateX(100%)}}
.sc-drwo.out{pointer-events:none}
.an .sc-drwo.out .sc-mdrw>.m-drw{animation:sc-drwout 200ms cubic-bezier(.3,0,.8,.15) forwards}
@keyframes sc-drwout{to{transform:translateX(-100%)}}
.lm[dir=rtl] .sc-drwo.out .sc-mdrw>.m-drw{animation-name:sc-drwoutr}
@keyframes sc-drwoutr{to{transform:translateX(100%)}}
.an .sc-drwo.out .m-scrim{animation:sc-fadeout 200ms linear forwards}
@keyframes sc-fadeout{to{opacity:0}}
.an[data-motion=reduced] .sc-mdrw>.m-drw.mo-drwin{animation:m-fade 150ms linear backwards}
.an[data-motion=reduced] .sc-drwo.out .sc-mdrw>.m-drw{animation:sc-fadeout 150ms linear forwards}
.an[data-eink=on] .sc-mdrw>.m-drw,.an[data-eink=on] .sc-drwo.out .m-scrim{animation:none}
.an .m-sgl>.m-li{transition:background-color 200ms cubic-bezier(.2,0,0,1),color 200ms cubic-bezier(.2,0,0,1)}
.sc-thead{display:flex;align-items:flex-end;gap:12px;margin-bottom:20px}
.sc-thead>.m-ib{align-self:center;margin-inline-start:-12px}
.sc-sec{display:flex;align-items:center;justify-content:space-between;gap:12px;margin:24px 0 12px}
.sc-lab{font-weight:600;font-size:14px;line-height:20px;color:var(--m-tt);padding:20px 16px 8px}
.sc-foot{font-weight:400;font-size:13px;line-height:18px;color:var(--m-onv);padding:8px 16px 0;margin:0}
.sc-chips{display:flex;flex-wrap:wrap;gap:8px}
.sc-empty{display:flex;flex-direction:column;align-items:center;text-align:center;gap:10px;padding:56px 24px;max-width:460px;margin:0 auto}
.sc-empty p{margin:0}
.sc-eart{width:96px;height:96px;border-radius:32px;display:flex;align-items:center;justify-content:center;background:var(--m-pc);color:var(--m-onpc);margin-bottom:8px}
.sc-eart.err{background:var(--m-errc);color:var(--m-onerrc)}
.sc-eart.mute{background:var(--m-s3);color:var(--m-onv)}
.sc-eacts{display:flex;flex-wrap:wrap;justify-content:center;gap:8px;margin-top:8px}
.sc-ban{display:flex;align-items:center;gap:12px;min-height:48px;padding:4px 8px 4px 16px;border-radius:16px;font-weight:400;font-size:14px;line-height:20px;margin-bottom:12px}
.sc-ban .t{flex:1;min-width:0}
.sc-ban.info{background:var(--m-pc);color:var(--m-onpc)}
.sc-ban.warn{background:var(--m-tc);color:var(--m-ontc)}
.sc-ban.bad{background:var(--m-errc);color:var(--m-onerrc)}
.sc-ban.ok{background:var(--m-okc);color:var(--m-on)}
.sc-ban.mute{background:var(--m-s3);color:var(--m-on)}
.sc-field{display:flex;flex-direction:column;gap:4px;position:relative}
.sc-field .lb{font-weight:500;font-size:12px;line-height:16px;color:var(--m-onv);padding-inline-start:16px}
.sc-in{height:56px;border-radius:4px 4px 0 0;background:var(--m-s3);border:0;border-bottom:1px solid var(--m-onv);padding:0 16px;font-weight:400;font-size:16px;line-height:24px;color:var(--m-on);box-sizing:border-box;width:100%;outline:none}
.sc-in:focus{border-bottom:2px solid var(--m-p)}
.sc-choice{display:flex;align-items:center;gap:16px;width:100%;text-align:start;padding:14px 16px;border-radius:20px;background:var(--m-cd);box-shadow:inset 0 0 0 1px var(--m-olv);box-sizing:border-box;transition:background-color 160ms,box-shadow 160ms}
.sc-choice.on{background:var(--m-sc);box-shadow:inset 0 0 0 2px var(--m-p)}
.sc-cic{width:44px;height:44px;border-radius:14px;display:flex;align-items:center;justify-content:center;background:var(--m-s3);flex:none}
.sc-radio{width:20px;height:20px;border-radius:50%;box-shadow:inset 0 0 0 2px var(--m-onv);flex:none}
.sc-choice.on .sc-radio{box-shadow:inset 0 0 0 2px var(--m-p),inset 0 0 0 5px var(--m-cd),inset 0 0 0 10px var(--m-p)}
.sc-av{width:36px;height:36px;border-radius:50%;display:inline-flex;align-items:center;justify-content:center;font-weight:700;font-size:13px;line-height:1;color:#fff;position:relative;flex:none}
.sc-av>i{position:absolute;inset:auto -1px -1px auto;width:10px;height:10px;border-radius:50%;background:var(--m-ok);box-shadow:0 0 0 2px var(--m-s)}
.sc-qr{display:grid;grid-template-columns:repeat(25,1fr);background:#fff;padding:12px;border-radius:20px;box-sizing:border-box}
.sc-qr>i{aspect-ratio:1/1;display:block}
.sc-kbd{display:inline-flex;align-items:center;justify-content:center;min-width:24px;height:22px;padding:0 6px;border-radius:6px;background:var(--m-s3);font-weight:600;font-size:12px;line-height:1;color:var(--m-onv)}
.sc-row{display:flex;align-items:center;gap:12px}
.sc-grow{flex:1;min-width:0}
.sc-ell{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.an[data-eink=on] .sc-choice.on{box-shadow:inset 0 0 0 3px #000}
.an[data-eink=on] .sc-pback{animation:none}
`;

function build(A, o) {
  const normal = A._normalKeys || [];
  const more = `more(s, b) { const st = s.st || 'normal'; const m = { normalShown: ${JSON.stringify(normal)}.indexOf(st) < 0 }; return this.areaMore ? Object.assign(m, this.areaMore(s, b)) : m; }
${o.logic || ''}`;
  const html = artboard({
    title: `Lumen Android · ${A.phone ? 'Phone' : A.tabP ? 'Tablet portrait' : 'Tablet'} · ${o.title || A.name}`,
    w: A.w, h: A.ht, ink: !!o.ink, tray: !!o.tray,
    state: Object.assign({ toast: null, stack: [], view: A.home, st: 'normal', big: false, bs: false, drawer: false, sheet: null, menu: null, dlg: null }, o.state || {}),
    body: o.body,
    logic: logic(A, more) + (o.mount ? `\n  componentDidMount() { ${o.mount} }` : ''),
    extraCss: CSS + SY.CSS + (o.css || ''),
  });
  // One scheme for every board: Phone-<Area>, Tablet-<Area>, Tablet-<Area>-Portrait.
  const file = path.join(P.PROJECT, `${A.file}-${A.name}${A.suffix || ''}.dc.html`);
  return write(file, html, { force: !!o.force });
}

module.exports = { DEV, STATES, area, logic, frame, insets, navBar, navRail, drawer, boardSettings, emptyBlock, loadingBlock, banner, stateSwitch,
  sheet, dialog, menu, screens, go, SY, MO, sec, card, label, foot, aiTag, chips, field, radio, avatar, qr, CSS, build, S, T };
