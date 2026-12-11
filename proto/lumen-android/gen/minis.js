// Small reference screens used on several boards (not screen boards: those are ported later from
// the Apple boards). Each returns the inner markup of a frame.
'use strict';
const P = require('../kit/paths');
const S = require('../kit/shell');
const T = require('../kit/tokens');
const K = require(P.LUMEN_KIT + '/ink');
const Th = require(P.LUMEN_KIT + '/tiles');

const hero = (o = {}) => `<div class="m-card hero glow" style="padding:18px 20px;${o.style || ''}">
<div class="m-over" style="display:flex;align-items:center;gap:6px">${S.ms('smartphone', 16)}<span>Continue · from Sam's phone</span></div>
<div class="m-headlineS" style="margin-top:6px">Ch. 3 — Kinetic theory</div><div class="m-bodyM m-v">Physics 201 · PDF · page 12 of 38</div>
<div style="display:flex;align-items:center;gap:12px;margin-top:14px">${S.btn('Continue reading', { icon: 'menu_book' })}<span class="m-bodyM m-v">32% read</span></div></div>`;

const writeGroup = (o = {}) => S.bgroup([{ label: 'Write', icon: 'stylus', on: o.on || true, onClick: o.w }, { label: 'Type', icon: 'title', onClick: o.t }, { label: 'Photo', icon: 'photo_camera', onClick: o.p }], { connected: true, label: 'New entry' });

function phoneToday(o = {}) {
  return `${S.statusBar(true)}
${S.largeBar({ over: 'Tuesday 9 December', title: 'Today', actions: [{ icon: 'search', label: 'Search' }, { icon: 'account_circle', label: 'My library' }] })}
<div style="position:absolute;inset-inline:16px;top:${o.top || 196}px;display:flex;flex-direction:column;gap:12px">
${hero()}
<div class="m-card" style="padding:14px 16px"><div class="m-titleM">Today's note</div><div class="m-bodyM m-v" style="margin-bottom:10px">Journal · Morning pages</div>${writeGroup()}</div>
${S.list([{ icon: 'style', iconBg: 'var(--m-pc)', iconC: 'var(--m-onpc)', title: '23 cards due', sub: 'About 9 min · 3 decks', chevron: true }, { icon: 'checklist', iconBg: 'var(--m-s3)', title: 'Tasks for today', value: '3', chevron: true }])}
</div>
${S.fab({ label: 'New', icon: 'edit', style: 'position:absolute;inset-inline-end:16px;bottom:120px' })}
<div style="position:absolute;inset-inline:0;bottom:0;padding-bottom:20px;background:var(--m-s2)">${S.navBar({ active: o.active || 'today', handlers: o.handlers })}</div><div class="m-gh"></div>`;
}

function phoneSettings() {
  const r = (icon, c, title, sub, value) => ({ icon, iconBg: `color-mix(in srgb,${c} 16%,transparent)`, iconC: c, title, sub, value, chevron: true });
  return `${S.statusBar(true)}${S.largeBar({ nav: { label: 'Back' }, title: 'Settings', actions: [{ icon: 'search', label: 'Search settings' }] })}
<div style="position:absolute;inset-inline:16px;top:180px;display:flex;flex-direction:column;gap:16px">
${S.list([r('palette', '#1F5EFF', 'Appearance', 'Lumen blue · Automatic'), r('ink_pen', '#E8772E', 'Pen and handwriting', 'Stylus button, finger drawing')])}
${S.list([r('auto_awesome', '#6A4BD8', 'AI', null, 'On'), r('school', '#C89A12', 'Study'), r('devices', '#2F6FDB', 'Sync and devices', null, 'Synced')])}
${S.list([r('accessibility_new', '#5B6170', 'Accessibility', 'TalkBack, font size, remove animations')])}
</div><div class="m-gh"></div>`;
}

// Expanded width: permanent drawer + Library header with the wavy index progress (B detail).
function tabletLibrary(o = {}) {
  const RH = 132;
  const rows = [['Lecture 14 — Thermodynamics', 190, Th.scaled(K.lecturePage(3, 'ipad'), 1180, 820, 190, RH, { paper: 'lined' }), 'Physics 201 · 9:41'],
    ['Ch. 3 — Kinetic theory', 100, Th.pdfPage(100, RH, { ink: true }), 'PDF · p. 12'], ['The Overstory', 90, Th.epubCover(90, RH), '41%'],
    ['Morning pages', 100, Th.journalPage(100, RH), 'Journal · 7:12'], ['Thesis outline', 100, Th.mdPage(100, RH, Th.MD.thesis), 'Yesterday']];
  return `${S.statusBar()}<div style="position:absolute;top:32px;bottom:0;inset-inline-start:0;display:flex">${S.drawer({ active: 'notes' })}</div>
<main style="position:absolute;inset-inline-start:296px;inset-inline-end:0;top:32px;bottom:0;padding:12px 28px 0;overflow:hidden">
<div style="display:flex;align-items:center;gap:8px">${S.searchBar({ style: 'flex:1' })}${S.ib('view_agenda', 'View')}${S.ib('swap_vert', 'Sort')}${S.ib('more_vert', 'More')}</div>
<div class="m-headlineL" style="margin:20px 0 2px">All notes</div><div class="m-bodyM m-v" style="margin-bottom:14px">48 notebooks, notes, PDFs and books</div>
<div class="m-banner" style="flex-direction:column;align-items:stretch;gap:6px;padding:12px 18px 10px"><div style="display:flex;align-items:center;gap:12px">${S.ms('sync', 22)}<span style="flex:1"><b>Updating index</b> <span>38 of 48 · handwriting becomes searchable as it goes</span></span></div>${S.wavy(0.79, o.waveW || 880, { id: 'tl', label: 'Updating index', track: 'color-mix(in srgb,var(--m-p) 22%,transparent)' })}</div>
<div class="m-titleL" style="margin:22px 0 12px">Recent</div>
<div style="display:flex;gap:18px;align-items:flex-start">${rows.map(([t, w, art, meta]) => Th.tileCell(w, RH, art, t, meta, { cell: Math.max(w, 116), boxH: RH })).join('')}</div>
<div class="m-titleL" style="margin:18px 0 10px">Everything else</div><div class="m-chips">${['All', 'Notebooks', 'Notes', 'PDFs', 'Books', 'Recordings'].map((k, i) => S.chip(k, { on: !i })).join('')}</div>
</main>${S.fab({ label: 'New', icon: 'edit', style: 'position:absolute;inset-inline-end:24px;bottom:24px' })}`;
}

function notebookPage(w, h, o = {}) {
  return `<div class="page paper-lined" style="position:absolute;inset:0;overflow:hidden;--gap:30px"><div style="position:absolute;inset:0 auto auto 0;width:1180px;height:820px;transform:translate(${o.x || 0}px,${o.y || -80}px)">${K.lecturePage(3, 'ipad')}</div></div>`;
}

module.exports = { hero, writeGroup, phoneToday, phoneSettings, tabletLibrary, notebookPage };
