// Motion boards: each autoplays once on mount and has a Replay button.
'use strict';
const { page, S, icon, K, T, OUT, motionChrome, path } = require('./common');
const Th = require('../../kit/tiles');
const C = require('../../kit/content');

const out = (n, html) => page.write(path.join(OUT, 'motion', n + '.dc.html'), html);
// Logic skeleton: `steps` is a JS array literal of [ms, patch]; stage 0 is the reset patch.
const seqLogic = (reset, steps, vals, extra = '') => `
  componentDidMount() { this.go(); }
  go() { this.setState(${reset}); this.play(${steps}); }
  ${extra}
  vals() { const s = this.state.s; const st = this.state; return Object.assign({ replayAll: () => this.go() }, ${vals}); }`;
const MOTION_CSS = `
@keyframes lm-reveal{from{clip-path:inset(-20px 100% -20px -20px)}to{clip-path:inset(-20px -20px -20px -20px)}}
.reveal{animation:lm-reveal 700ms cubic-bezier(.3,.7,.2,1) both}
[data-motion=reduced] .reveal{animation:lm-fade-in 160ms both}
@media (prefers-reduced-motion:reduce){.reveal{animation:lm-fade-in 160ms both}}
.mv{transition:all 560ms cubic-bezier(.2,.8,.2,1)}
.mv-fast{transition:all 300ms cubic-bezier(.2,.8,.2,1)}
[data-motion=reduced] .mv,[data-motion=reduced] .mv-fast{transition:opacity 160ms!important}`;
const reducedToggle = (top, left) => `<label class="glass" style="position:absolute;left:${left}px;top:${top}px;height:44px;display:flex;align-items:center;gap:10px;padding:0 8px 0 16px;z-index:200;font:600 13px Inter;cursor:pointer" for="rm">Reduce Motion<input id="rm" type="checkbox" class="switch" checked="{{ rmOn }}" onChange="{{ flipRm }}" style="transform:scale(.8)"></label>`;
const RM_VALS = `rmOn: !!st.reduceMotion, flipRm: this.toggle('reduceMotion')`;

// ---------- OpenNotebook (iPad): a cover grows into the page ----------
function openNotebook() {
  const covers = [['physics', 'Lecture 13', 'Physics 201'], ['thesis', 'Lab book', 'Thesis'], ['journal', 'Field notes', 'Journal'], ['studio', 'Studio', 'sketches'], ['recipes', 'Weeknight', 'dinners']];
  const grid = covers.map(([f, a, b], i) => `<div style="position:absolute;left:${304 + (i + 1) * 150}px;top:200px"><div class="mv" style="opacity:{{ gridOp }}">${Th.tileCell(124, 164, Th.coverFor(124, 164, f, a, b), a, b, { cell: 130 })}</div></div>`).join('');
  const body = `${S.statusBar('ipad')}
<div style="position:absolute;left:304px;top:86px"><div class="mv" style="opacity:{{ gridOp }}"><h1 class="t-large">Physics 201</h1><div class="sec t-subhead" style="margin-top:2px">14 notebooks and PDFs</div></div></div>
${grid}
<div style="position:absolute;left:304px;top:372px;width:130px"><div class="mv" style="opacity:{{ gridOp }}"><div class="tile-title">Lecture 14</div><div class="tile-meta">Edited 9:41</div></div></div>
<div class="mv" style="{{ bookStyle }};position:absolute;overflow:hidden;box-shadow:var(--sh-tile);z-index:10">
<div class="page mv" style="position:absolute;left:0;top:0;width:1180px;height:820px;transform-origin:0 0;{{ pageStyle }}">${K.lecturePage(1, 'ipad')}</div>
<div class="mv on-cover" style="{{ coverStyle }}">${Th.coverFor(124, 164, 'physics', 'Lecture 14', 'Physics 201')}</div></div>
<sc-if value="{{ chrome }}" hint-placeholder-val="{{ false }}"><div class="anim-fade" style="position:absolute;inset:0;z-index:20;pointer-events:none"><div style="pointer-events:auto">${S.titlePill({ title: 'Lecture 14 — Thermodynamics', sub: 'Physics 201 · page 1 of 12', backHref: '/ipad/Library.dc.html', panel: 'noop' })}${S.ipadToolbar([[{ icon: 'undo', label: 'Undo' }, { icon: 'redo', label: 'Redo' }], [{ icon: 'share', label: 'Share' }, { icon: 'more', label: 'More' }]])}</div></div></sc-if>
${reducedToggle(752, 954)}
${motionChrome('Open notebook', 'The cover grows into the page, 560 ms')}`;
  const logic = seqLogic(`{ s: 0 }`, `[[350, { s: 1 }], [1000, { s: 2 }]]`, `{
    gridOp: s ? 0 : 1, chrome: s >= 2, noop: () => {},
    // Arabic: the grid mirrors, so the book starts from the mirrored tile and its cover hinges on the other edge
    bookStyle: s ? 'left:0;top:0;width:1180px;height:820px;border-radius:0' : 'left:' + (this.langId() === 'AR' ? 1180 - 304 - 124 : 304) + 'px;top:200px;width:124px;height:164px;border-radius:7px',
    pageStyle: s ? 'transform:scale(1)' : 'transform:scale(${(124 / 1180).toFixed(4)},${(164 / 820).toFixed(4)})',
    coverStyle: s ? 'transform:scale(${(1180 / 124).toFixed(3)},${(820 / 164).toFixed(3)}) perspective(900px) rotateY(' + (this.langId() === 'AR' ? 70 : -70) + 'deg);opacity:0' : 'transform:none;opacity:1',
    ${RM_VALS} }`);
  const css = MOTION_CSS + `
.on-cover{position:absolute;left:0;top:0;width:124px;height:164px;transform-origin:0 50%;backface-visibility:hidden}
.lm[lang=ar] .on-cover{transform-origin:100% 50%}`;
  return page.artboard({ title: 'Lumen · Motion · Open notebook', w: 1180, h: 820, state: { s: 0 }, body, logic, extraCss: css });
}

// ---------- PenTray (iPad): expand, pick colour, pick width, collapse, draw ----------
function penTray() {
  const tools = ['fountain', 'ballpoint', 'pencil', 'highlighter', 'eraser', 'lasso'];
  const colIds = ['a', 'k', 'r', 'b', 'n', 't'];
  const panel = `<div class="mv-fast" style="position:absolute;inset:0;padding:18px 22px;opacity:{{ panelOp }}">
<div style="display:flex;justify-content:space-between;align-items:center"><span style="font:600 15px Inter">Fountain pen</span><svg width="120" height="28" viewBox="0 0 120 28" aria-hidden="true"><path class="{{ prevCls }}" d="${K.stroke(K.catmull([[6, 18], [30, 8], [60, 18], [90, 8], [114, 14]], 8), { w: 2.2, seed: 5, raw: true, nib: -0.6 })}" style="{{ thinStyle }}"/><path class="{{ prevCls }}" d="${K.stroke(K.catmull([[6, 18], [30, 8], [60, 18], [90, 8], [114, 14]], 8), { w: 4.4, seed: 5, raw: true, nib: -0.6 })}" style="{{ boldStyle }}"/></svg></div>
<div style="display:flex;gap:14px;margin-top:10px;height:96px;align-items:flex-end">${tools.map((t, i) => `<div class="tray-tool${i === 0 ? ' on' : ''}" style="width:56px;height:92px;padding-top:${i === 0 ? 0 : 14}px">${K.toolArt(t, i === 0 ? '#1B2547' : '#9AA0AE', 36, 84)}<span class="tt-dot"></span></div>`).join('')}</div>
<div style="display:flex;align-items:center;gap:8px;margin-top:14px">${colIds.map((c) => `<span class="swatch {{ sw.${c} }}" style="--sw:var(--ink-${c})"><i style="background:var(--ink-${c})"></i></span>`).join('')}<span class="swatch swatch-wheel"><i></i></span><span style="flex:1"></span>${[0, 1, 2].map((i) => `<span class="wbtn {{ wb.w${i} }}" style="width:56px">${K.strokeSample([1.4, 2.6, 4.4][i], { w: 40, h: 22 })}</span>`).join('')}</div></div>`;
  // Resting tray: the DS pen figures (owner live edit), the active pen in the current colour; never icon glyphs.
  const compact = `<div class="mv-fast" style="position:absolute;inset:0;display:flex;align-items:center;justify-content:center;gap:4px;opacity:{{ compactOp }}">${tools.map((t, i) => `<div class="tray-tool${i === 0 ? ' on' : ''}" style="width:32px;height:64px;padding-top:${i === 0 ? 4 : 12}px">${K.toolArt(t, i === 0 ? '{{ curColor }}' : '#9AA0AE', 24, 56)}</div>`).join('')}<span class="gsep"></span><span class="swatch swatch-s on" style="--sw:{{ curColor }}"><i style="background:{{ curColor }}"></i></span></div>`;
  const drawn = `<sc-if value="{{ drawn }}" hint-placeholder-val="{{ false }}"><svg class="reveal" width="1180" height="820" style="position:absolute;inset:0;pointer-events:none" aria-hidden="true">${K.P(K.stroke(K.catmull([[84, 642], [150, 638], [210, 641], [256, 636]], 8), { w: 4.2, seed: 9, raw: true, nib: -0.6, taperEnd: 0.4 }), 'r')}${K.P(K.stroke(K.handLoop(910, 620, 46, 22, { seed: 12, start: -2.6, turn: Math.PI * 2 + 0.5, k: 22 }), { w: 3.6, seed: 12, taperStart: 0.1, taperEnd: 0.2 }), 'r')}</svg></sc-if>`;
  const body = `<div class="page" style="position:absolute;inset:0">${K.lecturePage(1, 'ipad')}</div>${drawn}
${S.statusBar('ipad')}${S.titlePill({ title: 'Lecture 14 — Thermodynamics', sub: 'Physics 201 · page 1 of 12', backHref: '/ipad/Notebook.dc.html' })}
<div class="glass tray" style="{{ trayStyle }};position:absolute">${compact}${panel}</div>
${reducedToggle(752, 954)}
${motionChrome('Pen tray', 'Expand, pick red, go bold, write')}`;
  const logic = seqLogic(`{ s: 0 }`, `[[500, { s: 1 }], [1300, { s: 2 }], [2000, { s: 3 }], [2900, { s: 4 }], [3400, { s: 5 }]]`, `{
    trayStyle: s >= 1 && s <= 3 ? 'left:316px;top:548px;width:548px;height:248px;border-radius:34px' : 'left:440px;top:732px;width:300px;height:64px;border-radius:32px',
    panelOp: s >= 1 && s <= 3 ? 1 : 0, compactOp: s >= 1 && s <= 3 ? 0 : 1,
    sw: { a: s < 2 ? 'on' : '', k: '', r: s >= 2 ? 'on' : '', b: '', n: '', t: '' },
    wb: { w0: '', w1: s < 3 ? 'on' : '', w2: s >= 3 ? 'on' : '' },
    prevCls: s >= 2 ? 'ik-r' : 'ik-a', thinStyle: s >= 3 ? 'opacity:0' : 'opacity:1', boldStyle: s >= 3 ? 'opacity:1' : 'opacity:0',
    curColor: s >= 2 ? 'var(--ink-r)' : 'var(--ink-a)', drawn: s >= 5, ${RM_VALS} }`);
  return page.artboard({ title: 'Lumen · Motion · Pen tray', w: 1180, h: 820, state: { s: 0 }, body, logic, extraCss: MOTION_CSS });
}

// ---------- SheetPresent (iPhone): medium inset sheet, then large, then dismiss ----------
function sheetPresent() {
  const docs = ['lec14', 'ch3', 'morning', 'thesisOutline', 'labmeeting', 'sourdough', 'pset6', 'studio'].map(C.doc);
  const kindIcon = { notebook: 'notebook', pdf: 'pdf', note: 'note', recording: 'voice', epub: 'epub' };
  const rows = docs.map((d) => S.listRow({ icon: kindIcon[d.kind] || 'note', iconBg: d.folder ? C.folder(d.folder).color : '#59607A', title: d.short || d.title, sub: d.edited, chevron: true })).join('');
  const opts = [['notebook', 'Notebook', '#1F5EFF'], ['note', 'Note', '#7E9C7A'], ['whiteboard', 'Whiteboard', '#E8772E'], ['scan', 'Scan', '#59607A'], ['voice', 'Recording', '#E5281C'], ['download', 'Import', '#2F6FDB']];
  const sheetBody = `<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:10px;padding:4px 16px 0">${opts.map(([ic, l, c]) => `<button class="card" style="height:96px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:8px;border-radius:20px"><span style="width:40px;height:40px;border-radius:12px;background:${c};color:#fff;display:flex;align-items:center;justify-content:center">${icon(ic, 21, { color: '#fff' })}</span><span style="font:600 13px Inter">${l}</span></button>`).join('')}</div>
<div class="list-label" style="padding-top:22px">Paper</div><div style="display:flex;gap:10px;padding:0 16px">${[['paper-lined', 'Lined'], ['paper-dotted', 'Dotted'], ['paper-grid', 'Grid'], ['', 'Plain']].map(([p, l], i) => `<div style="flex:1"><div class="page ${p}" style="height:110px;border-radius:12px;box-shadow:var(--sh-tile);--gap:12px;--top:14px;${i === 0 ? 'outline:3px solid var(--tint);outline-offset:2px' : ''}"></div><div style="font:600 12px Inter;margin-top:8px;text-align:center">${l}</div></div>`).join('')}</div>`;
  const body = `<div class="mv" style="position:absolute;inset:0;background:var(--bg2);transform-origin:50% 0;{{ backStyle }}">
${S.statusBar('iphone')}${S.iphoneNavBar({ large: true, title: 'Notes', over: '48 items', trailing: [{ icon: 'search', label: 'Search' }] })}
<div style="position:absolute;left:16px;right:16px;top:168px">${S.list([rows])}</div>
${S.iphoneTabBar({ active: 'notes' })}</div>
<div class="mv" style="position:absolute;inset:0;background:#000;pointer-events:none;opacity:{{ dim }}"></div>
<div class="mv" role="dialog" aria-label="New" style="position:absolute;background:var(--bg2);box-shadow:var(--sh-sheet);overflow:hidden;z-index:60;{{ sheetStyle }}"><div class="grabber"></div>
<div class="sheet-head" style="position:relative"><button class="btn btn-plain" onClick="{{ dismiss }}" style="height:44px;font-weight:500">Cancel</button><div class="sh-title">New</div><button class="btn btn-plain" style="height:44px;font-weight:700">Create</button></div>${sheetBody}</div>
<div class="glass" style="position:absolute;right:16px;top:56px;z-index:200"><button class="btn btn-filled btn-s" onClick="{{ replayAll }}" style="height:44px">${icon('repeat', 16, { sw: 2 })}Replay</button></div>
${S.homeIndicator()}`;
  const logic = seqLogic(`{ s: 0 }`, `[[400, { s: 1 }], [1600, { s: 2 }], [3000, { s: 3 }]]`, `{
    sheetStyle: s === 1 ? 'left:8px;right:8px;top:432px;height:434px;border-radius:40px;transform:none' : s === 2 ? 'left:0;right:0;top:62px;height:812px;border-radius:38px 38px 0 0;transform:none' : 'left:8px;right:8px;top:432px;height:434px;border-radius:40px;transform:translateY(110%)',
    backStyle: s === 2 ? 'transform:scale(.94);border-radius:36px;overflow:hidden' : 'transform:none',
    dim: s === 1 ? 0.12 : s === 2 ? 0.28 : 0, dismiss: this.on({ s: 3 }) }`);
  return page.artboard({ title: 'Lumen · Motion · Sheet', w: 402, h: 874, state: { s: 0 }, body, logic, extraCss: MOTION_CSS, rootStyle: 'background:#000' });
}

// ---------- CardFlip (iPhone): flip, rate Good, next card arrives ----------
function cardFlip() {
  const card = C.cards[6];
  // Card text is the user's content: it takes the direction of its own text (dir=auto), as in Study.
  // Flip token: 520 ms ease out, the same as Study's real card.
  const face = (inner, style) => `<div class="card card-shadow mv" style="position:absolute;inset:0;backface-visibility:hidden;-webkit-backface-visibility:hidden;padding:24px;display:flex;flex-direction:column;transition:transform 520ms cubic-bezier(.2,.8,.2,1);${style}">${inner}</div>`;
  const front = face(`<div class="t-over sec">Question · Organic chemistry</div><div dir="auto" style="font:700 26px/32px Inter;letter-spacing:-.6px;margin-top:14px">${card.front}</div><div style="flex:1;display:flex;align-items:center;justify-content:center">${K.chemMarkovnikov(1)}</div><div class="sec t-footnote" style="text-align:center">Tap to show the answer</div>`, '{{ frontStyle }}');
  const back = face(`<div class="t-over sec">Answer</div><div dir="auto" style="font:700 30px/36px Inter;letter-spacing:-.7px;margin-top:14px;color:var(--good)">${card.back}</div><p dir="auto" class="t-callout sec" style="margin-top:12px">${card.note}</p><div style="flex:1;display:flex;align-items:center;justify-content:center">${K.chemMarkovnikov(1)}</div><div class="sec t-footnote">${card.source}</div>`, '{{ backStyle }}');
  const rate = [['Again', 'again', '1m'], ['Hard', 'hard', '6m'], ['Good', 'good', '10m'], ['Easy', 'easy', '4d']];
  const body = `<div style="position:absolute;inset:0;background:var(--bg2)"></div>${S.statusBar('iphone')}
${S.iphoneNavBar({ title: 'Organic chemistry', sub: '{{ subLine }}', leading: [{ icon: 'close', label: 'End session' }], trailing: [{ icon: 'more', label: 'More' }] })}
<div style="position:absolute;left:20px;right:20px;top:112px"><div class="progress tint" style="{{ progStyle }}"><i></i></div></div>
<div class="card mv" style="position:absolute;left:28px;right:28px;top:150px;height:520px;opacity:.7;{{ nextStyle }}"><div style="padding:24px"><div class="t-over sec">Question · Organic chemistry</div><div dir="auto" style="font:700 26px/32px Inter;letter-spacing:-.6px;margin-top:14px">What does a Grignard reagent add to?</div></div></div>
<sc-if value="{{ showCur }}" hint-placeholder-val="{{ true }}"><div class="{{ curCls }}" style="position:absolute;left:20px;right:20px;top:140px;height:540px;--dx:0;--rot:0deg"><div style="position:absolute;inset:0">${front}${back}</div></div></sc-if>
<sc-if value="{{ rating }}" hint-placeholder-val="{{ false }}"><div class="anim-rise" style="position:absolute;left:20px;right:20px;bottom:110px;display:flex;gap:8px">${rate.map(([l, c, t]) => `<button class="{{ rb.${c} }}" style="flex:1;height:64px;border-radius:18px;background:color-mix(in srgb,var(--${c}) 13%,transparent);color:var(--${c});display:flex;flex-direction:column;align-items:center;justify-content:center;gap:2px;transition:transform 120ms"><span style="font:700 15px Inter">${l}</span><span class="num" style="font:600 12px 'Inter Tight',Inter,system-ui,sans-serif;opacity:.8">${t}</span></button>`).join('')}</div></sc-if>
${motionChrome('Card flip', 'Flip, rate Good, next card', { device: 'iphone' })}${S.homeIndicator()}`;
  const css = MOTION_CSS + `.pressed{transform:scale(.94);box-shadow:inset 0 0 0 2px currentColor}.away{animation:lm-card-away 420ms cubic-bezier(.4,0,.6,1) both;--dx:0!important}`;
  const logic = seqLogic(`{ s: 0 }`, `[[700, { s: 1 }], [1400, { s: 2 }], [2300, { s: 3 }], [2650, { s: 4 }], [3100, { s: 5 }]]`, `{
    frontStyle: s >= 1 ? 'transform:perspective(1400px) rotateY(180deg)' : 'transform:perspective(1400px) rotateY(0)',
    backStyle: s >= 1 ? 'transform:perspective(1400px) rotateY(0)' : 'transform:perspective(1400px) rotateY(-180deg)',
    rating: s >= 2 && s < 5, rb: { again: '', hard: '', good: s >= 3 ? 'pressed' : '', easy: '' },
    curCls: s >= 4 ? 'away' : '', showCur: s < 5,
    nextStyle: s >= 4 ? 'transform:none;opacity:1;left:20px;right:20px;top:140px;height:540px' : 'transform:translateY(-14px) scale(.94);opacity:.7',
    subLine: s >= 4 ? '9 of 31 · 22 due' : '8 of 31 · 23 due', progStyle: s >= 4 ? '--v:29%' : '--v:26%' }`);
  return page.artboard({ title: 'Lumen · Motion · Card flip', w: 402, h: 874, state: { s: 0 }, body, logic, extraCss: css });
}

// ---------- SyncState (iPhone): offline -> syncing -> synced ----------
function syncState() {
  const loaderD = 'M30 70 C 50 40, 70 30, 90 52 S 120 86, 140 56 S 170 24, 190 48';
  const items = C.sync.waiting.map((t, i) => `<div class="row"><span class="row-main"><span class="row-title" style="display:block">${t}</span><span class="row-sub">${['2 pages changed', '1 page added', '3 edits'][i]}</span></span><span style="width:24px;height:24px;display:flex;align-items:center;justify-content:center;color:{{ it.c${i} }}">${''}<sc-if value="{{ it.d${i} }}" hint-placeholder-val="{{ false }}">${icon('checkCircleDone', 22, { sw: 1.8 })}</sc-if><sc-if value="{{ it.w${i} }}" hint-placeholder-val="{{ true }}">${icon('clock', 20)}</sc-if></span></div>`).join('');
  const devices = C.devices.slice(0, 2).map((d) => S.listRow({ title: d.name, sub: '{{ devLine }}', lead: `<span style="color:var(--label3);display:flex">${icon(d.kind === 'ipad' ? 'ipad' : d.kind === 'iphone' ? 'iphone' : 'androidPhone', 22)}</span>` })).join('');
  const body = `<div style="position:absolute;inset:0;background:var(--bg2)"></div>${S.statusBar('iphone')}
${S.iphoneNavBar({ large: true, title: 'Sync', leading: [{ icon: 'back', label: 'Settings' }] })}
<div class="card card-shadow" style="position:absolute;left:16px;right:16px;top:170px;height:196px;overflow:hidden">
<div class="mv ss-badge" style="{{ badgeStyle }}"><sc-if value="{{ off }}" hint-placeholder-val="{{ true }}">${icon('cloudOff', 28)}</sc-if><sc-if value="{{ busy }}" hint-placeholder-val="{{ false }}"><span class="anim-spin" style="display:flex">${icon('sync', 28)}</span></sc-if><sc-if value="{{ done }}" hint-placeholder-val="{{ false }}"><span class="anim-pop" style="display:flex">${icon('check', 30, { sw: 2.4 })}</span></sc-if></div>
<div style="position:absolute;left:92px;top:24px"><div style="font:700 22px Inter;letter-spacing:-.4px">{{ title }}</div><div class="sec t-subhead" style="margin-top:2px">{{ line }}</div></div>
<svg width="200" height="56" viewBox="20 20 180 72" style="opacity:{{ loaderOp }}" class="mv ss-wave" aria-hidden="true"><path d="${loaderD}" fill="none" stroke="var(--tint)" stroke-width="3" stroke-linecap="round" stroke-dasharray="260" class="mv" style="{{ dashStyle }}"/></svg>
<div style="position:absolute;left:20px;right:20px;bottom:22px"><div class="progress tint" style="{{ progStyle }}"><i></i></div><div class="sec t-footnote" style="margin-top:8px;display:flex;justify-content:space-between"><span>{{ progLine }}</span><span>Encrypted on this iPhone</span></div></div></div>
<div class="list-label" style="position:absolute;left:16px;top:372px">Waiting to send</div>
<div style="position:absolute;left:16px;right:16px;top:418px">${S.list([items])}</div>
<div class="list-label" style="position:absolute;left:16px;top:588px">Devices</div>
<div style="position:absolute;left:16px;right:16px;top:634px;opacity:{{ devOp }}" class="mv">${S.list([devices])}</div>
${motionChrome('Sync state', 'Offline, syncing, synced', { device: 'iphone' })}${S.homeIndicator()}`;
  const logic = seqLogic(`{ s: 0 }`, `[[1300, { s: 1 }], [1900, { s: 2 }], [2500, { s: 3 }], [3100, { s: 4 }], [3500, { s: 5 }]]`, `{
    off: s === 0, busy: s >= 1 && s < 5, done: s >= 5,
    badgeStyle: s === 0 ? 'background:var(--fill2);color:var(--label2)' : s < 5 ? 'background:var(--tint-soft);color:var(--tint-text)' : 'background:var(--success-soft);color:var(--success)',
    title: s === 0 ? 'Offline' : s < 5 ? 'Syncing' : 'Synced',
    line: s === 0 ? '3 changes waiting · last sync 9:40' : s < 5 ? this._tf('Sending {0} of 3 changes', Math.min(3, s)) : 'Up to date · 3 devices',
    loaderOp: s >= 1 ? 1 : 0, dashStyle: 'stroke-dashoffset:' + [260, 225, 160, 80, 0, 0][s] + ';stroke:' + (s >= 5 ? 'var(--success)' : 'var(--tint)'),
    progStyle: '--v:' + [0, 12, 40, 72, 100, 100][s] + '%', progLine: s === 0 ? 'Waiting for a connection' : s < 5 ? [0, 12, 40, 72, 100][s] + '%' : 'Done at 9:41',
    it: { d0: s >= 2, w0: s < 2, c0: s >= 2 ? 'var(--success)' : 'var(--label4)', d1: s >= 3, w1: s < 3, c1: s >= 3 ? 'var(--success)' : 'var(--label4)', d2: s >= 4, w2: s < 4, c2: s >= 4 ? 'var(--success)' : 'var(--label4)' },
    devLine: s >= 5 ? 'Synced just now' : 'Last seen 9:12', devOp: s >= 5 ? 1 : 0.55 }`);
  // Static placement lives in classes so it mirrors in Arabic (style attributes with holes stay physical);
  // the wave draws in the direction of progress, so it turns with the progress bar.
  const css = MOTION_CSS + `
.ss-badge{position:absolute;left:20px;top:22px;width:56px;height:56px;border-radius:18px;display:flex;align-items:center;justify-content:center}
.ss-wave{position:absolute;right:14px;top:84px}
.lm[lang=ar] .ss-wave{transform:scaleX(-1)}`;
  return page.artboard({ title: 'Lumen · Motion · Sync state', w: 402, h: 874, state: { s: 0 }, body, logic, extraCss: css });
}

// ---------- ThemeSwitch (iPad): day / night slider, then paper ----------
function themeSwitch() {
  const RH = 150, LW = Math.round(RH * 1180 / 820);
  const tiles = [
    Th.tileCell(LW, RH, Th.scaled(K.lecturePage(3, 'ipad'), 1180, 820, LW, RH), 'Lecture 14 — Thermodynamics', 'Physics 201 · 9:41'),
    Th.tileCell(116, RH, Th.pdfPage(116, RH, { ink: true }), 'Ch. 3 — Kinetic theory', 'PDF · Page 12', { cell: 134 }),
    Th.tileCell(104, RH, Th.epubCover(104, RH), 'The Overstory', '41%', { cell: 120 }),
    Th.tileCell(116, RH, Th.journalPage(116, RH), 'Morning pages', 'Journal · 7:12', { cell: 130 }),
  ].join('');
  const pop = `<div class="popover" style="position:absolute;right:24px;top:92px;width:340px;padding:18px 18px 16px;z-index:40">
<div style="font:600 16px Inter;letter-spacing:-.2px">Appearance</div>
<div style="position:relative;height:56px;border-radius:28px;margin-top:14px;overflow:hidden" class="mv" >
<div class="mv" style="position:absolute;inset:0;{{ trackStyle }}"></div>
<span style="position:absolute;left:18px;top:16px;color:#E8A23A;display:flex">${icon('sun', 24)}</span><span style="position:absolute;right:18px;top:16px;color:#C9D4FF;display:flex">${icon('moon', 24)}</span>
<div class="mv" style="position:absolute;top:4px;width:48px;height:48px;border-radius:50%;background:#fff;box-shadow:0 3px 10px rgba(0,0,0,.25);display:flex;align-items:center;justify-content:center;{{ knobStyle }}">${icon('appearance', 22, { color: '#3A3A40' })}</div></div>
<div style="margin-top:14px">${S.segmented([{ label: 'Light', onClick: 'toLight', on: 'segLight' }, { label: 'Dark', onClick: 'toDark', on: 'segDark' }, { label: 'Automatic', onClick: 'toAuto', on: 'segAuto' }], { small: true })}<div class="sec t-footnote" style="margin:8px 2px 0">{{ autoLine }}</div></div>
<label class="row" for="pl" style="padding:12px 2px 0;min-height:0"><span class="row-main"><span class="row-title" style="display:block;font-size:14.5px">Keep pages light</span><span class="row-sub">Dark interface, white paper</span></span><input id="pl" type="checkbox" class="switch" checked="{{ plOn }}" onChange="{{ flipPl }}"></label>
<label class="row" for="wp" style="padding:10px 2px 0;min-height:0"><span class="row-main"><span class="row-title" style="display:block;font-size:14.5px">Warm paper look</span><span class="row-sub">Cream interface and pages in Light</span></span><input id="wp" type="checkbox" class="switch" checked="{{ wpOn }}" onChange="{{ flipWp }}"></label></div>`;
  const body = `${S.sidebarEcho()}${S.statusBar('ipad')}${S.ipadSidebar({ active: 'all' })}
<main style="position:absolute;left:304px;top:0;width:852px;height:820px">
<div style="position:absolute;left:0;top:86px"><h1 class="t-large">All notes</h1><div class="sec t-subhead" style="margin-top:2px">48 notebooks, notes, PDFs and books</div></div>
<div style="position:absolute;left:0;right:0;top:170px"><h2 class="t-title3" style="font-weight:700">Recent</h2><div style="display:flex;gap:22px;align-items:flex-start;margin-top:14px">${tiles}</div></div>
<div class="page card-shadow" style="position:absolute;left:0;right:0;top:420px;height:300px;border-radius:24px;overflow:hidden">${Th.scaled(K.lecturePage(2, 'ipad'), 1180, 820, 852, 592)}</div></main>
${S.ipadToolbar([[{ icon: 'grid', label: 'View' }, { icon: 'appearance', label: 'Appearance' }], S.glassBtn({ icon: 'plus', label: 'New', tint: true, size: 52 })], { right: 24 })}
${pop}
${motionChrome('Theme switch', 'Light, Dark, Automatic (follows iPadOS), 420 ms cross-fade', { left: 304 })}`;
  const css = MOTION_CSS + `.ts *{transition:background-color 420ms ease,color 420ms ease,fill 420ms ease,box-shadow 420ms ease}[data-motion=reduced].ts *{transition-duration:160ms}`;
  const logic = seqLogic(`{ theme: 'light', sel: 'light' }`, `[[900, { theme: 'dark', sel: 'dark' }], [2500, { theme: 'light', sel: 'auto' }], [4000, { theme: 'dark', sel: 'auto', sys: true }], [5600, { theme: 'light', sel: 'light', sys: false }]]`, `{
    toLight: () => { this.stop(); this.setState({ theme: 'light', sel: 'light' }); }, toDark: () => { this.stop(); this.setState({ theme: 'dark', sel: 'dark' }); }, toAuto: () => { this.stop(); this.setState({ theme: this.props.dark || st.sys ? 'dark' : 'light', sel: 'auto' }); },
    segLight: st.sel === 'light' ? 'on' : '', segDark: st.sel === 'dark' ? 'on' : '', segAuto: st.sel === 'auto' ? 'on' : '',
    autoLine: st.sel === 'auto' ? (this.themeName() === 'dark' ? 'Follows iPadOS. iPadOS turned dark at sunset' : 'Follows iPadOS. Now Light') : st.sel === 'dark' ? 'Always dark' : 'Always light',
    knobStyle: st.sel === 'dark' ? 'left:calc(100% - 52px)' : st.sel === 'auto' ? 'left:calc(50% - 24px)' : 'left:4px',
    trackStyle: this.themeName() === 'dark' ? 'background:linear-gradient(90deg,#1B2547,#0B0C10)' : 'background:linear-gradient(90deg,#FFE9B8,#CFE0FF)',
    plOn: !!st.pagesLight, flipPl: this.toggle('pagesLight'),
    // Warm paper look is a Light variant (owner decision 1): it shows only while the theme is light.
    wpOn: !!st.warm, flipWp: () => { this.stop(); const w = !st.warm; this.setState({ warm: w, theme: this.themeName() === 'dark' ? 'dark' : w ? 'paper' : 'light' }); } }`);
  return page.artboard({ title: 'Lumen · Motion · Theme switch', w: 1180, h: 820, state: { theme: 'light' }, body, logic, extraCss: css, rootClass: 'ts' });
}

// ---------- Recording (iPhone): live waveform and transcript ----------
function recording() {
  const N = 44;
  const lines = C.transcript.slice(0, 4);
  const body = `<div style="position:absolute;inset:0;background:var(--bg)"></div>${S.statusBar('iphone')}
${S.iphoneNavBar({ title: 'New recording', sub: 'Thesis · Lab meeting', leading: [{ icon: 'close', label: 'Close' }], trailing: [{ icon: 'more', label: 'More' }] })}
<div style="position:absolute;left:0;right:0;top:128px;text-align:center"><div class="num" style="font:600 64px/70px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-2px">{{ time }}</div>
<div class="sec t-footnote" style="display:flex;align-items:center;justify-content:center;gap:8px;margin-top:4px"><span style="width:8px;height:8px;border-radius:50%;background:var(--record);opacity:{{ recDot }}" class="{{ dotCls }}"></span>{{ status }}</div></div>
<div style="position:absolute;left:20px;right:20px;top:246px;height:120px;display:flex;align-items:center;gap:3px;overflow:hidden">
<sc-for list="{{ bars }}" as="b" hint-placeholder-count="${N}"><span style="{{ b.st }}"></span></sc-for></div>
<div style="position:absolute;left:20px;right:20px;top:380px;display:flex;justify-content:space-between" class="sec num t-caption2"><span>-0:08</span><span>Now</span></div>
<div style="position:absolute;left:16px;right:16px;top:408px">
<div style="display:flex;align-items:center;gap:8px;margin:0 4px 10px"><span class="t-over sec">Live transcript</span><span class="badge-soft badge" style="font-size:10.5px">On this iPhone</span></div>
<div class="card" style="padding:0 18px;height:214px;overflow:hidden;display:flex;flex-direction:column;justify-content:flex-end;-webkit-mask-image:linear-gradient(transparent 0,#000 44px);mask-image:linear-gradient(transparent 0,#000 44px)">${lines.map((l, i) => `<sc-if value="{{ tl.l${i} }}" hint-placeholder-val="{{ ${i < 2} }}"><div class="anim-rise" style="display:flex;gap:12px;padding:12px 0;${i ? 'border-top:.5px solid var(--sep)' : ''}"><span class="num sec" style="font:600 12px 'Inter Tight',Inter,system-ui,sans-serif;width:38px;flex-shrink:0;padding-top:2px">${l.t}</span><div><div style="font:600 13px Inter">${l.who}</div><div style="font:400 15px/21px Inter;margin-top:2px">${l.text}</div></div></div></sc-if>`).join('')}</div></div>
<div style="position:absolute;left:0;right:0;bottom:116px;display:flex;align-items:center;justify-content:center;gap:40px">
${S.glassBtn({ icon: 'flag', label: 'Mark this moment', size: 52 })}
<button onClick="{{ toggleRec }}" aria-label="{{ recLabel }}" style="position:relative;width:76px;height:76px;border-radius:50%;box-shadow:0 0 0 4px var(--bg),0 0 0 6px var(--sep-strong);display:flex;align-items:center;justify-content:center"><sc-if value="{{ live }}" hint-placeholder-val="{{ true }}"><span class="anim-ring" style="position:absolute;inset:0;border-radius:50%;background:var(--record);opacity:.35"></span></sc-if><span class="mv-fast" style="{{ coreStyle }};background:var(--record)"></span></button>
${S.glassBtn({ icon: 'pause', label: 'Pause', size: 52 })}</div>
<sc-if value="{{ saved }}" hint-placeholder-val="{{ false }}">${S.toast({ text: 'Saved to Thesis · 0:07', icon: 'check', bottom: 210 })}</sc-if>
${motionChrome('Recording', 'Live waveform, 110 ms ticks', { device: 'iphone' })}${S.homeIndicator()}`;
  const extra = `
  wave(n) { const t = n * 0.45; return Array.from({ length: ${N} }, (_, i) => { const k = i + n; return Math.max(0.08, Math.abs(Math.sin(k * 0.55) * 0.55 + Math.sin(k * 1.9 + t) * 0.3 + Math.sin(k * 0.17) * 0.2)); }); }
  go() { this.stop(); this.setState({ n: 0, live: true, saved: false }); this._tick = setInterval(() => { const n = this.state.n + 1; if (n >= 64) { clearInterval(this._tick); this._tick = null; this.setState({ live: false, saved: true }); return; } this.setState({ n }); }, 110); }`;
  const logic = `
  componentDidMount() { this.go(); }
  ${extra}
  vals() { const st = this.state; const n = st.n; const secs = Math.floor(n * 0.11);
    const h = this.wave(n);
    return { replayAll: () => this.go(), live: st.live, saved: st.saved,
      time: '00:0' + Math.min(9, secs) + '.' + Math.floor((n * 11) % 100 / 10),
      status: st.live ? 'Recording · Thesis' : 'Stopped', recDot: st.live ? 1 : 0.3, dotCls: st.live ? 'anim-pulse' : '',
      bars: h.map((v, i) => ({ st: 'flex:1;border-radius:3px;background:' + (i > ${N - 4} ? 'var(--record)' : 'var(--label)') + ';opacity:' + (i > ${N - 4} ? 1 : 0.35 + 0.65 * (i / ${N})) + ';height:' + Math.round(10 + v * 100) + 'px;transition:height 110ms linear' })),
      tl: { l0: true, l1: n > 14, l2: n > 34, l3: n > 54 },
      coreStyle: st.live ? 'width:30px;height:30px;border-radius:8px' : 'width:60px;height:60px;border-radius:50%',
      recLabel: st.live ? 'Stop recording' : 'Record again',
      toggleRec: () => { if (st.live) { this.stop(); this.setState({ live: false, saved: true }); } else { this.go(); } } };
  }`;
  return page.artboard({ title: 'Lumen · Motion · Recording', w: 402, h: 874, state: { n: 0, live: true, saved: false }, body, logic, extraCss: MOTION_CSS });
}

// ---------- SearchResults (iPhone): typing, then results arrive ----------
function searchResults() {
  const res = C.search.results;
  const kindIcon = { lec14: 'notebook', ch3: 'pdf', thesisOutline: 'note', labmeeting: 'voice', slides: 'slides' };
  const handSnip = `<div class="page" style="position:relative;height:64px;border-radius:12px;margin-top:10px;overflow:hidden;box-shadow:inset 0 0 0 .5px var(--sep)"><div style="position:absolute;left:-43px;top:-291px;width:1180px;height:820px;transform:scale(.62);transform-origin:0 0">${K.lecturePage(3, 'ipad')}</div><div style="position:absolute;left:6px;top:14px;width:56px;height:26px;border-radius:8px;background:rgba(255,226,77,.5);mix-blend-mode:multiply"></div></div>`;
  const row = (r, i) => { const d = C.doc(r.doc); const snip = r.snippet.replace(/(Carnot)/i, '<mark style="background:var(--tint-soft);color:var(--tint-text);border-radius:4px;padding:0 2px">$1</mark>'); return `<sc-if value="{{ rs.r${i} }}" hint-placeholder-val="{{ ${i < 2} }}"><div class="anim-rise" style="padding:14px 16px;${i ? 'border-top:.5px solid var(--sep)' : ''}"><div style="display:flex;align-items:center;gap:10px"><span class="row-icon" style="width:28px;height:28px;background:${d.folder ? C.folder(d.folder).color : '#59607A'}">${icon(kindIcon[r.doc] || 'note', 16, { color: '#fff', sw: 1.9 })}</span><div style="flex:1;min-width:0"><div class="row-title">${d.short || d.title}</div><div class="row-sub">${r.where}</div></div></div><div style="font:400 14.5px/20px Inter;margin-top:8px;color:var(--label3)">${snip}</div>${r.hand ? handSnip : ''}</div></sc-if>`; };
  const body = `<div style="position:absolute;inset:0;background:var(--bg2)"></div>${S.statusBar('iphone')}
<div style="position:absolute;left:16px;right:16px;top:58px;display:flex;gap:10px;align-items:center"><label class="search glass" style="flex:1;min-width:0;height:48px;padding-left:16px">${icon('search', 19)}<input aria-label="Search" value="{{ q }}" readonly style="font-size:17px"><span style="width:2px;height:22px;background:var(--tint);border-radius:1px" class="anim-pulse"></span></label><button class="btn btn-plain" style="height:44px;font-weight:500">Cancel</button></div>
<div style="position:absolute;left:16px;right:0;top:122px;display:flex;gap:8px">${[['All', '{{ cnt.all }}', true], ['Handwriting', '1'], ['PDFs', '1'], ['Recordings', '1']].map(([l, c, on]) => `<span class="chip chip-s ${on ? 'on' : ''}">${l} <span class="num" style="opacity:.7">${c}</span></span>`).join('')}</div>
<div style="position:absolute;left:16px;right:16px;top:168px">
<sc-if value="{{ searching }}" hint-placeholder-val="{{ false }}"><div class="card" style="padding:16px">${[0, 1, 2].map(() => `<div style="display:flex;gap:12px;align-items:center;margin-bottom:16px"><span class="skel" style="width:28px;height:28px;border-radius:8px"></span><div style="flex:1"><div class="skel" style="height:12px;width:60%;border-radius:6px"></div><div class="skel" style="height:10px;width:40%;border-radius:5px;margin-top:8px"></div></div></div>`).join('')}<div class="sec t-footnote">Searching handwriting, PDFs, books and recordings</div></div></sc-if>
<sc-if value="{{ hasRes }}" hint-placeholder-val="{{ true }}"><div class="card">${res.map(row).join('')}</div></sc-if></div>
${motionChrome('Search results', 'Typing, then results arrive in 40 ms steps', { device: 'iphone' })}${S.homeIndicator()}`;
  const steps = [];
  'carnot'.split('').forEach((c, i) => steps.push([250 + i * 130, `{ q: '${'carnot'.slice(0, i + 1)}', k: ${i < 2 ? 0 : 1} }`]));
  steps.push([1300, '{ k: 2 }'], [1500, '{ k: 3 }'], [1700, '{ k: 4 }'], [1900, '{ k: 5 }'], [2100, '{ k: 6 }']);
  const logic = seqLogic(`{ q: '', k: 0 }`, `[${steps.map(([ms, p]) => `[${ms}, ${p}]`).join(', ')}]`, `{
    q: st.q, searching: st.k === 1, hasRes: st.k >= 2,
    rs: { r0: st.k >= 2, r1: st.k >= 3, r2: st.k >= 4, r3: st.k >= 5, r4: st.k >= 6 },
    cnt: { all: st.k >= 2 ? String(Math.min(5, st.k - 1)) : '0' } }`);
  return page.artboard({ title: 'Lumen · Motion · Search results', w: 402, h: 874, state: { q: '', k: 0 }, body, logic, extraCss: MOTION_CSS + '.skel{background:linear-gradient(90deg,var(--fill) 0%,var(--fill3) 50%,var(--fill) 100%);background-size:200% 100%;animation:lm-shimmer 1.2s linear infinite}' });
}

out('OpenNotebook', openNotebook());
out('PenTray', penTray());
out('SheetPresent', sheetPresent());
out('CardFlip', cardFlip());
out('SyncState', syncState());
out('ThemeSwitch', themeSwitch());
out('Recording', recording());
out('SearchResults', searchResults());

// ---------- Motion pass: catalog patterns that were new for Apple (iPhone boards, same format) ----------
// Every move here comes from kit/motion.js, the helper the Places and Read boards use, so the board is the screen motion.
const MO = require('../../kit/motion');
const ph = (inner, title, sub) => `<div style="position:absolute;inset:0;background:var(--bg2)"></div>${S.statusBar('iphone')}${inner}
${reducedToggle(764, 222)}${motionChrome(title, sub, { device: 'iphone' })}${S.homeIndicator()}`;
const PH = { w: 402, h: 874 };
const MO_CSS = MOTION_CSS + `
.mp-big{font:600 64px/70px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-2px}
.mp-row{display:flex;align-items:center;gap:12px;min-height:52px;padding:0 16px;background:var(--card)}
.mp-row+.mp-row{box-shadow:inset 0 .5px 0 var(--sep)}
.mp-row.gone{animation:mp-fold 320ms cubic-bezier(.22,1,.36,1) 120ms forwards;overflow:hidden}
@keyframes mp-fold{from{max-height:52px;min-height:0}to{max-height:0;min-height:0;opacity:0}}
[data-motion=reduced] .mp-row.gone{animation:none;display:none}
.mp-cb{width:24px;height:24px;border-radius:50%;box-shadow:inset 0 0 0 1.6px var(--label3);display:grid;place-items:center;flex:none;color:transparent}
.mp-row.mo-done .mp-cb{background:var(--tint);box-shadow:none;color:#fff}
.mp-thumb{width:110px;height:146px;border-radius:12px;overflow:hidden;position:relative;box-shadow:0 0 0 .5px var(--sep),var(--sh-tile)}
.mp-thumb .page{position:absolute;inset:0}
.mp-sig path{fill:none;stroke:var(--tint);stroke-width:5;stroke-linecap:round;stroke-linejoin:round}
.mp-sig .ghost{opacity:.14}`;

// Push and pop on the iPhone stack (lib.js screens() does the same with VIS/UND)
function pushPop() {
  const rows = [['appearance', 'Appearance', '#0A84FF'], ['pen', 'Pen and handwriting', '#FF9F0A'], ['sync', 'Sync and devices', '#30D158']];
  const root = `<sc-if value="{{ vis.root }}" hint-placeholder-val="{{ true }}"><section class="mo-view {{ und.root }}" style="position:absolute;inset:0;background:var(--bg2)">${S.statusBar('iphone')}<h1 class="nav-large" style="position:absolute;left:20px;top:108px;margin:0">Settings</h1><div style="position:absolute;left:16px;right:16px;top:170px">${S.list(rows.map(([k, t, c]) => S.listRow({ icon: k === 'appearance' ? 'appearance' : k === 'pen' ? 'pen' : 'sync', iconBg: c, title: t, chevron: true })), { style: 'border-radius:20px;overflow:hidden' })}</div></section></sc-if>`;
  const sub = `<sc-if value="{{ vis.app }}" hint-placeholder-val="{{ false }}"><section class="mo-view {{ und.app }}" style="position:absolute;inset:0;background:var(--bg2)">${S.statusBar('iphone')}${S.iphoneNavBar({ leading: [{ icon: 'back', label: 'Back' }] })}<h1 class="nav-large" style="position:absolute;left:20px;top:108px;margin:0">Appearance</h1><div style="position:absolute;left:16px;right:16px;top:170px">${S.list([S.listRow({ title: 'Theme', value: 'Automatic' }), S.listRow({ title: 'Look', value: 'Lumen blue' }), S.listRow({ title: 'Text size', value: '100 %' })], { style: 'border-radius:20px;overflow:hidden' })}</div></section></sc-if>`;
  const body = `${root}${sub}${reducedToggle(764, 222)}${motionChrome('Push and pop', 'The page slides in over the list, 420 ms; back slides it out', { device: 'iphone' })}${S.homeIndicator()}`;
  const logic = seqLogic(`{ v: 'root', pp: null, pd: null }`, `[[600, { v: 'app', pp: 'root', pd: 'push' }], [1100, { pp: null }], [2000, { v: 'root', pp: 'app', pd: 'back' }], [2500, { pp: null }]]`, `{
    vis: { root: st.v === 'root' || st.pp === 'root', app: st.v === 'app' || st.pp === 'app' },
    und: { root: st.pp === 'root' ? 'mo-oldv' + (st.pd === 'back' ? ' back' : '') : '', app: st.pp === 'app' ? 'mo-oldv' + (st.pd === 'back' ? ' back' : '') : '' }, ${RM_VALS} }`);
  return page.artboard(Object.assign({ title: 'Lumen · Motion · Push and pop', state: { v: 'root' }, body, logic, extraCss: MO_CSS }, PH));
}

function numberRoll() {
  const inner = `<div style="position:absolute;left:24px;right:24px;top:140px;display:flex;flex-direction:column;gap:36px">
<div><div class="t-over sec">Page</div><div class="mp-big num">${MO.roll('{{ pg }}')}<span class="sec" style="font-size:30px"> / 12</span></div></div>
<div><div class="t-over sec">Cards due</div><div class="mp-big num">${MO.roll('{{ due }}')}</div></div>
<div><div class="t-over sec">Recording</div><div class="mp-big num no-tr" translate="no" dir="ltr">${MO.roll('{{ tm.m }}')}:${MO.roll('{{ tm.t }}')}${MO.roll('{{ tm.u }}')}</div></div></div>`;
  const logic = seqLogic(`{ pg: 3, due: 23, sec: 7 }`, `[[500, { pg: 4 }], [1000, { pg: 5, sec: 8 }], [1500, { due: 22 }], [2000, { pg: 4, sec: 9 }], [2600, { sec: 10 }]]`, `{
    pg: String(st.pg), due: String(st.due), tm: { m: String(Math.floor(st.sec / 60)), t: String(Math.floor((st.sec % 60) / 10)), u: String(st.sec % 10) }, ${RM_VALS} }`);
  return page.artboard(Object.assign({ title: 'Lumen · Motion · Number roll', state: { pg: 3, due: 23, sec: 7 }, body: ph(inner, 'Number roll', 'Up when it grows, down when it shrinks, 300 ms'), logic, extraCss: MO_CSS }, PH));
}

function toastStack() {
  const inner = `<h1 class="nav-large" style="position:absolute;left:20px;top:108px;margin:0">Notes</h1><div style="position:absolute;left:16px;right:16px;top:170px;border-radius:20px;overflow:hidden">${['Lecture 14', 'Lab book', 'Journal'].map((t) => `<div class="mp-row"><span class="grow" style="flex:1;font:500 16px Inter">${t}</span>${icon('archive', 20)}</div>`).join('')}</div>
<sc-if value="{{ prevOn }}" hint-placeholder-val="{{ false }}"><div class="toast mo-prev" aria-hidden="true" style="bottom:200px">${icon('check', 18, { sw: 2.4 })}<span>{{ prev }}</span></div></sc-if>
<sc-if value="{{ on }}" hint-placeholder-val="{{ false }}"><div class="toast anim-toast" role="status" style="bottom:200px">${icon('check', 18, { sw: 2.4 })}${MO.swap('{{ text }}')}<button class="btn btn-plain" style="height:36px">Undo</button></div></sc-if>`;
  const logic = seqLogic(`{ t: null, p: null }`, `[[500, { t: 'Lecture 14 archived' }], [1700, { t: 'Lab book archived', p: 'Lecture 14 archived' }], [2100, { p: null }]]`, `{
    on: !!st.t, text: st.t || '', prevOn: !!(st.p && st.t), prev: st.p || '', ${RM_VALS} }`);
  return page.artboard(Object.assign({ title: 'Lumen · Motion · Toast stack', state: { t: null }, body: ph(inner, 'Toast stack', 'The old toast steps back, the text swaps, 320 ms'), logic, extraCss: MO_CSS }, PH));
}

function selectionPill() {
  const inner = `<div style="position:absolute;left:16px;right:16px;top:120px;display:flex;flex-direction:column;gap:30px">
<div><div class="t-over sec" style="margin-bottom:10px">Segmented control</div>${S.segmented([['Day', 'sg.s0'], ['Week', 'sg.s1'], ['Month', 'sg.s2']].map(([l, on]) => ({ label: l, on })), { fit: false })}</div>
<div><div class="t-over sec" style="margin-bottom:10px">Filter chips</div><div data-pill style="display:flex;gap:8px;flex-wrap:wrap">${['All', 'Notebooks', 'PDFs', 'Books'].map((l, i) => `<span class="chip {{ ch.c${i} }}">${l}</span>`).join('')}</div></div></div>
`;
  const body = ph(inner, 'Sliding selection', 'The selection slides from the old choice, 240 ms');
  const logic = seqLogic(`{ k: 0 }`, `[[500, { k: 1 }], [1300, { k: 2 }], [2100, { k: 0 }]]`, `{
    sg: { s0: st.k === 0 ? 'on' : '', s1: st.k === 1 ? 'on' : '', s2: st.k === 2 ? 'on' : '' }, ch: { c0: st.k === 0 ? 'on' : '', c1: st.k === 1 ? 'on' : '', c2: st.k === 2 ? 'on' : '', c3: '' }, ${RM_VALS} }`);
  return page.artboard(Object.assign({ title: 'Lumen · Motion · Sliding selection', state: { k: 0 }, body, logic, extraCss: MO_CSS }, PH));
}

function strikeUndo() {
  const t = ['Re-run the drift test', 'Book the trap for Thursday', 'Email Lena the plots'];
  const inner = `<h1 class="nav-large" style="position:absolute;left:20px;top:108px;margin:0">This week</h1><div style="position:absolute;left:16px;right:16px;top:170px;border-radius:20px;overflow:hidden">${t.map((x, i) => `<div class="mp-row {{ rw.r${i} }}"><span class="mp-cb">${icon('check', 14, { sw: 2.6 })}</span><span class="mo-strike" style="font:500 16px Inter">${x}</span></div>`).join('')}</div>
<sc-if value="{{ tOn }}" hint-placeholder-val="{{ false }}"><div class="toast anim-toast" role="status" style="bottom:200px">${icon('check', 18, { sw: 2.4 })}<span>Task done</span><button class="btn btn-plain" style="height:36px">Undo</button></div></sc-if>`;
  const logic = seqLogic(`{ d: 0 }`, `[[500, { d: 1 }], [1100, { d: 2 }], [2300, { d: 0 }]]`, `{
    rw: { r0: st.d === 1 ? 'mo-done' : st.d === 2 ? 'mo-done gone' : '', r1: '', r2: '' }, tOn: st.d > 0, ${RM_VALS} }`);
  return page.artboard(Object.assign({ title: 'Lumen · Motion · Strike and undo', state: { d: 0 }, body: ph(inner, 'Strike-through and undo', 'Line from the reading start, fold, Undo'), logic, extraCss: MO_CSS }, PH));
}

function inkMark() {
  const d = 'M6 40 C 22 10, 34 10, 40 34 S 58 52, 66 26 S 88 8, 96 34 S 118 50, 128 24 S 150 10, 160 32 S 182 44, 194 18';
  const inner = `<sc-if value="{{ run }}" hint-placeholder-val="{{ true }}"><div style="position:absolute;left:0;right:0;top:220px;display:flex;flex-direction:column;align-items:center;gap:22px"><div class="glow mo-bloom" style="position:relative;isolation:isolate">${require('../../kit/brand').appIcon('arch', 96)}</div>
<svg class="mp-sig mo-ink" width="300" height="84" viewBox="0 0 200 56" aria-hidden="true"><path class="ghost" d="${d}"/><path class="ink" style="--len:380" d="${d}"/></svg><div class="t-title2">Welcome to Inkstead</div></div></sc-if>`;
  const logic = seqLogic(`{ run: false }`, `[[60, { run: true }]]`, `{ run: st.run, ${RM_VALS} }`);
  return page.artboard(Object.assign({ title: 'Lumen · Motion · Ink mark', state: { run: true }, body: ph(inner, 'Ink mark', 'A pen line written once, 1.2 s; the light blooms behind'), logic, extraCss: MO_CSS }, PH));
}

function firstFrame() {
  const inner = `<h1 class="nav-large" style="position:absolute;left:20px;top:108px;margin:0">Physics 201</h1><sc-if value="{{ run }}" hint-placeholder-val="{{ true }}"><div style="position:absolute;left:16px;right:16px;top:180px;display:grid;grid-template-columns:repeat(3,1fr);gap:14px">${['paper-lined', 'paper-grid', 'paper-dotted', 'paper-lined', 'paper-plain', 'paper-grid'].map((p) => `<div class="mp-thumb"><span class="page ${p} mo-ff" style="--gap:14px"></span></div>`).join('')}</div></sc-if>`;
  const logic = seqLogic(`{ run: false }`, `[[60, { run: true }]]`, `{ run: st.run, ${RM_VALS} }`);
  return page.artboard(Object.assign({ title: 'Lumen · Motion · First frame', state: { run: true }, body: ph(inner, 'First frame', 'Cached page first, sharp render fades in, no shimmer'), logic, extraCss: MO_CSS }, PH));
}

// Motion map: what moves on each iPhone screen (iPad rows are added by the tablet pass).
function motionMap() {
  const C2 = (t) => `<span class="no-tr" translate="no" dir="ltr">${t}</span>`;
  const R = [
    ['All places', 'Push and pop: the page slides in over the list, back slides it out', 'Row, Back, edge swipe', C2('page 420 smooth'), 'Crossfade 160 ms'],
    ['All places', 'Toast stack: the old toast steps back, the text swaps', 'Any result with Undo', C2('toast 320 · quick 180'), 'Crossfade'],
    ['All places', 'Sheets rise, popovers and menus grow from their button, alerts grow in place', 'Open and close', C2('sheet 420 smooth · base 260'), 'Crossfade 160 ms'],
    ['All places', 'Sliding selection in segmented controls, chips and the tab bar', 'Tap a segment, chip or tab', C2('quick 180 + 60 smooth'), 'Jump'],
    ['All places', 'Appearance crossfade', 'Light, Dark, Automatic', C2('quick, 350 ms'), 'Instant'],
    ['Tab bar', 'No transition between tabs (iOS): the selection slides only', 'Tap a tab', C2('quick'), 'Jump'],
    ['Today', 'Day title swaps, open-task count rolls, task strike', 'Day tap; tick', C2('base 260 · quick'), 'Crossfade; strike shown'],
    ['Library', 'Tile zooms into the page, first frame on tiles', 'Tile tap; load', C2('page 560 smooth'), 'Crossfade'],
    ['Search', 'Results arrive in steps, count rolls', 'Typing settles', C2('stagger 40 · quick'), 'Crossfade'],
    ['Tasks', 'Strike from the reading start, fold, Undo', 'Tick', C2('250 ms · sheet'), 'Shown at once'],
    ['Sync', 'Status swaps, the orb breathes while syncing', 'Sync now', C2('quick · breathe'), 'Still orb'],
    ['Study', 'Card flips, rated card leaves, next comes up', 'Show answer; rate', C2('flip 520 · base'), 'Crossfade'],
    ['Voice', 'Recording orb follows the level, breathes when paused; timer digits roll', 'Record; Pause', C2('breathe · quick'), 'Still orb'],
    ['Notebook, PDF, ePub, Slides, Scan', 'Page number rolls; the pen tray widens into its panel', 'Page turn; tray', C2('quick · snappy'), 'Instant'],
    ['First run', 'Pen line written under the mark, light blooms', 'Welcome', C2('1.2 s · breathe once'), 'Written line'],
    ['Reading and writing surfaces', 'Nothing moves on the page while reading or writing', '', '', ''],
  ];
  // iPad rows: moves that only exist where the sidebar, a list and the content column share the screen.
  const RP = [
    ['iPad · content column', 'Push: the sub-page slides in over the old one (old moves a third, dims); back slides it out', 'Row in the column; Back', C2('sheet 420 smooth'), 'Crossfade 160 ms'],
    ['iPad · content column', 'A sibling picked in the sidebar or list crossfades in place', 'Sidebar item; list row', C2('quick 180 ease out'), 'Crossfade 160 ms'],
    ['iPad · content column', 'A tile or card zooms into the column', 'Tile or card tap', C2('page 560 smooth'), 'Crossfade'],
    ['Settings (iPad)', 'Category pages crossfade, rows push', 'Category; row', C2('quick · sheet'), 'Crossfade'],
    ['Library (iPad)', 'Folders and smart folders crossfade, a sub-folder pushes', 'Sidebar; folder', C2('quick · sheet'), 'Crossfade'],
    ['Tasks (iPad)', 'List, To-do, Calendar and Reminders crossfade; list title swaps', 'Smart list; view', C2('quick · base'), 'Crossfade'],
    ['AI (iPad)', 'Answer and source pages push from the chat', 'Source; Back', C2('sheet 420 smooth'), 'Crossfade'],
    ['Voice (iPad)', 'Player, notes and chat panes crossfade; conversation title swaps', 'Recording; tab', C2('quick · base'), 'Crossfade'],
    ['PDF (iPad)', 'Page number rolls in the scrubber', 'Scrub; page turn', C2('quick'), 'Instant'],
  ];
  const tk = [['quick', 'quick 180 ms snappy (controls only)', 'spatialFast 0.9 · 1400'], ['standard', 'sheet 420 ms smooth', 'spatialDefault 0.9 · 700'], ['emphasized', 'page 560 ms smooth', 'spatialSlow 0.9 · 300'], ['fade', 'quick 180 ms ease out', 'effectsDefault 1 · 1600'], ['breathe', 'breathe 3.8 s loop', 'breathe 3800 ms loop']];
  const th = (a) => `<tr>${a.map((x) => `<th style="text-align:start;padding:8px 12px;font:600 12px Inter;color:var(--label2);border-bottom:.5px solid var(--sep)">${x}</th>`).join('')}</tr>`;
  const td = (a) => `<tr>${a.map((x) => `<td style="padding:9px 12px;font:500 13px/18px Inter;vertical-align:top;border-bottom:.5px solid var(--sep)">${x}</td>`).join('')}</tr>`;
  const body = `<div style="position:absolute;inset:0;background:var(--bg2);overflow:auto;padding:40px 48px">
<div class="t-over sec">Lumen · Motion</div><h1 class="t-large" style="margin:4px 0 6px">Motion map</h1><p class="sec t-subhead" style="margin:0 0 24px;max-width:760px">What moves on each iPhone screen, what starts it, its token and what Reduce Motion does. Catalog names are aliases of the kit tokens, not a third set.</p>
<div class="card" style="padding:8px 8px 4px;margin-bottom:24px"><table style="width:100%;border-collapse:collapse">${th(['Catalog', 'Apple token', 'Android'])}${tk.map(([a, b, c]) => td([C2(a), C2(b), C2(c)])).join('')}</table></div>
<div class="card" style="padding:8px 8px 4px"><table style="width:100%;border-collapse:collapse">${th(['Place', 'What moves', 'Trigger', 'Token', 'Reduce Motion'])}${R.map(td).join('')}</table></div>
<h2 class="t-title3" style="margin:28px 0 10px">iPad</h2><p class="sec t-subhead" style="margin:0 0 12px;max-width:760px">iPad boards add these moves; every row above also applies.</p>
<div class="card" style="padding:8px 8px 4px"><table style="width:100%;border-collapse:collapse">${th(['Place', 'What moves', 'Trigger', 'Token', 'Reduce Motion'])}${RP.map(td).join('')}</table></div>
<p class="sec t-footnote" style="margin:18px 0 0">SwiftUI: .navigationTransition(.zoom(sourceID:in:)) for tiles, .contentTransition(.numericText()) for numbers, .transition(.push(from:)) and matchedGeometryEffect for the selection, PhaseAnimator for the orb, @Environment(\\.accessibilityReduceMotion) for the fallbacks.</p></div>`;
  return page.artboard({ title: 'Lumen · Motion · Map', w: 1180, h: 1760, state: {}, body, logic: 'vals() { return {}; }', extraCss: '' });
}

out('PushPop', pushPop());
out('NumberRoll', numberRoll());
out('ToastStack', toastStack());
out('SelectionPill', selectionPill());
out('StrikeUndo', strikeUndo());
out('InkMark', inkMark());
out('FirstFrame', firstFrame());
out('Map', motionMap());
