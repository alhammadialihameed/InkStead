// Boards: Components, Ink and pen tray, Glow, Navigation, Patterns, Motion.
'use strict';
const { T, S, board, card, grid, lab, ul, tl, tbl, frame, scaled, build } = require('./common');
const M = require('./minis');
const W = require('../kit/words');
const P = require('../kit/paths');
const K = require(P.LUMEN_KIT + '/ink');
const B = require(P.LUMEN_KIT + '/brand');

const row = (inner, gap = 16, extra = '') => `<div style="display:flex;gap:${gap}px;align-items:center;flex-wrap:wrap${extra}">${inner}</div>`;
// A device frame fitted to the width it gets.
const fr = (w, h, inner, o) => scaled(w, h, 1, frame(w, h, inner, o));
const sub = (t) => `<div class="m-titleS m-v" style="margin:20px 0 10px">${t}</div>`;

// ---------- Components ----------
function components() {
  const buttons = `${row(['filled', 'tonal', 'outlined', 'elevated', 'text'].map((k) => S.btn(k === 'filled' ? 'Continue reading' : k === 'tonal' ? 'Import' : k === 'outlined' ? 'Rename' : k === 'elevated' ? 'Share' : 'Show all', { kind: k })).join('') + S.btn('Delete', { kind: 'danger' }) + S.btn('New', { disabled: true }))}
${sub('Sizes XS 32, S 40 and M 56 dp. Round by default, square on request; a press morphs the corners.')}${row(S.btn('Start', { size: 'xs' }) + S.btn('Start') + S.btn('Start', { size: 'm', icon: 'play_arrow' }) + S.btn('Start', { sq: true }) + S.btn('Start', { size: 'm', sq: true }))}`;
  const groups = `${sub('Connected button group, from B: one choice of Write, Type or Photo')}
<div class="m-cbg" role="group" aria-label="New entry">${[['Write', 'stylus', 'gW', 'pickW'], ['Type', 'title', 'gT', 'pickT'], ['Photo', 'photo_camera', 'gP', 'pickP']].map(([l, i, on, c]) => `<button class="m-btn tonal {{ ${on} }}" onClick="{{ ${c} }}">${S.ms(i, 18)}<span>${l}</span></button>`).join('')}</div>
${sub('Standard button group: independent actions')}${S.bgroup([{ label: 'Undo', icon: 'undo' }, { label: 'Redo', icon: 'redo' }, { label: 'Add page', icon: 'note_add' }])}`;
  const fabs = `${row(S.fab({ icon: 'edit', aria: 'New' }) + S.fab({ label: 'New', icon: 'edit' }) + S.fab({ icon: 'edit', size: 'l', aria: 'New' }) + S.fab({ icon: 'add', kind: 'primary', aria: 'Add' }), 24)}
${sub('FAB menu: New opens up to six actions. Tap the FAB.')}
<div style="position:relative;height:380px;border-radius:20px;background:var(--m-s1);overflow:hidden">
<sc-if value="{{ fabOpen }}" hint-placeholder-val="{{ false }}"><div class="m-scrim m-a-fade" onClick="{{ closeFab }}" style="background:color-mix(in srgb,var(--m-s) 60%,transparent)"></div>${S.fabMenu({ items: [{ icon: 'stylus_note', label: 'New notebook' }, { icon: 'article', label: 'New note' }, { icon: 'picture_as_pdf', label: 'Import PDF or book' }, { icon: 'document_scanner', label: 'Scan pages' }, { icon: 'mic', label: 'Record' }], onClose: 'closeFab', style: 'position:absolute;inset-inline-end:20px;bottom:20px' })}</sc-if>
<sc-if value="{{ fabShut }}" hint-placeholder-val="{{ true }}">${S.fab({ label: 'New', icon: 'edit', onClick: 'openFab', style: 'position:absolute;inset-inline-end:20px;bottom:20px' })}</sc-if></div>`;
  const ibs = row(S.ib('bookmark', 'Bookmark') + S.ib('bookmark', 'Bookmarked', { on: true, f: 1 }) + S.ib('share', 'Share', { cls: 'filled' }) + S.ib('mic', 'Record', { cls: 'tonal' }) + S.ib('more_vert', 'More', { cls: 'outlined' }) + S.ib('redo', 'Redo', { disabled: true }) + S.ib('tune', 'Filters', { cls: 'tonal sq' }), 8);
  const chips = `${sub('Filter chips. Tap them.')}<div class="m-chips">${['Notebooks', 'Notes', 'PDFs', 'Books', 'Recordings'].map((k, i) => S.chip(k, { on: `c${i}`, onClick: `fc${i}` })).join('')}</div>
${sub('Assist and input chips')}<div class="m-chips">${S.chip('Add to calendar.txt', { kind: 'assist', icon: 'event' })}${S.chip('carnot', { kind: 'input' })}${S.chip('Physics 201', { kind: 'input', icon: 'folder', iconC: T.folders.physics.dot })}${S.chip('Summarise this page', { kind: 'assist', icon: 'auto_awesome', iconC: 'var(--m-ter)' })}</div>`;
  const switches = `${S.list([{ title: 'Draw with finger', sub: 'Pen draws, finger scrolls when off', toggle: 'sw1', onToggle: 'flip1' }, { title: 'AI features', sub: 'Labelled AI; core flows work without', ai: true, toggle: 'sw2', onToggle: 'flip2' }, { title: 'Sync over mobile data', toggle: false }])}
${sub('Sliders: thick track, bar handle, stop dot')}${row(S.ms('line_weight', 22, { c: 'var(--m-onv)' }) + S.slider(0.42, { label: 'Pen width', style: 'max-width:420px;flex:1;min-width:0' }), 12, ';flex-wrap:nowrap')}${row(S.ms('format_size', 22, { c: 'var(--m-onv)' }) + S.slider(0.7, { label: 'Text size', style: 'max-width:420px;flex:1;min-width:0' }), 12, ';flex-wrap:nowrap')}`;
  const lists = `${grid('1fr 1fr', `<div><div class="m-titleS m-v" style="margin-bottom:10px">Segmented list, from B</div>${S.list([{ icon: 'history', iconBg: 'var(--m-s3)', title: 'Recent', chevron: true }, { icon: 'push_pin', iconBg: 'var(--m-s3)', title: 'Pinned', value: 6, chevron: true }, { icon: 'description', iconBg: 'var(--m-pc)', iconC: 'var(--m-onpc)', title: 'All notes', value: 48, chevron: true, on: true }])}</div>
<div><div class="m-titleS m-v" style="margin-bottom:10px">Folders</div>${S.list(S.FOLDERS.map(([k, n, c]) => ({ lead: `<span class="lead">${S.folderIcon(k, 26)}</span>`, title: n, value: c, chevron: true })))}</div>`, 20)}`;
  const bars = `${fr(412, 64, S.topBar({ nav: { label: 'Back' }, title: 'Lecture 14 — Thermodynamics', sub: 'Physics 201 · Page 3 of 12', actions: [{ icon: 'undo', label: 'Undo' }, { icon: 'mic', label: 'Record' }, { icon: 'more_vert', label: 'More' }] }), { style: 'border-radius:16px;overflow:hidden' })}${lab('Small top app bar, in editors')}
<div style="height:16px"></div>${fr(412, 190, S.largeBar({ over: 'Tuesday 9 December', title: 'Today', actions: [{ icon: 'search', label: 'Search' }, { icon: 'account_circle', label: 'My library' }] }), { style: 'border-radius:16px;overflow:hidden' })}${lab('Large flexible top app bar for top-level places; it collapses to small on scroll')}
<div style="height:16px"></div>${S.searchBar({ lead: 'brand', trailing: [{ icon: 'mic', label: 'Search by voice' }, { icon: 'settings', label: 'Settings' }] })}${lab('Search app bar, on the phone in Notes')}`;
  const tabs = `${S.tabs([{ label: 'Pages', on: 'tPages', onClick: 'goPages' }, { label: 'Highlights', on: 'tHl', onClick: 'goHl' }, { label: 'Bookmarks', on: 'tBm', onClick: 'goBm' }])}<div class="m-bodyM m-v" style="padding:12px 4px">{{ tabText }}</div>`;
  const progress = `${row(`<div>${S.wavy(0.62, 300, { id: 'cp', label: 'Updating index' })}${lab('Wavy linear, from B: index and import')}</div><div style="width:300px">${S.linear(0.62)}${lab('Flat linear: reduced motion and e-ink')}</div>`, 40)}
<div style="height:16px"></div>${row(`<div style="text-align:center">${S.circular(0.62, 48)}${lab('Circular')}</div><div style="text-align:center">${S.wavyRing(0.62, 52)}${lab('Wavy circular, in Study')}</div><div style="text-align:center">${S.loading(48)}${lab('Loading indicator')}</div><div style="text-align:center">${S.loading(48, { contained: true })}${lab('Contained, for pull to refresh')}</div><div style="text-align:center"><span style="position:relative;display:inline-block">${S.ms('style', 28)}<span class="m-badge" style="position:absolute;top:-4px;inset-inline-start:18px">23</span></span>${lab('Badge')}</div>`, 36)}`;
  const tips = `${row(`<div style="text-align:center">${S.ib('bookmark', 'Bookmark this page')}<div>${S.tooltip('Bookmark this page')}</div>${lab('Plain tooltip')}</div>
${S.richTooltip({ title: 'Pen draws, finger scrolls', text: 'Two fingers tap to undo, three to redo. Tap the active pen again for its settings.', actions: [{ label: 'Got it' }, { label: 'Draw with finger' }] })}`, 32, ';align-items:flex-start')}`;
  const menus = `<div style="position:relative;height:420px">${S.ib('more_vert', 'More', { onClick: 'toggleMenu', cls: 'outlined' })}
<sc-if value="{{ menuOn }}" hint-placeholder-val="{{ true }}">${S.menu([{ icon: 'edit_square', label: 'Rename' }, { icon: 'content_copy', label: 'Duplicate' }, { icon: 'drive_file_move', label: 'Move' }, { icon: 'keep', label: 'Pin', on: true }, { gap: true }, { icon: 'share', label: 'Share', key: 'Ctrl+Shift+S' }, { icon: 'download', label: 'Export' }, { gap: true }, { icon: 'delete', label: 'Delete', danger: true, onClick: 'askDelete' }], { cls: 'm-a-pop', style: 'position:absolute;top:52px;inset-inline-start:0;transform-origin:top left' })}</sc-if></div>`;
  const snack = `${S.snackbar({ text: 'Moved to Trash', action: 'Undo', close: true })}<div style="height:12px"></div>${S.snackbar({ text: 'Synced · 3 devices' })}`;
  const dialogs = row(S.dialog({ icon: 'delete', title: 'Delete Lecture 14?', text: 'It moves to Trash for 30 days. Ink, audio and highlights go with it.', actions: [{ label: 'Cancel' }, { label: 'Delete' }], style: 'width:340px' }) + S.dialog({ title: 'Rename', body: `<div style="height:56px;border-radius:4px 4px 0 0;background:var(--m-s4);border-bottom:2px solid var(--m-p);padding:8px 16px;box-sizing:border-box"><div class="m-bodyS m-pt">Name</div><div class="m-bodyL">Lecture 14 — Thermodynamics</div></div>`, actions: [{ label: 'Cancel' }, { label: 'Rename' }], style: 'width:340px' }), 24, ';align-items:flex-start');
  const sheet = (body) => fr(412, 560, `<div style="position:absolute;inset:0;padding:16px">${M.hero()}</div>${S.bottomSheet({ title: 'Paper', body })}`, { style: 'border-radius:20px;overflow:hidden' });
  const sheets = row(`<div style="flex:1;min-width:0;max-width:412px">${sheet(`<div style="padding:0 24px 8px">${S.list([{ icon: 'check_box_outline_blank', title: 'Blank' }, { icon: 'reorder', title: 'Lined', on: true }, { icon: 'more_horiz', title: 'Dotted' }, { icon: 'grid_on', title: 'Grid' }])}</div>`)}${lab('Bottom sheet, compact width')}</div>
<div style="flex:1;min-width:0;max-width:560px">${fr(560, 560, `<div style="position:absolute;inset:0;padding:20px">${M.hero()}</div>${S.sideSheet({ title: 'Pen settings', body: `<div style="padding:0 24px">${sub('Width')}${S.slider(0.42, { label: 'Pen width' })}${sub('Pressure')}${S.slider(0.6, { label: 'Pressure' })}<div style="height:12px"></div>${S.list([{ title: 'Draw with finger', toggle: false }])}</div>` })}`, { style: 'border-radius:20px' })}${lab('Side sheet, medium width and up')}</div>`, 24, ';align-items:flex-start');
  const pickers = row(S.datePicker({ first: 1, sel: 9, today: 9 }) + S.timePicker(), 24, ';align-items:flex-start');
  const body = `${grid('1fr 1fr', card('Buttons', '', buttons) + card('Button groups', '', groups))}
${grid('1fr 1fr', card('FAB, extended FAB, large FAB', '', fabs) + card('Icon buttons and chips', '48 dp target, 40 dp visual; 56 dp in e-ink.', ibs + chips))}
${grid('1fr 1fr', card('Switches and sliders', '', switches) + card('Lists', 'Segmented lists replace grouped lists everywhere (Settings, Library, sheets).', lists))}
${grid('1fr 1fr', card('Top app bars and search', '', bars) + card('Tabs and progress', '', tabs + '<div style="height:20px"></div>' + progress))}
${grid('1fr 1fr', card('Tooltips', 'Rich tooltip replaces the Apple popover for tips.', tips) + card('Menus and snackbars', 'Menus: 16 dp corners, grouped with gaps, selected item tinted. Ctrl shortcuts shown on keyboards.', menus + snack))}
${card('Dialogs', 'Short confirmations only; forms open as full-screen dialogs on compact and as dialogs from medium.', dialogs)}
${card('Sheets', 'Bottom sheet on compact; side sheet from medium (600 dp). Both follow predictive back.', sheets)}
${card('Date and time pickers', 'Calendar entries (calendar.txt) and reminders. The time field is always left-to-right.', pickers)}`;
  const logic = `vals() { const s = this.state; const t = s.tab || 'pages';
    return { gW: s.g === 'W' ? 'on' : '', gT: s.g === 'T' ? 'on' : '', gP: s.g === 'P' ? 'on' : '', pickW: this.on({ g: 'W' }), pickT: this.on({ g: 'T' }), pickP: this.on({ g: 'P' }),
      fabOpen: !!s.fab, fabShut: !s.fab, openFab: this.on({ fab: true }), closeFab: this.on({ fab: false }),
      ${[0, 1, 2, 3, 4].map((i) => `c${i}: (s.chips || [1,0,0,0,0])[${i}] ? 'on' : '', fc${i}: () => { const a = (this.state.chips || [1,0,0,0,0]).slice(); a[${i}] = a[${i}] ? 0 : 1; this.setState({ chips: a }); }`).join(',\n      ')},
      sw1: s.sw1 ? 'on' : '', sw2: s.sw2 === false ? '' : 'on', flip1: this.toggle('sw1'), flip2: () => this.setState({ sw2: s.sw2 === false }),
      tPages: t === 'pages' ? 'on' : '', tHl: t === 'hl' ? 'on' : '', tBm: t === 'bm' ? 'on' : '', goPages: this.on({ tab: 'pages' }), goHl: this.on({ tab: 'hl' }), goBm: this.on({ tab: 'bm' }),
      tabText: t === 'pages' ? '12 pages · page 3 open' : t === 'hl' ? '3 highlights since yesterday' : '2 bookmarks',
      menuOn: s.menu !== false, toggleMenu: () => this.setState({ menu: s.menu === false }), askDelete: this.on({ menu: false }) }; }`;
  return build('DS-Components.dc.html', { title: 'Lumen Android · Components', h: 4200, state: { g: 'W', fab: true }, logic, body: board({ title: 'Components', intro: 'Material 3 Expressive components in Lumen colours and type. Buttons are round and morph toward square on press; lists are segmented; progress can be wavy.', body }) });
}

// ---------- Ink and pen tray ----------
const PEN_NAMES = { fountain: 'Fountain pen', ballpoint: 'Ballpoint', pencil: 'Pencil', brush: 'Brush', marker: 'Marker', highlighter: 'Highlighter', calligraphy: 'Calligraphy', eraser: 'Eraser', lasso: 'Lasso', ruler: 'Ruler', shapes: 'Shapes' };
function inkTray() {
  const CW = 1264, CH = 760;
  // The same draggable tray the screens use (kit/shell.js trayDock): drag the grip, it springs to the nearest edge or floats.
  const trays = S.trayDock({ v: 'pt', dev: 'tablet' });
  const canvas = scaled(CW, CH, 1, `<div style="position:relative;width:${CW}px;height:${CH}px;border-radius:20px;overflow:hidden;box-shadow:inset 0 0 0 1px var(--m-olv)">
<div class="page paper-lined" style="position:absolute;inset:0;--gap:34px"><div style="position:absolute;inset:0" ${K.INK_SURFACE_ATTRS('ink')}>${K.INK_SVG(CW, CH, 'ink')}</div></div>
<div class="m-chips" style="position:absolute;inset:16px auto auto 16px">{{ fingerChip }}</div>${trays}
<sc-if value="{{ wheelOn }}" hint-placeholder-val="{{ false }}"><div class="m-menu m-a-pop" style="position:absolute;inset:auto auto 110px 50%;transform:translateX(-50%);min-width:0;width:auto;flex-direction:row;flex-wrap:wrap;max-width:320px;padding:10px;gap:8px">${T.ink.map((x) => `<button class="m-ib" style="width:36px;height:36px" aria-label="${x.name}" onClick="{{ pt.pick_${x.id} }}"><i style="display:block;width:26px;height:26px;border-radius:50%;background:${x.light}"></i></button>`).join('')}</div></sc-if></div>`);
  const ctl = `<div class="ds-tw" style="margin-bottom:16px"><span class="m-labelL m-v">Dock</span><div class="m-cbg">${[['bottom', 'Bottom'], ['left', 'Left'], ['right', 'Right'], ['top', 'Top'], ['float', 'Floating']].map(([d, t]) => `<button class="m-btn tonal xs {{ pt.d_${d} }}" onClick="{{ pt.dock_${d} }}">${t}</button>`).join('')}</div>
${S.btn('Collapse', { kind: 'outlined', size: 'xs', icon: 'expand_more', onClick: 'pt.collapse' })}${S.btn('Open', { kind: 'outlined', size: 'xs', icon: 'expand_less', onClick: 'pt.expand' })}${S.btn('Undo', { kind: 'outlined', size: 'xs', icon: 'undo', onClick: 'bar.undo' })}${S.btn('Clear', { kind: 'outlined', size: 'xs', icon: 'delete', onClick: 'bar.clear' })}
<span class="m-labelL m-v" style="margin-inline-start:12px">Draw with finger</span><button class="m-sw {{ pt.fingerCls }}" role="switch" aria-label="Draw with finger" onClick="{{ pt.finger }}"><i>${S.ms('check', 16)}</i></button></div>`;
  const figs = `<div style="display:flex;gap:16px 22px;align-items:flex-end;flex-wrap:wrap">${['fountain', 'ballpoint', 'pencil', 'brush', 'marker', 'highlighter', 'calligraphy', 'eraser', 'lasso', 'ruler', 'shapes'].map((k) => `<div style="text-align:center;width:52px">${K.toolArt(k, S.inkHex({ fountain: 'a', ballpoint: 'b', pencil: 'g', brush: 'u', marker: 'r', highlighter: 'y', calligraphy: 'k' }[k] || 'a'), 30, 72)}<div class="ds-lab">${PEN_NAMES[k]}</div></div>`).join('')}</div>`;
  const behaviour = ul([tl('Same behaviour as Apple.', 'Drag the grip: the tray follows the finger, snaps to an edge (bottom, top, left or right) when let go within 48 dp of it, or stays floating where it was dropped. Left and right are physical: the tray follows the writing hand and does not mirror in Arabic. It turns between horizontal and vertical as it changes sides, collapses to a mini pen that shows the current pen and colour, and shows colours inline next to the pens. The dock is kept per device class and synced, the same in every notebook.'),
    tl('Floating toolbar.', 'The Material 3 Expressive floating toolbar in surfaceContainerHigh, 34 dp corners when horizontal, 28 dp when vertical. No blur, no glass.'),
    tl('Active pen.', 'It rises out of the tray; tap it again for width, pressure and colour, in a side sheet from medium width and a bottom sheet on compact.'),
    tl('Draw with finger.', 'In the tray and in Settings, Pen and handwriting. Off: the pen draws, a finger scrolls and pinches. The core decides what a touch means (ADR 0001), never the platform.'),
    tl('Stylus button.', 'S Pen, USI and BOOX pens: hold for the eraser by default; change it in Settings. Palm rejection comes from the core arbiter.'),
    tl('Right to left.', 'Docks are logical: start is left in English and right in Arabic, so the tray mirrors with the layout. The order inside the tray follows the reading direction.'),
    tl('Compose.', 'A Box with Modifier.offset read from an Animatable<Offset>; pointerInput with detectDragGestures on the grip moves it, and on release animateTo the nearest anchor with spring(dampingRatio 0.8, stiffness 380). AnchoredDraggableState with the four edge anchors works too; floating is the drop point clamped to the window.')]);
  const eink = `<div class="an" data-theme="light" data-eink="on" style="background:transparent;display:flex;gap:24px;align-items:center;flex-wrap:wrap">${S.tray({ dock: 'bottom', active: 'fountain', color: 'a', kinds: ['fountain', 'ballpoint', 'highlighter', 'eraser', 'lasso'], colors: ['a', 'r', 'b'] })}${S.trayMini({ color: 'a' })}</div>`;
  const body = `${card('Pen tray on a live page', 'Draw on the page. Pens, colours, dock, collapse and Draw with finger all work. Drag the tray by its grip.', ctl + canvas)}
${grid('1.2fr 1fr', card('Behaviour', '', behaviour) + card('Pen figures', 'Lumen drawings, the same on every platform: content, not icons.', figs + '<div style="height:20px"></div><div class="m-titleS m-v" style="margin-bottom:10px">E-ink: greyscale, a black outline, no shadow, no motion</div>' + eink))}`;
  const logic = `vals() { const pt = this.trayVals('pad', { top: 20, bottom: 20, side: 20, key: 'pad' });
    return { ink: this.inkVals('pad'), bar: this.inkBar('pad'), pt,
      wheelOn: !!this.state.wheel, fingerChip: this.state.finger ? 'Finger draws' : 'Pen draws, finger scrolls' }; }`;
  return build('DS-Ink.dc.html', { title: 'Lumen Android · Ink and pen tray', h: 2000, ink: true, tray: true, state: { dock: 'bottom' }, logic, extraCss: '.ds-abs{position:absolute}', body: board({ title: 'Ink and pen tray', intro: 'Pens, ink and the tray are Lumen; the container is a Material 3 floating toolbar. Ink colours never follow dynamic colour.', body }) });
}

// ---------- Glow ----------
function glow() {
  const c = (over, title, subt, action, extra = '') => `<div class="m-card hero glow" style="padding:20px 22px;min-height:190px">${over ? `<div class="m-over">${over}</div>` : ''}<div class="m-headlineS" style="margin-top:6px">${title}</div><div class="m-bodyM m-v">${subt}</div><div style="display:flex;align-items:center;gap:12px;margin-top:16px">${action}</div>${extra}</div>`;
  const cards = `<div class="ds-g3 ds-g3-1" style="display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:20px">
<div>${M.hero({ style: 'min-height:190px' })}${lab('Today, hero card')}</div>
<div>${c('Study', '23 cards due', 'About 9 min · 3 decks · streak 12 days', S.btn('Start', { icon: 'play_arrow' }), `<span style="position:absolute;inset-inline-end:22px;top:22px">${S.wavyRing(0.62, 64)}</span>`)}${lab('Study, hero card')}</div>
<div>${c('Session complete', '23 cards reviewed', 'Next review tomorrow · streak 13 days', S.btn('Done') + S.btn('Review mistakes', { kind: 'tonal' }))}${lab('Study, session complete')}</div>
<div>${c('', 'Welcome to Inkstead', 'Your notes are plain files in a folder you choose.', S.btn('Choose a folder', { icon: 'folder_open' }), `<span style="position:absolute;inset-inline-end:22px;top:22px">${B.appIcon('arch', 56)}</span>`)}${lab('First run, welcome card')}</div>
<div>${c('Sync', 'Synced · 3 devices', 'End-to-end encrypted · last change 9:41', S.btn('Add a device', { kind: 'tonal', icon: 'add' }), `<span style="position:absolute;inset-inline-end:22px;top:22px">${S.ms('cloud_done', 40, { c: 'var(--m-ok)' })}</span>`)}${lab('Sync, status hero')}</div>
<div>${c('Settings · AI', 'AI is on, on this phone <span class="m-ai">AI</span>', 'Summaries and search help. Everything works without it.', S.btn('Turn off', { kind: 'tonal' }))}${lab('AI, intro and status hero')}</div></div>`;
  const never = `<div class="ds-g3 ds-g3-1" style="display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:20px">
<div class="m-card" style="padding:16px 18px"><div class="m-titleM">Lists, settings, menus</div><div class="m-bodyM m-v">Plain surfaces. No light behind rows or chips.</div></div>
<div class="m-card" style="padding:16px 18px"><div class="m-titleM">Pages, PDFs, books, ink</div><div class="m-bodyM m-v">Content is never lit; the page colour is sacred.</div></div>
<div class="m-card" style="padding:16px 18px"><div class="m-titleM">Sheets, dialogs, pen tray</div><div class="m-bodyM m-v">Floating parts use elevation and shape only.</div></div></div>`;
  const body = `${card('The six places', 'One soft blue light behind the one hero card of a top-level screen. Toggle Dark, Dynamic colour, More contrast and E-ink above to see how it behaves.', cards)}
${card('Never', '', never)}
${grid('1fr 1fr', card('Rules', '', ul(['At most one glow per screen, on the hero card only, at the Study strength.', 'The card is a Material card of 28 dp in surfaceContainerLow; the glow sits inside it, clipped by the shape.', 'With dynamic colour on, the glow follows the new primary; otherwise it is Lumen blue.', 'More contrast and e-ink: no glow; the card keeps its shape and outline.', 'The glow never moves. No pulsing, no parallax.'])) + card('Implementation note', '', `<p class="ds-note">Two radial gradients drawn behind the card content in primary at 36% and 18% alpha (40% and 20% in dark), clipped to the card shape. The geometry matches the Apple glow, so screenshots match.</p><p class="ds-mono no-tr" translate="no" dir="ltr" style="margin-top:8px">Modifier.drawBehind { drawCircle(Brush.radialGradient(...)) }</p>`))}`;
  return build('DS-Glow.dc.html', { title: 'Lumen Android · Glow', h: 1700, body: board({ title: 'Glow', intro: 'The Lumen light, carried over unchanged: one blue light, only behind the hero card in six places.', body }) });
}

// ---------- Navigation by width class ----------
function navigation() {
  const mediumScreen = () => `${S.statusBar()}<div style="position:absolute;top:32px;bottom:0;inset-inline-start:0;display:flex">${S.navRail({ active: 'today', onMenu: 'openDrw' })}</div>
<main style="position:absolute;inset-inline-start:96px;inset-inline-end:0;top:32px;bottom:0;padding:8px 24px;overflow:hidden">
${S.largeBar({ over: 'Tuesday 9 December', title: 'Today', actions: [{ icon: 'search', label: 'Search' }] })}<div style="display:flex;flex-direction:column;gap:14px">${M.hero()}
<div class="m-card" style="padding:14px 16px"><div class="m-titleM">Today's note</div><div class="m-bodyM m-v" style="margin-bottom:10px">Journal · Morning pages</div>${M.writeGroup()}</div>
${S.list([{ icon: 'style', iconBg: 'var(--m-pc)', iconC: 'var(--m-onpc)', title: '23 cards due', sub: 'About 9 min · 3 decks', chevron: true }, { icon: 'checklist', iconBg: 'var(--m-s3)', title: 'Tasks for today', value: '3', chevron: true }])}</div></main>
<sc-if value="{{ drwOpen }}" hint-placeholder-val="{{ false }}"><div class="m-scrim m-a-fade" onClick="{{ closeDrw }}"></div><div class="m-a-fade" style="position:absolute;top:0;bottom:0;inset-inline-start:0;display:flex">${S.drawer({ active: 'today', modal: true, onClose: 'closeDrw' })}</div></sc-if>`;
  // Phone in landscape: expanded width but compact height, so the rail and a small top app bar; content in two columns.
  const landscapeScreen = () => `${S.statusBar()}<div style="position:absolute;top:32px;bottom:0;inset-inline-start:0;display:flex">${S.navRail({ active: 'today', onMenu: 'openDrw' })}</div>
<main style="position:absolute;inset-inline-start:96px;inset-inline-end:0;top:32px;bottom:0;padding:0 24px;overflow:hidden">
${S.topBar({ title: 'Today', sub: 'Tuesday 9 December', actions: [{ icon: 'search', label: 'Search' }, { icon: 'account_circle', label: 'My library' }] })}
<div style="display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:16px;align-items:start">${M.hero()}
<div style="display:flex;flex-direction:column;gap:12px"><div class="m-card" style="padding:12px 16px"><div class="m-titleM">Today's note</div><div class="m-bodyM m-v" style="margin-bottom:8px">Journal · Morning pages</div>${M.writeGroup()}</div>
${S.list([{ icon: 'style', iconBg: 'var(--m-pc)', iconC: 'var(--m-onpc)', title: '23 cards due', sub: 'About 9 min · 3 decks', chevron: true }])}</div></div></main>
<sc-if value="{{ drwOpen }}" hint-placeholder-val="{{ false }}"><div class="m-scrim m-a-fade" onClick="{{ closeDrw }}"></div><div class="m-a-fade" style="position:absolute;top:0;bottom:0;inset-inline-start:0;display:flex">${S.drawer({ active: 'today', modal: true, onClose: 'closeDrw' })}</div></sc-if>`;
  const largeScreen = () => `${S.statusBar()}<div style="position:absolute;top:32px;bottom:0;inset-inline-start:0;display:flex">${S.drawer({ active: 'notes' })}</div>
<div style="position:absolute;inset-inline-start:296px;width:380px;top:32px;bottom:0;padding:12px 16px;box-sizing:border-box;overflow:hidden">${S.searchBar({})}<div class="m-headlineM" style="margin:18px 8px 12px">All notes</div>
${S.list([{ icon: 'stylus_note', iconBg: 'var(--m-s3)', title: 'Lecture 14 — Thermodynamics', sub: 'Physics 201 · 9:41', on: true }, { icon: 'picture_as_pdf', iconBg: 'var(--m-s3)', title: 'Ch. 3 — Kinetic theory', sub: 'PDF · page 12 of 38' }, { icon: 'menu_book', iconBg: 'var(--m-s3)', title: 'The Overstory', sub: 'Book · 41%' }, { icon: 'article', iconBg: 'var(--m-s3)', title: 'Thesis outline', sub: 'Thesis · yesterday' }, { icon: 'graphic_eq', iconBg: 'var(--m-s3)', title: 'Lab meeting', sub: 'Recording · 42 min' }])}</div>
<div style="position:absolute;inset-inline-start:676px;inset-inline-end:0;top:32px;bottom:0;padding:0 0 0 0;overflow:hidden;background:var(--m-s1)">${S.topBar({ title: 'Lecture 14 — Thermodynamics', sub: 'Physics 201 · Page 3 of 12', actions: [{ icon: 'open_in_full', label: 'Open full screen' }, { icon: 'share', label: 'Share' }, { icon: 'more_vert', label: 'More' }], style: 'background:var(--m-s1)' })}<div style="position:absolute;inset:64px 16px 16px 16px;border-radius:12px;overflow:hidden">${M.notebookPage(560, 680, { x: -10, y: -60 })}</div></div>`;
  const pick = T.widths.map((w) => w.id);
  const view = `<div style="position:relative;display:flex;justify-content:center;align-items:flex-start">
<sc-if value="{{ wCompact }}" hint-placeholder-val="{{ false }}"><div style="width:100%;max-width:313px">${scaled(412, 915, 0.76, frame(412, 915, M.phoneToday()))}</div></sc-if>
<sc-if value="{{ wLandscape }}" hint-placeholder-val="{{ false }}"><div style="width:100%;max-width:915px">${scaled(915, 412, 1, frame(915, 412, landscapeScreen()))}</div></sc-if>
<sc-if value="{{ wMedium }}" hint-placeholder-val="{{ false }}"><div style="width:100%;max-width:640px">${scaled(800, 1000, 0.8, frame(800, 1000, mediumScreen()))}</div></sc-if>
<sc-if value="{{ wExpanded }}" hint-placeholder-val="{{ true }}"><div style="width:100%;max-width:1127px">${scaled(1280, 800, 0.88, frame(1280, 800, M.tabletLibrary()))}</div></sc-if>
<sc-if value="{{ wLarge }}" hint-placeholder-val="{{ false }}"><div style="width:100%;max-width:1127px">${scaled(1280, 800, 0.88, frame(1280, 800, largeScreen()))}</div></sc-if></div>`;
  const ctl = `<div class="ds-tw" style="margin-bottom:20px"><div class="m-cbg" role="group" aria-label="Width class" style="flex-wrap:wrap;row-gap:4px">${T.widths.map((w) => `<button class="m-btn tonal {{ b_${w.id} }}" onClick="{{ go_${w.id} }}">${w.label}</button>`).join('')}</div><span class="m-bodyM m-v">{{ wInfo }}</span></div>`;
  const table = tbl(['Window class', 'Size', 'Typical devices', 'Navigation', 'New', 'Sheets'], T.widths.map((w) => [w.label, `<span class="no-tr" translate="no" dir="ltr">${w.range.replace('<', '&lt;').replace('>=', '&ge;')}</span>`, w.devices, w.nav, w.id === 'compact' ? 'Extended FAB; it collapses to a FAB on scroll' : w.id === 'medium' || w.id === 'landscape' ? 'FAB in the rail' : 'Extended FAB at the bottom end', w.id === 'compact' ? 'Bottom sheets, full-screen dialogs' : w.id === 'landscape' ? 'Bottom sheets up to 640 dp wide, dialogs' : 'Side sheets, dialogs']));
  const body = `${card('Pick a window class', 'On a device the board picks the class of that device. Medium and compact height: tap the menu button in the rail to open the modal drawer with the folders.', ctl + view)}
${card('Breakpoints', 'Jetpack WindowSizeClass from material3-adaptive. A compact height, a phone in landscape, wins over the width: rail, small top app bar, no large top app bar.', table)}
${grid('1fr 1fr', card('Places and order', '', ul(['Five places on every width, in the iPhone order: Today, Notes, Study, Tasks, Voice.', 'The drawer adds the library: Recent, Pinned, All notes, Folders, Tags and Trash, with the sync status and Settings at the bottom.', 'Settings opens from the top app bar of Notes on a phone and from the foot of the rail on medium width.', 'Badges: the Study due count only. Never a dot for sync.'])) + card('Foldables, ChromeOS, BOOX', '', ul(['Foldables: the layout follows the window class, not the device. In book posture an open fold puts list and detail on either side of the hinge.', 'ChromeOS and keyboards: Ctrl shortcuts, focus rings and hover states; a right click opens the same menu as a long press, and resizable windows step through the classes live.', 'BOOX Note and Tab, about 600 to 840 dp: medium layout with e-ink mode on and 56 dp targets.', 'Older Huawei phones with HarmonyOS 2 to 4 or EMUI: the same build without Google services; navigation is identical.'])))}`;
  const logic = `vals() { const w = this.state.w || ({ 'phone-p': 'compact', 'phone-l': 'landscape', 'tab-p': 'medium', 'tab-l': 'expanded' })[this.dsDevice()] || 'expanded'; const info = ${JSON.stringify(Object.fromEntries(T.widths.map((x) => [x.id, x.nav])))};
    const o = { wCompact: w === 'compact', wLandscape: w === 'landscape', wMedium: w === 'medium', wExpanded: w === 'expanded', wLarge: w === 'large', wInfo: info[w], drwOpen: !!this.state.drw, openDrw: this.on({ drw: true }), closeDrw: this.on({ drw: false }) };
    ${JSON.stringify(pick)}.forEach((k) => { o['b_' + k] = w === k ? 'on' : ''; o['go_' + k] = this.on({ w: k, drw: false }); }); return o; }`;
  return build('DS-Navigation.dc.html', { title: 'Lumen Android · Navigation', h: 2000, logic, body: board({ title: 'Navigation by width class', intro: 'One app, one set of components, sized by window class: the navigation bar on phones, the rail on medium windows and phones in landscape, the permanent drawer with the whole library from 840 dp, list and detail panes from 1200 dp.', body }) });
}

// ---------- Patterns ----------
function patterns() {
  const prev = M.phoneToday();
  const cur = M.phoneSettings();
  const pb = (stage) => {
    if (stage === 0) return frame(412, 915, cur);
    if (stage === 2) return frame(412, 915, prev);
    return frame(412, 915, `<div style="position:absolute;inset:0;filter:brightness(.92)">${prev}</div><div class="m-scrim" style="background:rgba(0,0,0,.18)"></div>
<div style="position:absolute;inset:0;transform:translateX(24px) scale(.9);transform-origin:50% 50%;border-radius:28px;overflow:hidden;box-shadow:0 12px 40px -8px rgba(0,0,0,.45);background:var(--m-s)">${cur}</div>
<div style="position:absolute;inset:440px auto auto 6px;width:40px;height:40px;border-radius:20px;background:var(--m-s3);display:flex;align-items:center;justify-content:center;box-shadow:0 2px 8px rgba(0,0,0,.25)">${S.ms('arrow_back', 22)}</div>`);
  };
  const back = `<div class="ds-stack" style="display:flex;gap:28px;align-items:flex-start">
<div style="display:grid;grid-template-columns:repeat(3,minmax(0,206px));gap:16px;flex:none">${[0, 1, 2].map((i) => `<div style="min-width:0">${scaled(412, 915, 0.5, pb(i))}${lab(['Settings open', 'Back in progress: the page scales to 90% and Today shows behind it', 'Released: back on Today'][i])}</div>`).join('')}</div>
<div style="flex:1;min-width:0">${ul(['Every screen supports predictive back on Android 14 and later; the app opts in with android:enableOnBackInvokedCallback in the manifest.', 'Sheets and dialogs shrink and follow the finger, then close; the drawer slides closed.', 'In the editor, back first closes the tray menu or a selection, then leaves the notebook. Saving is continuous, so there is no Save dialog.', 'Up, the arrow in the top app bar, goes to the parent place; back goes to the previous screen. They differ only after a deep link.', 'E-ink and reduced motion: no preview animation; the release jumps.'])}</div></div>`;
  const sheetsRule = tbl(['Need', 'Compact width', 'Medium width and up'], [['Choose one of a few, such as Paper or Sort', 'Bottom sheet', 'Menu, or a bottom sheet up to 640 dp wide'], ['Settings of a tool, such as Pen settings', 'Bottom sheet at half height', 'Side sheet of 360 dp'], ['A short form, such as Rename or New folder', 'Dialog', 'Dialog'], ['A long form, such as Add a device or Import', 'Full-screen dialog', 'Dialog of 560 dp, or a side sheet'], ['Confirm something destructive', 'Dialog with the verb on the button', 'Dialog'], ['Tell, with Undo', 'Snackbar', 'Snackbar']]);
  const nt = (x) => `<span class="no-tr" translate="no" lang="en" dir="ltr">${x}</span>`;
  const words = tbl(['On Apple', 'On Android', 'Where'], W.WORDS.map(([a, b, c]) => [nt(a), nt(b), c]));
  const body = `${card('Sheets, dialogs and snackbars', 'Which container for which job, by window class.', sheetsRule)}
${card('Predictive back', '', back)}
${card('Word table', 'The English words. Apple words never appear on Android; Dutch and Arabic use the system terms of their own language. Google Play is named only as one of the stores, and the app never depends on Google Play Services.', words)}
${card('Right to left and long text', '', '<p class="ds-note">Mirroring, Arabic type, digits, number agreement, long words and mixed direction have their own board: Languages and RTL.</p>')}`;
  return build('DS-Patterns.dc.html', { title: 'Lumen Android · Patterns', h: 3200, body: board({ wordsOk: true, title: 'Patterns', intro: 'Containers by window class, predictive back and the Android word table.', body }) });
}

// ---------- Motion ----------
// Spring values checked against androidx.compose.material3 1.4.0, the version Compose BOM 2026.06.01 (android/gradle/
// libs.versions.toml) pins: tokens/ExpressiveMotionTokens.kt and StandardMotionTokens.kt. In that version MotionScheme,
// MaterialTheme.motionScheme and MotionScheme.expressive() are internal, so the app keeps these values as its own tokens.
function motion() {
  const n = (t) => `<span class="no-tr" translate="no" dir="ltr">${t}</span>`;
  const v = (x) => n(`${x[0]} · ${x[1]}`);
  const E = T.springs.expressive, St = T.springs.standard;
  const sp = tbl(['Token', 'Expressive: damping · stiffness', 'Standard', 'Used for'], [
    ['spatialFast', E.spatialFast, St.spatialFast, 'Small parts: switch thumb, chips, FAB menu items, the shape morph of a pressed button.'],
    ['spatialDefault', E.spatialDefault, St.spatialDefault, 'Sheets, the pen tray dock, toolbar collapse, the navigation indicator.'],
    ['spatialSlow', E.spatialSlow, St.spatialSlow, 'Full screen: opening a notebook, container transform.'],
    ['effectsFast', E.effectsFast, St.effectsFast, 'Colour and opacity on press.'],
    ['effectsDefault', E.effectsDefault, St.effectsDefault, 'Theme switch, sync state, fades.'],
    ['effectsSlow', E.effectsSlow, St.effectsSlow, 'Wavy progress and the loading indicator.']].map(([k, e, st, u]) => [n(k), v(e), v(st), u]), { mono: [0, 1, 2] });
  const today = tbl(['In the app today', 'Damping · stiffness', 'Used by', 'Becomes'], [
    [n('springSnappy'), n('0.85 · 438.6'), 'Selection, rolling counts, swipe actions', n('spatialFast · 0.6 · 800')],
    [n('springSmooth'), n('1.0 · 195'), 'Sheets, panels, the recent shelf', n('spatialDefault · 0.8 · 380')],
    [n('springBouncy'), n('0.7 · 246.7'), 'Sticky notes, the study streak', n('spatialDefault · 0.8 · 380')]], { mono: [0, 1] });
  const map = tbl(['Lumen motion', 'Apple timing', 'Android token', 'Note'], T.motionMap.map(([a, b, c, d]) => [a, n(b), n(c), d]), { mono: [1, 2] });
  const demoFab = `<div style="position:relative;height:330px;border-radius:20px;background:var(--m-s1);overflow:hidden"><sc-if value="{{ run }}" hint-placeholder-val="{{ true }}">${S.fabMenu({ items: [{ icon: 'stylus_note', label: 'New notebook' }, { icon: 'article', label: 'New note' }, { icon: 'document_scanner', label: 'Scan pages' }, { icon: 'mic', label: 'Record' }], style: 'position:absolute;inset-inline-end:16px;bottom:16px' })}</sc-if></div>`;
  const demoSheet = fr(340, 330, `<div style="position:absolute;inset:0;padding:14px">${M.hero()}</div><sc-if value="{{ run }}" hint-placeholder-val="{{ true }}">${S.bottomSheet({ title: 'Paper', body: `<div style="padding:0 16px">${S.list([{ title: 'Lined', on: true }, { title: 'Dotted' }])}</div>` })}</sc-if>`, { style: 'border-radius:20px;overflow:hidden' });
  const demoBits = `<div style="display:flex;flex-direction:column;gap:22px;align-items:flex-start">
${S.list([{ title: 'Draw with finger', toggle: 'swOn', onToggle: 'flipSw' }], { style: 'width:300px;max-width:100%' })}
<div class="m-cbg">${['Write', 'Type', 'Photo'].map((l, i) => `<button class="m-btn tonal {{ g${i} }}" onClick="{{ pick${i} }}">${l}</button>`).join('')}</div>
<div style="display:flex;gap:24px;align-items:center;flex-wrap:wrap">${S.wavy(0.55, 220, { id: 'mo' })}${S.loading(44)}</div></div>`;
  const rules = ul([tl('Springs, not durations.', 'Spatial motion uses the expressive springs, colour and fades use the effects springs. Inkstead keeps the values as its own tokens (design/tokens, generated into Tokens.Motion) and calls spring() with them, because MotionScheme and MaterialTheme.motionScheme are internal in material3 1.4.0.'),
    tl('Interruptible.', 'A sheet or the tray follows the finger and settles from its current speed.'),
    tl('Remove animations.', 'The system setting, or Reduce motion in the app: spatial springs become 150 ms fades, wavy progress becomes the flat bar, and the loading indicator stops morphing.'),
    tl('E-ink.', 'No animation at all: state changes jump, and the screen refreshes once after the change.'),
    tl('Content never moves.', 'Pages, ink and text do not bounce.'),
    tl('Vibration.', 'A tick on a pen change and a dock snap; never on scroll.')]);
  const body = `${card('Spring tokens', 'Checked against androidx.compose.material3 1.4.0, the version that Compose BOM 2026.06.01 in android/ pins: ExpressiveMotionTokens and StandardMotionTokens.', sp)}
${grid('1fr 1fr', card('From the app today to the tokens', 'Tokens.Motion in inkdesign has three springs of its own. They move to the Material values; the tests in MotionTest change with them.', today) + card('Rules', '', rules))}
${card('From Lumen motions to Android', '', map)}
${card('Live', 'Replay runs the entrance again. Turn on Reduce motion or E-ink above to compare.', `<div class="ds-tw" style="margin-bottom:16px">${S.btn('Replay', { icon: 'replay', onClick: 'again' })}</div>${grid('1fr 340px 1fr', `<div>${demoFab}${lab('FAB menu: spatialFast, the items stagger')}</div><div>${demoSheet}${lab('Bottom sheet: spatialDefault')}</div><div>${demoBits}${lab('Switch thumb, connected group, wavy progress, loading indicator')}</div>`)}`)}`;
  const logic = `vals() { const s = this.state; const g = s.g == null ? 0 : s.g; return { run: this.state.run, again: () => this.replay('run'), swOn: s.sw ? 'on' : '', flipSw: this.toggle('sw'),
    g0: g === 0 ? 'on' : '', g1: g === 1 ? 'on' : '', g2: g === 2 ? 'on' : '', pick0: this.on({ g: 0 }), pick1: this.on({ g: 1 }), pick2: this.on({ g: 2 }) }; }`;
  return build('DS-Motion.dc.html', { title: 'Lumen Android · Motion', h: 2000, logic, body: board({ title: 'Motion', intro: 'Material 3 Expressive springs next to the Lumen motions they replace: physics where things move, quick fades where only colour changes.', body }) });
}

module.exports = { components, inkTray, glow, navigation, patterns, motion };
