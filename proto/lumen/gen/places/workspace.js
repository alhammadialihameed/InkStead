// SPDX-License-Identifier: GPL-3.0-or-later
// Open tabs, as the core workspace keeps them (core/src/workspace.rs, FFI workspace / set_workspace /
// window_workspace / workspace_windows / close_workspace_window):
// - tabs belong to this device: kept in the private cache, never synced;
// - at most 24 tabs (opening one more closes the leftmost tab that is not on screen);
// - one active tab, an optional split view (second pane + ratio 0.2 to 0.8) and an optional
//   picture-in-picture tab; one tab is never in two places;
// - extra windows on iPad, each with its own tabs, at most 16 kept and reopened after a restart.
// A locked notebook shows as "Locked notebook" unless "Show titles of locked notebooks" is on.
// The library password flow moved to vault.js (one library password; a notebook lock uses Face ID).
'use strict';
const L = require('./lib');
const { S, C, icon, btn } = L;

const TABS = [
  { id: 'lec14', ic: 'notebook', color: '#E8772E', area: 'Notebook', sub: 'Notebook · page 3' },
  { id: 'ch3', ic: 'pdf', color: '#E5484D', area: 'PDF', sub: 'PDF · page 12 of 38' },
  { id: 'thesisOutline', ic: 'note', color: '#2F6FDB', area: 'Markdown', sub: 'Markdown note' },
  { id: 'labbook', ic: 'lock', color: '#1B2547', area: 'Extras', sub: 'Opens with Face ID', locked: true },
];
const title = (id) => { const d = C.doc(id); return d.short || d.title; };

function tabs(A) {
  const P = A.ipad;
  const row = (t) => `<div class="pl-tab {{ TV.${t.id} }}"><div class="row" style="min-height:58px;gap:12px">
<span class="row-icon" style="background:${t.color}">${icon(t.ic, 17, { color: '#fff' })}</span>
<button class="row-main" onClick="{{ ${A.h('front_' + t.id, { $call: 'front_' + t.id })} }}" aria-label="Bring ${t.locked ? 'the locked notebook' : title(t.id)} to the front" style="min-width:0;flex:1 1 0;overflow:hidden;text-align:left"><span class="row-title ellip" style="display:block">${t.locked ? '{{ lockedTitle }}' : title(t.id)}</span><span class="row-sub ellip" style="display:block">${t.sub}<span class="tint" style="font-weight:600">{{ TW.${t.id} }}</span></span></button>
<button class="gbtn" style="width:40px;height:40px" onClick="{{ ${A.x({ tabMenu: t.id })} }}" aria-label="Options for this tab">${icon('more', 20, { sw: 2.4 })}</button>
<button class="gbtn" style="width:40px;height:40px" onClick="{{ ${A.h('closeTab_' + t.id, { $call: 'closeTab_' + t.id })} }}" aria-label="Close this tab">${icon('close', 17, { sw: 2.2 })}</button></div>
<sc-if value="{{ ${A.is('tabMenu', t.id)} }}" hint-placeholder-val="{{ false }}"><div class="pl-tabacts anim-rise">${(P ? [
    ['Open in split view', 'split', A.h('split_' + t.id, { $call: 'split_' + t.id })],
    ['Picture in picture', 'float', A.h('pip_' + t.id, { $call: 'pip_' + t.id })],
    ['Move to a new window', 'window', A.h('win_' + t.id, { $call: 'win_' + t.id })],
  ] : []).concat([['Close other tabs', 'close', A.h('others_' + t.id, { $call: 'others_' + t.id })]])
    .map(([l, i, h]) => L.chip(l, { s: true, icon: i, onClick: h })).join('')}</div></sc-if></div>`;
  const body = `<div class="sec t-footnote" style="padding:0 4px 10px">{{ tabsLine }}</div>
<sc-if value="{{ tabsAny }}" hint-placeholder-val="{{ true }}"><div class="list">${TABS.map(row).join('')}</div></sc-if>
<sc-if value="{{ tabsEmpty }}" hint-placeholder-val="{{ false }}"><div class="pl-card" style="padding:22px;text-align:center"><b style="font:600 15px Inter">No open tabs</b><div class="sec t-footnote" style="margin-top:4px">Notes you open from the library show up here.</div></div></sc-if>
${P ? `<sc-if value="{{ splitOn }}" hint-placeholder-val="{{ false }}"><div class="list-label" style="padding:20px 16px 7px">Split view</div><div class="list">
<div class="row"><span class="row-icon" style="background:var(--tint)">${icon('split', 17, { color: '#fff' })}</span><span class="row-main"><span class="row-title">{{ splitLine }}</span><span class="row-sub">Left side {{ ratioLabel }} of the width</span></span></div>
<div class="row" style="flex-direction:column;align-items:stretch;gap:4px;padding-top:12px"><div style="display:flex;justify-content:space-between"><span class="row-title">Divider</span><span class="sec num">{{ ratioLabel }}</span></div><input type="range" class="slider" min="20" max="80" step="5" value="{{ S.ratio }}" onInput="{{ H.ratioIn }}" aria-label="Width of the left side" style="--v:{{ ratioPct }}"><div class="pl-split" aria-hidden="true"><i style="flex:{{ S.ratio }}"></i><i style="flex:{{ ratioRest }}"></i></div></div>
${S.listRow({ title: 'Swap sides', onClick: A.h('swapSides', { $call: 'swapSides' }) })}${S.listRow({ title: 'Close split view', danger: true, onClick: A.x({ split: null, $toast: 'Split view closed' }) })}</div></sc-if>
<sc-if value="{{ pipOn }}" hint-placeholder-val="{{ false }}"><div class="list-label" style="padding:20px 16px 7px">Picture in picture</div><div class="list"><div class="row"><span class="row-icon" style="background:#5B6B8C">${icon('float', 17, { color: '#fff' })}</span><span class="row-main"><span class="row-title">{{ pipLine }}</span><span class="row-sub">Floats over the other tabs. Drag it to a corner.</span></span></div>${S.listRow({ title: 'Stop floating', danger: true, onClick: A.x({ pip: null, $toast: 'Back in the tab row' }) })}</div></sc-if>
<div class="list-label" style="padding:20px 16px 7px">Windows</div><div class="list"><div class="row"><span class="row-icon" style="background:#8B8D98">${icon('window', 17, { color: '#fff' })}</span><span class="row-main"><span class="row-title">This window</span><span class="row-sub">{{ winLine }}</span></span></div>
<sc-if value="{{ win2 }}" hint-placeholder-val="{{ false }}"><div class="row anim-rise"><span class="row-icon" style="background:#8B8D98">${icon('window', 17, { color: '#fff' })}</span><span class="row-main"><span class="row-title">Window 2</span><span class="row-sub">{{ win2Line }}</span></span>${btn('Close', { s: true, onClick: A.x({ wins: [], $toast: 'Window closed and forgotten' }) })}</div></sc-if></div>
<div class="list-foot">Each window keeps its own tabs. Up to 16 windows are remembered and open again after a restart.</div>` : ''}
<div class="list" style="margin-top:16px">${S.listRow({ title: 'Close all tabs', danger: true, onClick: A.h('closeAllTabs', { tabs: [], tabMenu: null, split: null, pip: null, $toast: 'All tabs closed' }) })}</div>
<div class="list-foot">Tabs are kept on this ${P ? 'iPad' : 'iPhone'} only and never synced. Up to 24 stay open: opening one more closes the oldest tab that is not on screen.${P ? '' : ' On iPhone one tab is on screen at a time.'}</div>`;
  const close = A.h('tabsClose', { sheet: null, tabMenu: null });
  return S.sheet({ device: A.device, title: 'Open tabs', trailing: { label: 'Done', bold: true, onClick: close }, onDismiss: close, width: 560, detent: 'large', height: P ? 680 : undefined, body });
}

// Button for the iPad toolbar ("4 tabs" pill) and the iPhone More menu item.
const tabsPill = (A) => `<button class="glass" onClick="{{ ${A.h('tabsOpen', { sheet: 'tabs', menu: null, tabMenu: null })} }}" style="height:52px;display:flex;align-items:center;gap:8px;padding:0 18px;font:600 14.5px Inter" aria-label="Open tabs">${icon('tabs', 20)}<span class="num">{{ tabsCount }}</span></button>`;

const STATE = { tabs: ['lec14', 'ch3', 'thesisOutline', 'labbook'], active: 'lec14', tabMenu: null, split: 'ch3', ratio: 50, swapped: false, pip: null, wins: [] };

const LOGIC = `
  tabSay(t) { this.setState(this.applyPatch(Object.assign({ tabMenu: null, toastAct: '' }, t))); }
  tabClose(id) { const s = this.state; const t = (s.tabs || []).filter((x) => x !== id); this.tabSay({ tabs: t, active: s.active === id ? (t[0] || null) : s.active, split: s.split === id ? null : s.split, pip: s.pip === id ? null : s.pip, toast: 'Tab closed' }); }
  tabOthers(id) { this.tabSay({ tabs: [id], active: id, split: null, pip: null, toast: 'Other tabs closed' }); }
  tabFront(id, name) { const s = this.state; this.tabSay({ active: id, split: s.split === id ? null : s.split, pip: s.pip === id ? null : s.pip, toast: '“' + name + '” is in front' }); }
  tabSplit(id, name) { const s = this.state; const a = s.active === id ? ((s.tabs || []).find((x) => x !== id) || id) : s.active; this.tabSay({ active: a, split: id === a ? null : id, pip: s.pip === id ? null : s.pip, toast: 'Opened side by side' }); }
  tabPip(id, name) { const s = this.state; this.tabSay({ pip: id, split: s.split === id ? null : s.split, active: s.active === id ? ((s.tabs || []).find((x) => x !== id) || id) : s.active, toast: '“' + name + '” floats over the other tabs' }); }
  tabWin(id, name) { const s = this.state; const t = (s.tabs || []).filter((x) => x !== id); this.tabSay({ tabs: t, wins: [id], active: s.active === id ? (t[0] || null) : s.active, split: s.split === id ? null : s.split, pip: s.pip === id ? null : s.pip, toast: 'Moved to a new window' }); }
  ${TABS.map((t) => { const n = JSON.stringify(t.locked ? 'Locked notebook' : title(t.id)); return `closeTab_${t.id}() { this.tabClose('${t.id}'); } others_${t.id}() { this.tabOthers('${t.id}'); } front_${t.id}() { this.tabFront('${t.id}', ${n}); } split_${t.id}() { this.tabSplit('${t.id}', ${n}); } pip_${t.id}() { this.tabPip('${t.id}', ${n}); } win_${t.id}() { this.tabWin('${t.id}', ${n}); }`; }).join('\n  ')}
  swapSides() { this.setState(this.applyPatch({ swapped: !this.state.swapped, toastAct: '', toast: 'Sides swapped' })); }
  wsVals(s, base) {
    base.H.ratioIn = (e) => this.setState({ ratio: +e.target.value });
    const tabs = s.tabs || []; const TV = {}, TW = {};
    const T = ${JSON.stringify(Object.fromEntries(TABS.map((t) => [t.id, t.locked ? 'Locked notebook' : title(t.id)])))};
    const showLocked = !!s.showTitles;
    const name = (id) => id === 'labbook' && showLocked ? 'Lab book' : T[id];
    ${JSON.stringify(TABS.map((t) => t.id))}.forEach((id) => { TV[id] = tabs.indexOf(id) >= 0 ? '' : 'pl-hide'; TW[id] = id === s.active ? ' · in front' : id === s.split ? ' · split view' : id === s.pip ? ' · picture in picture' : ''; });
    const splitOk = !!s.split && tabs.indexOf(s.split) >= 0 && tabs.indexOf(s.active) >= 0 && s.split !== s.active;
    const left = s.swapped ? s.split : s.active, right = s.swapped ? s.active : s.split;
    const r = s.ratio || 50;
    return { TV, TW, tabsAny: tabs.length > 0, tabsEmpty: !tabs.length, tabsCount: tabs.length + (tabs.length === 1 ? ' tab' : ' tabs'),
      tabsLine: tabs.length ? this._tf('{0} of 24 open on this ${'{{DEV}}'} · never synced', tabs.length) : 'Nothing open',
      lockedTitle: showLocked ? 'Lab book' : 'Locked notebook',
      splitOn: splitOk, splitLine: splitOk ? name(left) + '  |  ' + name(right) : '', ratioLabel: r + '%', ratioPct: Math.round((r - 20) / 60 * 100) + '%', ratioRest: 100 - r,
      pipOn: !!s.pip && tabs.indexOf(s.pip) >= 0, pipLine: s.pip ? name(s.pip) : '',
      winLine: tabs.length === 1 ? this._tf('1 tab') : this._tf('{0} tabs', tabs.length), win2: (s.wins || []).length > 0, win2Line: (s.wins || []).length ? '1 tab · ' + name(s.wins[0]) : '' };
  }`;

const CSS = `
.pl-tab+.pl-tab{border-top:.5px solid var(--sep)}
.pl-tabacts{display:flex;flex-wrap:wrap;gap:8px;padding:0 16px 14px 60px}
.pl-split{display:flex;gap:4px;height:26px;margin-top:6px}.pl-split>i{border-radius:7px;background:var(--fill2);transition:flex 200ms}.pl-split>i:first-child{background:var(--tint-soft);box-shadow:inset 0 0 0 1.5px var(--tint)}
`;

const build = (A) => ({ tabs: tabs(A), LOGIC: LOGIC.replace('{{DEV}}', A.ipad ? 'iPad' : 'iPhone') });
module.exports = { tabs, tabsPill, STATE, LOGIC, CSS, build, TABS };
