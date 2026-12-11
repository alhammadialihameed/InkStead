// System boards part 2: Components, Icons, Ink.
'use strict';
// Tray pens = DS pen figures (gen/pen figureBar), never icon glyphs.
const PEN = require('../pen/pen');
const { page, S, icon, K, T, OUT, header, THEME_VALS, sect, cap, path } = require('./common');
const Th = require('../../kit/tiles');
const I = require('../../kit/icons');

const W = 1440;
const out = (n, html) => page.write(path.join(OUT, 'system', n + '.dc.html'), html);

// ---------------- Components ----------------
// Each panel renders the same set in a fixed theme. Interactive states live in state.<key>_<theme>.
function components() {
  const PW = 640;
  const lab = (t) => `<div class="sec" style="font:600 11px Inter;letter-spacing:.06em;text-transform:uppercase;margin:0 0 10px">${t}</div>`;
  const colHead = (cols) => `<div style="display:grid;grid-template-columns:minmax(56px,110px) repeat(${cols.length},minmax(0,1fr));gap:10px;margin-bottom:8px"><span></span>${cols.map((c) => `<span class="sec" style="font:600 11.5px Inter">${c}</span>`).join('')}</div>`;
  const grid = (label, cells) => `<div style="display:grid;grid-template-columns:minmax(56px,110px) repeat(${cells.length},minmax(0,1fr));gap:10px;align-items:center;margin-bottom:8px"><span style="font:500 13px Inter">${label}</span>${cells.map((c) => `<div>${c}</div>`).join('')}</div>`;
  const panel = (th) => {
    const k = (n) => `${n}_${th}`;
    const btn = (kind, label) => grid(label, [`<button class="btn btn-${kind}">Create</button>`, `<button class="btn btn-${kind} is-pressed" tabindex="-1">Create</button>`, `<button class="btn btn-${kind}" disabled>Create</button>`]);
    const buttons = `${lab('Buttons')}${colHead(['Default', 'Pressed', 'Disabled'])}${btn('filled', 'Filled')}${btn('tinted', 'Tinted')}${btn('gray', 'Gray')}${btn('plain', 'Plain')}${btn('danger', 'Danger')}
<div class="ds-wrap" style="display:flex;gap:10px;margin-top:6px;align-items:center"><button class="btn btn-filled btn-l">Large</button><button class="btn btn-dark">Dark</button><button class="btn btn-gray btn-s">Small</button><button class="btn btn-gray btn-icon" aria-label="Share">${icon('share', 20)}</button><button class="btn btn-filled btn-rect">Rectangle</button></div>`;
    const glass = `${lab('Glass controls over content')}<div style="position:relative;height:150px;border-radius:20px;overflow:hidden" class="page ds-tbhost">
<div aria-hidden="true" style="position:absolute;inset:0">${Th.scaled(K.lecturePage(2, 'ipad'), 1180, 820, 600, 417)}</div>
<div class="ds-tb" style="position:absolute;left:14px;top:14px;display:flex;gap:10px;align-items:center"><div class="glass" style="height:52px;display:flex;align-items:center;padding:0 4px"><button class="gbtn" aria-label="Pen">${icon('pen', 22)}</button><button class="gbtn on" aria-label="Lasso, selected">${icon('lasso', 22)}</button><button class="gbtn is-pressed" aria-label="Eraser, pressed" tabindex="-1">${icon('eraser', 22)}</button><span class="gsep"></span><button class="gbtn" disabled aria-label="Redo, unavailable">${icon('redo', 22)}</button></div>${S.glassBtn({ icon: 'plus', label: 'New', tint: true, size: 52 })}</div>
<div class="glass title-pill" style="position:absolute;left:14px;bottom:14px;height:48px"><button class="gbtn" aria-label="Back">${icon('back', 21, { sw: 2 })}</button><span class="tp-text"><span class="tp-title">Lecture 14</span><span class="tp-sub">Physics 201</span></span></div>
<div class="glass" data-tr style="position:absolute;right:14px;bottom:14px;height:48px;display:flex;align-items:center;gap:8px;padding:0 16px;font:600 13px Inter">${icon('cloud', 18)}<span>Synced</span></div></div>`;
    const controls = `${lab('Selection controls')}
<div class="ds-wrap" style="display:flex;align-items:center;gap:14px;margin-bottom:14px">${S.segmented([{ label: 'Grid', onClick: k('seg0'), on: k('segOn0') }, { label: 'List', onClick: k('seg1'), on: k('segOn1') }, { label: 'Columns', onClick: k('seg2'), on: k('segOn2') }], { style: 'width:280px' })}
<input type="checkbox" class="switch" aria-label="Switch A" checked="{{ ${k('swA')} }}" onChange="{{ ${k('flipA')} }}"><input type="checkbox" class="switch" aria-label="Switch B" checked="{{ ${k('swB')} }}" onChange="{{ ${k('flipB')} }}"><input type="checkbox" class="switch" aria-label="Switch, unavailable" disabled></div>
<div style="display:flex;align-items:center;gap:12px;margin-bottom:14px"><span style="color:var(--label2);display:flex">${icon('sun', 18)}</span><input type="range" class="slider" aria-label="Brightness" min="0" max="100" value="{{ ${k('sl')} }}" onInput="{{ ${k('slide')} }}" style="{{ ${k('slStyle')} }}"><span style="color:var(--label2);display:flex">${icon('sun', 22)}</span>
<div class="stepper"><button onClick="{{ ${k('dec')} }}" aria-label="Fewer">${icon('minus', 18, { sw: 2 })}</button><i></i><button onClick="{{ ${k('inc')} }}" aria-label="More">${icon('plus', 18, { sw: 2 })}</button></div><span class="num" style="font:600 15px 'Inter Tight',Inter,system-ui,sans-serif;width:28px">{{ ${k('n')} }}</span></div>
<div style="display:flex;align-items:center;gap:8px;flex-wrap:wrap"><button class="chip {{ ${k('chipCls')} }}" onClick="{{ ${k('chip')} }}">#physics</button><button class="chip">#thesis</button><button class="chip is-pressed" tabindex="-1">Pressed</button><button class="chip" disabled>Disabled</button><span class="chip tinted">${icon('ai', 15)}Ask AI</span><span class="badge">23</span><span class="badge-soft badge">4</span><span class="badge badge-red">REC</span><span class="badge-ai">AI</span><span class="token">#exam</span></div>
<div style="display:flex;align-items:center;gap:12px;margin-top:14px"><div class="progress tint" style="width:180px;--v:62%"><i></i></div><span class="sec num t-footnote">62%</span><div class="progress" style="width:120px;--v:30%"><i></i></div></div>`;
    const fields = `${lab('Fields')}<div class="ds-grid2" style="display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:12px">
<label class="search" style="height:44px">${icon('search', 18)}<input placeholder="Search" aria-label="Search"></label>
<label class="search" style="height:44px;box-shadow:0 0 0 2px var(--tint-ring)">${icon('search', 18)}<input value="carnot" aria-label="Search, focused" readonly><button class="gbtn" aria-label="Clear" style="width:32px;height:32px;color:var(--label2)">${icon('closeCircle', 18)}</button></label>
<div class="field"><label for="f1-${th}">Title</label><input id="f1-${th}" class="input" value="Lecture 14 — Thermodynamics"></div>
<div class="field"><label for="f2-${th}">Folder</label><input id="f2-${th}" class="input" value="Physics 201" disabled></div></div>`;
    const lists = `${lab('Lists')}<div class="list">
${S.listRow({ icon: 'notebook', title: 'Lecture 14 — Thermodynamics', sub: 'Physics 201 · Edited 9:41', chevron: true })}
<div class="row is-pressed"><span class="row-icon" style="background:#E8772E">${icon('pdf', 18, { color: '#fff', sw: 1.9 })}</span><span class="row-main"><span class="row-title" style="display:block">Pressed row</span></span><span class="row-chev">${icon('chevRight', 16, { sw: 2.2 })}</span></div>
<div class="row on"><span class="row-icon" style="background:var(--tint-fill)">${icon('check', 18, { color: '#fff', sw: 2.2 })}</span><span class="row-main"><span class="row-title" style="display:block">Selected row</span></span></div>
${S.listRow({ title: 'Paper', value: 'Lined · White', chevron: true })}
${S.listRow({ title: 'AI summaries', sub: 'Labelled AI, can be turned off', toggle: k('swC'), onToggle: k('flipC') })}
<div class="row is-disabled"><span class="row-main"><span class="row-title" style="display:block">Disabled row</span></span></div>
<div class="row danger"><span class="row-main"><span class="row-title" style="display:block">Move to Trash</span></span></div></div>`;
    const nav = `${lab('Sidebar and tab bar')}<div class="ds-narrow-stack" style="display:flex;flex-wrap:wrap;gap:16px;align-items:flex-start">
<div class="glass ds-reg" style="width:230px;max-width:100%;border-radius:22px;padding:6px"><div class="sb-row on" style="height:38px"><span class="sb-ic">${icon('notes', 22)}</span><span class="sb-label">All notes</span><span class="sb-count">48</span></div><div class="sb-row is-pressed" style="height:38px"><span class="sb-ic">${icon('pin', 22)}</span><span class="sb-label">Pinned</span><span class="sb-count">6</span></div><div class="sb-row" style="height:38px"><span class="sb-ic">${I.folderDot('#E8772E', 20)}</span><span class="sb-label">Physics 201</span><span class="sb-count">14</span></div><div class="sb-row" style="height:38px"><span class="sb-ic">${icon('study', 22)}</span><span class="sb-label">Study</span><span class="badge">23</span></div></div>
<div class="ds-cmp" style="flex:1 1 auto;min-width:min(100%,280px);position:relative;height:84px"><nav class="glass tabbar" style="left:0;right:0;bottom:10px">${[['calendar', 'Today', 'on'], ['notes', 'Notes', ''], ['study', 'Study', 'is-pressed'], ['tasks', 'Tasks', ''], ['voice', 'Voice', '']].map(([ic, l, c]) => `<button class="tab ${c}" aria-label="${l}">${icon(ic, 24, { sw: c === 'on' ? 1.9 : 1.6 })}<span>${l}</span></button>`).join('')}</nav></div></div>`;
    const overlays = `${lab('Menus, alerts, toasts')}<div class="ds-narrow-stack" style="display:flex;flex-wrap:wrap;gap:16px;align-items:flex-start">
${S.menu({ cls: '', style: 'position:relative;min-width:236px;width:max-content;max-width:100%;flex-shrink:0', items: [{ head: 'Lecture 14' }, { label: 'Pin', icon: 'pin' }, { label: 'Rename', icon: 'rename' }, { label: 'Move', icon: 'move' }, { sep: true }, { label: 'Sort by date', check: true, icon: 'sort' }, { sep: true }, { label: 'Move to Trash', icon: 'trash', danger: true }] })}
<div style="display:flex;flex-direction:column;gap:16px;flex:1;align-items:flex-start"><div class="alert" style="position:relative;inset:auto;transform:none;width:300px;max-width:100%"><div class="alert-title">Delete 3 pages?</div><div class="alert-msg">They move to Trash for 30 days.</div><div class="alert-actions"><button class="btn btn-gray">Cancel</button><button class="btn btn-danger-filled">Delete</button></div></div>
<div class="toast" style="position:relative;inset:auto;transform:none">${icon('trash', 18)}<span>Moved to Trash</span><button class="btn btn-plain" style="height:36px">Undo</button></div></div></div>`;
    const tiles = `${lab('Tiles and pens')}<div class="ds-wrap" style="display:flex;flex-wrap:wrap;gap:18px;align-items:flex-end">
${Th.tileCell(96, 124, Th.coverFor(96, 124, 'physics', 'Lecture 13', 'Physics 201'), 'Default', 'Physics 201', { cell: 104 })}
${Th.tileCell(96, 124, Th.coverFor(96, 124, 'thesis', 'Lab book', 'Thesis'), 'Selected', 'Thesis', { cell: 104, sel: true })}
${Th.tileCell(96, 124, Th.journalPage(96, 124), 'Drop target', 'Journal', { cell: 104, cls: 'tile-drop' })}
<div style="display:flex;flex-direction:column;gap:12px;margin-left:8px"><div style="display:flex;gap:8px">${['a', 'r', 'b', 'n'].map((c, i) => `<button class="swatch ${i === 0 ? 'on' : ''}" style="--sw:var(--ink-${c})" aria-label="${c}"><i style="background:var(--ink-${c})"></i></button>`).join('')}<button class="swatch swatch-wheel" aria-label="More colours"><i></i></button></div>
<div style="display:flex;gap:8px">${[1.4, 2.6, 4].map((w, i) => `<button class="wbtn ${i === 1 ? 'on' : ''}" aria-label="Width ${i + 1}">${K.strokeSample(w, { w: 48, h: 24 })}</button>`).join('')}</div></div></div>`;
    return `<div class="lm ds-panel" data-theme="${th}" style="width:${PW}px;border-radius:30px;background:var(--bg2);padding:28px 26px;box-shadow:0 0 0 .5px var(--sep)">
<div style="display:flex;flex-wrap:wrap;gap:4px 16px;justify-content:space-between;align-items:baseline;margin-bottom:22px"><span style="font:700 22px Inter;letter-spacing:-.4px">${th === 'light' ? 'Light' : 'Dark'}</span><span class="sec t-footnote">Tap the switches, segments, slider, stepper and #physics</span></div>
<div style="display:flex;flex-direction:column;gap:30px">${[buttons, glass, controls, fields, lists, nav, overlays, tiles].map((x) => `<section>${x}</section>`).join('')}</div></div>`;
  };
  const body = `<div class="ds-bg" style="position:absolute;inset:0;background:var(--bg)"></div>${header('Components', 'Every control in light and dark, with its real states: default, pressed, selected and disabled. Glass sits on controls over content, never on the content itself.')}
<div class="ds-main" style="position:absolute;left:64px;right:64px;top:250px;display:flex;flex-direction:column;gap:40px"><div class="ds-split" style="display:flex;gap:32px;align-items:flex-start">${panel('light')}${panel('dark')}</div></div>`;
  const keys = ['light', 'dark'];
  const state = {};
  keys.forEach((t) => Object.assign(state, { ['seg_' + t]: 0, ['swA_' + t]: true, ['swB_' + t]: false, ['swC_' + t]: true, ['sl_' + t]: 62, ['n_' + t]: 3, ['chip_' + t]: true }));
  const logic = `${THEME_VALS}
  vals() {
    const o = this.themeVals(); const st = this.state;
    ['light', 'dark'].forEach((t) => {
      [0, 1, 2].forEach((i) => { o['seg' + i + '_' + t] = this.on({ ['seg_' + t]: i }); o['segOn' + i + '_' + t] = st['seg_' + t] === i ? 'on' : ''; });
      ['A', 'B', 'C'].forEach((x) => { o['sw' + x + '_' + t] = st['sw' + x + '_' + t]; o['flip' + x + '_' + t] = this.toggle('sw' + x + '_' + t); });
      o['sl_' + t] = st['sl_' + t]; o['slStyle_' + t] = '--v:' + st['sl_' + t] + '%';
      o['slide_' + t] = (e) => this.setState({ ['sl_' + t]: Number(e.target.value) });
      o['n_' + t] = st['n_' + t];
      o['inc_' + t] = this.on((s) => ({ ['n_' + t]: Math.min(9, s['n_' + t] + 1) }));
      o['dec_' + t] = this.on((s) => ({ ['n_' + t]: Math.max(0, s['n_' + t] - 1) }));
      o['chipCls_' + t] = st['chip_' + t] ? 'on' : ''; o['chip_' + t] = this.toggle('chip_' + t);
    });
    return o;
  }`;
  return page.artboard({ ds: true, title: 'Lumen · System · Components', w: W, h: 2680, state, body, logic, extraCss: DUO_CSS });
}

// ---------------- Icons ----------------
function icons() {
  const groups = Object.entries(I.GROUPS);
  const cell = (n) => `<div style="width:84px;height:84px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:9px;border-radius:16px"><span style="color:var(--label)">${icon(n, 24)}</span><span class="sec" style="font:500 10px/12px Inter;max-width:80px;text-align:center;overflow:hidden;text-overflow:ellipsis;white-space:nowrap">${n}</span></div>`;
  const sections = groups.map(([g, list]) => `<section class="card card-shadow" style="padding:20px 20px 12px"><div style="display:flex;align-items:baseline;gap:12px;margin:0 4px 6px"><h2 class="t-headline">${g}</h2><span class="sec t-footnote num">${list.length}</span></div><div style="display:flex;flex-wrap:wrap">${list.map(cell).join('')}</div></section>`).join('');
  const total = new Set(groups.flatMap(([, l]) => l)).size;
  const sizes = `<div class="card card-shadow ds-wrap" style="padding:20px 24px;display:flex;align-items:center;gap:16px 36px"><span class="t-headline">Sizes</span>${[17, 20, 22, 24, 28].map((s) => `<span style="display:flex;align-items:center;gap:10px">${icon('notebook', s)}<span class="sec num t-footnote">${s}</span></span>`).join('')}<span style="width:1px;height:28px;background:var(--sep)"></span><span class="sec t-footnote" style="max-width:420px">One 1.7 stroke, round caps and joins on a 24 grid. Filled only for play, pause, stop and record.</span><span style="display:flex;gap:14px">${['playFill', 'pauseFill', 'stopFill', 'recordFill'].map((n) => icon(n, 22, { color: n === 'recordFill' ? 'var(--record)' : 'currentColor' })).join('')}</span></div>`;
  const body = `<div class="ds-bg" style="position:absolute;inset:0;background:var(--bg2)"></div>${header('Icons', `<span class="num">${total}</span> line icons drawn for Lumen on one 24 point grid with one stroke weight, so they sit with SF Symbols without copying them.`)}
<div class="ds-main" style="position:absolute;left:64px;right:64px;top:250px;display:flex;flex-direction:column;gap:18px">${sizes}${sections}</div>`;
  return page.artboard({ ds: true, title: 'Lumen · System · Icons', w: W, h: 2620, body, logic: `${THEME_VALS}\n  vals() { return this.themeVals(); }` });
}

// ---------------- Ink ----------------
// On a device the test strip is as wide as the screen and carries that size class's tray (the iPhone tray
// shows fewer pens); on the canvas both trays exist and the iPad one is shown.
// iPhone Duo outer display: toolbar items move into a vertical side bar on the trailing edge (symbols only),
// filling from the top; the title pill and status stay at the bottom.
const DUO_CSS = `.lm[data-dev=duo-o] .ds-tbhost{height:330px !important}
.lm[data-dev=duo-o] .ds-tb{inset-inline-start:auto !important;inset-inline-end:14px;flex-direction:column}
.lm[data-dev=duo-o] .ds-tb>.glass{flex-direction:column;height:auto !important;width:52px;padding:4px 0 !important}
.lm[data-dev=duo-o] .ds-tb .gsep{width:24px;height:1px;margin:4px 0}`;
const INK_CSS = `.lm[data-dev]:not([data-dev=canvas]) .ds-strip{width:100% !important}
.lm[data-dev=canvas] .ds-cmp-tray{display:none !important}`;
function inkBoard() {
  const kinds = ['fountain', 'ballpoint', 'pencil', 'brush', 'marker', 'highlighter', 'calligraphy', 'watercolor', 'tape', 'eraser', 'lasso', 'ruler', 'shapes', 'text'];
  const names = { fountain: 'Fountain pen', ballpoint: 'Ballpoint', pencil: 'Pencil', brush: 'Brush', marker: 'Marker', highlighter: 'Highlighter', calligraphy: 'Calligraphy', watercolor: 'Watercolour', tape: 'Tape', eraser: 'Eraser', lasso: 'Lasso', ruler: 'Ruler', shapes: 'Shapes', text: 'Text' };
  const col = { fountain: '#1B2547', ballpoint: '#2457C5', pencil: '#6B6F7A', brush: '#C8372D', marker: '#0E7C74', highlighter: '#FFE24D', calligraphy: '#111114', watercolor: '#7E9C7A', tape: '#E58FA6', eraser: '#E8E8EC', lasso: '#1F5EFF', ruler: '#B0B4BE', shapes: '#59607A', text: '#0B0B0F' };
  const pens = `<div class="card card-shadow" style="padding:22px 24px 18px"><div class="ds-wrap" style="display:flex;justify-content:space-between;align-items:flex-end;row-gap:18px">${kinds.map((k) => `<div style="display:flex;flex-direction:column;align-items:center;gap:10px;width:76px"><div style="height:96px;display:flex;align-items:flex-end">${K.toolArt(k, col[k], 40, 94)}</div><span data-ctx="pen" style="font:600 11.5px Inter;text-align:center">${names[k]}</span></div>`).join('')}</div></div>`;
  const widths = `<div class="card card-shadow" style="padding:20px 24px"><div class="ds-wrap" style="display:flex;gap:18px;align-items:center">${[0.8, 1.4, 2.4, 3.8, 5.6, 8].map((w) => `<div style="display:flex;flex-direction:column;align-items:center;gap:6px">${K.strokeSample(w, { w: 96, h: 48, seed: Math.round(w * 10) })}<span class="sec num" style="font:600 11.5px 'Inter Tight',Inter,system-ui,sans-serif">${w}</span></div>`).join('')}</div></div>`;
  const nibs = `<div class="card card-shadow" style="padding:20px 24px"><div class="ds-wrap" style="display:flex;gap:22px;align-items:center">${[['Fountain', -0.6], ['Ballpoint', 0], ['Brush', -0.9], ['Calligraphy', 0.9]].map(([n, nib], i) => `<div style="display:flex;flex-direction:column;align-items:center;gap:6px">${K.strokeSample(3.4, { w: 110, h: 48, nib, seed: 50 + i })}<span style="font:600 11.5px Inter">${n}</span></div>`).join('')}</div></div>`;
  const paperCard = (cls, th, label, sub, style = '') => `<div><div class="lm page ${cls}" data-theme="${th}" style="width:170px;height:120px;border-radius:14px;box-shadow:var(--sh-tile);--gap:${cls === 'paper-lined' ? 18 : 16}px;--top:22px;${style}"></div>${cap(label, sub)}</div>`;
  const papers = `<div class="ds-wrap" style="display:flex;gap:18px">${paperCard('paper-lined', 'light', 'Lined · White', 'Rules #E4E9F1, 36 pt')}${paperCard('paper-dotted', 'paper', 'Dotted · Cream', '16 pt dots')}${paperCard('paper-grid', 'light', 'Grid · White', '16 pt grid')}${paperCard('', 'light', 'Plain · Grey', 'For sketching', 'background:#F1F1F3')}${paperCard('paper-lined', 'dark', 'Lined · Night', 'Light ink on dark')}</div>`;
  const SW = 1312, SH = 380;
  const strip = `<div class="ds-scroll" style="position:relative">
<div class="page paper-lined card-shadow ds-strip" style="position:relative;width:${SW}px;height:${SH}px;border-radius:26px;overflow:hidden;--gap:36px;--top:62px">
<div style="position:absolute;inset:0" ${K.INK_SURFACE_ATTRS('ink')}>${K.INK_SVG(SW, SH, 'ink')}${S.inkSelBar('ink', 'bar')}</div>
<sc-if value="{{ ink.empty }}" hint-placeholder-val="{{ true }}"><div class="sec" data-tr style="position:absolute;left:48px;right:48px;top:70px;font:500 30px/36px ${T.family.hand};pointer-events:none">Draw here. Try the highlighter, the eraser, a lasso, or a quick shape and hold.</div></sc-if>
<div class="sec t-footnote num" data-tr style="position:absolute;right:22px;top:18px">{{ ink.count }} strokes</div>
<div class="ds-reg">${PEN.figureBar({ v: 'bar', dev: 'ipad', varsHole: 'figVars', tools: ['fountain', 'ballpoint', 'pencil', 'brush', 'highlighter', 'eraser', 'lasso', 'shape'], colors: ['a', 'k', 'r', 'b', 'n', 't', 'u'], clear: true, style: 'position:absolute;left:50%;bottom:16px;transform:translateX(-50%)' })}</div>
<div class="ds-cmp ds-cmp-tray">${PEN.figureBar({ v: 'bar', dev: 'iphone', varsHole: 'figVars', tools: ['fountain', 'ballpoint', 'highlighter', 'eraser'], colors: ['a', 'r', 'b'], clear: true, style: 'position:absolute;left:50%;bottom:12px;transform:translateX(-50%)' })}</div>
</div></div>`;
  const body = `<div class="ds-bg" style="position:absolute;inset:0;background:var(--bg2)"></div>${header('Ink', 'Pens, colours, widths and papers. Width follows speed and pressure; strokes are filled shapes, so they stay sharp at any zoom. The strip below really draws.')}
<div class="ds-main" style="position:absolute;left:64px;right:64px;top:250px;display:flex;flex-direction:column;gap:34px">
<section>${sect('Test strip', 'Pointer, pen and touch. Undo, redo, lasso to move, recolour or delete.')}${strip}</section>
<section>${sect('Pens and tools')}${pens}</section>
<section class="ds-stack" style="display:flex;flex-wrap:wrap;gap:24px"><div>${sect('Widths')}${widths}</div><div>${sect('Nibs')}${nibs}</div></section>
<section>${sect('Papers', 'Pages follow the theme; PDFs keep their own white.')}${papers}</section>
</div>`;
  return page.artboard({ ds: true, title: 'Lumen · System · Ink', w: W, h: 1390, ink: true, body, extraCss: PEN.FIG_CSS + INK_CSS, logic: `${THEME_VALS}\n  ${PEN.FIGURE_VARS_JS}\n  vals() { return Object.assign(this.themeVals(), { ink: this.inkVals('board'), bar: this.inkBar('board'), figVars: this.figVars() }); }` });
}

out('Components', components());
out('Icons', icons());
out('Ink', inkBoard());
