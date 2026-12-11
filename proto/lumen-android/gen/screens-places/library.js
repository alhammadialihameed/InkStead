// SPDX-License-Identifier: GPL-3.0-or-later
// Library / Notes (Android): All notes with kind chips, grid or list, sort menu, folders from the drawer,
// FAB menu New (notebook, note, PDF from the file picker with the read-or-write choice, scan, recording, folder,
// quick note to Inbox), tile menu by long press or right-click (ChromeOS), multi-select with a contextual bar,
// move sheet, lock notebook, open tabs, indexing with the wavy progress, a PDF dropped from another app, and
// Ctrl shortcuts on tablets. States: empty library, loading, damaged file, offline, folder access lost.
'use strict';
const L = require('./lib');
const { SC, S, C, ms } = L;

const KINDS = [['all', 'All'], ['notebook', 'Notebooks'], ['note', 'Notes'], ['pdf', 'PDFs'], ['epub', 'Books'], ['recording', 'Recordings']];
const ITEMS = [['lec14', 'Lecture 14 — Thermodynamics', 'notebook', 'physics', 'Edited 9:41'], ['ch3', 'Ch. 3 — Kinetic theory', 'pdf', 'physics', 'Page 12 of 38'], ['overstory', 'The Overstory', 'epub', '', '41%'],
  ['morning', 'Morning pages', 'notebook', 'journal', 'Journal · 7:12'], ['thesis', 'Thesis outline', 'note', 'thesis', 'Yesterday'], ['labmeeting', 'Lab meeting 3 Dec', 'recording', 'thesis', '42:18'],
  ['sourdough', 'Sourdough ratios', 'note', 'recipes', 'Mon'], ['pset6', 'Problem set 6', 'pdf', 'physics', 'Due Fri'], ['orgchem', 'Organic chemistry', 'notebook', 'physics', 'Sun'],
  ['lec13', 'Lecture 13', 'notebook', 'physics', '2 Dec'], ['studio', 'Studio sketches', 'notebook', 'studio', '1 Dec'], ['reading', 'Reading list', 'note', 'journal', '28 Nov']];
const KICON = { notebook: 'menu_book', note: 'description', pdf: 'picture_as_pdf', epub: 'auto_stories', recording: 'graphic_eq' };

function build(dev) {
  const A = SC.area(dev, 'Library'); A.home = A.phone ? 'home' : 'all';
  const W = A.wide; const tw = A.phone ? 108 : 132, th = A.phone ? 136 : 164;
  const ctxOpen = (id) => A.x({ ctx: id, menu: null });
  const sel = (id) => `SEL.${id}`;
  const tileOf = ([id, t, k, f, meta]) => `<sc-if value="{{ KV.${k} }}" hint-placeholder-val="{{ true }}"><div class="lb-cell {{ ${sel(id)} }}" role="button" onClick="{{ OPEN.${id} }}" onContextMenu="{{ ${ctxOpen(id)} }}" aria-label="${t}">${L.Th.tile(tw, th, L.docArt(id, tw, th))}<span class="sc-tt sc-ell">${t}</span><span class="sc-tm sc-ell">${f && !meta.startsWith(L.folderName(f)) ? L.folderName(f) + ' · ' : ''}${meta}</span><span class="lb-selck">${ms('check', 18)}</span>${S.ib('more_vert', 'More for ' + t, { onClick: ctxOpen(id), cls: 'lb-more' })}</div></sc-if>`;
  const rowOf = ([id, t, k, f, meta]) => `<sc-if value="{{ KV.${k} }}" hint-placeholder-val="{{ true }}"><div class="m-li two lb-row {{ ${sel(id)} }}" role="button" onClick="{{ OPEN.${id} }}" onContextMenu="{{ ${ctxOpen(id)} }}"><span class="lead">${ms(KICON[k], 22)}</span><span class="t">${t}<small>${f && !meta.startsWith(L.folderName(f)) ? L.folderName(f) + ' · ' : ''}${meta}</small></span>${S.ib('more_vert', 'More for ' + t, { onClick: ctxOpen(id) })}</div></sc-if>`;
  const kinds = SC.chips(KINDS.map(([k, l]) => S.chip(l, { on: A.on('kind', k), onClick: A.x({ kind: k }) })).join(''));
  const indexBan = `<sc-if value="{{ S.indexing }}" hint-placeholder-val="{{ true }}"><div class="m-banner lb-idx">${ms('manage_search', 22)}<span style="flex:1;min-width:0"><b>Updating index</b> <span>38 of 48 · handwriting becomes searchable as it goes</span></span>${S.ib('close', 'Hide', { onClick: A.h('idxX', { indexing: false }) })}</div></sc-if>`;
  const grid = `<sc-if value="{{ ${A.is('layout', 'grid')} }}" hint-placeholder-val="{{ true }}"><div class="lb-grid">${ITEMS.map(tileOf).join('')}</div></sc-if><sc-if value="{{ ${A.is('layout', 'list')} }}" hint-placeholder-val="{{ false }}"><div class="m-sgl">${ITEMS.map(rowOf).join('')}</div></sc-if>`;
  const tbtns = `<span class="sc-row" style="gap:0">${S.ib('swap_vert', 'Sort', { onClick: A.h('sortM', { menu: 'sort' }) })}${S.ib('{{ layoutIcon }}', 'Grid or list', { onClick: A.h('lay', { $call: 'flipLayout' }) })}</span>`;
  const tools = `<div class="lb-tools sc-scroll">${kinds}</div>`;
  // Recent, as on Apple Lumen: the folder in front of the meta; on tablet the open page of Lecture 14 (not its cover),
  // its coordinates rounded to whole pixels (the thumbnail is drawn at a tenth of the size) to keep the board small.
  const recent = `${SC.sec('Recent')}<div class="lb-hs sc-scroll">${ITEMS.slice(0, 5).map(([id, t, , f, meta]) => (id === 'lec14' && !A.phone ? (h) => h.replace(/(\d)\.\d+/g, '$1') : (h) => h)(L.tile(id === 'lec14' && !A.phone ? 'lec14page' : id, A.phone ? 96 : 120, A.phone ? 122 : 150, t, f && !meta.startsWith(L.folderName(f)) ? L.folderName(f) + ' · ' + meta : meta, { onClick: `OPEN.${id}` }))).join('')}</div>`;
  // Tablet: a Folders row of real folder tiles under Recent, as on iPad (the phone root lists folders as rows).
  // Compose: LazyRow of folder cards; the folder shape is a GenericShape path filled with the folder colour.
  const FOLD = [['physics', 'Physics 201', '3 folders · 14 items', 14], ['thesis', 'Thesis', '2 folders · 9 items', 9], ['journal', 'Journal', '31 items', 31], ['studio', 'Studio sketches', '7 items', 7], ['recipes', 'Recipes', '12 items', 12], ['lab', 'Lab group', 'Shared · Dr. Okafor', 12]];
  const foldT = ([id, t, meta, n]) => { const art = id === 'lab' ? L.Th.folderTile(132, 104, 'thesis', n).replace(/fill="#[0-9A-Fa-f]{6}"/g, 'fill="#5B6B8C"') : L.Th.folderTile(132, 104, id, n);
    return `<button class="sc-tile lb-fcell" style="width:132px" onClick="{{ ${id === 'physics' ? SC.go(A, 'physics') : A.toast('Opens ' + t)} }}" aria-label="${t}, ${meta}"><span class="lb-ft">${art}${id === 'lab' ? `<span class="lb-shb">${ms('group', 12)}Shared</span>` : ''}</span><span class="sc-tt sc-ell">${t}</span><span class="sc-tm sc-ell">${meta}</span></button>`; };
  const folders = A.phone ? '' : `${SC.sec('Folders', S.btn('New folder', { kind: 'text', onClick: A.toast('New folder') }))}<div class="lb-hs sc-scroll">${FOLD.map(foldT).join('')}</div>`;

  const allBody = `${indexBan}<sc-if value="{{ S.dropped }}" hint-placeholder-val="{{ false }}">${SC.banner('picture_as_pdf', 'Problem set 7.pdf added from Files.', { tone: 'ok' })}</sc-if>${recent}${folders}${SC.sec('Everything else', tbtns)}${tools}<div style="height:12px"></div>${grid}`;
  const folderBody = `<div class="sc-row" style="justify-content:flex-end">${tbtns}</div><div class="sc-chips" style="margin-bottom:12px">${['Lectures', 'Problem sets', 'Lab'].map((s, i) => S.chip(s + ' · ' + [9, 3, 2][i], { kind: 'assist', icon: 'folder', onClick: A.toast('Opens ' + s) })).join('')}</div>${tools}<div style="height:12px"></div><div class="lb-grid">${ITEMS.filter((x) => x[3] === 'physics').map(tileOf).join('')}</div>`;
  const emptyFolder = SC.emptyBlock({ icon: 'create_new_folder', tone: 'mute', title: 'Exam prep is empty', body: 'Drag notes here, or make something new in this folder.', actions: [{ label: 'New notebook', icon: 'add', onClick: A.toast('New notebook in Exam prep') }, { label: 'Move notes here', onClick: A.x({ view: 'all', selecting: true }) }] });

  const top = A.phone
    ? `<div class="lb-sbar">${S.searchBar({ lead: 'brand', onClick: A.toast('Opens Search'), trailing: [{ icon: 'tab', label: 'Open tabs', onClick: A.h('tabsS', { sheet: 'tabs' }) }, { icon: 'account_circle', label: 'My library', onClick: A.h('acct', { menu: 'acct' }) }] })}</div>`
    : `<div class="sc-row" style="margin-bottom:8px">${S.searchBar({ style: 'flex:1', onClick: A.toast('Opens Search'), trailing: [{ icon: 'mic', label: 'Search by voice', onClick: A.toast('Opens Search') }] })}${S.ib('tab', 'Open tabs', { onClick: 'H.tabsS' })}${S.ib('select_check_box', 'Select', { onClick: A.h('selOn', { selecting: true, sel: [] }) })}${S.ib('more_vert', 'More', { onClick: A.h('moreM', { menu: 'more' }) })}</div>`;
  const selBar = `<sc-if value="{{ S.selecting }}" hint-placeholder-val="{{ false }}"><div class="lb-selbar m-a-fade">${S.ib('close', 'Done selecting', { onClick: A.h('selOff', { selecting: false, sel: [] }) })}<b class="m-titleM sc-grow">{{ selText }}</b>${S.ib('drive_file_move', 'Move', { onClick: A.h('moveS', { sheet: 'move' }) })}${S.ib('share', 'Share', { onClick: A.x({ sheet: 'share' }) })}${S.ib('push_pin', 'Pin', { onClick: A.x({ selecting: false, sel: [], $toast: 'Pinned' }) })}${S.ib('delete', 'Delete', { onClick: A.x({ selecting: false, sel: [], $toast: 'Moved to Trash' }) })}</div></sc-if>`;

  // Phone root, as on iPhone: sync state, the places, then the folders. The tablet shows these in its drawer.
  const fRow = (id, title, n, o = {}) => ({ lead: `<span class="lead lb-fl">${S.ms('folder', 22, { f: 1, c: L.folderColor(id) })}</span>`, title, sub: o.sub, value: n, chevron: true, onClick: o.onClick || A.toast('Opens ' + title) });
  const homeBody = `<button class="sc-ban ok lb-sync" onClick="{{ ${A.toast('Opens Sync')} }}">${S.ms('cloud_done', 22)}<span class="t"><b>Synced</b> · Up to date · 3 devices</span>${S.ms('chevron_right', 22)}</button>
${S.list([{ icon: 'search', title: 'Search', chevron: true, onClick: A.toast('Opens Search') }, { icon: 'history', title: 'Recent', chevron: true, onClick: SC.go(A, 'all') }, { icon: 'push_pin', title: 'Pinned', value: 6, chevron: true, onClick: A.toast('Opens Pinned') }, { icon: 'description', title: 'All notes', value: 48, chevron: true, onClick: SC.go(A, 'all') }])}
${SC.label('Folders')}${S.list([fRow('physics', 'Physics 201', 14, { onClick: SC.go(A, 'physics') }), fRow('thesis', 'Thesis', 9), fRow('journal', 'Journal', 31), fRow('studio', 'Studio sketches', 7), fRow('recipes', 'Recipes', 12), fRow('lab', 'Lab group', 6, { sub: 'Shared · Dr. Okafor' })])}
${S.list([{ icon: 'sell', title: 'Tags', value: 6, chevron: true, onClick: A.toast('Opens Tags') }], { style: 'margin-top:16px' })}`;
  const views = SC.screens(A, [
    ...(A.phone ? [{ id: 'home', first: true, title: 'Notes', body: homeBody, actions: [{ icon: 'more_vert', label: 'More', onClick: 'H.moreM' }], lead: '' }] : []),
    { id: 'all', first: !A.phone, back: A.phone ? 'home' : undefined, title: 'All notes', sub: '48 notebooks, notes, PDFs and books', body: allBody, actions: A.phone ? [{ icon: 'select_check_box', label: 'Select', onClick: 'H.selOn' }, { icon: 'more_vert', label: 'More', onClick: 'H.moreM' }] : [], lead: '' },
    { id: 'physics', back: 'all', title: 'Physics 201', sub: '14 items · 3 sub-folders', body: folderBody, actions: [{ icon: 'more_vert', label: 'Folder options', onClick: A.h('folderM', { menu: 'folder' }) }] },
    { id: 'exam', back: 'all', title: 'Exam prep', sub: 'New folder', body: emptyFolder },
  ]);
  const content = SC.stateSwitch(A, {
    normal: views,
    empty: SC.emptyBlock({ icon: 'edit_note', title: 'Your library is empty', body: 'Start a notebook to write by hand, a note to type, or bring your notes from another app.', actions: [{ label: 'New notebook', icon: 'add', onClick: A.toast('Opens New notebook') }, { label: 'Bring your notes along', onClick: A.toast('Opens Import') }] }),
    loading: `${SC.loadingBlock('Opening your library')}<div style="display:flex;justify-content:center">${S.wavy(0.3, 240, { id: 'ld', label: 'Reading the library folder' })}</div><p class="m-bodyS m-v" style="text-align:center">Reading 48 files in Syncthing › Notes</p>`,
    error: `${SC.banner('error', 'Lecture 12.inkj could not be read. The other 47 items are fine.', { tone: 'bad', action: 'Details', onAction: A.x({ dlg: 'damaged' }) })}${views}`,
    offline: SC.banner('cloud_off', 'Offline. Everything here works; changes sync when you are back.', { tone: 'mute' }),
    denied: SC.emptyBlock({ icon: 'folder_off', tone: 'err', title: 'Inkstead lost access to your library folder', body: 'Android no longer lets Inkstead open Syncthing › Notes. This happens after the folder moves or its app is reinstalled. Nothing was deleted.', actions: [{ label: 'Choose the folder again', onClick: A.x({ sheet: 'tree' }) }, { label: 'Use a folder on this device', onClick: A.toast('Opens Settings › Library') }] }),
  });

  const ctxItems = [{ label: 'Open', icon: 'open_in_new', onClick: A.x({ ctx: null, $toast: 'Opens the note' }) }, W ? { label: 'Open in new window', icon: 'open_in_new', key: 'Ctrl+Shift+N', onClick: A.x({ ctx: null, $toast: 'Opened in a new window' }) } : null, { label: 'Pin', icon: 'push_pin', onClick: A.x({ ctx: null, $toast: 'Pinned' }) }, { label: 'Rename', icon: 'edit', key: W ? 'F2' : null, onClick: A.x({ ctx: null, dlg: 'rename' }) }, { label: 'Move to…', icon: 'drive_file_move', onClick: A.x({ ctx: null, sheet: 'move' }) }, { label: 'Share…', icon: 'share', onClick: A.x({ ctx: null, sheet: 'share' }) }, { label: 'Lock notebook…', icon: 'lock', onClick: A.x({ ctx: null, dlg: 'lock' }) }, { label: 'Open as…', icon: 'swap_horiz', onClick: A.x({ ctx: null, dlg: 'pdfchoice' }) }, { gap: true }, { label: 'Delete', icon: 'delete', danger: true, key: W ? 'Del' : null, onClick: A.x({ ctx: null, $toast: 'Moved to Trash' }) }].filter(Boolean);
  const ctxMenu = `<sc-if value="{{ anyCtx }}" hint-placeholder-val="{{ false }}"><div class="sc-ov"><div style="position:absolute;inset:0;z-index:84" onClick="{{ ${A.h('ctxX', { ctx: null })} }}"></div>${A.phone ? S.bottomSheet({ title: '{{ ctxTitle }}', body: S.list(ctxItems.filter((x) => !x.gap).map((x) => ({ icon: x.icon, title: x.label, onClick: x.onClick })), { segmented: false }), onDismiss: 'H.ctxX', style: 'z-index:85' }) : S.menu(ctxItems, { cls: 'm-a-pop', style: `position:absolute;z-index:85;top:${A.tab ? 300 : 360}px;inset-inline-start:${A.tab ? 520 : 300}px` })}</div></sc-if>`;
  const newItems = [['menu_book', 'Notebook', A.x({ menu: null, dlg: 'paper' })], ['description', 'Note', A.x({ menu: null, $toast: 'New note in Inbox' })], ['picture_as_pdf', 'PDF from Files', A.x({ menu: null, sheet: 'pdfpick' })], ['document_scanner', 'Scan', A.x({ menu: null, $toast: 'Opens Scan' })], ['mic', 'Recording', A.x({ menu: null, $toast: 'Opens Voice' })], ['create_new_folder', 'Folder', A.x({ menu: null, view: 'exam', $toast: 'Folder Exam prep made' })]];
  const fab = A.tabP ? '' : `<sc-if value="{{ ${A.is('menu', 'new')} }}" hint-placeholder-val="{{ false }}"><div class="sc-ov"><div class="m-scrim m-a-fade" style="z-index:84;opacity:.4" onClick="{{ ${A.h('newX', { menu: null })} }}"></div>${S.fabMenu({ items: newItems.map(([icon, label, onClick]) => ({ icon, label, onClick })), onClose: 'H.newX', style: `position:absolute;z-index:85;inset-inline-end:16px;bottom:${A.phone ? 116 : 24}px` })}</div></sc-if>
<sc-if value="{{ fabShown }}" hint-placeholder-val="{{ true }}">${S.fab({ label: A.phone ? '' : 'New', icon: 'edit', aria: 'New', onClick: A.h('newM', { menu: 'new' }), style: `position:absolute;inset-inline-end:${A.phone ? 16 : 24}px;bottom:${A.phone ? 116 : 24}px;z-index:31` })}</sc-if>`;

  // Opening a tile: the tile's container grows into the editor's first frame (catalog pattern 2). The editor itself
  // is its own board, so the frame says where it opens; back (arrow or the edge gesture) shrinks it away.
  const openClose = A.x({ openClose: true, $seq: [[220, { opening: null, openClose: false }]] });
  const opening = `<sc-if value="{{ openOn }}" hint-placeholder-val="{{ false }}"><div class="lb-open {{ openCls }}" data-mo-view>${S.statusBar(A.phone)}${S.topBar({ nav: { icon: 'arrow_back', label: 'Back', onClick: openClose }, title: '{{ openTitle }}', sub: '{{ openSub }}', actions: [{ icon: 'undo', label: 'Undo' }, { icon: 'more_vert', label: 'More' }] })}<div class="{{ openPaper }}"></div><button class="sc-edge lb-edge" aria-label="Back gesture (predictive back)" onClick="{{ ${openClose} }}"></button></div></sc-if>`;
  const overlay = `${opening}${ctxMenu}
${SC.menu(A, { key: 'sort', top: A.phone ? 330 : 360, end: 24, items: [{ head: 'Sort by' }, { label: 'Date edited', on: A.on('sort', 'edited'), onClick: A.x({ sort: 'edited', menu: null }) }, { label: 'Date created', on: A.on('sort', 'created'), onClick: A.x({ sort: 'created', menu: null }) }, { label: 'Name', on: A.on('sort', 'name'), onClick: A.x({ sort: 'name', menu: null }) }, { label: 'Size', on: A.on('sort', 'size'), onClick: A.x({ sort: 'size', menu: null }) }, { gap: true }, { label: 'Folders first', icon: 'folder', onClick: A.x({ menu: null, $toast: 'Folders first' }) }] })}
${SC.menu(A, { key: 'more', top: A.phone ? 96 : 100, end: 16, items: [{ label: 'Quick note to Inbox', icon: 'bolt', onClick: A.x({ menu: null, $toast: 'Saved to Inbox' }) }, { label: 'Import…', icon: 'move_to_inbox', onClick: A.x({ menu: null, $toast: 'Opens Import' }) }, { label: 'Trash', icon: 'delete', onClick: A.x({ menu: null, $toast: 'Opens Trash' }) }, { label: 'Tags', icon: 'sell', onClick: A.x({ menu: null, $toast: 'Opens Tags' }) }, { gap: true }, { label: 'Simulate: PDF dropped from another app', icon: 'file_download', onClick: A.x({ menu: null, drop: true, $seq: [[1300, { drop: false, dlg: 'pdfchoice' }]] }) }, { label: 'Physics 201 folder', icon: 'folder', onClick: A.x({ menu: null, view: 'physics' }) }] })}
${SC.menu(A, { key: 'folder', top: 96, end: 16, items: [{ label: 'New sub-folder', icon: 'create_new_folder', onClick: A.x({ menu: null, $toast: 'Sub-folder made' }) }, { label: 'Colour and symbol…', icon: 'palette', onClick: A.x({ menu: null, $toast: 'Opens Colour and symbol' }) }, { label: 'Encrypt this folder…', icon: 'lock', onClick: A.x({ menu: null, dlg: 'lock' }) }, { label: 'Share folder…', icon: 'group_add', onClick: A.x({ menu: null, $toast: 'Opens Share' }) }] })}
${SC.menu(A, { key: 'acct', top: 96, end: 16, items: [{ head: 'Libraries' }, { label: 'My library', icon: 'check', on: true, onClick: A.x({ menu: null }) }, { label: 'Lab group · shared', icon: 'group', onClick: A.x({ menu: null, $toast: 'Opens Lab group' }) }, { gap: true }, { label: 'Settings', icon: 'settings', onClick: A.x({ menu: null, $toast: 'Opens Settings' }) }] })}
${SC.sheet(A, { key: 'move', title: 'Move to', body: S.list(L.C.folders.map((f) => ({ lead: `<span class="lead">${S.folderIcon(f.id)}</span>`, title: f.name, value: String(f.count), onClick: A.x({ sheet: null, selecting: false, sel: [], $toast: 'Moved to ' + f.name }) }))) + `<div style="margin-top:12px">${S.btn('New folder', { kind: 'tonal', icon: 'create_new_folder', onClick: A.x({ sheet: null, view: 'exam' }) })}</div>` })}
${SC.sheet(A, { key: 'tabs', title: 'Open tabs', body: `<p class="m-bodyM m-v" style="margin:0 0 12px">On this ${A.phone ? 'phone' : 'tablet'} only, never synced. Up to 24.</p>${S.list([{ icon: 'menu_book', title: 'Lecture 14 — Thermodynamics', sub: 'Active', on: true }, { icon: 'picture_as_pdf', title: 'Ch. 3 — Kinetic theory', sub: 'Page 12' }, { icon: 'lock', title: 'Locked notebook', sub: 'Unlock to see the title' }, { icon: 'description', title: 'Thesis outline' }].map((r) => Object.assign(r, { trail: S.ib('close', 'Close tab') })))}${W ? `<div class="sc-lab" style="padding-inline:0">Split view</div>${S.list([{ icon: 'vertical_split', title: 'Open Ch. 3 next to Lecture 14', sub: 'Drag the divider: 20 to 80 percent', onClick: A.x({ sheet: null, $toast: 'Split view: Lecture 14 | Ch. 3' }) }])}` : ''}` })}
${SC.sheet(A, { key: 'share', title: 'Share or export', body: S.list([{ icon: 'picture_as_pdf', title: 'PDF', sub: 'Pages with ink, flattened' }, { icon: 'description', title: 'Markdown', sub: 'Typed text and image of ink' }, { icon: 'image', title: 'Image', sub: 'This page as PNG' }, { icon: 'folder_zip', title: '.inkj archive', sub: 'Full notebook, editable in Inkstead' }].map((r) => Object.assign(r, { onClick: A.x({ sheet: 'android' }) }))) })}
${SC.SY.shareSheet(A, { key: 'android', title: 'Lecture 14 — Thermodynamics.pdf', sub: 'PDF · 4.2 MB', icon: 'picture_as_pdf' })}
${SC.SY.picker(A, { key: 'pdfpick', mode: 'doc', title: 'Open from', path: ['Downloads'], rootOn: 2, items: [{ name: 'Problem set 7.pdf', sub: '1.2 MB · 9:30', icon: 'picture_as_pdf', c: '#E8772E', pick: A.x({ sheet: null, dlg: 'pdfchoice' }) }, { name: 'Lab manual v3.pdf', sub: '8.4 MB · Mon', icon: 'picture_as_pdf', c: '#E8772E', pick: A.x({ sheet: null, dlg: 'pdfchoice' }) }, { name: 'Syllabus.pdf', sub: '320 KB · 2 Sep', icon: 'picture_as_pdf', c: '#E8772E', pick: A.x({ sheet: null, dlg: 'pdfchoice' }) }] })}
${SC.SY.picker(A, { key: 'tree', mode: 'tree', title: 'Choose a folder', path: ['Internal storage', 'Syncthing'], rootOn: 5, items: [{ name: 'Notes', sub: '214 items', on: 'lbOn' }], onUse: A.x({ dlg: 'grant' }) })}
${SC.SY.treeConfirm(A, { key: 'grant', folder: 'Notes', onAllow: A.x({ dlg: null, sheet: null, st: 'normal', $toast: 'Access restored' }) })}
${SC.dialog(A, { key: 'pdfchoice', title: 'Open this PDF as', body: `<div class="lb-ch">${SC.radio('Read as PDF', 'Highlights and notes in the margin. The file stays as it is.', A.on('pdfas', 'read'), A.x({ pdfas: 'read' }), { icon: 'chrome_reader_mode' })}${SC.radio('Write on it like a notebook', 'Pages become notebook pages you can ink on. The PDF itself is kept.', A.on('pdfas', 'write'), A.x({ pdfas: 'write' }), { icon: 'stylus' })}</div><button class="sc-row lb-all" onClick="{{ ${A.h('pdfAll', { $toggle: 'pdfAll' })} }}">${S.sw('pdfAllCls', null, 'Use this for all PDFs').replace('<button', '<span').replace('</button>', '</span>')}<span class="m-bodyM">Use this for all PDFs</span></button>`, actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Add', onClick: A.x({ dlg: null, dropped: true, $toast: 'Problem set 7 added to Physics 201' }) }] })}
${SC.dialog(A, { key: 'paper', title: 'New notebook', body: `${SC.field('Name', 'Lecture 15')}<div class="lb-papers">${['Blank', 'Lined', 'Grid', 'Dotted', 'Cornell', 'Planner'].map((p, i) => `<button class="lb-paper {{ ${A.on('paper', p)} }}" onClick="{{ ${A.x({ paper: p })} }}"><span class="page paper-${['blank', 'lined', 'grid', 'dotted', 'lined', 'dotted'][i]}" style="--gap:10px"></span><small>${p}</small></button>`).join('')}</div>`, actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Create', onClick: A.x({ dlg: null, $toast: 'Opens Lecture 15' }) }] })}
${SC.dialog(A, { key: 'rename', title: 'Rename', body: SC.field('Name', 'Lecture 14 — Thermodynamics'), actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Rename', onClick: A.x({ dlg: null, $toast: 'Renamed' }) }] })}
${SC.dialog(A, { key: 'lock', icon: 'lock', title: 'Lock this notebook?', text: 'It opens with your fingerprint, face or screen lock. The first lock sets up the library password once; keep the recovery code somewhere safe.', actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Lock', onClick: A.x({ dlg: null, $toast: 'Locked. Opens with your screen lock.' }) }] })}
${SC.dialog(A, { key: 'damaged', icon: 'error', title: 'Lecture 12.inkj could not be read', text: 'The file ends early, probably from an interrupted copy. Inkstead kept it untouched. The last good version is from 2 Dec.', actions: [{ label: 'Close', onClick: 'H.closeAll' }, { label: 'Restore 2 Dec version', onClick: A.x({ dlg: null, st: 'normal', $toast: 'Restored' }) }] })}
<sc-if value="{{ S.drop }}" hint-placeholder-val="{{ false }}"><div class="lb-drop m-a-fade">${ms('picture_as_pdf', 48)}<b class="m-titleL">Drop to add Problem set 7.pdf</b><span class="m-bodyM">From Files · ChromeOS and split-screen drag and drop</span></div></sc-if>`;

  const body = SC.frame(A, { active: 'notes', fab, overlay, raw: `<div class="sc-main" style="inset:32px 0 ${A.phone ? 100 : 0}px ${A.tab ? 296 : A.tabP ? 96 : 0}px">${A.phone ? '' : `<div class="lb-wtop">${top}</div>`}${A.phone ? `${top}<div class="lb-under">${content}</div>` : `<div class="sc-main sc-scroll lb-wmain"><div class="sc-zoom {{ bigCls }}">${content}</div></div>`}${selBar}</div>`, onNew: A.h('newM', { menu: 'new' }), onFolder: (k) => (k === 'physics' ? A.x({ view: 'physics' }) : null), folder: '{{ none }}' });

  const ids = ITEMS.map((x) => x[0]);
  const logic = `
  flipLayout() { this.setState({ layout: this.state.layout === 'list' ? 'grid' : 'list' }); }
  areaMore(s) {
    const k = s.kind || 'all'; const KV = {}; ${JSON.stringify(KINDS.map((x) => x[0]))}.forEach((x) => { KV[x] = k === 'all' || k === x; });
    const sel = s.sel || []; const SEL = {}, OPEN = {};
    ${JSON.stringify(ids)}.forEach((id) => { SEL[id] = sel.indexOf(id) >= 0 ? 'lb-on' : (s.selecting ? 'lb-sel' : '');
      OPEN[id] = () => { const st = this.state; if (st.selecting) { const c = (st.sel || []).slice(); const i = c.indexOf(id); if (i >= 0) c.splice(i, 1); else c.push(id); this.setState({ sel: c }); } else this.setState(this.applyPatch({ opening: id, openClose: false, $toast: id === 'ch3' || id === 'pset6' ? 'Opens the PDF' : 'Opens the notebook' })); }; });
    const titles = ${JSON.stringify(Object.fromEntries(ITEMS.map((x) => [x[0], x[1]])))};
    const kinds = ${JSON.stringify(Object.fromEntries(ITEMS.map((x) => [x[0], x[2]])))};
    // Container transform (kit/motion.js): the tapped tile grows into the document's first page; back reverses it.
    const op = s.opening; const paper = { notebook: 'paper-lined', note: 'paper-plain', pdf: 'paper-plain', epub: 'paper-plain', recording: 'paper-plain' }[kinds[op]] || 'paper-lined';
    const subs = ${JSON.stringify(Object.fromEntries(ITEMS.map((x) => [x[0], x[3] ? L.folderName(x[3]) : 'Library'])))};
    const openV = { openOn: !!op, openTitle: titles[op] || '', openSub: subs[op] || '', openCls: s.openClose ? 'lb-closing' : '', openPaper: 'page ' + paper + ' lb-paper' };
    return { ...openV, KV, SEL, OPEN, anyCtx: !!s.ctx, ctxTitle: titles[s.ctx] || '', selText: sel.length ? sel.length + ' selected' : 'Select items', layoutIcon: s.layout === 'list' ? 'grid_view' : 'view_agenda',
      pdfAllCls: s.pdfAll ? 'on' : '', fabShown: !s.selecting && !s.menu, lbOn: 'on' };
  }`;
  const css = L.CSS + `
.lb-wtop{position:absolute;inset:0 0 auto 0;padding:12px 28px 0;z-index:5;background:var(--m-cv)}
.lb-wmain{inset:72px 0 0 0}
.lb-wmain .sc-tpage{padding-top:8px}
.lb-sbar{position:absolute;inset:0 0 auto 0;padding:8px 16px;z-index:5;background:var(--m-cv)}
.lb-sync{width:100%;border:0;text-align:start;font:inherit;cursor:pointer}.lb-sync .t b{font-weight:600}
.lb-fl{background:transparent!important}
.lb-under{position:absolute;inset:72px 0 0 0}
.lb-under .sc-view{top:0}
.lb-idx{gap:12px;padding:8px 8px 8px 18px;margin-bottom:4px}
.lb-tools{overflow-x:auto;${A.phone ? 'margin:0 -16px;padding:0 16px' : ''}}
.lb-tools .sc-chips{flex-wrap:nowrap;width:max-content}
.lb-hs{display:flex;gap:16px;overflow-x:auto;${A.phone ? 'margin:0 -16px;padding:0 16px' : ''}}
.lb-ft{position:relative;display:block;width:132px;height:104px;--card:var(--m-cd,var(--m-s1));--sep:var(--m-olv)}
.lb-ft text.ar-only{display:none}.lb-ft text.lat-only:lang(ar){display:none}.lb-ft text.ar-only:lang(ar){display:inline}
.lb-shb{position:absolute;inset-inline-end:8px;bottom:26px;display:inline-flex;align-items:center;gap:3px;padding:2px 7px;border-radius:999px;background:rgba(255,255,255,.22);color:#fff;font-size:11px;font-weight:600}
.an[data-eink=on] .lb-ft svg path{fill:#fff;stroke:#000;stroke-width:1.5}.an[data-eink=on] .lb-ft text{fill:#000}
.lb-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(${tw + 8}px,1fr));gap:18px 14px}
.lb-cell{position:relative;display:flex;flex-direction:column;align-items:flex-start;gap:2px;min-width:0;cursor:default;border-radius:12px;padding:6px;margin:-6px;transition:background-color 160ms}
.lb-cell .tile{margin-bottom:6px}
.lb-open{position:absolute;inset:0;z-index:60;background:var(--m-s);display:flex;flex-direction:column}
.lb-open .m-tab{background:var(--m-s)}
.lb-paper{flex:1;margin:0;border-radius:0;--gap:30px;--top:40px}
.lb-edge{top:96px}
.lb-closing{animation:lb-close 220ms cubic-bezier(.3,0,.8,.15) forwards}
@keyframes lb-close{to{transform:scale(.92);opacity:0;border-radius:28px}}
.an[data-motion=reduced] .lb-closing{animation:m-fade 150ms linear reverse forwards}
.lb-cell .sc-tt,.lb-cell .sc-tm{width:100%}
.lb-more{position:absolute !important;top:0;inset-inline-end:0;opacity:0}
.lb-cell:hover .lb-more{opacity:1}
.lb-selck{position:absolute;top:12px;inset-inline-start:12px;width:24px;height:24px;border-radius:50%;background:var(--m-s);box-shadow:inset 0 0 0 2px var(--m-onv);display:none;align-items:center;justify-content:center;color:transparent}
.lb-sel .lb-selck,.lb-on .lb-selck{display:flex}
.lb-on{background:var(--m-sc)}
.lb-on .lb-selck{background:var(--m-p);box-shadow:none;color:var(--m-onp)}
.lb-row.lb-on{background:var(--m-sc)}
.lb-thumb{width:40px;height:52px;position:relative;flex:none}
.lb-selbar{position:absolute;inset:0 0 auto 0;height:64px;display:flex;align-items:center;gap:4px;padding:0 4px;background:var(--m-sc);color:var(--m-onsc);z-index:40}
.lb-ch{display:flex;flex-direction:column;gap:10px}
.lb-all{margin-top:14px;gap:12px;text-align:start}
.lb-papers{display:grid;grid-template-columns:repeat(3,1fr);gap:10px;margin-top:14px}
.lb-paper{display:flex;flex-direction:column;align-items:center;gap:4px;padding:6px;border-radius:12px}
.lb-paper .page{display:block;width:100%;height:64px;border-radius:6px;box-shadow:inset 0 0 0 1px var(--m-olv)}
.lb-paper.on{background:var(--m-sc)}
.lb-paper small{font-size:12px}
.lb-drop{position:absolute;inset:40px;z-index:99;border-radius:28px;border:3px dashed var(--m-p);background:color-mix(in srgb,var(--m-pc) 85%,transparent);color:var(--m-onpc);display:flex;flex-direction:column;align-items:center;justify-content:center;gap:10px;text-align:center}`;
  return SC.build(A, { title: 'Library', body, logic, css, state: { view: A.phone ? 'home' : 'all', kind: 'all', layout: 'grid', sort: 'edited', indexing: true, selecting: false, sel: [], ctx: null, pdfas: 'write', paper: 'Lined' } });
}

const coverage = L.cov('Library', [
  ['All notes with kind filters, grid or list, sort', 'library (list, sort)', 'Library › chips, Sort menu, Grid or list'],
  ['Folders and sub-folders from the drawer or rail', 'library (folders)', 'Library › drawer Physics 201 → folder page with sub-folder chips'],
  ['Empty folder', 'library (folders)', 'Library › New › Folder → Exam prep'],
  ['New: notebook with paper, note, PDF, scan, recording, folder', 'library (create)', 'Library › FAB menu (FAB in the rail on medium width)'],
  ['Open a PDF from the Android file picker (ACTION_OPEN_DOCUMENT)', 'pdf (import, SAF)', 'Library › New › PDF from Files → picker'],
  ['Open a new PDF to read or to write on (companion notebook), use for all PDFs', 'pdf (companion notebook)', 'Library › Open this PDF as dialog'],
  ['Tile menu by long press or right-click with Ctrl shortcuts', 'library (actions)', 'Library › tile ⋮ / right-click (ChromeOS): Open in new window Ctrl+Shift+N, Rename F2, Delete'],
  ['Multi-select with contextual action bar: move, share, pin, delete', 'library (batch)', 'Library › Select'],
  ['Move to a folder', 'library (move)', 'Library › Move to sheet'],
  ['Share or export through the Android sharesheet', 'export', 'Library › Share… → format → Android sharesheet'],
  ['Lock a notebook with the screen lock; first lock sets up the library password', 'crypto (vault, NotebookAccess)', 'Library › tile menu › Lock notebook…'],
  ['Encrypt a folder', 'encryption', 'Library › folder ⋮ › Encrypt this folder…'],
  ['Open tabs on this device only, split view on tablets', 'workspace', 'Library › Open tabs sheet'],
  ['Index progress with handwriting search (wavy progress)', 'search (index)', 'Library › Updating index banner'],
  ['Drop a PDF from another app (ChromeOS, split screen)', 'pdf (import)', 'Library › More › Simulate drop → overlay → choice'],
  ['Library switcher (own and shared libraries)', 'share (libraries)', 'Library (phone) › account button menu'],
  ['Damaged file is kept untouched with restore', 'history (versions)', 'Library › state Error › Details', 'error'],
  ['Folder access lost (persisted URI permission revoked) and re-granted', 'library (root, SAF)', 'Library › state No permission → Choose the folder again', 'denied'],
  ['Empty library', 'library', 'Library › state Empty', 'empty'],
]);
module.exports = { build, coverage, portrait: true };
