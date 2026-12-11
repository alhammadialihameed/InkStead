// SPDX-License-Identifier: GPL-3.0-or-later
// Device galleries for the DS boards (Components, Patterns, Ink, Languages). Each frame is a Lumen screen laid out
// for that device and orientation at its own point size, then shown at a fixed scale: the iPad library keeps its
// sidebar in landscape and hides it in portrait, iPhone landscape drops the status bar and puts two lists side by
// side, the iPhone Duo outer display moves toolbar items into a vertical side bar, and the half-folded Duo gives each
// half its own controls. Everything is built from the kit pieces the screens use (sidebar, nav bar, tab bar, title
// pill, glass groups, tiles, folder tiles, journal ink, DS pen figures, sheets, menus).
// iPhone Duo frames are approximate (Apple publishes no sizes); layout goes by size class, and nothing interactive
// sits on the fold when it is half folded. The Duo shows finger ink only; no stylus is claimed.
'use strict';
const S = require('../../kit/shell');
const Th = require('../../kit/tiles');
const K = require('../../kit/ink');
const C = require('../../kit/content');
const T = require('../../kit/tokens');
const { icon } = require('../../kit/icons');
const PEN = require('../pen/pen');

// Point sizes and the scale each frame is shown at on the canvas board.
const GEO = {
  'ipad-l': { w: 1180, h: 820, k: 0.5, name: 'iPad landscape', size: '1180 × 820 pt' },
  'ipad-p': { w: 820, h: 1180, k: 0.5, name: 'iPad portrait', size: '820 × 1180 pt' },
  'iphone-p': { w: 402, h: 874, k: 0.6, name: 'iPhone portrait', size: '402 × 874 pt', phone: true },
  'iphone-l': { w: 874, h: 402, k: 0.6, name: 'iPhone landscape', size: '874 × 402 pt', phone: true },
  'duo-o': { w: 470, h: 760, k: 0.56, name: 'iPhone Duo outer', size: '≈ 470 × 760 pt', phone: true },
  'duo-i': { w: 940, h: 780, k: 0.48, name: 'iPhone Duo open', size: '≈ 940 × 780 pt' },
  'duo-h': { w: 940, h: 780, k: 0.48, name: 'iPhone Duo half folded', size: '≈ 940 × 780 pt' },
};
const FOLD = 28;
const HALF = (940 - FOLD) / 2; // 456

// ---------------- pieces ----------------
const fig = (kind, on, dev) => { const g = PEN.G[dev]; return `<span style="display:flex;width:${g.tool}px;justify-content:center;align-items:flex-start;height:${g.thick}px;overflow:hidden"><span style="display:block;width:${g.aw}px;height:${g.ah}px;transform:translateY(${on ? g.offOn : g.off}px)">${PEN.figure(kind, dev)}</span></span>`; };
const sw = (c, on) => `<span class="swatch${on ? ' on' : ''}" style="--sw:var(--ink-${c})"><i style="background:var(--ink-${c})"></i></span>`;
// The pen tray from the DS pen figures. It keeps the dock the person chose (UI-06), so it never mirrors.
function tray(dev, style, tools, colors = ['a', 'r', 'b', 'g']) {
  const h = PEN.G[dev].thick;
  return `<div class="no-mirror" style="position:absolute;${style};display:flex;justify-content:center;z-index:30;pointer-events:none"><div class="glass thick" style="display:inline-flex;align-items:stretch;height:${h}px;border-radius:${h / 2}px;padding:0 12px;overflow:hidden">
<span style="display:flex;align-items:center;width:16px;justify-content:center"><i style="width:4px;height:24px;border-radius:2px;background:var(--label4)"></i></span>${tools.map((k, i) => fig(k, i === 0, dev)).join('')}
<span style="align-self:center;width:1px;height:26px;margin:0 10px;background:var(--sep-strong)"></span><span style="display:flex;align-items:center;gap:8px">${colors.map((c, i) => sw(c, i === 0)).join('')}</span></div></div>`;
}
const PAD_TOOLS = ['fountain', 'ballpoint', 'pencil', 'highlighter', 'eraser', 'lasso'];
const PHONE_TOOLS = ['fountain', 'highlighter', 'eraser', 'lasso'];

// A journal page with real handwriting (Morning pages, the Journal notebook in the library).
// dy moves the writing below the bars, the way the notebook screens start the page under the title pill.
const journal = (style, w, h, k = 1, dy = 40) => `<div class="page" style="position:absolute;${style};overflow:hidden"><div style="position:absolute;left:0;top:${dy}px;width:${w}px;height:${h}px">${K.morningPage(w, h, { scale: k })}</div></div>`;
// Page 2 of the same notebook, for the book posture.
function journal2(style, w, h, k = 1) {
  const RULE = 34 * k, R0 = 150 * k + 50; let r = '';
  for (let y = R0; y < h; y += RULE) r += `<path d="M0 ${y.toFixed(1)}H${w}" class="rl"/>`;
  const rows = [['Lab, 14:00', 'm'], ['Trap holds at 300 K, drift gone.'], ['W by the gas > 0 on the top path.'], [''], ['Ask Dr. Okafor about Thursday.', 'r']];
  const fs = 27 * k;
  return `<div class="page" style="position:absolute;${style};overflow:hidden"><svg width="${w}" height="${h}" style="position:absolute;left:0;top:0" aria-hidden="true">${r}</svg>${rows.map(([t, c], i) => t ? K.line(56 * k, R0 + RULE * i - 5 * k, fs, t, { color: c || 'a', rot: [-0.3, 0.2, -0.4, 0, 0.3][i], weight: 500 }) : '').join('')}</div>`;
}
const glassGroupAt = (style, items, h = 48) => `<div style="position:absolute;${style};z-index:20">${S.glassGroup(items.map((i) => ({ icon: i, label: i })), { height: h })}</div>`;
const glassBtnAt = (style, ic, o = {}) => `<div style="position:absolute;${style};z-index:20">${S.glassBtn(Object.assign({ icon: ic, label: ic, size: o.size || 48 }, o))}</div>`;
const pill = (style, title, sub, o = {}) => `<div class="glass title-pill" style="position:absolute;${style};z-index:20"><span class="gbtn">${icon('back', 22, { sw: 2 })}</span>${o.panel ? `<span class="gbtn">${icon('sidebar', 22)}</span>` : ''}<div class="tp-text"><span class="tp-title">${title}</span><span class="tp-sub">${sub}</span></div></div>`;
const pageCount = (style) => `<div class="glass" style="position:absolute;${style};height:48px;display:flex;align-items:center;gap:6px;padding:0 10px;z-index:20"><span class="gbtn" style="width:32px">${icon('chevUp', 18, { sw: 2 })}</span><span class="num amt" style="font:600 15px Inter">1 / 3</span><span class="gbtn" style="width:32px">${icon('chevDown', 18, { sw: 2 })}</span></div>`;
// iPhone Duo outer display: top and bottom toolbar items move to one vertical side bar on the trailing edge.
// Back (or Close) at the top, then Done; the other items fill from the bottom up. Symbols only.
const sideBar = (style, top = ['back', 'check'], bottom = ['undo', 'redo', 'voice', 'more']) => `<div class="glass" style="position:absolute;${style};width:56px;border-radius:28px;display:flex;flex-direction:column;align-items:center;justify-content:space-between;padding:6px 0;z-index:25">
<span style="display:flex;flex-direction:column;gap:2px">${top.map((i) => `<span class="gbtn${i === 'check' ? ' tint' : ''}">${icon(i, 22, { sw: i === 'back' || i === 'close' ? 2 : i === 'check' ? 2.2 : 1.7 })}</span>`).join('')}</span>
<span style="display:flex;flex-direction:column-reverse;gap:2px">${bottom.map((i) => `<span class="gbtn">${icon(i, 22)}</span>`).join('')}</span></div>`;
const tabBar = (style = '') => S.iphoneTabBar({ active: 'notes' }).replace('style="position:absolute"', `style="position:absolute;${style}"`);
const sidebar = (style) => S.ipadSidebar({ active: 'all', style });
const foldBand = () => `<div class="ds-foldband" aria-hidden="true" style="left:${HALF}px;width:${FOLD}px"></div>`;

// ---------------- library content ----------------
const KIND_IC = { notebook: 'notebook', pdf: 'pdf', md: 'note', epub: 'book', whiteboard: 'whiteboard', recording: 'voice' };
const secHead = (t, right) => `<div style="display:flex;align-items:baseline;justify-content:space-between;margin:26px 0 12px"><h2 style="margin:0;font:700 20px/25px Inter;letter-spacing:-.35px">${t}</h2>${right ? `<span class="tint" style="font:600 14px Inter">${right}</span>` : ''}</div>`;
const RECENT = [
  (w, h) => [Th.coverFor(w, h, 'physics', 'Lecture 14', 'Thermodynamics'), 'Lecture 14 — Thermodynamics', 'Physics 201 · Edited 9:41'],
  (w, h) => [Th.pdfPage(w, h, { ink: true }), 'Ch. 3 — Kinetic theory', 'PDF · Page 12 of 38'],
  (w, h) => [Th.epubCover(w, h), 'The Overstory', '41% · Part two, Trunk'],
  (w, h) => [Th.journalPage(w, h), 'Morning pages', 'Journal · 7:12'],
  (w, h) => [Th.mdPage(w, h, Th.MD.thesis), 'Thesis outline', 'Thesis · Yesterday'],
];
const tileRow = (n, w, h) => `<div style="display:flex;gap:20px;align-items:flex-start">${RECENT.slice(0, n).map((f) => { const [art, t, m] = f(w, h); return Th.tileCell(w, h, art, t, m, { cell: w }); }).join('')}</div>`;
const tileRow2 = (n, w, h) => `<div style="display:flex;gap:20px;align-items:flex-start">${RECENT.slice().reverse().slice(0, n).map((f) => { const [art, t, m] = f(w, h); return Th.tileCell(w, h, art, t, m, { cell: w }); }).join('')}</div>`;
const folderRow = (n, w) => `<div style="display:flex;gap:20px;flex-wrap:wrap">${C.folders.slice(0, n).map((f) => Th.tileCell(w, Math.round(w * 0.72), Th.folderTile(w, Math.round(w * 0.72), f.id, f.count), f.name, `${f.count} items`, { cell: w })).join('')}</div>`;
const libHead = () => `<h1 class="t-large" style="margin:0">All notes</h1><div class="sec t-subhead" style="margin-top:2px">${C.counts.all} notebooks, notes, PDFs and books</div>`;
const libToolbar = (right, top = 28) => `<div style="position:absolute;right:${right}px;top:${top}px;display:flex;gap:10px;z-index:20">${S.glassGroup([{ icon: 'list', label: 'View' }, { icon: 'sort', label: 'Sort' }, { icon: 'more', label: 'More' }], { height: 48 })}${S.glassBtn({ icon: 'plus', label: 'New', tint: true, size: 48 })}</div>`;
// Regular width library: optional sidebar, header, Recent shelf, Folders. x0/x1 bound the content column.
function libRegular(o) {
  const x0 = o.x0, w = o.x1 - x0;
  const tw = 128, th = 168, n = Math.max(2, Math.min(5, Math.floor((w + 20) / (tw + 20))));
  const fw = 128, fn = Math.max(2, Math.min(6, Math.floor((w + 20) / (fw + 20))));
  return `${o.status !== false ? S.statusBar('ipad') : ''}${o.sidebar ? S.sidebarEcho() + sidebar(`left:10px;top:10px;bottom:10px;height:auto${o.sbw ? `;width:${o.sbw}px` : ''}`) : ''}
${o.toggle ? glassBtnAt(`left:${x0 - 6}px;top:28px`, 'sidebar') : ''}${libToolbar(o.right ?? 24, 28)}
<div style="position:absolute;left:${x0}px;width:${w}px;top:${o.top ?? 96}px">${libHead()}${secHead('Recent', 'Show all')}${tileRow(n, tw, th)}${secHead('Folders', 'New folder')}${folderRow(o.folders ?? fn, fw)}${o.more ? secHead('Everything else', 'Date edited') + tileRow2(n, tw, th) : ''}</div>
${o.search !== false ? S.searchPill({ left: x0 + Math.max(0, (w - 400) / 2), bottom: 24, width: Math.min(400, w) }) : ''}`;
}
const banner = `<div style="display:flex;align-items:center;gap:10px;padding:10px 14px;border-radius:16px;font:500 13.5px/18px Inter;background:var(--success-soft);margin-bottom:14px">${icon('cloud', 18)}<span style="flex:1"><b>Synced</b> · Up to date · 3 devices</span>${icon('chevRight', 15, { sw: 2.2, color: 'var(--label3)' })}</div>`;
const placesList = () => S.list([S.listRow({ icon: 'search', iconBg: '#8B8D98', title: 'Search', chevron: true }), S.listRow({ icon: 'recent', iconBg: '#5B6B8C', title: 'Recent', chevron: true }), S.listRow({ icon: 'pin', iconBg: '#E8772E', title: 'Pinned', value: '6', chevron: true }), S.listRow({ icon: 'notes', iconBg: '#1F5EFF', title: 'All notes', value: '48', chevron: true })]);
const folderHex = (f) => { const v = T.folders && T.folders[f.color || f.id]; return (v && (v.hex || v.light || v)) || f.color; };
const folderList = (n = 5) => S.list(C.folders.slice(0, n).map((f) => S.listRow({ dot: folderHex(f), title: f.name, value: String(f.count), chevron: true })));
const listLabel = (t) => `<div class="list-label" style="padding:20px 20px 7px">${t}</div>`;
// Compact width library: the Notes home list (iPhone portrait, Duo outer).
function libCompact(o = {}) {
  const right = o.side ? 78 : 16;
  return `<div style="position:absolute;inset:0;background:var(--bg2)"></div>${S.statusBar('iphone')}
${o.side ? sideBar('right:8px;top:60px;bottom:112px', [], ['search', 'gear']) : `<div style="position:absolute;right:16px;top:56px;z-index:20">${S.glassGroup([{ icon: 'search', label: 'Search' }, { icon: 'gear', label: 'Settings' }], { height: 44 })}</div>`}
<div style="position:absolute;left:16px;right:${right}px;top:${o.side ? 70 : 104}px"><div style="height:16px"></div><h1 class="nav-large" style="margin:0 0 18px">Notes</h1>${banner}${placesList()}${listLabel('Folders')}${folderList(5)}</div>
${tabBar(o.side ? `right:${right}px` : '')}`;
}
// iPhone landscape: no status bar, an inline title, two lists side by side inside the safe area, a shorter tab bar.
function libPhoneLandscape() {
  return `<div style="position:absolute;inset:0;background:var(--bg2)"></div>
<div style="position:absolute;left:62px;right:62px;top:14px;height:44px;display:flex;align-items:center;justify-content:center;font:600 17px Inter;letter-spacing:-.3px;z-index:20">Notes</div>
<div style="position:absolute;right:62px;top:12px;z-index:20">${S.glassGroup([{ icon: 'search', label: 'Search' }, { icon: 'gear', label: 'Settings' }], { height: 44 })}</div>
<div style="position:absolute;left:62px;right:62px;top:70px;display:grid;grid-template-columns:1fr 1fr;gap:20px"><div>${banner.replace('margin-bottom:14px', 'margin-bottom:10px')}${placesList()}</div><div>${folderList(4)}</div></div>
${tabBar('left:227px;right:227px;bottom:10px;height:54px')}`;
}

// ---------------- notebook screens ----------------
const NB_TITLE = 'Morning pages', NB_SUB = 'Journal · Page 1 of 3';
function nbRegular(w, h, o = {}) {
  return `${journal('inset:0', w, h)}${S.statusBar('ipad')}${pill('left:16px;top:28px', NB_TITLE, NB_SUB, { panel: true })}
${glassGroupAt(`right:${o.narrow ? 16 : 214}px;top:28px`, ['undo', 'redo'])}${o.narrow ? '' : glassGroupAt('right:16px;top:28px', ['voice', 'share', 'more'])}
${tray('ipad', `left:0;right:${o.narrow ? 0 : 140}px;bottom:22px`, o.narrow ? PAD_TOOLS.slice(0, 5) : PAD_TOOLS)}${o.narrow ? '' : pageCount('right:20px;bottom:32px')}`;
}
function nbPhone() {
  return `${journal('inset:0', 402, 874, 0.72, 78)}${S.statusBar('iphone')}${glassBtnAt('left:16px;top:56px', 'back', { size: 44, sw: 2 })}
<div style="position:absolute;left:70px;right:150px;top:59px;text-align:center;z-index:20"><div style="font:600 15px Inter;letter-spacing:-.2px" class="ellip">${NB_TITLE}</div><div class="sec" style="font:500 12px Inter">${NB_SUB}</div></div>
${glassGroupAt('right:16px;top:56px', ['undo', 'voice', 'more'], 44)}${tray('iphone', 'left:0;right:0;bottom:30px', PHONE_TOOLS.slice(0, 3), ['a', 'r', 'b'])}`;
}
function nbPhoneLandscape() {
  return `${journal('inset:0', 874, 402, 0.72, 16)}${glassBtnAt('left:62px;top:12px', 'back', { size: 44, sw: 2 })}
<div style="position:absolute;left:120px;top:14px;z-index:20"><div style="font:600 15px Inter;letter-spacing:-.2px">${NB_TITLE}</div><div class="sec" style="font:500 12px Inter">${NB_SUB}</div></div>
${glassGroupAt('right:62px;top:12px', ['undo', 'redo', 'voice', 'more'], 44)}${tray('iphone', 'left:0;right:0;bottom:14px', PHONE_TOOLS, ['a', 'r', 'b'])}`;
}
function nbDuoOuter() {
  return `${journal('inset:0', 470, 760, 0.8, 52)}${S.statusBar('iphone')}
<div style="position:absolute;left:16px;right:78px;top:58px;text-align:center;z-index:20"><div style="font:600 15px Inter;letter-spacing:-.2px">${NB_TITLE}</div><div class="sec" style="font:500 12px Inter">${NB_SUB}</div></div>
${sideBar('right:8px;top:60px;bottom:24px')}${tray('iphone', 'left:0;right:72px;bottom:26px', PHONE_TOOLS.slice(0, 3), ['a', 'r'])}`;
}
// Book posture: two pages, one per half. Each half carries its own controls at its top; the tray sits in one half.
function nbDuoHalf() {
  return `${journal(`left:0;top:0;bottom:0;width:${HALF}px`, HALF, 780, 0.8, 50)}${journal2(`right:0;top:0;bottom:0;width:${HALF}px`, HALF, 780, 0.8)}
${pill('left:14px;top:22px;max-width:400px', NB_TITLE, NB_SUB)}${glassGroupAt('right:14px;top:22px', ['undo', 'redo', 'more'])}
${tray('iphone', `right:0;width:${HALF}px;bottom:22px`, PHONE_TOOLS, ['a', 'r', 'b'])}${foldBand()}`;
}

// ---------------- frames and galleries ----------------
function frame(dev, inner, k) {
  const g = Object.assign({}, GEO[dev], k ? { k } : {}); const W = Math.round(g.w * g.k), H = Math.round(g.h * g.k);
  return `<div class="ds-sc-box ds-mini${g.phone ? ' ds-mini-phone' : ''}" inert aria-hidden="true" style="width:${W}px;height:${H}px"><div class="ds-mini-in" style="width:${g.w}px;height:${g.h}px;zoom:${g.k}"><div style="position:absolute;inset:0;background:var(--bg)"></div>${inner}</div></div>`;
}
function variant(dev, note, inner, k) {
  const g = GEO[dev];
  return `<figure class="ds-sc" data-devs="${dev}" style="margin:0">${frame(dev, inner, k)}
<figcaption style="margin-top:12px"><div style="display:flex;flex-wrap:wrap;align-items:center;gap:4px 8px"><b style="font:600 14px/18px Inter;letter-spacing:-.15px">${g.name}</b><span class="ds-sc-tag">This device</span></div>
<div class="ter num" style="font:500 12px/16px Inter;margin-top:1px"><bdi class="no-tr amt" dir="ltr">${g.size}</bdi></div><div class="sec" style="font:500 13px/18px Inter;margin-top:4px">${note}</div></figcaption></figure>`;
}
const group = (label, items) => `<div class="ds-gal-group"><div class="ds-gal-label no-tr">${label}</div><div class="ds-gal-row">${items.join('')}</div></div>`;
const gallery = (name, sub, body) => `<div class="ds-gal"><div style="font:600 18px Inter;letter-spacing:-.3px">${name}</div><div class="sec" style="font:500 14px/20px Inter;margin:4px 0 22px;max-width:760px">${sub}</div>${body}</div>`;

// Library: navigation by device (Components board).
function navigation() {
  return gallery('Navigation by device', 'The same library, laid out for each device. Sidebar where the width is regular, tab bar where it is compact; the places and their order never change.', [
    group('iPad', [
      variant('ipad-l', 'Sidebar stays. Recent and folders run across the full width; search floats at the bottom.', libRegular({ sidebar: true, x0: 304, x1: 1156 })),
      variant('ipad-p', 'Sidebar slides in over the content from its button. Tiles keep their size; fewer per row.', libRegular({ toggle: true, x0: 32, x1: 796, folders: 5, more: true })),
    ]),
    group('iPhone', [
      variant('iphone-p', 'Notes home: places, then folders. Tab bar at the bottom.', libCompact() + S.homeIndicator()),
      variant('iphone-l', 'No status bar. Inline title, two lists side by side inside the safe area, a shorter tab bar.', libPhoneLandscape()),
    ]),
    group('iPhone Duo', [
      variant('duo-o', 'Compact width, like iPhone. Toolbar items move to the side bar, filling from the bottom; the tab bar stays.', libCompact({ side: true })),
      variant('duo-i', 'Regular width, like iPad. A narrower sidebar; tiles get the rest.', libRegular({ sidebar: true, sbw: 240, x0: 270, x1: 920, folders: 4 })),
      variant('duo-h', 'Two equal panes: the sidebar in one half, the library in the other. Each half keeps its own controls.', `${S.sidebarEcho()}${sidebar(`left:10px;top:10px;bottom:10px;height:auto;width:${HALF - 20}px`)}<div style="position:absolute;right:0;top:0;bottom:0;width:${HALF}px">${libRegular({ x0: 20, x1: 440, top: 92, right: 16, folders: 4, search: false, status: false })}</div>${S.statusBar('ipad')}${foldBand()}`),
    ]),
  ].join(''));
}
// Notebook: toolbars and the pen tray by device (Patterns and Ink boards).
function notebook() {
  return gallery('Notebook by device', 'The page fills the screen on every device. Only the bars and the pen tray move, and the tray keeps the side you chose.', [
    group('iPad', [
      variant('ipad-l', 'Title pill on the leading side, actions on the trailing side, the full tray at the bottom.', nbRegular(1180, 820)),
      variant('ipad-p', 'The same bars. The tray shows five tools; the rest sit behind the more button.', nbRegular(820, 1180, { narrow: true })),
    ]),
    group('iPhone', [
      variant('iphone-p', 'Back, title and three actions on top; three pens in the tray.', nbPhone()),
      variant('iphone-l', 'No status bar. Bars sit inside the safe area; the tray shows four tools.', nbPhoneLandscape()),
    ]),
    group('iPhone Duo', [
      variant('duo-o', 'Back, then Done at the top of the side bar; undo, redo, record and more fill from the bottom. Symbols only.', nbDuoOuter()),
      variant('duo-i', 'Regular width: the iPad bars and the full tray.', nbRegular(940, 780, { narrow: true })),
      variant('duo-h', 'Book: one page per half. Controls sit at the top of their own half; the tray docks inside one half, never across the fold. Finger ink.', nbDuoHalf()),
    ]),
  ].join(''));
}
// Pen tray, compact trio (Ink board).
function trays() {
  return gallery('Pen tray by device', 'One tray, the same docks. Its size follows the device, never the language.', `<div class="ds-gal-row">${[
    variant('ipad-l', '68 pt. Bottom, left, right or top; it keeps the side you chose.', nbRegular(1180, 820), 0.44),
    variant('iphone-p', '62 pt at the bottom, or folded to one button.', nbPhone(), 0.5),
    variant('duo-h', 'Docked inside one half, never across the fold.', nbDuoHalf(), 0.44),
  ].join('')}</div>`);
}
const sheetBody = S.list([S.listRow({ icon: 'readMode', title: 'Read it', sub: 'Text, highlights and notes. The tray stays away.' }), S.listRow({ icon: 'pen', title: 'Write on it', sub: 'The pen tray, pages like a notebook.' })], { style: 'margin:16px' });
const sheetOf = (dev) => S.sheet({ device: dev, title: 'Open this PDF as', leading: { label: 'Cancel' }, trailing: { label: 'Add', bold: true }, body: sheetBody });
function sheets() {
  const duoSheet = sheetOf('iphone').replace(/<div class="sheet-head" style="position:relative">[\s\S]*?<\/div><div class="sheet-body/, '<div class="sheet-head" style="position:relative;justify-content:center;padding-right:70px"><div class="sh-title">Open this PDF as</div></div><div class="sheet-body');
  return gallery('Sheets and alerts', 'A sheet keeps its content on every device; only where it sits changes.', `<div class="ds-gal-row">${[
    variant('ipad-l', 'Form sheet in the centre; the library stays behind it.', libRegular({ sidebar: true, x0: 304, x1: 1156, search: false }) + sheetOf('ipad')),
    variant('iphone-p', 'From the bottom, inset at the medium detent.', libCompact() + sheetOf('iphone')),
    variant('duo-o', 'Cancel and Add move into a vertical bar on the trailing edge.', libCompact({ side: true }) + duoSheet + `<div class="glass" style="position:absolute;right:14px;bottom:150px;width:56px;border-radius:28px;display:flex;flex-direction:column;align-items:center;padding:6px 0;gap:2px;z-index:80"><span class="gbtn">${icon('close', 20, { sw: 2 })}</span><span class="gbtn tint">${icon('check', 22, { sw: 2.2 })}</span></div>`),
    variant('duo-h', 'Alerts, sheets and menus move off the fold into one half; buttons in a centred row.', `${S.sidebarEcho()}${sidebar(`left:10px;top:10px;bottom:10px;height:auto;width:${HALF - 20}px`)}<div style="position:absolute;right:0;top:0;bottom:0;width:${HALF}px;overflow:hidden">${libRegular({ x0: 20, x1: 440, top: 92, right: 16, folders: 4, search: false, status: false })}<div class="scrim"></div><div class="alert" style="position:absolute;left:50%;top:50%;transform:translate(-50%,-50%)"><div class="alert-title">Delete 3 pages?</div><div class="alert-msg">They move to Trash for 30 days.</div><div class="alert-actions"><span class="btn btn-gray">Cancel</span><span class="btn btn-danger-filled">Delete</span></div></div></div>${foldBand()}`),
  ].join('')}</div>`);
}
function menus() {
  const m = S.menu({ cls: '', style: 'position:absolute;right:16px;top:108px;min-width:250px;z-index:40', items: [{ head: NB_TITLE }, { label: 'Pin', icon: 'pin' }, { label: 'Rename', icon: 'rename' }, { label: 'Move', icon: 'move' }, { sep: true }, { label: 'Move to Trash', icon: 'trash', danger: true }] });
  const pop = S.popover({ cls: '', width: 340, style: 'position:absolute;left:320px;bottom:104px;z-index:40', title: 'Fountain pen', body: `<div style="padding:4px 20px 20px">${S.segmented([{ label: 'Soft' }, { label: 'Natural', on: true }, { label: 'Firm' }], { small: true, fit: false })}</div>` });
  const sh = S.sheet({ device: 'iphone', detent: 'small', title: 'Fountain pen', body: `<div style="padding:4px 20px 20px">${S.segmented([{ label: 'Soft' }, { label: 'Natural', on: true }, { label: 'Firm' }], { fit: false })}</div>` });
  return gallery('Popovers and menus', 'A popover where there is room, a sheet where there is not. Menus stay menus.', `<div class="ds-gal-row">${[
    variant('ipad-l', 'The pen card grows from the active pen.', nbRegular(1180, 820) + pop),
    variant('iphone-p', 'The same pen card as a small sheet.', nbPhone() + sh),
    variant('iphone-p', 'Menus open in place from their button.', nbPhone() + m),
  ].join('')}</div>`);
}
function listDetail() {
  const listPane = (style, n) => `<div style="position:absolute;${style};background:var(--bg2);border-inline-end:.5px solid var(--sep)"><h1 class="nav-large" style="position:absolute;left:20px;top:40px;margin:0;font-size:28px">All notes</h1><div style="position:absolute;left:12px;right:12px;top:100px">${S.list(C.docs.slice(0, n).map((d) => S.listRow({ icon: KIND_IC[d.kind] || 'notebook', title: d.short || d.title, sub: d.edited || '', chevron: true })))}</div></div>`;
  return gallery('List and detail', 'The list and the open note are the same objects everywhere; the split follows the width.', `<div class="ds-gal-row">${[
    variant('ipad-l', 'Split view: list and note side by side.', `${journal('left:380px;right:0;top:0;bottom:0', 800, 820)}${S.statusBar('ipad')}${listPane('left:0;top:0;bottom:0;width:380px', 9)}${pill('left:396px;top:28px', NB_TITLE, NB_SUB)}${glassGroupAt('right:16px;top:28px', ['share', 'more'])}`, 0.44),
    variant('iphone-p', 'List first; the note pushes in.', libCompact()),
    variant('duo-h', 'Two equal panes. Controls for a pane sit at the top of that pane.', `${listPane(`left:0;top:0;bottom:0;width:${HALF}px`, 9)}${journal(`right:0;top:0;bottom:0;width:${HALF}px`, HALF, 780, 0.8, 50)}${pill(`left:${HALF + FOLD + 14}px;top:22px;max-width:410px`, NB_TITLE, NB_SUB)}${foldBand()}`, 0.44),
  ].join('')}</div>`);
}
// Legacy name kept for callers.
const toolbars = notebook;

const CSS = `.lm .ds-gal{padding:24px 0 30px;border-top:.5px solid var(--sep)}
.lm .ds-gal:first-child{border-top:0}
.lm .ds-gal-group+.ds-gal-group{margin-top:30px}
.lm .ds-gal-label{font:600 12px Inter;color:var(--label3);text-transform:uppercase;letter-spacing:.6px;margin-bottom:12px}
.lm[lang=ar] .ds-gal-label{text-transform:none;letter-spacing:0;font-size:13px}
.lm .ds-gal-row{display:flex;flex-wrap:wrap;gap:30px 34px;align-items:flex-start}
.lm .ds-sc{width:min-content;min-width:200px}
.lm .ds-mini{position:relative;overflow:hidden;flex-shrink:0;border-radius:18px;box-shadow:0 0 0 3px #15161A,var(--sh-tile)}
.lm .ds-mini-phone{border-radius:26px}
.lm .ds-mini-in{position:absolute;top:0;inset-inline-start:0;pointer-events:none}
.lm .ds-mini :is(.glass,.glass.thick,.menu,.popover,.alert,.scrim,.sheet,.sheet-form){backdrop-filter:none;-webkit-backdrop-filter:none}
.lm .ds-mini :is(.glass,.glass.thick):not(.tinted){background:var(--g-solid)}
.lm .ds-mini .glass::after{display:none}
.lm .ds-mini .sb-echo{display:none}
.lm .ds-mini .anim-pop,.lm .ds-mini .anim-sheet,.lm .ds-mini .anim-scrim,.lm .ds-mini .anim-sheet-form,.lm .ds-mini .anim-spin{animation:none}
.lm .ds-foldband{position:absolute;top:0;bottom:0;z-index:60;background:repeating-linear-gradient(135deg,rgba(255,90,60,.2) 0 6px,transparent 6px 12px);box-shadow:inset 1px 0 rgba(220,60,40,.45),inset -1px 0 rgba(220,60,40,.45)}
@container ds (max-width:1000px){.lm .ds-sc .ds-mini{zoom:.8}}
@container ds (max-width:700px){.lm .ds-sc .ds-mini{zoom:.62}.lm .ds-gal-row{gap:24px 20px}}
@container ds (max-width:460px){.lm .ds-sc .ds-mini{zoom:.56}}
` + Object.keys(GEO).map((d) => `.lm[data-dev=${d}] .ds-sc[data-devs~=${d}] .ds-sc-tag{display:inline-block}.lm[data-dev=${d}] .ds-sc[data-devs~=${d}] .ds-mini{box-shadow:0 0 0 3px #15161A,0 0 0 6px var(--tint),var(--sh-tile)}`).join('\n');

module.exports = { navigation, notebook, toolbars, sheets, listDetail, menus, trays, CSS, variant, frame, GEO, FOLD, HALF, libRegular, libCompact, libPhoneLandscape, nbRegular, nbPhone, nbPhoneLandscape, nbDuoOuter, nbDuoHalf, sideBar, tabBar, tray, journal, pill, gallery, group };
