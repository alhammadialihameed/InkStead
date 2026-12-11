// Library (iPad + iPhone): All notes, Recent, Pinned, folders and sub-folders, grid/list, sort, kind
// filters, New menu with paper picker / planner / web page / folder, tile context menu (long press or
// right click), multi-select with batch bar, move / rename / tags / looks / export / history sheets,
// drag a tile onto a sidebar folder, empty folder, indexing banner, mounted shared folder.
'use strict';
const L = require('./lib');
const { S, Th, K, C, icon, btn, chip, sec, card } = L;
const PDF = require('./pdfchoice');
const WS = require('./workspace');
const V = require('./vault');

const DOCS = ['lec13', 'labmeeting', 'orgchem', 'sourdough', 'studio', 'pset6', 'dinners', 'morningNov', 'labbook', 'reading', 'arNote', 'fieldnotes', 'ch2', 'thesisPlan', 'invoice', 'slides', 'readingLog', 'todo', 'rovelli', 'arBook', 'welcome'];
const ALL = C.recent.concat(DOCS);
const bytes = (s) => { if (!s) return 0; const m = /([\d.]+)\s*(KB|MB)/.exec(s); return m ? +m[1] * (m[2] === 'MB' ? 1024 : 1) : 0; };
const META = ALL.map((id, i) => { const d = C.doc(id); return { id, t: (d.short || d.title).toLowerCase(), k: d.kind, s: bytes(d.size), e: i, c: (i * 7) % ALL.length, f: d.folder || '', p: !!d.pinned }; });
const KINDS = [['all', 'All'], ['notebook', 'Notebooks'], ['note', 'Notes'], ['pdf', 'PDFs'], ['epub', 'Books'], ['recording', 'Recordings'], ['deck', 'Decks'], ['whiteboard', 'Whiteboards'], ['scan', 'Scans']];
const SORTS = [['edited', 'Date edited'], ['created', 'Date created'], ['name', 'Name'], ['size', 'Size'], ['kind', 'Kind']];
const COLORS10 = ['#E5484D', '#E8772E', '#E3AE2A', '#46A758', '#12A594', '#2F6FDB', '#8E4EC6', '#E07A98', '#A07553', '#8B8D98'];
// Folder symbols (owner round 1). Graduation cap, flask and music note are not in the kit icon set,
// so their paths are drawn here in the same 24-unit stroke style.
const { I: KIT_ICONS } = require('../../kit/icons');
const SYMBOLS = [['star', 'Star'], ['heart', 'Heart'], ['book', 'Book'], ['archive', 'Archive box'], ['cap', 'Graduation cap'], ['flask', 'Flask'], ['lightbulb', 'Light bulb'], ['music', 'Music'], ['home', 'House'], ['globe', 'Globe'], ['calendar', 'Calendar'], ['pencil', 'Pencil']];
const LOCAL_SYM = {
  cap: 'M2.5 9.5L12 5l9.5 4.5L12 14zM6.5 11.7v4.5c1.5 1.4 3.3 2.1 5.5 2.1s4-.7 5.5-2.1v-4.5M21.5 9.5v5',
  flask: 'M9 3.5h6M10.2 3.5v5.4L5.2 17.4a2.1 2.1 0 0 0 1.8 3.1h10a2.1 2.1 0 0 0 1.8-3.1l-5-8.5V3.5M7.4 14.5h9.2',
  music: 'M9 17.5V6.2l11-2.2v11.2M9 17.5a2.6 2.6 0 1 1-5.2 0a2.6 2.6 0 1 1 5.2 0zM20 15.2a2.6 2.6 0 1 1-5.2 0a2.6 2.6 0 1 1 5.2 0z',
};
// The kit's pencil is the drawing-tool barrel; the folder symbol uses the classic writing pencil.
const SYM_D = Object.fromEntries(SYMBOLS.map(([k]) => [k, LOCAL_SYM[k] || (k === 'pencil' ? KIT_ICONS.edit : KIT_ICONS[k])]));
const symSvg = (k, size) => `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${SYM_D[k]}"/></svg>`;
// Live folder glyph: the folder shape in the folder colour, or the chosen symbol in that colour.
const liveGlyph = (fid, size) => `<svg width="${size}" height="${size}" viewBox="0 0 24 24" aria-hidden="true" style="flex-shrink:0"><path sc-camel-d="{{ FG.${fid}.d }}" style="{{ FG.${fid}.st }}"/></svg>`;
// Owner's chip order; a chip shows only when that kind is present (All always shows).
const KIND_ORDER = [['notebook', 'Notebooks'], ['note', 'Notes'], ['pdf', 'PDFs'], ['epub', 'Books'], ['recording', 'Recordings'], ['deck', 'Decks'], ['whiteboard', 'Whiteboards'], ['scan', 'Scans']];
const kindsIn = (ids) => KIND_ORDER.filter(([k]) => ids.some((id) => C.doc(id).kind === k));
const TOP_NAMES = C.folders.map((f) => f.name).concat(['Lab group']);
const SUB_NAMES = [].concat(...C.folders.map((f) => (f.sub || []).map((s) => [s.name, f.name])));
const COVERS = [['Coral dots', 'radial-gradient(circle,#fff6 2px,transparent 2.5px) 0 0/10px 10px,#E8775F'], ['Sand dots', 'radial-gradient(circle,#0002 1.6px,transparent 2px) 0 0/9px 9px,#E9D8B4'], ['Ocean stripes', 'repeating-linear-gradient(135deg,#2D5E8C 0 6px,#3A73A6 6px 12px)'], ['Plum stripes', 'repeating-linear-gradient(90deg,#6B3D6E 0 5px,#80507F 5px 10px)'], ['Slate grid', 'linear-gradient(#fff2 1px,transparent 1px) 0 0/10px 10px,linear-gradient(90deg,#fff2 1px,transparent 1px) 0 0/10px 10px,#4A5160'], ['Teal waves', 'radial-gradient(circle at 50% 120%,transparent 8px,#fff3 9px,transparent 10px) 0 0/16px 10px,#1F8A84'], ['Amber sun', 'radial-gradient(circle at 70% 30%,#FFD56B 0 14px,transparent 15px),#E39A2A'], ['Mint blocks', 'conic-gradient(#BFE6D2 25%,#A6D9BF 0 50%,#BFE6D2 0 75%,#A6D9BF 0) 0 0/16px 16px'], ['Ink marble', 'radial-gradient(ellipse at 30% 40%,#3B4A7A,transparent 60%),radial-gradient(ellipse at 70% 70%,#1B2547,transparent 55%),#2A355E'], ['Kraft', 'repeating-linear-gradient(0deg,#0000 0 3px,#0000000d 3px 4px),#C9A57A']];

function build(device) {
  const A = L.area(device); const P = A.ipad;
  A.home = P ? 'all' : 'home';
  const W = P ? 1180 : 402, H = P ? 820 : 874;
  const tw = P ? 130 : 104, th = P ? 152 : 128;
  const nav = (view, extra = {}) => A.x(Object.assign({ view, menu: null, ctx: null, selecting: false, sel: [] }, P ? {} : { $push: view }, extra));
  const open = (view) => P ? A.x({ view, menu: null, ctx: null, selecting: false, sel: [], kind: 'all' }) : A.x({ $push: view, menu: null, kind: 'all' });
  const closeAll = A.h('closeAll', { menu: null, sheet: null, ctx: null, alert: null });
  const back = A.h('back', { $back: true, menu: null, selecting: false, sel: [], kind: 'all' });
  const sheet = (name) => A.x({ sheet: name, menu: null, ctx: null });
  // New folder always starts from the same defaults; Color and symbol starts from the folder's own look.
  const newFolder = A.h('newFolderS', { sheet: 'newFolder', menu: null, ctx: null, fname: 'Exam prep', fc: '#12A594', fsym: '' });
  const looksNote = A.h('looksNote', { sheet: 'looks', menu: null, ctx: null, looksFor: null });
  const looksF = (fid) => A.h('looksF_' + fid, { sheet: 'looks', menu: null, ctx: null, looksFor: fid, $call: 'loadLooks' });

  // ---------- one tile with long-press / right-click / select hooks ----------
  function tileW(id, o = {}) {
    const d = C.doc(id);
    const w = o.w || tw, h = o.h || th;
    const art = o.art || (id === 'lec14' ? Th.coverFor(w, h, 'physics', 'Lecture 14', 'Thermodynamics') : L.docArt(d, w, h));
    const badges = [d.pinned && o.pinBadge ? 'Pinned' : '', d.sample ? 'Sample' : ''].filter(Boolean)[0];
    // Locked / Encrypted follows the live lock state (core lock_notebook / remove_notebook_lock).
    const lockBadge = !badges && (d.kind === 'notebook' || d.kind === 'note') ? `<sc-if value="{{ LK.${id} }}" hint-placeholder-val="{{ ${id === 'labbook'} }}"><span class="tile-badge">${icon('lock', 10, { sw: 2.4 })}${d.kind === 'notebook' ? 'Locked' : 'Encrypted'}</span></sc-if>` : '';
    const meta = o.meta || d.edited;
    const hooks = `onPointerDown="{{ LP.${id}.down }}" onPointerMove="{{ LP.move }}" onPointerUp="{{ LP.up }}" onPointerCancel="{{ LP.up }}" onClick="{{ LP.click }}" onContextMenu="{{ LP.${id}.ctx }}"`;
    return `<div class="pl-tw ${o.fixed ? '' : `{{ HIDE.${id} }} `}{{ SEL.${id} }}"${o.fixed ? '' : ` style="{{ ORD.${id} }}"`}>
<a class="tile-cell" href="${A.href(d.area)}" aria-label="${(d.short || d.title)}, ${meta}" ${hooks} style="width:${o.cell || w}px">
<div class="tile-box" style="height:${o.boxH || h}px"><div class="tile" style="width:${w}px;height:${h}px;border-radius:7px">${art}${badges ? `<span class="tile-badge">${badges}</span>` : lockBadge}<span class="pl-tchk">${icon('check', 14, { sw: 2.8 })}</span></div></div>
<div class="tile-label"><div class="tile-title">${d.short || d.title}</div><div class="tile-meta">${meta}</div></div></a>
<sc-if value="{{ S.selecting }}" hint-placeholder-val="{{ false }}"><button class="pl-selhit" aria-label="Select ${d.short || d.title}" onClick="{{ LP.${id}.sel }}"></button></sc-if></div>`;
  }
  function rowW(id) {
    const d = C.doc(id);
    const hooks = `onPointerDown="{{ LP.${id}.down }}" onPointerMove="{{ LP.move }}" onPointerUp="{{ LP.up }}" onPointerCancel="{{ LP.up }}" onClick="{{ LP.click }}" onContextMenu="{{ LP.${id}.ctx }}"`;
    const thumb = `<span style="position:absolute;inset:0;display:flex;align-items:center;justify-content:center;background:${d.folder ? L.folderColor(d.folder) : '#5B6B8C'};color:#fff">${icon(L.kindIcon[d.kind], 20, { color: '#fff', sw: 1.8 })}</span>`;
    return `<div class="pl-tw pl-lrow {{ HIDE.${id} }} {{ SEL.${id} }}" style="{{ ORD.${id} }}"><a class="row" href="${A.href(d.area)}" ${hooks} style="min-height:68px">
<span class="pl-lthumb"><span class="tile" style="width:40px;height:52px;border-radius:5px;display:block">${thumb}<span class="pl-tchk">${icon('check', 12, { sw: 2.8 })}</span></span></span>
<span class="row-main"><span class="row-title" style="display:block">${d.short || d.title}</span><span class="row-sub">${d.folder ? `<span class="dot dot-s" style="background:${L.folderColor(d.folder)}"></span>${L.folderName(d.folder)} · ` : ''}${L.kindName[d.kind]}${P ? '' : ''}</span></span>
${P ? `<span class="row-value" style="width:150px">${d.when}</span><span class="row-value num" style="width:80px;text-align:right">${d.size || '—'}</span>` : `<span class="row-value" style="font-size:13px">${d.when}</span>`}</a>
<button class="gbtn pl-lmore" aria-label="More for ${d.short || d.title}" onClick="{{ LP.${id}.ctx }}">${icon('more', 20, { sw: 2.4 })}</button>
<sc-if value="{{ S.selecting }}" hint-placeholder-val="{{ false }}"><button class="pl-selhit" aria-label="Select ${d.short || d.title}" onClick="{{ LP.${id}.sel }}"></button></sc-if></div>`;
  }
  const gridOf = (ids, o = {}) => (o.light = o.light ?? false, 0) || `<sc-if value="{{ F.layout__grid }}" hint-placeholder-val="{{ true }}"><div class="pl-tgrid {{ kAnim }}" style="display:grid;grid-template-columns:repeat(${P ? 6 : 3},${tw}px);justify-content:space-between;row-gap:${P ? 26 : 20}px">${ids.map((id) => tileW(id, (o.light && id === 'thesisPlan') ? Object.assign({}, o, { art: Th.scribblePage(tw, th, { seed: 11, ruled: false }) }) : o)).join('')}</div></sc-if>
<sc-if value="{{ F.layout__list }}" hint-placeholder-val="{{ false }}"><div class="list {{ kAnim }}" style="display:flex;flex-direction:column">${ids.map(rowW).join('')}</div></sc-if>`;
  // Folder tile art in the live colour, with the chosen symbol on the front panel.
  const liveFolderArt = (fid, count) => Th.folderTile(tw, P ? 104 : 86, 'physics', count)
    .replace(/fill="#[0-9A-Fa-f]{6}"/g, 'fill="currentColor"')
    .replace('style="position:relative"', `style="{{ FT.${fid} }}"`)
    .replace('</svg>', `<g transform="translate(46.2 34.2) scale(1.15)"><path sc-camel-d="{{ FS.${fid} }}" fill="none" stroke="rgba(255,255,255,.96)" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/></g></svg>`);
  const folderT = (f, o = {}) => `<button class="tile-cell" onClick="{{ ${open('folder_' + f.id)} }}" aria-label="${f.name}, ${f.count} items" style="width:${tw}px">
<div class="tile-box" style="height:${P ? 110 : 92}px"><div class="tile" style="width:${tw}px;height:${P ? 104 : 86}px;background:transparent;box-shadow:none;overflow:visible">${liveFolderArt(f.id, f.count)}${o.badge || ''}</div></div>
<div class="tile-label"><div class="tile-title">${f.name}</div><div class="tile-meta">${o.meta || (f.sub ? f.sub.length + ' folders · ' : '') + f.count + ' items'}</div></div></button>`;
  // The folder made with New folder (Exam prep, or whatever name was typed).
  const newFolderT = `<sc-if value="{{ S.made }}" hint-placeholder-val="{{ false }}"><button class="tile-cell anim-pop" onClick="{{ ${open('examprep')} }}" aria-label="{{ newName }}, empty folder" style="width:${tw}px">
<div class="tile-box" style="height:${P ? 110 : 92}px"><div class="tile" style="width:${tw}px;height:${P ? 104 : 86}px;background:transparent;box-shadow:none;overflow:visible">${liveFolderArt('new', 0)}</div></div>
<div class="tile-label"><div class="tile-title">{{ newName }}</div><div class="tile-meta">Empty</div></div></button></sc-if>`;
  const mountT = (name, meta) => `<a class="tile-cell" href="${A.href('Share')}" aria-label="${name}, shared folder, ${meta}" style="width:${tw}px">
<div class="tile-box" style="height:${P ? 110 : 92}px"><div class="tile" style="width:${tw}px;height:${P ? 104 : 86}px;background:transparent;box-shadow:none;overflow:visible">${Th.folderTile(tw, P ? 104 : 86, 'thesis', 12).replace(/fill="#[0-9A-F]+"/g, 'fill="#5B6B8C"')}<span class="tile-badge" style="left:auto;right:6px;top:auto;bottom:24px;background:var(--tint-fill)">${icon('people', 11, { sw: 2.2 })}Shared</span></div></div>
<div class="tile-label"><div class="tile-title">${name}</div><div class="tile-meta">${meta}</div></div></a>`;

  // ---------- headers, filters ----------
  const sortBtn = `<button class="btn btn-plain" onClick="{{ H.menuSort }}" style="height:32px;color:var(--label2);font-weight:500;font-size:14px;padding:0 4px">{{ sortLabel }}${icon('chevDown', 14, { sw: 2.2 })}</button>`;
  A.h('menuSort', { menu: 'sort' });
  // Type filter chips (owner round 1): All always, then only the kinds this page holds.
  KIND_ORDER.forEach(([k]) => A.h('kind_' + k, { kind: k, $toggle: 'kflip' })); A.h('kind_all', { kind: 'all', $toggle: 'kflip' });
  const kindChips = (ids, o = {}) => `<div class="pl-chips pl-scroll" role="toolbar" aria-label="Show only" style="flex-wrap:nowrap;overflow-x:auto;${P ? '' : 'margin:0 -16px;padding:0 16px;'}${o.style || ''}">${[['all', 'All']].concat(kindsIn(ids)).map(([k, n]) => chip(n, { s: true, on: A.on('kind', k), onClick: 'H.kind_' + k })).join('')}</div>`;
  const head = (title, sub, o = {}) => P ? `<div class="anim-fade" style="display:flex;align-items:flex-end;justify-content:space-between"><div>${o.crumb || ''}<h1 class="t-large" style="display:flex;align-items:center;gap:12px">${o.glyph || (o.dot ? `<span class="dot" style="width:14px;height:14px;background:${o.dot}"></span>` : '')}${title}</h1><div class="sec t-subhead" style="margin-top:2px">${sub}</div></div>${o.right || ''}</div>` : '';
  const indexing = `<sc-if value="{{ S.indexing }}" hint-placeholder-val="{{ false }}"><div class="pl-ban info anim-rise" style="margin-top:14px">${icon('sync', 18, { cls: 'anim-spin', color: 'var(--tint-text)' })}<span class="grow">Updating index: <b class="num">{{ idxN }}</b> of 48 · handwriting becomes searchable as it goes</span></div></sc-if>`;

  // ---------- views ----------
  const recentShelf = () => {
    const RH = P ? 172 : 150, LW = Math.round(RH * 1180 / 820);
    const items = [
      ['lec14', LW, Th.scaled(K.lecturePage(3, 'ipad'), 1180, 820, LW, RH, { paper: 'lined' }), 'Physics 201 · Edited 9:41'],
      ['ch3', 133, Th.pdfPage(133, RH, { ink: true }), 'PDF · Page 12 of 38', 152],
      ['overstory', 117, Th.epubCover(117, RH), '41% · Part two, Trunk', 134],
      ['morning', 132, Th.journalPage(132, RH), 'Journal · 7:12'],
      ['thesisOutline', 132, Th.mdPage(132, RH, Th.MD.thesis), 'Thesis · Yesterday'],
    ];
    return `<div class="${P ? '' : 'pl-scroll'}" style="display:flex;align-items:flex-start;justify-content:space-between;gap:${P ? 0 : 16}px;${P ? '' : 'overflow-x:auto;margin:0 -16px;padding:0 16px'}">${items.map(([id, w, art, meta, cell]) => tileW(id, { w, h: RH, art, meta, cell, boxH: RH, fixed: true })).join('')}</div>`;
  };
  const dropPdf = A.h('dropPdf', { menu: null, pdfFile: 'Problem set 7.pdf', pdfWhere: 'All notes', $seq: [[0, { pdfDrop: true }], [1400, { $call: 'pdfIncoming' }]] });
  const allView = `${head('All notes', `${C.counts.all} notebooks, notes, PDFs and books`, { right: `<button class="chip chip-s" onClick="{{ ${dropPdf} }}" style="margin-bottom:6px" aria-label="Prototype: drop a PDF on the library">${icon('download', 14, { sw: 2 })}Prototype · drop a PDF</button>` })}
${indexing}
${sec('Recent', `<button class="tint" style="font:600 14px Inter;height:44px" onClick="{{ ${open('recent')} }}">Show all</button>`, { style: 'margin-top:22px' })}
${recentShelf()}
${sec('Folders', `<button class="tint" style="font:600 14px Inter;height:44px" onClick="{{ ${newFolder} }}">New folder</button>`)}
<div style="display:grid;grid-template-columns:repeat(${P ? 6 : 3},${tw}px);justify-content:space-between;row-gap:20px">${C.folders.map((f) => folderT(f)).join('')}${newFolderT}${mountT('Lab group', 'Shared · Dr. Okafor')}</div>
${sec('Everything else', sortBtn)}
${kindChips(DOCS)}
<div style="height:16px"></div>
${gridOf(DOCS)}
<sc-if value="{{ noMatch }}" hint-placeholder-val="{{ false }}">${S.emptyState({ art: S.emptyArt('search', 96), title: 'Nothing of this kind', body: 'No {{ kindName }} in All notes yet.', actions: [{ label: 'Show everything', onClick: A.x({ kind: 'all' }) }] })}</sc-if>`;

  const recentGroups = [['Today', ['lec14', 'ch3', 'morning', 'orgchem', 'todo']], ['Yesterday', ['overstory', 'thesisOutline']], ['Earlier this week', ['lec13', 'pset6', 'sourdough', 'labmeeting']]];
  const recentIds = [].concat(...recentGroups.map((g) => g[1]));
  const recentView = `${head('Recent', 'The last 50 things you opened.', { right: btn('Clear Recent', { s: true, onClick: A.h('clearRecent', { $toast: 'Recent cleared' }) }) })}
${kindChips(recentIds, { style: 'margin-top:20px' })}
${recentGroups.map(([g, ids], gi) => `<div class="{{ RG.g${gi} }}">${L.label(g, { pad: '22px 20px 7px' })}<div class="list {{ kAnim }}">${ids.map((id) => { const d = C.doc(id); return `<a class="row {{ HIDE.${id} }}" href="${A.href(d.area)}"><span class="row-icon" style="background:${d.folder ? L.folderColor(d.folder) : '#5B6B8C'}">${icon(L.kindIcon[d.kind], 18, { color: '#fff', sw: 1.9 })}</span><span class="row-main"><span class="row-title" style="display:block">${d.short || d.title}</span><span class="row-sub">${d.edited}</span></span><span class="row-value">${g === 'Today' ? ['9:41', '9:20', '7:12', '8:05', '8:30'][ids.indexOf(id)] : d.when}</span><span class="row-chev">${icon('chevRight', 16, { sw: 2.2 })}</span></a>`; }).join('')}</div></div>`).join('')}`;

  const pinnedIds = ['ch3', 'morning', 'thesisOutline', 'orgchem'];
  const pinnedView = `${head('Pinned', 'Pinned items also stay on top of All notes.')}
${kindChips(['lec14'].concat(pinnedIds), { style: `margin-top:${P ? 22 : 0}px` })}
<div style="height:${P ? 20 : 16}px"></div>
<div class="{{ kAnim }}" style="display:grid;grid-template-columns:repeat(${P ? 6 : 3},${tw}px);justify-content:space-between;row-gap:26px"><div class="{{ kindAllOnly }}">${folderT(C.folder('physics'), { badge: `<span class="tile-badge" style="top:auto;bottom:24px">${icon('pin', 10, { sw: 2.4 })}Pinned</span>` })}</div>${tileW('lec14', { art: Th.coverFor(tw, th, 'physics', 'Lecture 14', 'Thermodynamics') })}${pinnedIds.map((id) => tileW(id)).join('')}</div>`;

  // iPad content column: a view opens as a branch of the column and the one being left stays for the move (push into a
  // folder, back with the crumb, crossfade between sidebar places; kit/motion.js and the iPad branch of L.logic).
  const tv = (name, first, parent) => L.tview(A, name, first, parent);
  const folderViews = C.folders.map((f) => {
    const ids = ALL.filter((id) => C.doc(id).folder === f.id);
    const crumb = P ? `<button class="tint" style="font:600 14px Inter;height:30px;display:flex;align-items:center;gap:2px" onClick="{{ ${open('all')} }}">${icon('chevLeft', 16, { sw: 2.4 })}All notes</button>` : '';
    const subs = (f.sub || []).map((s, i) => `<button class="pl-subf" onClick="{{ ${open(i === 0 && f.id === 'physics' ? 'sub_lectures' : 'folder_' + f.id)} }}" aria-label="${s.name}, ${s.count} items">${L.folderDot ? L.folderDot(f.color, 22) : ''}<span class="grow" style="text-align:left"><b>${s.name}</b><span>${s.count} items</span></span>${icon('chevRight', 15, { sw: 2.2, color: 'var(--label4)' })}</button>`).join('');
    const mount = f.id === 'thesis' ? `<div class="pl-ban info" style="margin-top:18px">${icon('people', 18, { color: 'var(--tint-text)' })}<span class="grow"><b>Lab group protocols</b> is shared with you and shown inside Thesis.</span><a class="btn btn-s btn-tinted" href="${A.href('Share')}">Manage</a></div>` : '';
    return `${tv('folder_' + f.id, false, 'all')}${head(f.name, `${f.count} items${f.sub ? ' · ' + f.sub.length + ' folders' : ''}`, { crumb, glyph: liveGlyph(f.id, 34), right: `<div style="display:flex;gap:8px">${btn('Share', { s: true, icon: 'personAdd', href: A.href('Share') })}${btn('Color and symbol', { s: true, icon: 'colorSymbol', onClick: looksF(f.id) })}</div>` })}
${subs ? `<div class="pl-subgrid" style="margin-top:22px">${subs}</div>` : ''}${mount}
${sec('Notes', sortBtn)}
${kindChips(ids)}<div style="height:16px"></div>
${gridOf(ids.length ? ids : [], { light: true })}</div></sc-if>`;
  }).join('');
  const subView = `${tv('sub_lectures', false, 'folder_physics')}${head('Lectures', '9 items · in Physics 201', { crumb: P ? `<button class="tint" style="font:600 14px Inter;height:30px;display:flex;align-items:center;gap:2px" onClick="{{ ${open('folder_physics')} }}">${icon('chevLeft', 16, { sw: 2.4 })}Physics 201</button>` : '', dot: '#E8772E' })}
${kindChips(['lec14', 'lec13'], { style: `margin-top:${P ? 22 : 0}px` })}<div style="height:${P ? 20 : 16}px"></div>
<div class="{{ kAnim }}" style="display:grid;grid-template-columns:repeat(${P ? 6 : 3},${tw}px);justify-content:space-between;row-gap:26px">${tileW('lec14', { art: Th.coverFor(tw, th, 'physics', 'Lecture 14', 'Thermodynamics') })}${tileW('lec13')}${[12, 11, 10, 9, 8, 7, 6].map((n) => `<a class="tile-cell" href="${A.href('Notebook')}" style="width:${tw}px" aria-label="Lecture ${n}"><div class="tile-box" style="height:${th}px">${Th.tile(tw, th, Th.coverFor(tw, th, 'physics', 'Lecture ' + n, 'Physics 201'))}</div><div class="tile-label"><div class="tile-title">Lecture ${n}</div><div class="tile-meta">${['Mon 1 Dec', 'Thu 27 Nov', 'Mon 24 Nov', 'Thu 20 Nov', 'Mon 17 Nov', 'Thu 13 Nov', 'Mon 10 Nov'][12 - n]}</div></div></a>`).join('')}</div></div></sc-if>`;
  const emptyView = `${tv('examprep', false, 'all')}${head('{{ newName }}', 'Empty · in All notes', { glyph: liveGlyph('new', 34), crumb: P ? `<button class="tint" style="font:600 14px Inter;height:30px;display:flex;align-items:center;gap:2px" onClick="{{ ${open('all')} }}">${icon('chevLeft', 16, { sw: 2.4 })}All notes</button>` : '' })}
${S.emptyState({ art: S.emptyArt('notebook', 120), title: 'This folder is empty.', body: 'Add a notebook, bring files in, or move things here from your library.', actions: [{ label: 'New in this folder', icon: 'plus', kind: 'filled', onClick: A.h('menuNew', { menu: 'new' }) }, { label: 'Import', icon: 'download', href: A.href('Import') }, { label: 'Move here', icon: 'move', onClick: sheet('moveHere') }], style: `margin-top:${P ? 80 : 40}px` })}</div></sc-if>`;

  // ---------- iPhone: Notes home (places list) ----------
  const phoneHome = `<sc-if value="{{ ${A.is('view', 'home')} }}" hint-placeholder-val="{{ true }}">${L.phonePage(A, {
    title: 'Notes', grouped: true, cls: 'anim-fade', trailing: [{ icon: 'search', label: 'Search', href: A.href('Search') }, { icon: 'gear', label: 'Settings', href: A.href('Settings') }],
    body: `<a class="pl-ban ok" href="${A.href('Sync')}" style="margin-bottom:14px">${icon('cloud', 18)}<span class="grow"><b>Synced</b> · Up to date · 3 devices</span>${icon('chevRight', 15, { sw: 2.2, color: 'var(--label3)' })}</a>
${S.list([S.listRow({ icon: 'search', iconBg: '#8B8D98', title: 'Search', chevron: true, href: A.href('Search') }), S.listRow({ icon: 'recent', iconBg: '#5B6B8C', title: 'Recent', chevron: true, onClick: open('recent') }), S.listRow({ icon: 'pin', iconBg: '#E8772E', title: 'Pinned', value: '6', chevron: true, onClick: open('pinned') }), S.listRow({ icon: 'notes', iconBg: '#1F5EFF', title: 'All notes', value: '48', chevron: true, onClick: open('all') })])}
${L.label('Folders')}
${S.list(C.folders.map((f) => S.listRow({ lead: liveGlyph(f.id, 22), title: f.name, value: String(f.count), chevron: true, onClick: open('folder_' + f.id) })).concat([`<sc-if value="{{ S.made }}" hint-placeholder-val="{{ false }}">${S.listRow({ lead: liveGlyph('new', 22), title: '{{ newName }}', value: '0', chevron: true, onClick: open('examprep') })}</sc-if>`, S.listRow({ lead: L.folderDot('#5B6B8C', 22), title: 'Lab group', sub: 'Shared · Dr. Okafor', chevron: true, href: A.href('Share') })]))}
${L.label('More')}
${S.list([S.listRow({ icon: 'tag', iconBg: '#12A594', title: 'Tags', value: '6', chevron: true, href: A.href('Extras') }), S.listRow({ icon: 'download', iconBg: '#46A758', title: 'Import', chevron: true, href: A.href('Import') }), S.listRow({ icon: 'trash', iconBg: '#8B8D98', title: 'Trash', value: '5', chevron: true, href: A.href('Extras') })])}`,
  })}</sc-if>`;

  // ---------- page wrappers ----------
  const viewBlock = (name, title, inner, phoneTitle) => P
    ? `${tv(name, name === 'all', null)}${inner}</div></sc-if>`
    : `<sc-if value="{{ ${A.is('view', name)} }}" hint-placeholder-val="{{ false }}">${L.phonePage(A, { title: phoneTitle || title, cls: 'anim-page', leading: [{ icon: 'back', label: 'Back', onClick: back }], trailing: [{ icon: 'sort', label: 'Sort', onClick: 'H.menuSort' }, { icon: 'more', label: 'More', onClick: 'H.menuMore' }], body: inner })}</sc-if>`;
  A.h('menuMore', { menu: 'more' });
  let views;
  if (P) {
    views = viewBlock('all', 'All notes', allView) + viewBlock('recent', 'Recent', recentView) + viewBlock('pinned', 'Pinned', pinnedView) + folderViews + subView + emptyView;
  } else {
    const fv = C.folders.map((f) => {
      const ids = ALL.filter((id) => C.doc(id).folder === f.id && id !== 'lec14');
      const subs = (f.sub || []).map((s, i) => S.listRow({ lead: L.folderDot(f.color, 22), title: s.name, value: String(s.count), chevron: true, onClick: open(i === 0 && f.id === 'physics' ? 'sub_lectures' : 'folder_' + f.id) }));
      const lec = f.id === 'physics' ? ['lec14'] : [];
      return `<sc-if value="{{ ${A.is('view', 'folder_' + f.id)} }}" hint-placeholder-val="{{ false }}">${L.phonePage(A, { title: `<span style="display:inline-flex;vertical-align:-3px;margin-right:8px">${liveGlyph(f.id, 30)}</span>${f.name}`, over: `${f.count} items`, cls: 'anim-page', leading: [{ icon: 'back', label: 'Back', onClick: back }], trailing: [{ icon: 'personAdd', label: 'Share folder', href: A.href('Share') }, { icon: 'more', label: 'More', onClick: 'H.menuMore' }],
        body: `<div style="display:flex;gap:8px;margin-bottom:14px">${btn('Color and symbol', { s: true, icon: 'colorSymbol', onClick: looksF(f.id) })}</div>${subs.length ? S.list(subs) : ''}${f.id === 'thesis' ? `<a class="pl-ban info" href="${A.href('Share')}" style="margin-top:12px">${icon('people', 18, { color: 'var(--tint-text)' })}<span class="grow"><b>Lab group protocols</b> is shared with you and shown here.</span></a>` : ''}<div style="height:22px"></div>${kindChips(lec.concat(ids))}<div style="height:14px"></div>${gridOf(lec.concat(ids), { light: true })}` })}</sc-if>`;
    }).join('');
    views = phoneHome
      + `<sc-if value="{{ ${A.is('view', 'all')} }}" hint-placeholder-val="{{ false }}">${L.phonePage(A, { title: 'All notes', over: '48 items', cls: 'anim-page', leading: [{ icon: 'back', label: 'Notes', onClick: back }], trailing: [{ icon: 'search', label: 'Search', href: A.href('Search') }, { icon: 'more', label: 'More', onClick: 'H.menuMore' }], body: allView })}</sc-if>`
      + viewBlock('recent', 'Recent', recentView) + viewBlock('pinned', 'Pinned', pinnedView) + fv
      + `<sc-if value="{{ ${A.is('view', 'sub_lectures')} }}" hint-placeholder-val="{{ false }}">${L.phonePage(A, { title: 'Lectures', over: 'Physics 201', cls: 'anim-page', leading: [{ icon: 'back', label: 'Back', onClick: back }], trailing: [{ icon: 'more', label: 'More', onClick: 'H.menuMore' }], body: subView.replace(/^<sc-if[^>]*>/, '').replace(/<\/sc-if>$/, '') })}</sc-if>`
      + `<sc-if value="{{ ${A.is('view', 'examprep')} }}" hint-placeholder-val="{{ false }}">${L.phonePage(A, { title: `<span style="display:inline-flex;vertical-align:-3px;margin-right:8px">${liveGlyph('new', 30)}</span>{{ newName }}`, over: 'Empty folder', cls: 'anim-page', leading: [{ icon: 'back', label: 'Back', onClick: back }], body: emptyView.replace(/^<sc-if[^>]*>/, '').replace(/<\/sc-if>$/, '') })}</sc-if>`;
  }

  // ---------- toolbars ----------
  const ipadTools = `<sc-if value="{{ S.selecting }}" hint-placeholder-val="{{ false }}"><div style="position:absolute;right:24px;top:28px;display:flex;gap:12px;z-index:20" class="anim-fade"><div class="glass" style="height:52px;display:flex;align-items:center;padding:0 6px">${btn('Select all', { kind: 'plain', onClick: 'H.selAll' })}${btn('Done', { kind: 'plain', onClick: A.h('selDone', { selecting: false, sel: [] }), style: 'font-weight:700' })}</div></div></sc-if>
<sc-if value="{{ notSelecting }}" hint-placeholder-val="{{ true }}"><div style="position:absolute;right:24px;top:28px;display:flex;gap:12px;align-items:center;z-index:20">${WS.tabsPill(A)}<div class="glass" style="height:52px;display:flex;align-items:center;padding:0 4px"><button class="gbtn" onClick="{{ ${A.h('flipLayout', { $call: 'flipLayout' })} }}" aria-label="Show as grid or list"><sc-if value="{{ F.layout__grid }}" hint-placeholder-val="{{ true }}">${icon('list', 22)}</sc-if><sc-if value="{{ F.layout__list }}" hint-placeholder-val="{{ false }}">${icon('grid', 22)}</sc-if></button><button class="gbtn" onClick="{{ H.menuSort }}" aria-label="Sort">${icon('sort', 22)}</button><button class="gbtn" onClick="{{ H.menuMore }}" aria-label="More">${icon('more', 22, { sw: 2.6 })}</button></div>${S.glassBtn({ icon: 'plus', label: 'New', tint: true, size: 52, onClick: 'H.menuNew' })}</div></sc-if>`;
  A.h('selAll', { $call: 'selAll' });
  const phoneNew = `<sc-if value="{{ notSelecting }}" hint-placeholder-val="{{ true }}"><sc-if value="{{ notHome }}" hint-placeholder-val="{{ false }}"><div style="position:absolute;right:16px;bottom:100px;z-index:21">${S.glassBtn({ icon: 'plus', label: 'New', tint: true, size: 56, onClick: 'H.menuNew' })}</div></sc-if></sc-if>`;
  const selBar = `<sc-if value="{{ S.selecting }}" hint-placeholder-val="{{ false }}"><div style="position:absolute;left:${P ? 290 : 0}px;right:0;bottom:${P ? 26 : 104}px;display:flex;justify-content:center;z-index:25;pointer-events:none"><div class="glass anim-rise" role="toolbar" aria-label="Selection actions" style="height:56px;display:flex;align-items:center;gap:2px;padding:0 8px;pointer-events:auto">
<span class="num" style="font:600 14px Inter;padding:0 12px;white-space:nowrap">{{ selCount }} selected</span><span class="gsep"></span>
${[['share', 'Share', `href="${A.href('Share')}"`], ['move', 'Move', `onClick="{{ ${sheet('move')} }}"`], ['tag', 'Tags', `onClick="{{ ${sheet('tags')} }}"`], ['pin', 'Pin', `onClick="{{ ${A.h('batchPin', { $toast: 'Pinned', selecting: false, sel: [] })} }}"`], ['duplicate', 'Duplicate', `onClick="{{ ${A.h('batchDup', { $toast: 'Duplicated', selecting: false, sel: [] })} }}"`], ['trash', 'Move to Trash', `onClick="{{ ${A.h('batchTrash', { alert: 'trash' })} }}"`]].map(([ic, lb, at]) => at.startsWith('href') ? `<a class="gbtn" ${at} aria-label="${lb}" style="width:${P ? 52 : 44}px">${icon(ic, 21)}</a>` : `<button class="gbtn${ic === 'trash' ? ' danger' : ''}" ${at} aria-label="${lb}" style="width:${P ? 52 : 44}px${ic === 'trash' ? ';color:var(--danger)' : ''}">${icon(ic, 21)}</button>`).join('')}</div></div></sc-if>`;
  const phoneSelHead = `<sc-if value="{{ S.selecting }}" hint-placeholder-val="{{ false }}"><div style="position:absolute;right:16px;top:56px;z-index:30" class="glass anim-fade"><div style="height:44px;display:flex;align-items:center;padding:0 4px">${btn('All', { kind: 'plain', onClick: 'H.selAll' })}${btn('Done', { kind: 'plain', onClick: 'H.selDone', style: 'font-weight:700' })}</div></div></sc-if>`;

  // ---------- menus ----------
  const scrimClose = `<div style="position:absolute;inset:0;z-index:58" onClick="{{ H.closeAll }}"></div>`;
  const menuPos = P ? 'right:84px;top:88px' : 'right:16px;top:108px';
  const newItems = [
    { head: 'New' },
    { label: 'Quick note to Inbox', icon: 'inbox', onClick: A.h('qcNote', { menu: null, $toast: 'New note in Inbox: “2026-12-09 09.41”' }) },
    { label: 'Notebook', icon: 'notebook', onClick: sheet('paper') },
    { label: 'Markdown note', icon: 'note', href: A.href('Markdown') },
    { label: 'Whiteboard', icon: 'whiteboard', href: A.href('Whiteboard') },
    { label: 'Recording', icon: 'mic', href: A.href('Voice') },
    { label: 'Folder', icon: 'folderAdd', onClick: newFolder },
    { sep: true },
    { label: 'Scan document', icon: 'scan', href: A.href('Scan') },
    { label: 'PDF from Files…', icon: 'pdf', onClick: A.h('newPdf', { menu: null, pdfFile: 'Lecture 15 slides.pdf', pdfWhere: 'All notes', $call: 'pdfIncoming' }) },
    { label: 'Import PDF, ePub or files…', icon: 'download', href: A.href('Import') },
    { label: 'Deck of flashcards', icon: 'deck', href: A.href('Study') },
    { label: 'Planner…', icon: 'planner', onClick: sheet('planner') },
    { label: 'Checklist', icon: 'checklist', href: A.href('Markdown') },
    { label: 'Database view', icon: 'base', href: A.href('Knowledge') },
    { label: 'Web page…', icon: 'web', onClick: sheet('web') },
    { label: 'From a template…', icon: 'template', href: A.href('Extras') },
  ];
  A.h('menuNew', { menu: 'new' });
  const sortItems = [{ head: 'Sort by' }].concat(SORTS.map(([k, n]) => ({ label: n, check: A.is('sort', k), onClick: A.x({ sort: k, menu: null }) }))).concat([{ sep: true }, { label: 'Ascending', check: A.is('dir', 'asc'), onClick: A.x({ dir: 'asc', menu: null }) }, { label: 'Descending', check: A.is('dir', 'desc'), onClick: A.x({ dir: 'desc', menu: null }) }, { sep: true }, { label: 'Folders first', check: 'S.foldersFirst', onClick: A.h('ff', { $toggle: 'foldersFirst', menu: null }) }]);
  const moreItems = [
    { label: 'Select', icon: 'checkCircle', onClick: A.h('selStart', { selecting: true, sel: [], menu: null }) },
    { label: 'Grid', icon: 'grid', check: A.is('layout', 'grid'), onClick: A.x({ layout: 'grid', menu: null }) },
    { label: 'List', icon: 'list', check: A.is('layout', 'list'), onClick: A.x({ layout: 'list', menu: null }) },
    { sep: true },
    { label: P ? 'Quick switcher   ⌘K' : 'Quick switcher', icon: 'command', href: A.href('Search') },
    { label: 'Ask about your notes', icon: 'sparkle', href: A.href('AI') },
    { sep: true },
    { label: 'Import…', icon: 'download', href: A.href('Import') },
    { label: 'Export library as .zip…', icon: 'export', onClick: sheet('export') },
    { label: 'Storage…', icon: 'archive', onClick: sheet('storage') },
    { label: 'Update index', icon: 'sync', onClick: A.h('reindex', { menu: null, $call: 'reindex' }) },
    { sep: true },
    // Core encryption: a folder can be encrypted (and notes made in it later). Shown only inside a folder.
    ...C.folders.map((f) => ({ label: 'Encrypt this folder…', icon: 'encrypted', if: A.is('view', 'folder_' + f.id), onClick: A.x({ menu: null, alert: 'encFolder' }) })),
    { label: 'Prototype · no library password yet', icon: 'key', onClick: A.x({ menu: null, encSet: false, $toast: 'Prototype: no library password yet. Lock a notebook to see the one-time setup.' }) },
  ].concat(P ? [] : [{ sep: true }, { label: 'Open tabs', icon: 'tabs', onClick: A.h('tabsOpen', { sheet: 'tabs', menu: null, tabMenu: null }) }]);
  const menus = `<sc-if value="{{ anyMenu }}" hint-placeholder-val="{{ false }}">${scrimClose}</sc-if>
<sc-if value="{{ ${A.is('menu', 'new')} }}" hint-placeholder-val="{{ false }}">${S.menu({ items: newItems, style: P ? 'right:24px;top:90px;z-index:60' : 'right:16px;bottom:166px;z-index:60', origin: P ? 'top right' : 'bottom right' })}</sc-if>
<sc-if value="{{ ${A.is('menu', 'sort')} }}" hint-placeholder-val="{{ false }}">${S.menu({ items: sortItems, style: menuPos + ';z-index:60' })}</sc-if>
<sc-if value="{{ ${A.is('menu', 'more')} }}" hint-placeholder-val="{{ false }}">${S.menu({ items: moreItems, style: menuPos + ';z-index:60;min-width:290px' })}</sc-if>`;

  // context menu (tile)
  const areas = [...new Set(ALL.map((id) => C.doc(id).area))];
  const ctx = `<sc-if value="{{ ctxOn }}" hint-placeholder-val="{{ false }}"><div style="position:absolute;inset:0;z-index:58;background:var(--scrim);opacity:.5" class="anim-scrim" onClick="{{ H.closeAll }}"></div>
<div class="menu anim-pop" role="menu" style="{{ ctxStyle }}">
<div class="menu-head" style="display:flex;align-items:center;gap:8px;padding:10px 14px 8px;color:var(--label);font-size:14px"><b class="ellip" style="flex:1">{{ ctxTitle }}</b><span class="sec" style="font-weight:500">{{ ctxKind }}</span></div>
${areas.map((a) => `<sc-if value="{{ CTXA.${a} }}" hint-placeholder-val="{{ false }}"><a class="menu-item" href="${A.href(a)}"><span class="grow">Open</span><span class="mi-ic">${icon('expand', 20)}</span></a>${P ? `<a class="menu-item" href="${A.href(a)}"><span class="grow">Open in New Window</span><span class="mi-ic">${icon('window', 20)}</span></a>` : ''}</sc-if>`).join('')}
<sc-if value="{{ ctxIsPdf }}" hint-placeholder-val="{{ false }}"><button class="menu-item" onClick="{{ ${A.h('ctxOpenAs', { ctx: null, menu: 'openAs' })} }}"><span class="grow">Open as…</span><span class="sec" style="font-size:14px">{{ ctxAsLabel }}</span><span class="mi-ic">${icon('readMode', 20)}</span></button></sc-if>
<div class="menu-sep"></div>
<button class="menu-item" onClick="{{ H.ctxPin }}"><span class="grow">{{ ctxPinLabel }}</span><span class="mi-ic">${icon('pin', 20)}</span></button>
<button class="menu-item" onClick="{{ ${sheet('rename')} }}"><span class="grow">Rename…</span><span class="mi-ic">${icon('rename', 20)}</span></button>
<button class="menu-item" onClick="{{ ${sheet('move')} }}"><span class="grow">Move to…</span><span class="mi-ic">${icon('move', 20)}</span></button>
<button class="menu-item" onClick="{{ ${sheet('tags')} }}"><span class="grow">Tags…</span><span class="mi-ic">${icon('tag', 20)}</span></button>
<button class="menu-item" onClick="{{ ${looksNote} }}"><span class="grow">Color, symbol and cover…</span><span class="mi-ic">${icon('colorSymbol', 20)}</span></button>
<button class="menu-item" onClick="{{ ${A.h('ctxDup', { ctx: null, $call: 'dupToast' })} }}"><span class="grow">Duplicate</span><span class="mi-ic">${icon('duplicate', 20)}</span></button>
<div class="menu-sep"></div>
<button class="menu-item" onClick="{{ ${sheet('export')} }}"><span class="grow">Export…</span><span class="mi-ic">${icon('export', 20)}</span></button>
<a class="menu-item" href="${A.href('Share')}"><span class="grow">Share with people…</span><span class="mi-ic">${icon('personAdd', 20)}</span></a>
<button class="menu-item" onClick="{{ ${sheet('history')} }}"><span class="grow">Version history</span><span class="mi-ic">${icon('history', 20)}</span></button>
<button class="menu-item" onClick="{{ ${A.h('ctxLock', { $call: 'ctxLockGo' })} }}"><span class="grow">{{ ctxLockLabel }}</span><span class="mi-ic">${icon('lock', 20)}</span></button>
<div class="menu-sep"></div>
<button class="menu-item danger" onClick="{{ H.ctxTrash }}"><span class="grow">Move to Trash</span><span class="mi-ic">${icon('trash', 20)}</span></button>
</div></sc-if>`;
  A.h('ctxPin', { $call: 'ctxPin' }); A.h('ctxTrash', { $call: 'ctxTrash' });
  const asItem = (mode, label, sub) => `<button class="menu-item" role="menuitemradio" aria-checked="{{ AS.${mode} }}" onClick="{{ ${A.h('as_' + mode, { menu: null, $call: 'as_' + mode })} }}" style="height:auto;min-height:58px;padding-top:9px;padding-bottom:9px"><span class="mi-check"><sc-if value="{{ AS.${mode} }}" hint-placeholder-val="{{ false }}">${icon('check', 16, { sw: 2.2 })}</sc-if></span><span class="grow" style="display:flex;flex-direction:column;gap:2px"><span>${label}</span><span class="sec" style="font:400 12.5px/16px Inter;white-space:normal">${sub}</span></span></button>`;
  const openAs = `<sc-if value="{{ ${A.is('menu', 'openAs')} }}" hint-placeholder-val="{{ false }}"><div class="menu anim-pop" role="menu" style="{{ openAsStyle }}"><div class="menu-head">Open “{{ ctxTitle }}” as</div>${asItem('read', PDF.MODES.read.title, PDF.MODES.read.line)}${asItem('write', 'Notebook', PDF.MODES.write.line)}<div class="menu-sep"></div><div class="sec" style="font:400 12px/16px Inter;padding:8px 14px 10px">Your ink and highlights stay with the PDF.</div></div></sc-if>`;
  const pdfUi = `<sc-if value="{{ ${A.is('sheet', 'pdfChoice')} }}" hint-placeholder-val="{{ false }}">${PDF.sheet(A)}</sc-if>${P ? PDF.dropOverlay(A, 'left:300px;top:70px;right:20px;bottom:20px') : ''}`;

  // drag ghost and drop highlight
  const drag = `<sc-if value="{{ dragOn }}" hint-placeholder-val="{{ false }}"><sc-if value="{{ dropOn }}" hint-placeholder-val="{{ false }}"><div style="{{ dropStyle }}"></div></sc-if>
<div style="{{ dragStyle }}"><div style="width:96px;height:120px;border-radius:9px;background:var(--card);box-shadow:0 0 0 .5px var(--sep-strong),0 22px 40px -12px rgba(10,14,30,.45);padding:10px;transform:rotate(-4deg)"><div style="font:600 11px/14px Inter">{{ dragTitle }}</div><div class="sec" style="font:500 10px Inter;margin-top:3px">{{ dragKind }}</div></div>
<sc-if value="{{ dropOn }}" hint-placeholder-val="{{ false }}"><span class="badge anim-pop" style="position:absolute;right:-6px;top:-8px">+1</span></sc-if></div></sc-if>`;

  // ---------- sheets ----------
  const sh = (o) => S.sheet(Object.assign({ device, onDismiss: 'H.closeAll', width: 600 }, o));
  const field = (lb, inner) => `<div class="field" style="margin-top:14px"><label>${lb}</label>${inner}</div>`;
  const segOf = (key, items, small) => S.segmented(items.map(([v, l]) => ({ label: l, on: A.on(key, v), onClick: A.x({ [key]: v }) })), { small });
  const paperPrev = (k, lb) => `<button class="pl-paper ${'{{ ' + A.on('paper', k) + ' }}'}" onClick="{{ ${A.x({ paper: k })} }}" aria-label="${lb} paper"><span class="page paper-${k}" style="--gap:${k === 'lined' ? 12 : 10}px;--top:6px"></span><span>${lb}</span></button>`;
  const paperSheet = sh({ title: 'New notebook', leading: { label: 'Cancel', onClick: 'H.closeAll' }, trailing: { label: 'Create', bold: true, href: A.href('Notebook') }, height: P ? 690 : undefined, detent: 'large',
    body: `${field('Name', '<input class="input" value="Untitled notebook" aria-label="Notebook name">')}
${L.label('Paper', { pad: '18px 4px 8px' })}<div style="display:grid;grid-template-columns:repeat(4,1fr);gap:10px">${[['blank', 'Blank'], ['lined', 'Lined'], ['dotted', 'Dotted'], ['grid', 'Grid']].map(([k, l]) => paperPrev(k, l)).join('')}</div>
${L.label('Paper color', { pad: '18px 4px 8px' })}<div style="display:flex;gap:12px">${[['white', 'White', '#FFFFFF'], ['cream', 'Cream', '#FBF7EE'], ['gray', 'Gray', '#E9EAEE'], ['dark', 'Dark', '#15171D']].map(([k, l, c]) => `<button class="pl-pcol {{ ${A.on('pcolor', k)} }}" onClick="{{ ${A.x({ pcolor: k })} }}" aria-label="${l}"><i style="background:${c}"></i><span>${l}</span></button>`).join('')}</div>
${L.label('Size and orientation', { pad: '18px 4px 8px' })}${segOf('psize', [['a4', 'A4'], ['letter', 'Letter'], ['a5', 'A5'], ['endless', 'Endless']])}<div style="height:8px"></div>${segOf('orient', [['portrait', 'Portrait'], ['landscape', 'Landscape']])}
${L.label('Pages flow', { pad: '18px 4px 8px' })}${segOf('flow', [['v', 'Top to bottom'], ['h', 'Side by side']])}
<div class="list" style="margin-top:18px">${S.listRow({ title: 'Cover', value: 'First page', chevron: true, onClick: looksNote })}${S.listRow({ title: 'Folder', value: 'Physics 201', chevron: true, onClick: sheet('move') })}${S.listRow({ title: 'Use for new pages', toggle: 'S.useDefault', onToggle: A.h('tUseDef', { $toggle: 'useDefault' }) })}</div>` });
  // Colour swatches and the symbol picker, shared by New folder and Color and symbol.
  const swatches = `<div class="pl-swatches">${COLORS10.map((c, i) => `<button class="swatch {{ ${A.on('fc', c)} }}" style="--sw:${c}" onClick="{{ ${A.x({ fc: c })} }}" aria-label="Color ${i + 1}"><i style="background:${c}"></i></button>`).join('')}</div>`;
  const symPicker = `<div class="pl-symgrid" role="radiogroup" aria-label="Symbol"><button class="pl-sym {{ ${A.on('fsym', '')} }}" onClick="{{ ${A.x({ fsym: '' })} }}" role="radio" aria-label="No symbol">${icon('folder', 21)}</button>${SYMBOLS.map(([k, n]) => `<button class="pl-sym {{ ${A.on('fsym', k)} }}" onClick="{{ ${A.x({ fsym: k })} }}" role="radio" aria-label="${n}">${symSvg(k, 21)}</button>`).join('')}</div>`;
  // Large live preview: the folder in the chosen colour with the chosen symbol on it.
  const preview = (name, where) => `<div class="pl-fprev"><svg viewBox="0 0 120 90" width="${P ? 128 : 112}" height="${P ? 96 : 84}" aria-hidden="true" style="{{ pvStyle }}"><path d="M4 14a6 6 0 0 1 6-6h30l9 9h61a6 6 0 0 1 6 6v57a6 6 0 0 1-6 6H10a6 6 0 0 1-6-6z" fill="currentColor"/><path d="M4 30a6 6 0 0 1 6-6h100a6 6 0 0 1 6 6v50a6 6 0 0 1-6 6H10a6 6 0 0 1-6-6z" fill="currentColor" style="filter:brightness(1.08)"/><g transform="translate(42 34) scale(1.5)"><path sc-camel-d="{{ pvSym }}" fill="none" stroke="rgba(255,255,255,.96)" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/></g></svg>
<b class="ellip">${name}</b><span class="sec t-footnote">${where}</span></div>`;
  A.h('mkFolder', { $call: 'mkFolder' });
  const folderSheet = sh({ title: 'New folder', leading: { label: 'Cancel', onClick: 'H.closeAll' }, trailing: { label: 'Create', bold: true, onClick: 'H.mkFolder', disabled: 'fnBad' }, detent: 'large', height: P ? 640 : undefined,
    body: `${preview('{{ fnameShow }}', 'In All notes')}
${field('Name', '<input class="input" value="{{ S.fname }}" onInput="{{ H.fnameIn }}" aria-label="Folder name" placeholder="Folder name">')}
<sc-if value="{{ hintOn }}" hint-placeholder-val="{{ false }}"><div class="pl-fhint anim-fade {{ hintCls }}" role="status">{{ hintText }}</div></sc-if>
${L.label('Color', { pad: '18px 4px 8px' })}${swatches}
${L.label('Symbol', { pad: '18px 4px 8px' })}${symPicker}` });
  const moveSheet = (title) => sh({ title, leading: { label: 'Cancel', onClick: 'H.closeAll' }, trailing: { label: 'Move', bold: true, onClick: A.h('doMove', { $call: 'doMove' }) }, detent: 'large', height: P ? 640 : undefined,
    body: `<div class="search" style="margin:6px 0 14px">${icon('search', 18)}<input placeholder="Search folders" aria-label="Search folders"></div>
<div class="list">${S.listRow({ icon: 'notes', iconBg: '#1F5EFF', title: 'All notes', onClick: A.x({ moveTo: 'All notes' }), right: `<sc-if value="{{ ${A.is('moveTo', 'All notes')} }}" hint-placeholder-val="{{ false }}">${icon('check', 18, { color: 'var(--tint-text)', sw: 2.4 })}</sc-if>` })}
${C.folders.map((f) => S.listRow({ lead: L.folderDot(f.color, 22), title: f.name, sub: f.sub ? f.sub.map((s) => s.name).join(', ') : `${f.count} items`, onClick: A.x({ moveTo: f.name }), right: `<sc-if value="{{ ${A.is('moveTo', f.name)} }}" hint-placeholder-val="{{ false }}">${icon('check', 18, { color: 'var(--tint-text)', sw: 2.4 })}</sc-if>` })).join('')}
${(C.folder('physics').sub).map((s) => S.listRow({ lead: `<span style="width:22px"></span>${L.folderDot('#E8772E', 18)}`, title: s.name, sub: 'in Physics 201', onClick: A.x({ moveTo: s.name }), right: `<sc-if value="{{ ${A.is('moveTo', s.name)} }}" hint-placeholder-val="{{ false }}">${icon('check', 18, { color: 'var(--tint-text)', sw: 2.4 })}</sc-if>` })).join('')}</div>
<button class="btn btn-plain" style="margin-top:10px" onClick="{{ ${newFolder} }}">${icon('folderAdd', 18)}New folder</button>` });
  const renameAlert = `<div class="scrim anim-scrim" onClick="{{ H.closeAll }}"></div><div class="alert anim-alert" role="alertdialog" aria-label="Rename"><div class="alert-title">Rename</div><div class="alert-msg">Links to it update everywhere.</div><input class="input" style="margin-top:14px;height:40px;font-size:15px" value="{{ ctxTitle }}" onInput="{{ H.typed }}" aria-label="New name"><div class="alert-actions">${btn('Cancel', { onClick: 'H.closeAll' })}${btn('Save', { kind: 'filled', onClick: A.h('saveRename', { $call: 'saveRename' }) })}</div></div>`;
  A.h('typed', { $call: 'noop' });
  const tagsSheet = sh({ title: 'Tags', leading: { label: 'Cancel', onClick: 'H.closeAll' }, trailing: { label: 'Done', bold: true, onClick: A.h('tagsDone', { sheet: null, $toast: 'Tags saved' }) }, detent: 'medium',
    body: `<div class="sec t-footnote" style="padding:8px 4px 12px">Tags are written into the note as #tags, so other apps see them too.</div>
<div class="pl-chips">${C.tags.map((t) => chip(t.name, { on: A.on('tg_' + t.name.slice(1), true), onClick: A.h('tg_' + t.name.slice(1), { $toggle: 'tg_' + t.name.slice(1) }) })).join('')}</div>
<div class="search" style="margin-top:16px">${icon('tag', 18)}<input placeholder="New tag" aria-label="New tag"></div>` });
  A.h('looksDone', { $call: 'looksDone' });
  const looksFolderSheet = sh({ title: 'Color and symbol', leading: { label: 'Cancel', onClick: 'H.closeAll' }, trailing: { label: 'Done', bold: true, onClick: 'H.looksDone' }, detent: 'large', height: P ? 520 : undefined,
    body: `${preview('{{ looksName }}', 'In All notes')}
${L.label('Color', { pad: '10px 4px 8px' })}${swatches}
${L.label('Symbol', { pad: '18px 4px 8px' })}${symPicker}` });
  const looksSheet = sh({ title: 'Color, symbol and cover', leading: { label: 'Cancel', onClick: 'H.closeAll' }, trailing: { label: 'Done', bold: true, onClick: 'H.looksDone' }, detent: 'large', height: P ? 660 : undefined,
    body: `${L.label('Color', { pad: '10px 4px 8px' })}${swatches}
${L.label('Symbol', { pad: '18px 4px 8px' })}${symPicker}
${L.label('Notebook cover', { pad: '18px 4px 8px' })}<div style="display:grid;grid-template-columns:repeat(${P ? 6 : 4},1fr);gap:10px"><button class="pl-cov {{ ${A.on('cover', 'first')} }}" onClick="{{ ${A.x({ cover: 'first' })} }}"><i class="page paper-lined" style="--gap:6px"></i><span>First page</span></button>${COVERS.map(([n, bg], i) => `<button class="pl-cov {{ ${A.on('cover', i)} }}" onClick="{{ ${A.x({ cover: i })} }}"><i style="background:${bg}"></i><span>${n}</span></button>`).join('')}<button class="pl-cov"><i style="display:flex;align-items:center;justify-content:center;background:var(--fill)">${icon('image', 22)}</i><span>Picture…</span></button></div>` });
  const exportSheet = sh({ title: 'Export', leading: { label: 'Cancel', onClick: 'H.closeAll' }, trailing: { label: 'Export', bold: true, onClick: A.h('doExport', { $call: 'doExport' }) }, detent: 'large', height: P ? 650 : undefined,
    body: `<div class="sec t-footnote" style="padding:8px 4px 10px">{{ exportWhat }}</div>
<div style="display:grid;grid-template-columns:repeat(${P ? 3 : 2},1fr);gap:10px">${[['pdf', 'PDF', 'pdf', 'Pages with ink and highlights'], ['png', 'Image', 'image', 'One PNG per page'], ['md', 'Markdown', 'note', 'Text and recognized handwriting'], ['ink', '.ink', 'notebook', 'Inkstead file, keeps every stroke'], ['zip', 'Archive', 'archive', 'A .zip with folders and files'], ['age', 'Encrypted', 'encrypted', '.zip.age with a passphrase']].map(([k, n, ic, sub]) => `<button class="pl-choice {{ ${A.on('fmt', k)} }}" style="padding:14px;flex-direction:column;align-items:flex-start;gap:8px" onClick="{{ ${A.x({ fmt: k })} }}">${icon(ic, 22)}<b style="font:600 15px Inter">${n}</b><span class="sec" style="font:500 12px/16px Inter">${sub}</span></button>`).join('')}</div>
<div class="list" style="margin-top:16px">${S.listRow({ title: 'Pages', value: 'All 12', chevron: true })}${S.listRow({ title: 'Include highlights and margins', toggle: 'S.exHl', onToggle: A.h('tExHl', { $toggle: 'exHl' }) })}${S.listRow({ title: 'Add a text layer from handwriting', toggle: 'S.exText', onToggle: A.h('tExText', { $toggle: 'exText' }) })}</div>
<sc-if value="{{ ${A.is('fmt', 'age')} }}" hint-placeholder-val="{{ false }}">${field('Passphrase', '<input class="input" type="password" value="harbor-velvet" aria-label="Passphrase">')}<div class="list-foot">Without it, nobody can open the archive. Not even us.</div></sc-if>` });
  const histSheet = sh({ title: 'Version history', leading: { label: 'Close', onClick: 'H.closeAll' }, trailing: { label: 'Restore', bold: true, onClick: A.h('restoreV', { alert: 'restore' }) }, detent: 'large', height: P ? 640 : undefined, width: P ? 760 : undefined,
    body: `<div style="display:flex;gap:16px;${P ? '' : 'flex-direction:column'}"><div style="flex:1;min-width:0">${L.label('Today', { pad: '6px 4px 6px' })}<div class="list">${[['v1', '9:41', 'Edited', 'This iPad · page 3'], ['v2', '9:12', 'Another device', "Sam's iPhone · page 3"], ['v3', '8:55', 'Before a large change', 'Lasso moved 14 strokes']].map(([k, t, r, s]) => S.listRow({ title: r, sub: s, value: t, onClick: A.x({ ver: k }), right: `<sc-if value="{{ ${A.is('ver', k)} }}" hint-placeholder-val="{{ false }}">${icon('checkCircle', 18, { color: 'var(--tint-text)' })}</sc-if>` })).join('')}</div>
${L.label('Earlier', { pad: '14px 4px 6px' })}<div class="list">${[['v4', 'Mon', 'Named: “Before exam review”', 'Page 1–12'], ['v5', '1 Dec', 'First version', 'This iPad']].map(([k, t, r, s]) => S.listRow({ title: r, sub: s, value: t, onClick: A.x({ ver: k }), right: `<sc-if value="{{ ${A.is('ver', k)} }}" hint-placeholder-val="{{ false }}">${icon('checkCircle', 18, { color: 'var(--tint-text)' })}</sc-if>` })).join('')}</div></div>
<div style="width:${P ? 250 : 'auto'}px;flex-shrink:0"><div class="page paper-lined card-shadow" style="position:relative;height:${P ? 320 : 200}px;border-radius:14px;overflow:hidden;--gap:16px;--top:12px">${Th.journalPage(P ? 250 : 370, P ? 320 : 200)}</div><div class="sec t-footnote" style="margin-top:8px;text-align:center">Page 3 · {{ verLabel }}</div>
<div style="display:flex;flex-direction:column;gap:8px;margin-top:12px">${btn('Name this version', { s: true, icon: 'rename', onClick: A.h('nameV', { $toast: 'Version named' }) })}${btn('Copy as a new notebook', { s: true, icon: 'duplicate', onClick: A.h('copyV', { sheet: null, $toast: 'Copied as “Lecture 14 (9:12)”' }) })}</div></div></div>` });
  const plannerSheet = sh({ title: 'New planner', leading: { label: 'Cancel', onClick: 'H.closeAll' }, trailing: { label: 'Create', bold: true, href: A.href('Notebook') }, detent: 'large', height: P ? 700 : undefined,
    body: `${field('Name', '<input class="input" value="Planner 2027" aria-label="Planner name">')}
<div class="list" style="margin-top:16px">${S.listRow({ title: 'Starts in', value: 'January 2027', chevron: true })}${S.listRow({ title: 'Weeks start on', value: 'Monday', chevron: true })}${S.listRow({ title: 'Language', value: 'English', chevron: true })}${S.listRow({ title: 'Hijri dates', toggle: 'S.hijri', onToggle: A.h('tHijri', { $toggle: 'hijri' }) })}${S.listRow({ title: 'Show appointments', sub: 'From calendar.txt and dated tasks', toggle: 'S.appts', onToggle: A.h('tAppts', { $toggle: 'appts' }) })}</div>
${L.label('Length', { pad: '18px 4px 8px' })}${segOf('plen', [[3, '3 months'], [6, '6'], [12, '12'], [18, '18']])}
${L.label('Pages', { pad: '18px 4px 8px' })}<div class="pl-chips">${[['pY', 'Year overview'], ['pM', 'Months'], ['pW', 'Weeks'], ['pD', 'Days']].map(([k, l]) => chip(l, { on: A.on(k, true), onClick: A.h('t' + k, { $toggle: k }) })).join('')}</div>
${L.label('Week layout and style', { pad: '18px 4px 8px' })}${segOf('playout', [['cols', 'Columns'], ['rows', 'Rows']])}<div style="height:8px"></div>${segOf('pstyle', [['light', 'Light'], ['calm', 'Calm'], ['colorful', 'Colorful']])}<div style="height:8px"></div>${segOf('psize', [['a4', 'A4'], ['a5', 'A5'], ['letter', 'Letter']])}` });
  const webSheet = sh({ title: 'Save a web page', leading: { label: 'Cancel', onClick: 'H.closeAll' }, trailing: { label: 'Save', bold: true, onClick: A.h('saveWeb', { sheet: null, $toast: 'Saved “Carnot cycle — Wikipedia”' }) }, detent: 'medium',
    body: `${field('Address', '<input class="input" value="https://en.wikipedia.org/wiki/Carnot_cycle" aria-label="Web address">')}
${L.label('Save as', { pad: '16px 4px 8px' })}${segOf('webAs', [['md', 'Markdown note'], ['pdf', 'PDF'], ['both', 'Both']])}
<div class="list" style="margin-top:14px">${S.listRow({ title: 'Download pictures', sub: 'Keeps the page readable offline', toggle: 'S.webPics', onToggle: A.h('tWebPics', { $toggle: 'webPics' }) })}${S.listRow({ title: 'Folder', value: 'Thesis', chevron: true })}</div>
<div class="list-foot">Offline? The link waits in a queue and is saved when you are back online. “Refresh from the web” later keeps your own edits.</div>` });
  const storageSheet = sh({ title: 'Storage', leading: { label: 'Close', onClick: 'H.closeAll' }, detent: 'large', height: P ? 600 : undefined,
    body: `<div class="pl-card" style="padding:18px"><div style="display:flex;justify-content:space-between;font:600 15px Inter"><span>Library</span><span class="num">1.42 GB</span></div><div class="pl-bar" style="margin-top:12px;height:10px;display:flex"><i style="width:28%;background:#E8772E"></i><i style="width:9%;background:#2F6FDB;border-radius:0"></i><i style="width:6%;background:#7E9C7A;border-radius:0"></i></div><div style="display:flex;gap:14px;margin-top:10px" class="sec t-footnote"><span><span class="dot" style="background:#E8772E"></span> Notebooks 980 MB</span><span><span class="dot" style="background:#2F6FDB"></span> PDFs and books 310 MB</span><span><span class="dot" style="background:#7E9C7A"></span> Audio 130 MB</span></div><div class="sec t-footnote" style="margin-top:10px">61.2 GB available on this iPad</div></div>
<div class="list" style="margin-top:16px">${S.listRow({ title: 'Inkstead cache', sub: 'Thumbnails and search index, rebuilt when needed', value: '212 MB' })}${S.listRow({ title: 'Clear cache', tint: true, onClick: A.h('clearCache', { sheet: null, $toast: 'Cache cleared · 212 MB freed' }) })}</div>
${L.label('Largest items', { pad: '18px 4px 8px' })}<div class="list">${['labmeeting', 'studio', 'labbook', 'morning'].map((id) => { const d = C.doc(id); return S.listRow({ title: d.short || d.title, sub: L.kindName[d.kind], value: d.size, right: `<button class="btn btn-s btn-danger" style="margin-left:8px" onClick="{{ ${A.h('trashBig_' + id, { $toast: `“${d.short || d.title}” moved to Trash` })} }}">Trash</button>` }); }).join('')}</div>` });
  const sheets = `<sc-if value="{{ ${A.is('sheet', 'paper')} }}" hint-placeholder-val="{{ false }}">${paperSheet}</sc-if>
<sc-if value="{{ ${A.is('sheet', 'newFolder')} }}" hint-placeholder-val="{{ false }}">${folderSheet}</sc-if>
<sc-if value="{{ ${A.is('sheet', 'move')} }}" hint-placeholder-val="{{ false }}">${moveSheet('Move')}</sc-if>
<sc-if value="{{ ${A.is('sheet', 'moveHere')} }}" hint-placeholder-val="{{ false }}">${moveSheet('Move here from…')}</sc-if>
<sc-if value="{{ ${A.is('sheet', 'rename')} }}" hint-placeholder-val="{{ false }}">${renameAlert}</sc-if>
<sc-if value="{{ ${A.is('sheet', 'tags')} }}" hint-placeholder-val="{{ false }}">${tagsSheet}</sc-if>
<sc-if value="{{ looksNoteOn }}" hint-placeholder-val="{{ false }}">${looksSheet}</sc-if>
<sc-if value="{{ looksFolder }}" hint-placeholder-val="{{ false }}">${looksFolderSheet}</sc-if>
<sc-if value="{{ ${A.is('sheet', 'export')} }}" hint-placeholder-val="{{ false }}">${exportSheet}</sc-if>
<sc-if value="{{ ${A.is('sheet', 'history')} }}" hint-placeholder-val="{{ false }}">${histSheet}</sc-if>
<sc-if value="{{ ${A.is('sheet', 'planner')} }}" hint-placeholder-val="{{ false }}">${plannerSheet}</sc-if>
<sc-if value="{{ ${A.is('sheet', 'web')} }}" hint-placeholder-val="{{ false }}">${webSheet}</sc-if>
<sc-if value="{{ ${A.is('sheet', 'storage')} }}" hint-placeholder-val="{{ false }}">${storageSheet}</sc-if>
<sc-if value="{{ ${A.is('alert', 'trash')} }}" hint-placeholder-val="{{ false }}">${S.alert({ title: 'Move {{ selCount }} items to Trash?', message: 'They stay in Trash for 30 days, then they are deleted for good.', actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Move to Trash', kind: 'danger', onClick: A.h('batchTrashOk', { alert: null, selecting: false, sel: [], $toast: 'Moved to Trash' }) }] })}</sc-if>
<sc-if value="{{ ${A.is('alert', 'lock')} }}" hint-placeholder-val="{{ false }}">${S.alert({ title: 'Lock this notebook?', message: 'It is encrypted with your library password and asks for Face ID, Touch ID or the device passcode each time it opens. There is no separate password per notebook.', actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Lock', kind: 'filled', onClick: A.h('lockOk', { $call: 'lockOkGo' }) }] })}</sc-if>
<sc-if value="{{ ${A.is('alert', 'encFolder')} }}" hint-placeholder-val="{{ false }}">${S.alert({ title: 'Encrypt this folder?', message: 'Every note in it, and every note you add to it later, is encrypted with your library password. Search, Spotlight and the AI skip them.', actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Encrypt', kind: 'filled', onClick: A.x({ alert: null, $toast: 'Folder encrypted. New notes in it are encrypted too' }) }] })}</sc-if>
<sc-if value="{{ ${A.is('alert', 'enc')} }}" hint-placeholder-val="{{ false }}">${S.alert({ title: 'Encrypt this note?', message: 'It is encrypted with your library password and opens while encrypted notes are unlocked. Search, Spotlight and the AI skip it.', actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Encrypt', kind: 'filled', onClick: A.h('lockOk', { $call: 'lockOkGo' }) }] })}</sc-if>
<sc-if value="{{ ${A.is('alert', 'rmlock')} }}" hint-placeholder-val="{{ false }}">${S.alert({ title: 'Remove the lock?', message: 'Face ID first. Then the notebook is plain files again, no longer encrypted, and opens without asking.', actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Remove lock', kind: 'danger', onClick: A.h('rmLock', { $call: 'rmLockGo' }) }] })}</sc-if>
<sc-if value="{{ ${A.is('sheet', 'tabs')} }}" hint-placeholder-val="{{ false }}">${WS.tabs(A)}</sc-if>
<sc-if value="{{ ${A.is('sheet', 'encSetup')} }}" hint-placeholder-val="{{ false }}">${V.setupSheet(A)}</sc-if>
<sc-if value="{{ ${A.is('alert', 'restore')} }}" hint-placeholder-val="{{ false }}">${S.alert({ title: 'Restore this version?', message: 'Page 3 goes back to {{ verLabel }}. The current page stays in the history, and the change syncs like any edit.', actions: [{ label: 'Cancel', onClick: A.x({ alert: null }) }, { label: 'Restore', kind: 'filled', onClick: A.h('restoreOk', { alert: null, sheet: null, $toast: 'Page 3 restored' }) }] })}</sc-if>`;

  const body = P
    ? L.ipadFrame(A, { active: '{{ sbActive }}', handlers: { all: open('all'), recent: open('recent'), pinned: open('pinned'), 'folder:physics': open('folder_physics'), 'folder:thesis': open('folder_thesis'), 'folder:journal': open('folder_journal'), 'folder:studio': open('folder_studio'), 'folder:recipes': open('folder_recipes') }, raw: `<main class="pl-scroll {{ selCls }}" style="position:absolute;left:290px;top:0;width:890px;bottom:0;padding:86px 24px 120px 14px">${views}</main>`,
      toolbar: ipadTools + `<sc-if value="{{ notSelecting }}" hint-placeholder-val="{{ true }}">${S.searchPill({ href: A.href('Search'), left: 530 })}</sc-if>` + selBar, overlay: menus + ctx + openAs + drag + sheets + pdfUi })
    : L.phoneFrame(A, { body: `<div class="{{ selCls }}" style="position:absolute;inset:0">${views}</div>${phoneSelHead}${phoneNew}${selBar}`, tab: 'notes', tabHandlers: { notes: A.h('tabNotes', { view: 'home', stack: [], selecting: false }) }, overlay: menus + ctx + openAs + drag + sheets + pdfUi });

  // the sidebar active row follows the view (rows are kit markup, so highlight by swapping the class hole)
  let bodyFixed = P ? body.replace(/class="sb-row( on)?" onClick="\{\{ (H\.[^ ]+) \}\}" aria-label="([^"]+?)(, selected)?"/g, (m, on, h, lab) => `class="sb-row {{ SB.${h.slice(2)} }}" onClick="{{ ${h} }}" aria-label="${lab}"`) : body;
  if (P) {
    C.folders.forEach((f) => {
      const was = `<span class="sb-ic">${L.folderDot(f.color, 20)}</span>`;
      if (bodyFixed.split(was).length !== 2) throw new Error('sidebar glyph not found once for ' + f.id);
      bodyFixed = bodyFixed.replace(was, `<span class="sb-ic">${liveGlyph(f.id, 20)}</span>`);
    });
    const top = '<div style="margin-top:4px">', foot = '<div class="sb-foot">';
    if (bodyFixed.split(top).length !== 2 || bodyFixed.split(foot).length !== 2) throw new Error('sidebar structure changed');
    bodyFixed = bodyFixed.replace(top, '<div class="pl-scroll pl-sbscroll">' + top).replace(foot, '</div>' + foot);
    const openNew = open('examprep');
    const rec = /(<button class="sb-row [^"]*" onClick="\{\{ [^ ]+ \}\}" aria-label="Recipes[^"]*"[^>]*>[\s\S]*?<\/button>)/;
    if (!rec.test(bodyFixed)) throw new Error('sidebar Recipes row not found');
    bodyFixed = bodyFixed.replace(rec, `$1<sc-if value="{{ S.made }}" hint-placeholder-val="{{ false }}"><button class="sb-row anim-rise {{ SB.${openNew.slice(2)} }}" onClick="{{ ${openNew} }}" aria-label="{{ newName }}, 0" style="height:38px"><span class="sb-ic">${liveGlyph('new', 20)}</span><span class="sb-label">{{ newName }}</span><span class="sb-count">0</span></button></sc-if>`);
  }
  const SBMAP = {}; if (P) { [['all', 'all'], ['recent', 'recent'], ['pinned', 'pinned'], ['examprep', 'examprep'], ...C.folders.map((f) => ['folder_' + f.id, 'folder_' + f.id])].forEach(([v]) => { const h = open(v).slice(2); SBMAP[h] = v; }); }

  const more = `
  flipLayout() { this.setState({ layout: this.state.layout === 'grid' ? 'list' : 'grid' }); }
  nameCheck(raw) {
    const nm = (raw || '').trim(), low = nm.toLowerCase();
    if (!nm) return { bad: true, text: '', cls: '' };
    const top = ${JSON.stringify(TOP_NAMES)}.find((n) => n.toLowerCase() === low);
    if (top) return { bad: true, text: 'There is already a folder called “' + top + '” in All notes. Choose another name.', cls: 'bad' };
    const sub = ${JSON.stringify(SUB_NAMES)}.find((x) => x[0].toLowerCase() === low);
    if (sub) return { bad: false, text: 'A folder with the same name exists in ' + sub[1] + '. Names only need to be different inside one folder.', cls: '' };
    return { bad: false, text: '', cls: '' };
  }
  mkFolder() {
    const s = this.state; if (this.nameCheck(s.fname).bad) return;
    const nm = s.fname.trim(); const fl = Object.assign({}, s.fl, { new: { c: s.fc, s: s.fsym } });
    this.setState(Object.assign({ fl, made: true, newName: nm, sheet: null, view: 'examprep', kind: 'all', toast: 'Folder “' + nm + '” created' }, ${P ? '{}' : "{ stack: ['home'] }"}));
    clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600);
  }
  loadLooks() { const f = (this.state.fl || {})[this.state.looksFor]; if (f) this.setState({ fc: f.c, fsym: f.s }); }
  looksDone() {
    const s = this.state, id = s.looksFor;
    if (!id) { this.setState({ sheet: null, toast: 'Look updated' }); }
    else { const fl = Object.assign({}, s.fl, { [id]: { c: s.fc, s: s.fsym } }); this.setState({ fl, sheet: null, toast: '“' + (FOLDER_NAMES[id] || s.newName) + '” updated' }); }
    clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600);
  }
  noop() {}
  selAll() { this.setState({ sel: ${JSON.stringify(ALL)} }); }
  reindex() { this.setState({ indexing: true, idxN: 12 }); this.play([[500, { idxN: 23 }], [1000, { idxN: 31 }], [1500, { idxN: 40 }], [2000, { idxN: 48 }], [2500, { indexing: false, toast: 'Index is up to date' }]]); clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 5200); }
  docTitle(id) { const d = DOCMETA[id]; return d ? d.title : ''; }
  ctxPin() { const id = this.state.ctx; const p = Object.assign({}, this.state.pins); p[id] = !this.isPinned(id); this.setState({ pins: p, ctx: null, toast: (p[id] ? 'Pinned “' : 'Unpinned “') + this.docTitle(id) + '”' }); clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
  isPinned(id) { const p = this.state.pins || {}; return id in p ? p[id] : !!(DOCMETA[id] && DOCMETA[id].pinned); }
  ctxTrash() { const id = this.state.ctx; const g = Object.assign({}, this.state.gone); g[id] = true; this.setState({ gone: g, ctx: null, toast: '“' + this.docTitle(id) + '” moved to Trash' }); clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
  dupToast() { this.setState({ toast: 'Duplicated as “' + this.docTitle(this.state.lastCtx) + ' copy”' }); clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
  saveRename() { this.setState({ sheet: null, toast: 'Renamed to “' + (this._typed || this.docTitle(this.state.lastCtx)) + '”' }); clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
  doMove() { const n = (this.state.sel || []).length; const what = n ? n + ' items' : '“' + this.docTitle(this.state.lastCtx) + '”'; this.setState({ sheet: null, selecting: false, sel: [], toast: 'Moved ' + what + ' to ' + (this.state.moveTo || 'Thesis') }); clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
  doExport() { const f = { pdf: 'PDF', png: 'images', md: 'Markdown', ink: '.ink', zip: '.zip', age: 'encrypted .zip.age' }[this.state.fmt]; this.setState({ sheet: null, toast: 'Exported as ' + f }); clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
  rootPt(e) { const root = e.currentTarget.closest('.lm'); const r = root.getBoundingClientRect(); const k = r.width / ${W}; return [(e.clientX - r.left) / k, (e.clientY - r.top) / k]; }
  openCtx(id, e) { const [x, y] = this.rootPt(e); this.setState({ ctx: id, lastCtx: id, ctxX: x, ctxY: y, menu: null }); }
  lp(id) {
    return {
      down: (e) => { if (this.state.selecting) return; this._lpFired = false; this._lpId = id; this._lpStart = this.rootPt(e); this._lpEl = e.currentTarget; const ev = { currentTarget: e.currentTarget, clientX: e.clientX, clientY: e.clientY };
        clearTimeout(this._lpT); this._lpT = setTimeout(() => { this._lpFired = true; this.openCtx(id, ev); }, 480); try { e.currentTarget.setPointerCapture(e.pointerId); } catch (x) {} },
      ctx: (e) => { if (e.preventDefault) e.preventDefault(); if (e.stopPropagation) e.stopPropagation(); this._lpFired = true; this.openCtx(id, e); },
      sel: (e) => { const s = (this.state.sel || []).slice(); const i = s.indexOf(id); if (i >= 0) s.splice(i, 1); else s.push(id); this.setState({ sel: s }); },
    };
  }
  lpMove(e) {
    if (!this._lpId || !this._lpStart) return; const [x, y] = this.rootPt(e); const dx = x - this._lpStart[0], dy = y - this._lpStart[1];
    if (!this._lpFired && Math.hypot(dx, dy) > 8) { clearTimeout(this._lpT); this._lpId = null; return; }
    if (this._lpFired && (this.state.drag || Math.hypot(dx, dy) > 10)) {
      let drop = null, dropRect = null; const el = document.elementFromPoint(e.clientX, e.clientY); const row = el && el.closest && el.closest('.sb-row');
      if (row && /^(Physics 201|Thesis|Journal|Studio sketches|Recipes)/.test(row.getAttribute('aria-label') || '')) { const root = this._lpEl.closest('.lm').getBoundingClientRect(); const rr = row.getBoundingClientRect(); const k = root.width / ${W}; drop = row.getAttribute('aria-label').split(',')[0]; dropRect = [(rr.left - root.left) / k, (rr.top - root.top) / k, rr.width / k, rr.height / k]; }
      this.setState({ ctx: null, drag: { id: this._lpId, x, y }, drop, dropRect });
    }
  }
  lpUp() {
    clearTimeout(this._lpT); const d = this.state.drag;
    if (d) { const to = this.state.drop; this.setState({ drag: null, drop: null, toast: to ? 'Moved “' + this.docTitle(d.id) + '” to ' + to : null }); if (to) { clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); } this._lpId = null; return; }
    this._lpId = null;
  }
  more(s, base) {
    base.H.fnameIn = (e) => this.setState({ fname: e.target.value });
    if (!this._LP) { this._LP = { move: (e) => this.lpMove(e), up: (e) => this.lpUp(e), click: (e) => { if (this._lpFired || this.state.selecting) { e.preventDefault(); this._lpFired = false; } } }; Object.keys(DOCMETA).forEach((id) => { this._LP[id] = this.lp(id); }); }
    const sel = s.sel || [], gone = s.gone || {};
    const metas = Object.keys(DOCMETA).map((k) => DOCMETA[k]);
    const key = { edited: (m) => m.e, created: (m) => m.c, name: (m) => m.t, size: (m) => -m.s, kind: (m) => m.k + m.t }[s.sort] || ((m) => m.e);
    const sorted = metas.slice().sort((a, b) => { const x = key(a), y = key(b); return (x < y ? -1 : x > y ? 1 : 0) * (s.dir === 'desc' ? -1 : 1); });
    const ORD = {}, HIDE = {}, SEL = {}; sorted.forEach((m, i) => { ORD[m.id] = 'order:' + i; });
    let shown = 0;
    metas.forEach((m) => { const kindOk = s.kind === 'all' || m.k === s.kind; HIDE[m.id] = (!kindOk || gone[m.id]) ? 'pl-hide' : ''; if (kindOk && !gone[m.id] && ${JSON.stringify(DOCS)}.indexOf(m.id) >= 0) shown++; SEL[m.id] = sel.indexOf(m.id) >= 0 ? 'sel' : ''; });
    const RG = {}; ${JSON.stringify(recentGroups.map((g) => g[1]))}.forEach((ids, i) => { RG['g' + i] = ids.some((id) => !HIDE[id]) ? '' : 'pl-hide'; });
    const SYM = ${JSON.stringify(SYM_D)}, FOLDER_D = ${JSON.stringify(KIT_ICONS.folder)};
    const FG = {}, FT = {}, FS = {};
    Object.keys(s.fl).forEach((id) => { const f = s.fl[id], d = f.s ? SYM[f.s] : '';
      FG[id] = d ? { d, st: 'fill:none;stroke:' + f.c + ';stroke-width:1.9;stroke-linecap:round;stroke-linejoin:round' } : { d: FOLDER_D, st: 'fill:' + f.c + ';stroke:' + f.c + ';stroke-width:1.2;stroke-linejoin:round' };
      FT[id] = 'position:relative;color:' + f.c; FS[id] = d || 'M0 0'; });
    const nc = this.nameCheck(s.fname), lf = s.looksFor;
    const c = s.ctx ? DOCMETA[s.ctx] : null;
    const CTXA = {}; if (c) CTXA[c.area] = true;
    const mx = Math.min(Math.max(12, (s.ctxX || 0) - 20), ${W} - 300), my = Math.min(Math.max(60, (s.ctxY || 0) + 8), ${H} - ${P ? 672 : 690});
    const SB = {}; const sbm = ${JSON.stringify(SBMAP)}; Object.keys(sbm).forEach((h) => { SB[h] = s.view === sbm[h] || (sbm[h] === 'folder_physics' && s.view === 'sub_lectures') ? 'on' : ''; });
    const kn = { notebook: 'notebooks', note: 'notes', pdf: 'PDFs', epub: 'books', recording: 'recordings', deck: 'decks', whiteboard: 'whiteboards', scan: 'scans' }[s.kind] || 'items';
    const d = s.drag, dr = s.dropRect;
    const verL = { v1: 'today 9:41', v2: 'today 9:12', v3: 'today 8:55', v4: 'Mon, “Before exam review”', v5: '1 Dec, first version' }[s.ver];
    return {
      ...this.wsVals(s, base), ...this.vaultVals(s, base),
      LP: this._LP, ORD, HIDE, SEL, CTXA, SB, RG, FG, FT, FS,
      kAnim: s.kflip ? 'pl-ka' : 'pl-kb', kindAllOnly: s.kind === 'all' ? '' : 'pl-hide',
      newName: s.newName, fnameShow: (s.fname || '').trim() || 'New folder', fnBad: nc.bad, hintOn: !!nc.text, hintText: nc.text, hintCls: nc.cls,
      pvStyle: 'color:' + s.fc, pvSym: s.fsym ? SYM[s.fsym] : 'M0 0',
      looksFolder: s.sheet === 'looks' && !!lf, looksNoteOn: s.sheet === 'looks' && !lf,
      looksName: lf ? (FOLDER_NAMES[lf] || s.newName) : '',
      sortLabel: ({ edited: 'Date edited', created: 'Date created', name: 'Name', size: 'Size', kind: 'Kind' })[s.sort],
      noMatch: shown === 0, kindName: kn,
      anyMenu: !!s.menu, notSelecting: !s.selecting, notHome: s.view !== 'home', selCls: s.selecting ? 'pl-selmode' : '', selCount: sel.length,
      ctxOn: !!c, ctxTitle: c ? c.title : (s.lastCtx ? DOCMETA[s.lastCtx].title : ''), ctxKind: c ? c.kindName : '',
      ctxIsPdf: !!c && c.k === 'pdf', ctxAsLabel: c && (s.asNb || {})[c.id] ? 'Notebook' : 'PDF',
      AS: { read: !(s.asNb || {})[s.lastCtx], write: !!(s.asNb || {})[s.lastCtx] },
      openAsStyle: 'left:' + mx + 'px;top:' + Math.min(my, ${H} - 260) + 'px;z-index:62;width:300px;--origin:top left',
      ctxPinLabel: c && this.isPinned(c.id) ? 'Unpin' : 'Pin', ctxLockLabel: c && c.k === 'notebook' ? ((s.locked || {})[c.id] ? 'Remove lock…' : 'Lock notebook…') : c && (s.locked || {})[c.id] ? 'Encrypted' : 'Encrypt…',
      LK: Object.fromEntries(Object.keys(DOCMETA).map((k) => [k, !!(s.locked || {})[k]])),
      ctxStyle: 'left:' + mx + 'px;top:' + my + 'px;z-index:62;min-width:270px;--origin:top left',
      dragOn: !!d, dropOn: !!s.drop, dragTitle: d ? DOCMETA[d.id].title : '', dragKind: d ? DOCMETA[d.id].kindName : '',
      dragStyle: d ? 'position:absolute;left:' + (d.x - 48) + 'px;top:' + (d.y - 60) + 'px;z-index:64;pointer-events:none' : '',
      dropStyle: dr ? 'position:absolute;left:' + dr[0] + 'px;top:' + dr[1] + 'px;width:' + dr[2] + 'px;height:' + dr[3] + 'px;border-radius:12px;box-shadow:0 0 0 2px var(--tint);background:var(--tint-soft);z-index:63;pointer-events:none' : '',
      exportWhat: s.lastCtx && s.sheet === 'export' && s.ctxFrom !== 'lib' ? '“' + DOCMETA[s.lastCtx].title + '” · choose a format' : 'Your whole library, 48 items, 1.42 GB',
      verLabel: verL || '',
      idxN: s.idxN,
    };
  }`;
  const DOCMETA = {}; META.forEach((m) => { const d = C.doc(m.id); DOCMETA[m.id] = Object.assign({}, m, { title: d.short || d.title, area: d.area, kindName: L.kindName[d.kind], pinned: !!d.pinned }); });
  const css = `
.pl-hide{display:none!important}
.pl-tw{position:relative}
.pl-selhit{position:absolute;inset:0;z-index:5;border-radius:10px}
.pl-tchk{display:none;position:absolute;right:6px;bottom:6px;width:24px;height:24px;border-radius:50%;box-shadow:inset 0 0 0 1.6px #fff,0 1px 4px rgba(0,0,0,.3);background:rgba(10,14,30,.18);color:transparent;align-items:center;justify-content:center;z-index:4;transition:background-color 160ms}
.pl-selmode .pl-tchk{display:flex}
.pl-tw.sel .pl-tchk{background:var(--tint);color:#fff;box-shadow:0 0 0 2px #fff}
.pl-tw.sel .tile{box-shadow:0 0 0 3px var(--tint),var(--sh-tile);transform:scale(.96)}
.pl-selmode .pl-tw .tile{transition:transform 220ms cubic-bezier(.2,.8,.2,1),box-shadow 220ms}
.pl-lrow{display:flex;align-items:center}
.pl-lrow>.row{flex:1}
.pl-lrow+.pl-lrow::before{content:'';position:absolute;top:0;right:0;left:72px;height:.5px;background:var(--sep);z-index:1}
.pl-lthumb{width:40px;height:52px;flex-shrink:0;position:relative}
.pl-lthumb .pl-tchk{right:-6px;bottom:-6px;width:20px;height:20px}
.pl-lmore{width:44px;margin-right:6px;color:var(--label3)}
.pl-subgrid{display:grid;grid-template-columns:repeat(3,1fr);gap:12px}
.pl-subf{display:flex;align-items:center;gap:12px;height:60px;padding:0 16px;border-radius:18px;background:var(--fill)}
.pl-subf b{display:block;font:600 15px Inter;letter-spacing:-.2px}.pl-subf span span{display:block;font:500 12.5px Inter;color:var(--label2)}
.pl-paper{display:flex;flex-direction:column;align-items:center;gap:8px;padding:8px;border-radius:16px;font:600 13px Inter;transition:background-color 160ms}
.pl-paper>.page{width:100%;height:96px;border-radius:8px;box-shadow:0 0 0 .5px var(--sep-strong),0 4px 10px -6px rgba(10,14,30,.3)}
.pl-paper.on{background:var(--tint-soft);color:var(--tint-text)}
.pl-paper.on>.page{box-shadow:0 0 0 2px var(--tint)}
.pl-pcol{display:flex;flex-direction:column;align-items:center;gap:6px;font:500 12.5px Inter;width:64px}
.pl-pcol>i{width:44px;height:44px;border-radius:50%;box-shadow:inset 0 0 0 1px var(--sep-strong)}
.pl-pcol.on>i{box-shadow:inset 0 0 0 1px var(--sep-strong),0 0 0 2px var(--bg2),0 0 0 4px var(--tint)}
.pl-sym{width:44px;height:44px;border-radius:50%;background:var(--card);color:var(--label2);display:flex;align-items:center;justify-content:center;justify-self:center;transition:background-color 180ms,color 180ms,transform 120ms}
.pl-sym:active{transform:scale(.9)}
.pl-sym.on{background:var(--tint-fill);color:#fff}
.pl-symgrid{display:grid;grid-template-columns:repeat(7,1fr);gap:10px 6px;padding:12px 8px;border-radius:20px;background:var(--card)}
.pl-swatches{display:flex;gap:4px;flex-wrap:nowrap;justify-content:space-between;padding:10px 12px;border-radius:20px;background:var(--card)}
${P ? '' : '.pl-swatches .swatch{width:31px;height:31px}.pl-swatches .swatch>i{width:24px;height:24px}'}
.pl-fprev{display:flex;flex-direction:column;align-items:center;gap:2px;padding:8px 0 4px}
.pl-fprev>svg{filter:drop-shadow(0 10px 18px rgba(10,14,30,.18));margin-bottom:8px;transition:color 260ms cubic-bezier(.2,.8,.2,1)}
.pl-fprev>svg path{transition:fill 260ms}
.pl-fprev>b{font:600 17px Inter;letter-spacing:-.3px;max-width:100%}
.pl-sbscroll{position:absolute;left:10px;right:10px;top:80px;bottom:76px;overflow-y:auto}
.pl-fhint{padding:8px 4px 0;font:500 13px/18px Inter;color:var(--label2)}
.pl-fhint.bad{color:var(--danger)}
.pl-ka>*{animation:pl-ka 260ms cubic-bezier(.2,.8,.2,1) both}
.pl-kb>*{animation:pl-kb 260ms cubic-bezier(.2,.8,.2,1) both}
@keyframes pl-ka{from{opacity:0;transform:translateY(8px) scale(.97)}}
@keyframes pl-kb{from{opacity:0;transform:translateY(8px) scale(.97)}}
[data-motion=reduced] .pl-ka>*,[data-motion=reduced] .pl-kb>*{animation:pl-kfade 160ms linear both}
@media (prefers-reduced-motion:reduce){.pl-ka>*,.pl-kb>*{animation:pl-kfade 160ms linear both}}
@keyframes pl-kfade{from{opacity:0}}
.pl-cov{display:flex;flex-direction:column;align-items:center;gap:6px;font:500 11.5px Inter;color:var(--label2)}
.pl-cov>i{width:100%;height:78px;border-radius:5px 8px 8px 5px;box-shadow:inset 3px 0 0 rgba(0,0,0,.18),0 0 0 .5px var(--sep-strong)}
.pl-cov.on>i{box-shadow:inset 3px 0 0 rgba(0,0,0,.18),0 0 0 2px var(--bg2),0 0 0 4px var(--tint)}
`;
  const state = { view: P ? 'all' : 'home', layout: 'grid', sort: 'edited', dir: 'asc', kind: 'all', menu: null, sheet: null, alert: null, ctx: null, lastCtx: 'lec14', selecting: false, sel: [], indexing: true, idxN: 31, paper: 'lined', pcolor: 'white', psize: 'a4', orient: 'portrait', flow: 'v', useDefault: true, fc: '#12A594', fsym: '', fname: 'Exam prep', made: false, newName: 'Exam prep', looksFor: null, kflip: false, fl: Object.assign(Object.fromEntries(C.folders.map((f) => [f.id, { c: f.color, s: '' }])), { new: { c: '#12A594', s: '' } }), cover: 'first', fmt: 'pdf', exHl: true, exText: true, ver: 'v2', moveTo: 'Thesis', tg_physics: true, tg_exam: true, hijri: false, appts: true, plen: 12, pY: true, pM: true, pW: true, pD: false, playout: 'cols', pstyle: 'calm', webAs: 'md', webPics: true, foldersFirst: true, pins: {}, gone: {}, drag: null, drop: null };
  return L.build('Library', A, {
    title: 'Library', state: Object.assign({}, state, PDF.STATE, WS.STATE, V.STATE, { asNb: {} }), body: bodyFixed, css: css + PDF.css(A) + WS.CSS + V.CSS,
    logic: `\n  more0() {}\n` + PDF.LOGIC + WS.LOGIC.replace('{{DEV}}', P ? 'iPad' : 'iPhone') + V.LOGIC + `
  ctxLockGo() { const id = this.state.lastCtx; const m = this.DM[id]; if (!m) return; const nb = m.k === 'notebook'; const on = !!(this.state.locked || {})[id]; this.setState({ ctx: null, alert: on ? (nb ? 'rmlock' : null) : (nb ? 'lock' : 'enc') }); }
  lockOkGo() { const id = this.state.lastCtx; const m = this.DM[id]; this.vaultLock(id, m.title, m.k === 'notebook'); }
  rmLockGo() { const id = this.state.lastCtx; this.vaultUnlockItem(id, this.DM[id].title); }
  setAs(mode) { const id = this.state.lastCtx, nb = mode === 'write'; const m = Object.assign({}, this.state.asNb); m[id] = nb; this.setState(this.applyPatch({ asNb: m, toastAct: '', toast: '“' + this.DM[id].title + '” opens as ' + (nb ? 'a notebook' : 'a PDF') + ' now' })); }
  as_read() { this.setAs('read'); }
  as_write() { this.setAs('write'); }
` + more.replace(/DOCMETA/g, 'this.DM').replace(/FOLDER_NAMES/g, 'this.FN') + `\n  get DM() { return ${JSON.stringify(DOCMETA)}; }\n  get FN() { return ${JSON.stringify(Object.fromEntries(C.folders.map((f) => [f.id, f.name])))}; }`,
    mount: `this.play([[1600, { idxN: 38 }], [2600, { idxN: 44 }], [3400, { idxN: 48 }], [3900, { indexing: false }]]);`,
  });
}

const coverage = L.cov([
  ['All notes with recent shelf, folders, every item kind as tiles', 'library', 'Sidebar All notes / Notes tab > All notes'],
  ['Grid and List layout', 'library', 'Toolbar grid/list button, or More > Grid / List'],
  ['Sort by Name, Modified, Created, Size, Kind; ascending/descending; Folders first', 'library (SortField)', 'Sort button > menu; tiles reorder live'],
  ['Filter by kind', 'library (ItemKind)', 'Type chips on All notes, Recent, Pinned, every folder and sub-folder (only kinds present); Search results for tags and saved searches'],
  ['Recent (last 50) and Clear Recent', 'library', 'Sidebar Recent; Clear Recent button'],
  ['Pinned items, pin and unpin', 'looks', 'Sidebar Pinned; tile menu > Pin / Unpin'],
  ['Folders and sub-folders tree', 'library', 'Folder tiles, sidebar folders, sub-folder buttons (Physics 201 > Lectures)'],
  ['New menu: notebook, Markdown note, whiteboard, recording, folder, scan, import, deck, planner, checklist, database view, web page, template', 'library, planner, knowledge, document', 'Toolbar + > New menu'],
  ['Notebook paper picker: Blank/Lined/Dotted/Grid, White/Cream/Gray/Dark, A4/Letter/A5/Endless, orientation, page flow, use for new pages', 'paper, pageflow', 'New > Notebook sheet'],
  ['Planner creation: length, pages, week start, layout, language, Hijri, style, paper, appointments', 'planner', 'New > Planner… sheet'],
  ['Web page as Markdown or PDF, download pictures, offline queue', 'document (web notes)', 'New > Web page… sheet'],
  ['New folder with color and symbol, live preview, duplicate-name hint', 'library, looks', 'New > Folder, or Folders > New folder; lands in the empty folder, shown in the sidebar and Folders'],
  ['Empty folder state with New in this folder, Import, Move here', 'library', 'Exam prep folder after creating it'],
  ['Tile context menu: open, open in new window, pin, rename, move, tags, looks, duplicate, export, share, history, lock, trash', 'library, looks, exchange, history, applock, collab', 'Long press or right click a tile; More button in List'],
  ['Rename with link update', 'library', 'Tile menu > Rename…'],
  ['Move to folder', 'library', 'Tile menu > Move to… sheet; batch Move'],
  ['Tags on items', 'library (tags)', 'Tile menu > Tags… sheet'],
  ['Folder colors (10), symbols (12), notebook covers (first page, built-in patterns, picture)', 'looks', 'Folder page > Color and symbol (live on tile, sidebar, title); tile menu > Color, symbol and cover…'],
  ['Export PDF / PNG / Markdown / .ink / Zip / encrypted .zip.age', 'exchange', 'Tile menu > Export…; More > Export library as .zip'],
  ['Notebook page versions: preview, restore, name, copy as new notebook', 'history', 'Tile menu > Version history'],
  ['Lock notebook / encrypt note', 'applock, encryption', 'Tile menu > Lock notebook…; Locked badge on Lab book'],
  ['Move to Trash with undo toast', 'library (trash)', 'Tile menu > Move to Trash'],
  ['Multi-select with batch share, move, tags, pin, duplicate, trash', 'library', 'More > Select; tap tiles; glass batch bar'],
  ['Drag to folder', 'library', 'Long press a tile, then drag onto a sidebar folder (iPad)'],
  ['Mounted shared folder inside own library', 'collab (mounts)', 'Lab group tile in Folders; banner in Thesis'],
  ['Index status with progress', 'library (index status)', 'Banner "Updating index: n of 48"; More > Update index'],
  ['Storage: library size, cache, clear cache, largest items', 'library', 'More > Storage…'],
  ['Sample "Welcome" notebook and badges (Pinned, Sample, Locked)', 'library', 'Welcome tile in Everything else'],
  ['Quick switcher and Ask about your notes entry points', 'library, ai', 'More menu (links to Search and AI)'],
], 'Library');

module.exports = { build, coverage };
if (require.main === module) { build('ipad'); build('iphone'); }
