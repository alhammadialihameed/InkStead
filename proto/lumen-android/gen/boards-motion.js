// SPDX-License-Identifier: GPL-3.0-or-later
// Motion boards (DS-Motion-<Moment>.dc.html and DS-Motion-Map.dc.html): one board per motion moment, in the same order
// as Apple's eight moments, then the catalog patterns Apple did not cover, then the per-screen map. Every board has a
// live demo with Replay and its states, the token, the Compose approach, the remove-animations fallback and the RTL
// note. All motion comes from kit/motion.js (the same helper the screen boards use), so the demo is the screen motion.
'use strict';
const { T, S, board, card, grid, lab, ul, tl, tbl, frame, scaled, build } = require('./common');
const M = require('./minis');
const P = require('../kit/paths');
const MO = require('../kit/motion');
const K = require(P.LUMEN_KIT + '/ink');
const B = require(P.LUMEN_KIT + '/brand');

const n = (t) => `<span class="no-tr" translate="no" dir="ltr">${t}</span>`;
const code = (t) => `<code class="no-tr mb-code" translate="no" dir="ltr">${t}</code>`;
const fr = (w, h, inner, o) => scaled(w, h, 1, frame(w, h, inner, Object.assign({ style: 'border-radius:28px;overflow:hidden;background:var(--m-cv)' }, o || {})));
const TK = MO.TOKENS;
const tok = (k, extra) => `${n(k)} = ${n(TK[k].android + (TK[k].spring ? ` · ${TK[k].spring[0]} · ${TK[k].spring[1]}` : ` · ${TK[k].ms} ms`))}${extra ? ' · ' + extra : ''}`;

const CSS = `
.mb-code{font:500 12.5px/18px ui-monospace,SFMono-Regular,Menlo,monospace;white-space:pre-wrap;word-break:break-word}
.mb-live{display:flex;flex-direction:column;gap:14px;align-items:stretch}.mb-live>*{min-width:0}
.mb-stage{display:flex;gap:28px;align-items:flex-start;flex-wrap:wrap}.mb-stage>.ds-fitw{flex:1 1 100%}
.mb-tile{display:flex;flex-direction:column;gap:6px;text-align:start;border-radius:16px;padding:0;background:none}
.mb-tile .page{width:100%;height:120px;border-radius:14px;box-shadow:0 0 0 1px var(--m-olv)}
.mb-tile b{font:600 13px/18px system-ui,sans-serif;color:var(--m-on)}
.mb-view{position:absolute;inset:0;background:var(--m-s);display:flex;flex-direction:column}
.mb-big{font:400 56px/64px system-ui,sans-serif;color:var(--m-on);font-variant-numeric:tabular-nums}
.mb-fc{width:300px;min-height:180px;padding:20px 22px;display:flex;flex-direction:column;gap:10px}
.mb-fc .q{font:600 20px/26px system-ui,sans-serif}
.mb-fc.mo-leave{animation:mb-leave 220ms cubic-bezier(.3,0,.8,.15) forwards}
@keyframes mb-leave{to{transform:translateX(40%) rotate(4deg);opacity:0}}
.lm[dir=rtl] .mb-fc.mo-leave{animation-name:mb-leaver}
@keyframes mb-leaver{to{transform:translateX(-40%) rotate(-4deg);opacity:0}}
.an[data-motion=reduced] .mb-fc.mo-leave{animation:m-fade 150ms linear reverse forwards}
.mb-row{display:flex;align-items:center;gap:12px;min-height:56px;padding:0 16px;border-radius:16px;background:var(--m-cd,var(--m-s1))}
.mb-row.gone{animation:mb-fold 300ms cubic-bezier(.2,0,0,1) 120ms forwards;overflow:hidden}
@keyframes mb-fold{from{max-height:56px;min-height:0}to{max-height:0;min-height:0;opacity:0;margin-top:-8px}}
.an[data-motion=reduced] .mb-row.gone,.an[data-eink=on] .mb-row.gone{animation:none;display:none}
.mb-cb{width:22px;height:22px;border-radius:6px;border:2px solid var(--m-onv);display:grid;place-items:center;flex:none}
.mb-row.mo-done .mb-cb{background:var(--m-p);border-color:var(--m-p);color:var(--m-onp)}
.mb-thumb{width:150px;height:200px;border-radius:12px;box-shadow:0 0 0 1px var(--m-olv);overflow:hidden;position:relative}
.mb-thumb .page{position:absolute;inset:0}
.mb-edgehint{position:absolute;inset-block:40% 40%;inset-inline-start:0;width:4px;border-radius:0 4px 4px 0;background:var(--m-p);opacity:.5}
.mb-pv{position:absolute;inset:0;background:var(--m-s);display:flex;flex-direction:column;transform-origin:50% 50%}
.mb-pv .sc-edge{position:absolute;inset-block:0;inset-inline-start:0;width:28px;touch-action:none;cursor:grab;z-index:2}
.mb-pv.sc-pback{animation:mb-pback 250ms cubic-bezier(.3,0,.8,.15) forwards}
@keyframes mb-pback{from{transform:translateX(var(--pb-x,0px)) scale(var(--pb-s,1));border-radius:28px}to{transform:translateX(calc(var(--pb-x,0px) * 3)) scale(.86);opacity:0;border-radius:28px}}
.mb-snack{position:absolute;inset-inline:12px;bottom:16px;z-index:5}
.mb-glowcard{padding:20px 22px;width:340px}
.mb-sig path{fill:none;stroke:var(--m-p);stroke-width:5;stroke-linecap:round;stroke-linejoin:round}
.mb-sig .ghost{opacity:.14}
.mb-bloom{position:absolute;inset:-40px;border-radius:50%;background:radial-gradient(closest-side,color-mix(in srgb,var(--m-p) 30%,transparent),transparent);pointer-events:none;opacity:0}
.an[data-eink=on] .mb-bloom{display:none}
`;

// One board. o: { id, name, intro, demo, caption, states: [[label, handler, onHole]], logic (vals body pieces), spec rows }
function mb(o) {
  const states = o.states ? `<div class="m-cbg" role="group" aria-label="States">${o.states.map(([l, h, on]) => `<button class="m-btn tonal xs {{ ${on} }}" onClick="{{ ${h} }}">${l}</button>`).join('')}</div>` : '';
  const live = `<div class="mb-live"><div class="ds-tw">${S.btn('Replay', { icon: 'replay', onClick: 'again' })}${states}</div>${o.demo}</div>`;
  const spec = tbl(['', ''], [
    ['Trigger', o.trigger], ['Token', `<span class="no-tr mb-tok" translate="no" dir="ltr">${o.token}</span>`], ['Compose', code(o.compose)], ['Remove animations', o.reduced], ['Right to left', o.rtl], ['E-ink', o.eink || 'No motion: the end state shows at once and the screen refreshes once.'], ['On the screens', o.where],
  ]);
  const body = `${grid('1.2fr 1fr', card('Live', o.caption || 'Replay runs it again. Turn on Reduce motion, E-ink or AR above to compare.', live) + card('Spec', '', spec))}${o.more || ''}`;
  return build(`DS-Motion-${o.id}.dc.html`, { title: `Lumen Android · Motion · ${o.name}`, h: o.h || 1200, ink: o.ink, tray: o.tray, state: o.state || {}, logic: o.logic, extraCss: CSS + (o.css || ''), body: board({ title: o.name, intro: o.intro, body }) });
}
// vals() with the common replay and state chips; body: extra entries (JS object literal body, without braces).
const L = (body, extra = '') => `vals() { const s = this.state; const ms = s.ms || ''; return { again: () => this.again(), ${body} }; }
  ${extra}`;

// ---------- 1. Open notebook: container transform from the tile ----------
function openNotebook() {
  const tiles = [['lined', 'Lecture 14'], ['dotted', 'Lab book'], ['grid', 'Problem set 6'], ['plain', 'Journal']];
  const lib = `${S.statusBar(true)}<div style="position:absolute;inset:40px 0 0;padding:8px 16px"><div class="m-headlineS" style="margin:8px 0 14px">Notes</div>
<div style="display:grid;grid-template-columns:1fr 1fr;gap:14px">${tiles.map(([p, t], i) => `<button class="mb-tile${i === 0 ? ' mb-src' : ''}" data-ct onClick="{{ openNb }}"><span class="page paper-${p}" style="--gap:12px"></span><b>${t}</b></button>`).join('')}</div></div>`;
  const nb = `<sc-if value="{{ nbOpen }}" hint-placeholder-val="{{ false }}"><div class="mb-view {{ nbCls }}" data-mo-view>${S.statusBar(true)}${S.topBar({ nav: { label: 'Back', onClick: 'closeNb' }, title: 'Lecture 14 — Thermodynamics', sub: 'Page 3 of 12' })}<div class="page paper-lined" style="flex:1;--gap:28px"></div></div></sc-if>`;
  const demo = `<div class="mb-stage">${fr(360, 600, lib + nb)}</div>`;
  return mb({ id: 'OpenNotebook', name: 'Open notebook', intro: 'The tile grows into the notebook: the page keeps its place under the finger, so it is clear what opened.', demo,
    states: [['Library', 'stLib', 'onLib'], ['Open', 'stOpen', 'onOpen']],
    trigger: 'Tap a notebook, note or PDF tile in Notes, Today or Search.', token: tok('emphasized', 'closing uses ' + n('standard')),
    compose: 'SharedTransitionLayout {\n  AnimatedContent(open) { o ->\n    Modifier.sharedBounds(rememberSharedContentState("nb-$id"), this,\n      boundsTransform = { _, _ -> spring(0.9f, 300f) })\n  }\n}',
    reduced: 'A 150 ms crossfade from the grid to the page.', rtl: 'Nothing to mirror: the page grows from where the tile is.',
    where: 'Library (tile to page overlay), Today, Search results, Settings rows (shared axis instead).',
    logic: L(`nbOpen: !!s.nb, nbCls: s.nbClose ? 'mb-closing' : '', onLib: s.nb ? '' : 'on', onOpen: s.nb ? 'on' : '',
      openNb: () => this.setState({ nb: true, nbClose: false }), closeNb: () => this.closeNb(), stLib: () => this.closeNb(), stOpen: () => { this._moFrom('.mb-src'); this.setState({ nb: true, nbClose: false }); }`,
    `closeNb() { if (!this.state.nb) return; this.setState({ nbClose: true }); clearTimeout(this._nbT); this._nbT = setTimeout(() => this.setState({ nb: false, nbClose: false }), 240); }
  again() { this.setState({ nb: false, nbClose: false }); setTimeout(() => { this._moFrom('.mb-src'); this.setState({ nb: true }); }, 350); }`),
    css: `.mb-closing{animation:mb-close 240ms cubic-bezier(.3,0,.8,.15) forwards}@keyframes mb-close{to{transform:scale(.6);opacity:0;border-radius:24px}}.an[data-motion=reduced] .mb-closing{animation:m-fade 150ms linear reverse forwards}` });
}

// ---------- 2. Pen tray ----------
function penTray() {
  const CW = 760, CH = 440;
  const canvas = scaled(CW, CH, 1, `<div style="position:relative;width:${CW}px;height:${CH}px;border-radius:20px;overflow:hidden;box-shadow:inset 0 0 0 1px var(--m-olv)">
<div class="page paper-lined" style="position:absolute;inset:0;--gap:34px"><div style="position:absolute;inset:0" ${K.INK_SURFACE_ATTRS('ink')}>${K.INK_SVG(CW, CH, 'ink')}</div></div>${S.trayDock({ v: 'pt', dev: 'tablet' })}</div>`);
  const ctl = `<div class="ds-tw"><div class="m-cbg">${[['bottom', 'Bottom'], ['left', 'Left'], ['right', 'Right'], ['top', 'Top'], ['float', 'Floating']].map(([d, t]) => `<button class="m-btn tonal xs {{ pt.d_${d} }}" onClick="{{ pt.dock_${d} }}">${t}</button>`).join('')}</div>${S.btn('Collapse', { kind: 'outlined', size: 'xs', icon: 'expand_more', onClick: 'pt.collapse' })}${S.btn('Open', { kind: 'outlined', size: 'xs', icon: 'expand_less', onClick: 'pt.expand' })}</div>`;
  return mb({ id: 'PenTray', name: 'Pen tray', intro: 'The tray already springs between docks (kit/shell.js trayDock). This board shows that motion; it was checked, not rebuilt.', demo: ctl + canvas, ink: true, tray: true, state: { dock: 'bottom' }, h: 1300,
    caption: 'Drag the grip: the tray follows the finger and snaps to an edge when let go within 48 dp of it, or stays floating. Left and right are physical and do not mirror in Arabic. Replay collapses and opens it.',
    trigger: 'Drag the grip, tap Collapse, change sides.', token: tok('quick', 'snap within 48 dp, else float'),
    compose: 'val offset = remember { Animatable(start, Offset.VectorConverter) }\nModifier.draggable2D { scope.launch { offset.snapTo(offset.value + it) } }\n// on release\noffset.animateTo(nearestDock, spring(0.9f, 700f), initialVelocity = v)',
    reduced: 'The tray jumps to the dock it lands on; collapse and open fade 150 ms.', rtl: 'Docks are logical: start is left in English and right in Arabic. Pen order follows the reading direction.',
    eink: 'The tray jumps; no shadow while dragging.', where: 'Notebook, PDF, Whiteboard, Math, ePub.',
    logic: L(`pt: this.trayVals('pad', { top: 16, bottom: 16, side: 16, key: 'pad' }), ink: this.inkVals('pad')`,
      `again() { const pt = this.trayVals('pad', { top: 16, bottom: 16, side: 16, key: 'pad' }); if (pt.collapse) pt.collapse(); setTimeout(() => { const p2 = this.trayVals('pad', { top: 16, bottom: 16, side: 16, key: 'pad' }); if (p2.expand) p2.expand(); }, 700); }`) });
}

// ---------- 3. Sheet present (sheets, dialogs, menus) ----------
function sheetPresent() {
  const screen = `${S.statusBar(true)}${S.topBar({ nav: { label: 'Back' }, title: 'Lecture 14', actions: [{ icon: 'more_vert', label: 'More', onClick: 'stMenu' }] })}<div class="page paper-lined" style="position:absolute;inset:104px 0 0;--gap:28px"></div>`;
  const sheet = `<sc-if value="{{ isSheet }}" hint-placeholder-val="{{ true }}">${S.bottomSheet({ title: 'Paper', onDismiss: 'stNone', body: `<div style="padding:0 16px 20px">${S.list([{ title: 'Lined', on: true }, { title: 'Dotted' }, { title: 'Grid' }])}</div>`, style: 'position:absolute' })}</sc-if>`;
  const dlg = `<sc-if value="{{ isDlg }}" hint-placeholder-val="{{ false }}"><div class="m-scrim m-a-fade" onClick="{{ stNone }}"></div><div class="rd-center" style="position:absolute;inset:0;display:grid;place-items:center;pointer-events:none"><div style="pointer-events:auto">${S.dialog({ icon: 'delete', title: 'Move to Trash?', text: 'Lecture 14 stays in Trash for 30 days.', cls: 'm-a-pop', actions: [{ label: 'Cancel', onClick: 'stNone' }, { label: 'Move', onClick: 'stNone' }] })}</div></div></sc-if>`;
  const menu = `<sc-if value="{{ isMenu }}" hint-placeholder-val="{{ false }}"><div style="position:absolute;inset:0" onClick="{{ stNone }}"></div>${S.menu([{ label: 'Rename', icon: 'edit' }, { label: 'Paper', icon: 'texture' }, { label: 'Export', icon: 'ios_share' }], { cls: 'm-a-pop', style: 'position:absolute;top:92px;inset-inline-end:12px;width:200px' })}</sc-if>`;
  return mb({ id: 'SheetPresent', name: 'Sheets, dialogs and menus', intro: 'A sheet rises from the bottom edge, a dialog grows a little in place, a menu grows from its button. The page behind stays still.',
    demo: `<div class="mb-stage">${fr(360, 600, screen + sheet + dlg + menu)}</div>`,
    states: [['Bottom sheet', 'stSheet', 'onSheet'], ['Dialog', 'stDlg', 'onDlg'], ['Menu', 'stMenu', 'onMenu'], ['Closed', 'stNone', 'onNone']],
    trigger: 'Paper, Share, Export, More, any confirm.', token: `${tok('standard')} (sheet) · ${tok('quick')} (dialog, menu) · ${tok('fade')} (scrim)`,
    compose: 'ModalBottomSheet(onDismissRequest, sheetState)  // its own spring and predictive back\nAlertDialog(...)  // enter: scaleIn(0.92f) + fadeIn(spring(0.9f, 1400f))\nDropdownMenu(expanded, transformOrigin from the anchor)',
    reduced: 'Sheet, dialog and menu fade in 150 ms; nothing slides.', rtl: 'Menus grow from the top end corner, so top right in English and top left in Arabic. A side sheet comes in from the end.',
    where: 'Every place: Paper and Share sheets, delete dialogs, overflow menus, the FAB menu.',
    logic: L(`isSheet: ms === 'sheet' || (!s.ms && s.run !== false), isDlg: ms === 'dlg', isMenu: ms === 'menu', onSheet: ms === 'sheet' || !s.ms ? 'on' : '', onDlg: ms === 'dlg' ? 'on' : '', onMenu: ms === 'menu' ? 'on' : '', onNone: ms === 'none' ? 'on' : '',
      stSheet: () => this.setState({ ms: 'sheet' }), stDlg: () => this.setState({ ms: 'dlg' }), stMenu: () => this.setState({ ms: 'menu' }), stNone: () => this.setState({ ms: 'none' })`,
    `again() { const m = this.state.ms && this.state.ms !== 'none' ? this.state.ms : 'sheet'; this.setState({ ms: 'none' }); setTimeout(() => this.setState({ ms: m }), 300); }`) });
}

// ---------- 4. Card flip and deck ----------
function cardFlip() {
  const card = `<div class="m-card mb-fc {{ fcCls }}" data-deck="{{ fcN }}"><div class="m-labelM m-v">From Lecture 9 — Alkenes</div><div class="q">{{ fcQ }}</div><sc-if value="{{ fcShown }}" hint-placeholder-val="{{ false }}"><div style="height:1px;background:var(--m-olv)"></div><div class="m-bodyL">{{ fcA }}</div></sc-if></div>`;
  const acts = `<sc-if value="{{ fcHidden }}" hint-placeholder-val="{{ true }}">${S.btn('Show answer', { onClick: 'fcShow' })}</sc-if><sc-if value="{{ fcShown }}" hint-placeholder-val="{{ false }}"><div class="ds-tw">${S.btn('Again', { kind: 'tonal', size: 'xs', onClick: 'fcAgain' })}${S.btn('Good', { size: 'xs', onClick: 'fcGood' })}</div></sc-if>`;
  return mb({ id: 'CardFlip', name: 'Card flip', intro: 'Show answer turns the card over; rating sends it away and the next card comes up from the deck. One move at a time.',
    demo: `<div class="mb-stage"><div style="display:flex;flex-direction:column;gap:16px;align-items:flex-start">${card}${acts}<span class="m-bodyS m-v no-tr" translate="no" dir="ltr"><span data-roll>{{ fcN }}</span> / 23</span></div></div>`,
    states: [['Question', 'fcQst', 'onQ'], ['Answer', 'fcShow', 'onA']],
    trigger: 'Show answer, then Again, Hard, Good or Easy (keys Space and 1 to 4).', token: `${tok('standard')} (turn) · leave 220 ms accelerate · next card ${tok('standard')}`,
    compose: 'val turn by animateFloatAsState(if (shown) 0f else -90f, spring(0.9f, 700f))\nModifier.graphicsLayer { rotationY = turn; cameraDistance = 12f * density }\n// next card\nAnimatedContent(card, transitionSpec = { (slideInVertically { it / 20 } + fadeIn()) togetherWith (slideOutHorizontally { it / 2 } + fadeOut()) })',
    reduced: 'The answer and the next card fade in 150 ms; the card does not turn or leave.', rtl: 'The card turns the other way and a rated card leaves to the left.',
    where: 'Study review session (phone and tablet).',
    logic: L(`fcN: String(s.fcI || 1), fcQ: ['Which carbon does H⁺ add to in an alkene?', 'Name CH₃–CH=CH₂.', 'What does Br₂ add across?'][((s.fcI || 1) - 1) % 3], fcA: ['The carbon that already has more hydrogens.', 'Propene.', 'The double bond, anti.'][((s.fcI || 1) - 1) % 3],
      fcShown: !!s.fcS, fcHidden: !s.fcS, fcCls: s.fcLeave ? 'mo-leave' : (s.fcS ? 'mo-flip' : ''), onQ: s.fcS ? '' : 'on', onA: s.fcS ? 'on' : '',
      fcShow: () => this.setState({ fcS: true }), fcQst: () => this.setState({ fcS: false }), fcAgain: () => this.rate(), fcGood: () => this.rate()`,
    `rate() { if (this.state.fcLeave) return; this.setState({ fcLeave: true }); clearTimeout(this._fcT); this._fcT = setTimeout(() => this.setState({ fcLeave: false, fcS: false, fcI: (this.state.fcI || 1) % 23 + 1 }), 220); }
  again() { this.setState({ fcS: false }); setTimeout(() => this.setState({ fcS: true }), 500); setTimeout(() => this.rate(), 1500); }`) });
}

// ---------- 5. Recording ----------
function recording() {
  const demo = `<div class="mb-stage">${fr(360, 520, `${S.statusBar(true)}${S.topBar({ nav: { icon: 'close', label: 'Cancel recording' }, title: 'Recording', sub: 'Inbox · Phone microphone' })}
<div style="position:absolute;inset:120px 0 0;display:flex;flex-direction:column;align-items:center;gap:28px"><div class="mb-big no-tr" translate="no" dir="ltr"><span data-roll>{{ rcM }}</span>:<span data-roll>{{ rcT }}</span><span data-roll>{{ rcU }}</span></div>
<span class="m-bodyM m-v">{{ rcWord }}</span><div style="margin-top:90px;display:flex;align-items:center;gap:22px">${S.btn('Mark', { kind: 'tonal', icon: 'flag' })}<button class="m-fab l mo-orb {{ rcCls }}" aria-label="Stop and save" onClick="{{ rcSave }}">${S.ms('stop', 36, { f: 1 })}</button>${S.btn('{{ rcPauseL }}', { kind: 'tonal', onClick: 'rcPause' })}</div></div>`)}</div>`;
  return mb({ id: 'Recording', name: 'Recording', intro: 'The one blue light of Voice: it follows the input level while recording, breathes slowly when paused and settles when the recording is saved. The digits of the timer roll one by one.',
    demo, states: [['Recording', 'rcGo', 'onRec'], ['Paused', 'rcPause', 'onPause'], ['Saved', 'rcSave', 'onSaved']],
    trigger: 'Record (hold the microphone in a conversation), Pause, Stop.', token: `level follows the microphone · paused ${tok('breathe')} · timer ${tok('quick')}`,
    compose: 'val level by animateFloatAsState(micLevel, spring(1f, 1600f))\nval breathe = rememberInfiniteTransition().animateFloat(0.9f, 1f,\n  infiniteRepeatable(tween(3800, easing = FastOutSlowInEasing), RepeatMode.Reverse))\nModifier.drawBehind { drawCircle(Brush.radialGradient(...), radius = r * level) }',
    reduced: 'The glow holds still at 70 %; digits change without rolling.', rtl: 'Nothing mirrors: the timer stays left to right (digits), the controls keep their order around Stop.',
    eink: 'No glow; the timer updates once a second.', where: 'Voice recorder (phone and tablet); the paused glow also marks the notification.',
    state: { rc: 'rec', sec: 7 },
    logic: L(`rcM: String(Math.floor((s.sec || 0) / 60)), rcT: String(Math.floor(((s.sec || 0) % 60) / 10)), rcU: String((s.sec || 0) % 10), rcCls: s.rc === 'pause' ? 'paused' : s.rc === 'saved' ? 'saved' : '',
      rcWord: s.rc === 'saved' ? 'Saved to Inbox' : s.rc === 'pause' ? 'Paused' : 'Listening', rcPauseL: s.rc === 'pause' ? 'Resume' : 'Pause', onRec: s.rc === 'rec' ? 'on' : '', onPause: s.rc === 'pause' ? 'on' : '', onSaved: s.rc === 'saved' ? 'on' : '',
      rcGo: () => this.rcStart(), rcPause: () => this.setState({ rc: this.state.rc === 'pause' ? 'rec' : 'pause' }), rcSave: () => { this.stop(); this.setState({ rc: 'saved' }); }`,
    `rcStart() { this.stop(); this.setState({ rc: 'rec' }); this._tick = setInterval(() => { if (this.state.rc === 'rec') this.setState({ sec: (this.state.sec || 0) + 1 }); }, 1000); }
  componentDidMount() { this.rcStart(); }
  again() { this.setState({ sec: 7 }); this.rcStart(); }`) });
}

// ---------- 6. Search results ----------
function searchResults() {
  const TABS = [['all', 'All', 38], ['hand', 'Handwriting', 9], ['pdf', 'PDF', 11], ['spoken', 'Spoken', 4]];
  const res = (t, w, c) => `<div class="m-card" style="padding:12px 14px;display:flex;flex-direction:column;gap:4px"><b class="m-titleS">${t}</b><span class="m-bodyS m-v">${w}</span><span class="m-bodyM no-tr" translate="no">${c}</span></div>`;
  const screen = `${S.statusBar(true)}<div style="position:absolute;inset:40px 0 0;display:flex;flex-direction:column">${S.searchBar({ query: 'carnot', lead: 'arrow_back', style: 'margin:8px 12px' })}
<div class="m-tabs" style="margin-top:4px">${TABS.map(([k, l]) => `<button role="tab" class="{{ tb.${k} }}" onClick="{{ tbGo.${k} }}"><span>${l}</span></button>`).join('')}</div>
<div style="padding:12px 16px;display:flex;flex-direction:column;gap:10px"><div class="m-titleS"><span data-roll>{{ resN }}</span> results</div>
<sc-if value="{{ run }}" hint-placeholder-val="{{ true }}"><div class="mo-stagger" style="display:flex;flex-direction:column;gap:10px">${res('Lecture 14 — Thermodynamics', 'Page 3 · handwriting', 'Carnot: η = 1 − Tc / Th')}${res('Ch. 3 — Kinetic theory', 'Page 14 · your highlight', '…the efficiency of a Carnot engine…')}${res('Thesis outline', 'Section 2', '2.3 Finite-time Carnot engines')}${res('Lecture 14 audio', '31:05', '“…the Carnot cycle is the upper bound…”')}</div></sc-if></div></div>`;
  return mb({ id: 'SearchResults', name: 'Search results', intro: 'Results arrive top to bottom, sharpening as they land; the count rolls to the new number and the tab underline slides to the source you picked.',
    demo: `<div class="mb-stage">${fr(360, 620, screen)}</div>`,
    trigger: 'Typing settles (300 ms after the last key), a source tab, a filter.', token: `stagger 35 ms, 6 items, ${n('320 ms')} · count ${tok('quick')} · underline ${tok('standard')}`,
    compose: 'LazyColumn { itemsIndexed(results, key = { _, r -> r.id }) { i, r ->\n  Row(Modifier.animateItem(fadeInSpec = tween(320, delayMillis = min(i, 6) * 35))) } }\nAnimatedContent(count, transitionSpec = { slideInVertically { it } togetherWith slideOutVertically { -it } })\nSecondaryIndicator(Modifier.tabIndicatorOffset(selected))  // animates itself',
    reduced: 'Results and count appear at once with a 150 ms fade; the underline jumps.', rtl: 'Tabs run right to left and the underline slides the other way; the list order is the same.',
    where: 'Search (phone and tablet), Library filters, Today search.',
    logic: L(`resN: String(({ all: 38, hand: 9, pdf: 11, spoken: 4 })[s.tab || 'all']), tb: { all: (s.tab || 'all') === 'all' ? 'on' : '', hand: s.tab === 'hand' ? 'on' : '', pdf: s.tab === 'pdf' ? 'on' : '', spoken: s.tab === 'spoken' ? 'on' : '' },
      tbGo: { all: () => this.setState({ tab: 'all' }), hand: () => this.setState({ tab: 'hand' }), pdf: () => this.setState({ tab: 'pdf' }), spoken: () => this.setState({ tab: 'spoken' }) }, run: this.state.run`,
    `again() { this.replay('run'); this.setState({ tab: 'all' }); setTimeout(() => this.setState({ tab: 'hand' }), 900); }`) });
}

// ---------- 7. Sync state ----------
function syncState() {
  const row = (k, ic, c, t, sub) => `<sc-if value="{{ sy.${k} }}" hint-placeholder-val="{{ ${k === 'ok'} }}"><div class="sc-row mo-reveal" style="display:flex;gap:14px;align-items:center">${ic}<span><div class="m-over">Sync</div><div class="m-headlineS">${t}</div><div class="m-bodyM m-v">${sub}</div></span></div></sc-if>`;
  const hero = `<div class="m-card hero glow mb-glowcard {{ syLive }}">${row('ok', S.ms('cloud_done', 40, { c: 'var(--m-ok)' }), '', 'Synced · 3 devices', 'End-to-end encrypted')}${row('run', S.loading(44), '', 'Syncing 12 changes', 'Lecture 14 and 11 more')}${row('off', S.ms('cloud_off', 40, { c: 'var(--m-onv)' }), '', 'Offline · 4 changes waiting', 'They go out when you are back online.')}${row('err', S.ms('sync_problem', 40, { c: 'var(--m-err)' }), '', 'Sync paused', 'The server is full. Nothing was lost.')}
<div style="margin-top:16px">${S.btn('Sync now', { icon: 'sync', onClick: 'syNow' })}</div></div>`;
  return mb({ id: 'SyncState', name: 'Sync state', intro: 'The status line swaps in place. While changes go out the card glows and breathes; when it is done the glow settles. No spinner moves anywhere else.',
    demo: `<div class="mb-stage">${hero}</div>`,
    states: [['Synced', 'syOk', 'onOk'], ['Syncing', 'syRun', 'onRun'], ['Offline', 'syOff', 'onOff'], ['Problem', 'syErr', 'onErr']],
    trigger: 'Sync now, a change saved, the network coming back.', token: `swap ${tok('fade')} · glow ${tok('breathe')}`,
    compose: 'AnimatedContent(state, transitionSpec = { fadeIn(spring(1f, 1600f)) togetherWith fadeOut(spring(1f, 1600f)) })\nval glow by rememberInfiniteTransition().animateFloat(0.45f, 1f, infiniteRepeatable(tween(1900), RepeatMode.Reverse))\n// glow only while state == Syncing',
    reduced: 'The line changes with a 150 ms fade; the glow holds still.', rtl: 'Text and icon mirror with the layout; the glow is round and does not move.',
    where: 'Sync and devices hero, the Library sync chip, Today status.',
    logic: L(`sy: { ok: (s.sy || 'ok') === 'ok', run: s.sy === 'run', off: s.sy === 'off', err: s.sy === 'err' }, syLive: s.sy === 'run' ? 'mo-live' : '', onOk: (s.sy || 'ok') === 'ok' ? 'on' : '', onRun: s.sy === 'run' ? 'on' : '', onOff: s.sy === 'off' ? 'on' : '', onErr: s.sy === 'err' ? 'on' : '',
      syOk: () => this.setState({ sy: 'ok' }), syRun: () => this.setState({ sy: 'run' }), syOff: () => this.setState({ sy: 'off' }), syErr: () => this.setState({ sy: 'err' }), syNow: () => this.again()`,
    `again() { this.play([[0, { sy: 'run' }], [2200, { sy: 'ok' }]]); }`) });
}

// ---------- 8. Theme switch ----------
function themeSwitch() {
  const demo = `<div class="mb-stage">${scaled(360, 640, 1, `<div class="an m-frame {{ thCls }}" data-theme="{{ thDemo }}" style="position:relative;width:360px;height:640px;border-radius:28px;overflow:hidden;background:var(--m-cv)">${M.phoneToday({ top: 180 })}</div>`)}</div>`;
  return mb({ id: 'ThemeSwitch', name: 'Theme switch', intro: 'Light, dark and automatic crossfade the colours of the whole window once. Nothing moves; ink colours stay what they are.',
    demo, states: [['Light', 'thL', 'onL'], ['Dark', 'thD', 'onD']],
    trigger: 'Settings, Appearance; the system switching at sunset in Automatic.', token: `${tok('fade')}, stretched to ${n('350 ms')}`,
    compose: 'Crossfade(targetState = colorScheme, animationSpec = tween(350)) { scheme ->\n  MaterialTheme(colorScheme = scheme) { content() } }\n// or animateColorAsState per role inside the theme',
    reduced: 'Colours change at once.', rtl: 'Nothing to mirror.', eink: 'One full refresh after the change.', where: 'Settings › Appearance (theme cards), Warm paper and Dynamic colour looks.',
    logic: L(`thDemo: s.thD ? 'dark' : 'light', thCls: s.thing ? 'mo-theming' : '', onL: s.thD ? '' : 'on', onD: s.thD ? 'on' : '',
      thL: () => this.th(false), thD: () => this.th(true)`,
    `th(d) { if (!!this.state.thD === d) return; this.setState({ thD: d, thing: !(this._moOff(this._moRoot())) }); clearTimeout(this._thT); this._thT = setTimeout(() => this.setState({ thing: false }), 460); }
  again() { this.th(!this.state.thD); setTimeout(() => this.th(!this.state.thD), 1100); }`) });
}

// ---------- 9. Number roll ----------
function numberRoll() {
  const demo = `<div class="mb-stage"><div style="display:flex;flex-direction:column;gap:8px;align-items:flex-start"><span class="m-labelL m-v">Page</span><div class="mb-big"><span data-roll>{{ pg }}</span><span class="m-v" style="font-size:28px"> / 12</span></div><div class="ds-tw">${S.ib('chevron_left', 'Previous page', { onClick: 'pgPrev' })}${S.ib('chevron_right', 'Next page', { onClick: 'pgNext' })}</div></div>
<div style="display:flex;flex-direction:column;gap:8px;align-items:flex-start"><span class="m-labelL m-v">Cards due</span><div class="mb-big"><span data-roll>{{ due }}</span></div>${S.btn('Review one', { kind: 'tonal', size: 'xs', onClick: 'dueDown' })}</div></div>`;
  return mb({ id: 'NumberRoll', name: 'Number roll', intro: 'A number that changes rolls: up when it grows, down when it shrinks. Only the digits move; the label stays.',
    demo, trigger: 'Page turn, a count that changes (cards due, results, items imported), timers.', token: tok('quick'),
    compose: 'AnimatedContent(page, transitionSpec = {\n  val up = targetState > initialState\n  (slideInVertically(spring(0.9f, 1400f)) { if (up) it else -it } + fadeIn()) togetherWith\n  (slideOutVertically { if (up) -it else it } + fadeOut()) }) { Text("$it") }',
    reduced: 'The number changes with a 150 ms fade.', rtl: 'Digits stay in their order; Arabic-Indic digits roll the same way.',
    where: 'Notebook, PDF, ePub and Slides page numbers; Scan page count; Today open tasks; Search counts; Import progress; Voice timer.',
    logic: L(`pg: String(s.pg || 3), due: String(s.due == null ? 23 : s.due), pgPrev: () => this.setState({ pg: Math.max(1, (s.pg || 3) - 1) }), pgNext: () => this.setState({ pg: Math.min(12, (s.pg || 3) + 1) }), dueDown: () => this.setState({ due: Math.max(0, (s.due == null ? 23 : s.due) - 1) })`,
    `again() { this.play([[0, { pg: 4 }], [500, { pg: 5 }], [1000, { pg: 4 }], [1300, { due: 22 }]]); }`) });
}

// ---------- 10. Snackbar stack ----------
function toastStack() {
  const rows = ['Lecture 14', 'Lab book', 'Journal'].map((t, i) => `<div class="mb-row"><span class="m-bodyL" style="flex:1">${t}</span>${S.ib('archive', 'Archive ' + t, { onClick: 'ts' + i })}</div>`).join('');
  const screen = `${S.statusBar(true)}<div style="position:absolute;inset:48px 16px 0;display:flex;flex-direction:column;gap:8px"><div class="m-headlineS" style="margin:8px 0">Notes</div>${rows}</div>
<sc-if value="{{ tPrevOn }}" hint-placeholder-val="{{ false }}"><div class="mb-snack mo-prev" aria-hidden="true">${S.snackbar({ text: '{{ tPrev }}' })}</div></sc-if>
<sc-if value="{{ tOn }}" hint-placeholder-val="{{ true }}"><div class="mb-snack m-a-rise">${S.snackbar({ text: '<span data-roll="swap">{{ tText }}</span>', action: 'Undo', onAction: 'tUndo' })}</div></sc-if>`;
  return mb({ id: 'ToastStack', name: 'Snackbar stack', intro: 'One snackbar at a time. A new message does not stack a second bar: the old one steps back and fades, the text swaps in place, and Undo always acts on the newest.',
    demo: `<div class="mb-stage">${fr(360, 520, screen)}</div>`,
    trigger: 'Any action with a result or Undo: archive, move, delete, task done.', token: `rise ${tok('standard')} · swap ${tok('fade')} · stays 4 s`,
    compose: 'SnackbarHost(hostState) { data -> AnimatedContent(data, transitionSpec = {\n  (fadeIn() + slideInVertically { it / 4 }) togetherWith (fadeOut() + scaleOut(targetScale = 0.95f)) }) { Snackbar(it) } }\n// hostState.showSnackbar(...) after currentSnackbarData?.dismiss()',
    reduced: 'The bar is replaced at once with a 150 ms fade.', rtl: 'Undo sits at the end, so on the left in Arabic.', where: 'Every place with Undo; Read boards use the same stack.',
    logic: L(`tOn: !!s.t, tText: s.t || '', tPrevOn: !!(s.tp && s.t), tPrev: s.tp || '', ts0: () => this.say('Lecture 14 archived'), ts1: () => this.say('Lab book archived'), ts2: () => this.say('Journal archived'), tUndo: () => this.setState({ t: null })`,
    `say(m) { const p = this.state.t; this.setState({ t: m, tp: p && p !== m ? p : null }); clearTimeout(this._tpT); this._tpT = setTimeout(() => this.setState({ tp: null }), 440); }
  again() { this.setState({ t: null }); setTimeout(() => this.say('Lecture 14 archived'), 200); setTimeout(() => this.say('Lab book archived'), 1300); }`) });
}

// ---------- 11. Selection pill ----------
function selectionPill() {
  const chips = `<div class="m-chips">${['Notebooks', 'Notes', 'PDFs', 'Books'].map((k, i) => S.chip(k, { on: `ch.c${i}`, onClick: `chGo.c${i}` })).join('')}</div>`;
  const tabs = `<div class="m-tabs" style="width:420px">${['Typed', 'Handwriting', 'PDF'].map((l, i) => `<button role="tab" class="{{ tbs.t${i} }}" onClick="{{ tbsGo.t${i} }}"><span>${l}</span></button>`).join('')}</div>`;
  const seg = `<div data-pill style="--pill:var(--m-sc);display:flex;gap:4px;padding:4px;border-radius:999px;background:var(--m-s2);width:max-content">${['Day', 'Week', 'Month'].map((l, i) => `<button class="m-btn xs {{ sg.s${i} }}" style="background:transparent;color:var(--m-on)" onClick="{{ sgGo.s${i} }}">${l}</button>`).join('')}</div>`;
  return mb({ id: 'SelectionPill', name: 'Sliding selection', intro: 'When one of many is picked, its mark slides from the old choice to the new one, so the eye follows the change. Chips, tabs and segmented rows use the same rule.',
    demo: `<div style="display:flex;flex-direction:column;gap:22px">${lab('Filter chips')}${chips}${lab('Tabs: the underline slides')}${tabs}${lab('One-of-many row ([data-pill])')}${seg}</div>`,
    trigger: 'Tap a chip, a tab or a segment.', token: tok('standard', 'colour ' + n('fade')),
    compose: 'val x by animateDpAsState(selectedOffset, spring(0.9f, 700f))\nBox(Modifier.offset { IntOffset(x.roundToPx(), 0) }.size(selectedSize).background(pill, CircleShape))\nSecondaryIndicator(Modifier.tabIndicatorOffset(selected))  // tabs',
    reduced: 'The mark appears on the new choice; colours fade 150 ms.', rtl: 'Rows run right to left; the mark slides the other way.', eink: 'The selected item turns black at once.',
    where: 'Library kind chips, Search tabs and filters, Today week strip, Tasks lists, Settings choices, FirstRun.',
    logic: L(`ch: { c0: (s.c == null ? 0 : s.c) === 0 ? 'on' : '', c1: s.c === 1 ? 'on' : '', c2: s.c === 2 ? 'on' : '', c3: s.c === 3 ? 'on' : '' }, chGo: { c0: () => this.setState({ c: 0 }), c1: () => this.setState({ c: 1 }), c2: () => this.setState({ c: 2 }), c3: () => this.setState({ c: 3 }) },
      tbs: { t0: (s.tb || 0) === 0 ? 'on' : '', t1: s.tb === 1 ? 'on' : '', t2: s.tb === 2 ? 'on' : '' }, tbsGo: { t0: () => this.setState({ tb: 0 }), t1: () => this.setState({ tb: 1 }), t2: () => this.setState({ tb: 2 }) },
      sg: { s0: (s.sg || 0) === 0 ? 'on' : '', s1: s.sg === 1 ? 'on' : '', s2: s.sg === 2 ? 'on' : '' }, sgGo: { s0: () => this.setState({ sg: 0 }), s1: () => this.setState({ sg: 1 }), s2: () => this.setState({ sg: 2 }) }`,
    `again() { this.play([[0, { c: 2, tb: 1, sg: 2 }], [900, { c: 0, tb: 0, sg: 0 }]]); }`) });
}

// ---------- 12. Strike-through and undo ----------
function strikeUndo() {
  const rows = ['Re-run the drift test', 'Book the trap for Thursday', 'Email Lena the plots'].map((t, i) => `<div class="mb-row {{ tk.r${i} }}"><button class="mb-cb" role="checkbox" aria-label="${t}" onClick="{{ tkGo.r${i} }}">${S.ms('check', 16)}</button><span class="m-bodyL mo-strike">${t}</span></div>`).join('');
  const screen = `${S.statusBar(true)}<div style="position:absolute;inset:48px 16px 0;display:flex;flex-direction:column;gap:8px"><div class="m-headlineS" style="margin:8px 0">This week</div>${rows}</div>
<sc-if value="{{ tOn }}" hint-placeholder-val="{{ false }}"><div class="mb-snack m-a-rise">${S.snackbar({ text: 'Task done', action: 'Undo', onAction: 'tkUndo' })}</div></sc-if>`;
  return mb({ id: 'StrikeUndo', name: 'Strike-through and undo', intro: 'Ticking a task draws a line through it from where reading starts, the row fades to half, then folds away. Undo brings it back where it was.',
    demo: `<div class="mb-stage">${fr(360, 460, screen)}</div>`,
    trigger: 'Tick a task or a checklist item.', token: `line 250 ms ${tok('fade')} · fold ${tok('standard')} after 600 ms`,
    compose: 'val p by animateFloatAsState(if (done) 1f else 0f, tween(250))\nModifier.drawWithContent { drawContent(); val x = if (rtl) size.width * (1 - p) else 0f\n  drawLine(color, Offset(x, cy), Offset(x + size.width * p, cy), 1.5.dp.toPx()) }\nLazyColumn { items(tasks, key = { it.id }) { Row(Modifier.animateItem()) } }',
    reduced: 'The line and the half tone appear at once; the row leaves without folding.', rtl: 'The line draws from the right.',
    where: 'Tasks, Today open tasks, Markdown checklists, Notebook task marks.',
    logic: L(`tk: { r0: this.cls(0), r1: this.cls(1), r2: this.cls(2) }, tkGo: { r0: () => this.tick(0), r1: () => this.tick(1), r2: () => this.tick(2) }, tOn: s.last != null, tkUndo: () => { const i = this.state.last; this.setState({ ['d' + i]: 0, last: null }); }`,
    `cls(i) { const d = this.state['d' + i]; return d === 2 ? 'mo-done gone' : d === 1 ? 'mo-done' : ''; }
  tick(i) { if (this.state['d' + i]) { this.setState({ ['d' + i]: 0 }); return; } this.setState({ ['d' + i]: 1, last: i }); setTimeout(() => { if (this.state['d' + i] === 1) this.setState({ ['d' + i]: 2 }); }, 600); }
  again() { this.setState({ d0: 0, d1: 0, d2: 0, last: null }); setTimeout(() => this.tick(0), 300); }`) });
}

// ---------- 13. Inkstead mark drawn ----------
function inkMark() {
  const d = 'M6 40 C 22 10, 34 10, 40 34 S 58 52, 66 26 S 88 8, 96 34 S 118 50, 128 24 S 150 10, 160 32 S 182 44, 194 18';
  const demo = `<div class="mb-stage"><sc-if value="{{ run }}" hint-placeholder-val="{{ true }}"><div style="position:relative;padding:30px 40px;display:flex;flex-direction:column;align-items:center;gap:18px"><span class="mb-bloom mo-bloom"></span>${B.appIcon('arch', 88)}
<svg class="mb-sig mo-ink" width="400" height="112" viewBox="0 0 200 56" aria-hidden="true"><path class="ghost" d="${d}"/><path class="ink" style="--len:380" d="${d}"/></svg><span class="m-titleM">Welcome to Inkstead</span></div></sc-if></div>`;
  return mb({ id: 'InkMark', name: 'Ink mark', intro: 'The one decorative motion: on the first screen and when an import finishes, a pen line is written once under the mark while a soft light blooms behind it.',
    demo, trigger: 'First run Welcome, Import finished.', token: `${n('1.2 s')} ${tok('emphasized')} curve · bloom ${tok('breathe')} once`,
    compose: 'val p = remember { Animatable(0f) }; LaunchedEffect(Unit) { p.animateTo(1f, tween(1200, easing = FastOutSlowInEasing)) }\nCanvas { val seg = PathMeasure().apply { setPath(path, false) }\n  val out = Path(); seg.getSegment(0f, seg.length * p.value, out); drawPath(out, ink, style = Stroke(5.dp.toPx(), cap = StrokeCap.Round)) }',
    reduced: 'The line shows written; the light is still.', rtl: 'The pen line is a drawing and keeps its direction; the text under it mirrors.', eink: 'The line shows written, no light.',
    where: 'FirstRun Welcome (signature), Import result.',
    logic: L(`run: this.state.run`, `again() { this.replay('run'); }`) });
}

// ---------- 14. First-frame placeholder ----------
function firstFrame() {
  const th = ['lined', 'grid', 'dotted'].map((p, i) => `<div class="mb-thumb"><span class="page paper-${p} mo-ff" style="--gap:14px"></span></div>`).join('');
  return mb({ id: 'FirstFrame', name: 'First frame', intro: 'A page that is still rendering shows its cached low-resolution image at once, slightly soft, and sharpens when the real render arrives. No grey boxes and no shimmer.',
    demo: `<div class="mb-stage"><sc-if value="{{ run }}" hint-placeholder-val="{{ true }}"><div style="display:flex;gap:16px">${th}</div></sc-if></div>`,
    trigger: 'Opening a notebook or PDF, scrolling to pages not yet drawn, the Library grid.', token: `${tok('fade')} after the render (here 260 ms)`,
    compose: 'Box { Image(cachedThumb, contentScale = ContentScale.FillBounds, modifier = Modifier.blur(3.dp))\n  AnimatedVisibility(page != null, enter = fadeIn(spring(1f, 1600f))) { Image(page!!) } }',
    reduced: 'The sharp page replaces the cached one without a fade.', rtl: 'Nothing to mirror.', where: 'Library tiles, Notebook and PDF pages, page strips.',
    logic: L(`run: this.state.run`, `again() { this.replay('run'); }`) });
}

// ---------- 15. Predictive back ----------
function predictiveBack() {
  const parent = `<div class="sc-pbprev" style="opacity:1;position:absolute;inset:0;background:var(--m-cv)">${S.statusBar(true)}<div class="g" style="padding:60px 20px 0;font:500 28px/36px system-ui,sans-serif;color:var(--m-on)">Settings</div><div style="padding:14px 16px">${S.list([{ icon: 'palette', title: 'Appearance', chevron: true }, { icon: 'stylus', title: 'Pen and handwriting', chevron: true }, { icon: 'sync', title: 'Sync', chevron: true }])}</div></div>`;
  const page = `<sc-if value="{{ pbShown }}" hint-placeholder-val="{{ true }}"><div class="mb-pv sc-view {{ pbCls }}" data-mo-view style="{{ pbStyle }}">${S.statusBar(true)}${S.topBar({ nav: { label: 'Back', onClick: 'pbBack' }, title: 'Appearance' })}<div style="padding:12px 16px">${S.list([{ title: 'Theme', value: 'Automatic' }, { title: 'Look', value: 'Lumen blue' }, { title: 'Text size', value: '100 %' }])}</div><span class="mb-edgehint"></span><div class="sc-edge" onClick="{{ pbBack }}" aria-hidden="true"></div></div></sc-if>`;
  return mb({ id: 'PredictiveBack', name: 'Predictive back', intro: 'Swiping in from the edge shows where back goes before it happens: the page shrinks toward the far side, its corners round and the screen behind appears. Let go early and it springs back.',
    demo: `<div class="mb-stage">${fr(360, 560, parent + page)}</div>`,
    caption: 'Drag from the start edge of the phone (the blue mark). Replay plays a swipe that commits.',
    states: [['Page', 'pbPage', 'onPage'], ['Peek 50 %', 'pbPeek', 'onPeek']],
    trigger: 'The system back gesture from either edge, or the back button.', token: `follows the finger · commit ${tok('standard')} · cancel ${tok('standard')}`,
    compose: 'PredictiveBackHandler { progress -> progress.collect { e ->\n  p = e.progress; edge = e.swipeEdge }\n  navController.popBackStack() }\nModifier.graphicsLayer { val s = 1f - 0.1f * p; scaleX = s; scaleY = s\n  translationX = (if (edge == EDGE_LEFT) 1 else -1) * 24.dp.toPx() * p; shape = RoundedCornerShape(28.dp * p); clip = true }\n// android:enableOnBackInvokedCallback="true"',
    reduced: 'The page does not move with the finger; back crossfades 150 ms after release.', rtl: 'The swipe works from both edges; the page moves away from the edge it came from, and the back arrow points right.',
    eink: 'Back jumps after release.', where: 'Every pushed screen on phone (Places), Library page overlay, Read boards.',
    logic: L(`pbShown: !s.pbGone, pbCls: s.pbGo ? 'sc-pback' : '', pbStyle: s.pbP ? 'transform:translateX(' + (s.pbP * 24 * (this._moRoot() ? this._moDir(this._moRoot()) : 1)) + 'px) scale(' + (1 - s.pbP * 0.1) + ');border-radius:' + Math.round(s.pbP * 28) + 'px' : '',
      onPage: !s.pbGone && !s.pbP ? 'on' : '', onPeek: s.pbP ? 'on' : '', pbBack: () => this.back(), pbPage: () => this.setState({ pbGone: false, pbGo: false, pbP: 0 }), pbPeek: () => this.setState({ pbGone: false, pbGo: false, pbP: 0.5 })`,
    `back() { this.setState({ pbGo: true }); clearTimeout(this._pbT); this._pbT = setTimeout(() => this.setState({ pbGone: true, pbGo: false, pbP: 0 }), 260); }
  again() { this.setState({ pbGone: false, pbGo: false, pbP: 0 }); this.play([[400, { pbP: 0.15 }], [520, { pbP: 0.3 }], [640, { pbP: 0.45 }], [760, { pbP: 0.55 }], [900, { pbGo: true }], [1160, { pbGone: true, pbGo: false, pbP: 0 }], [2000, { pbGone: false }]]); }`),
    css: `.mb-pv{transition:transform 80ms linear}.mb-pv.sc-pback{--pb-x:0px}` });
}

// ---------- 16. Tab switch (navigation bar) ----------
function tabSwitch() {
  const places = T.places;
  const body = places.map((p) => `<sc-if value="{{ pl.${p.id} }}" hint-placeholder-val="{{ ${p.id === 'today'} }}"><div class="mo-through" style="position:absolute;inset:40px 0 80px;padding:16px"><div class="m-headlineM">${p.label}</div><div style="display:flex;flex-direction:column;gap:10px;margin-top:14px">${[0, 1, 2].map((i) => `<div class="m-card" style="height:${[72, 110, 56][i]}px"></div>`).join('')}</div></div></sc-if>`).join('');
  const bar = `<nav class="m-nb" aria-label="Main" style="position:absolute;inset:auto 0 0 0">${places.map((p) => `<button class="m-nbi {{ plOn.${p.id} }}" onClick="{{ plGo.${p.id} }}"><i>${S.ms(p.icon, 24)}</i><span>${p.label}</span></button>`).join('')}</nav>`;
  return mb({ id: 'TabSwitch', name: 'Switching places', intro: 'The navigation bar switches places with a fade through: the old place fades out, the new one fades in and grows slightly. The active indicator expands from its centre. Pushed screens use the shared axis instead (see Predictive back).',
    demo: `<div class="mb-stage">${fr(360, 600, S.statusBar(true) + body + bar)}</div>`,
    trigger: 'Tap a place in the navigation bar, rail or drawer.', token: `fade through ${n('300 ms')}, ${tok('emphasized')} curve, new place after ${n('90 ms')} · indicator ${tok('standard')}`,
    compose: 'AnimatedContent(place, transitionSpec = {\n  (fadeIn(tween(210, delayMillis = 90)) + scaleIn(initialScale = 0.92f, animationSpec = tween(210, delayMillis = 90)))\n    togetherWith fadeOut(tween(90)) })\nNavigationBarItem(...)  // the indicator pill animates itself',
    reduced: 'The new place appears with a 150 ms fade; the indicator does not expand.', rtl: 'The bar runs right to left; the fade has no direction.',
    where: 'Navigation bar (phone), rail and drawer (tablet): Today, Notes, Study, Tasks, Voice.',
    logic: `vals() { const s = this.state; const cur = s.pl || 'today'; const pl = {}, plOn = {}, plGo = {};
    ${JSON.stringify(places.map((p) => p.id))}.forEach((id) => { pl[id] = cur === id; plOn[id] = cur === id ? 'on' : ''; plGo[id] = () => this.setState({ pl: id }); });
    return { again: () => this.again(), pl, plOn, plGo }; }
  again() { const ids = ${JSON.stringify(places.map((p) => p.id))}; const i = ids.indexOf(this.state.pl || 'today'); this.setState({ pl: ids[(i + 1) % ids.length] }); }` });
}

// ---------- 17. Map: every screen motion ----------
function map() {
  const R = (place, what, trig, tk, fb) => [place, what, trig, tk ? `<span class="no-tr" translate="no" dir="ltr">${tk}</span>` : '', fb];
  const rows = [
    R('All places', 'Push to a sub-screen, back', 'Row or button; back button or gesture', n('standard') + ' shared axis 30 dp · ' + n('emphasized') + ' container transform from a card or tile', 'Fade 150 ms'),
    R('All places', 'Predictive back', 'Edge swipe', 'Follows the finger; ' + n('standard') + ' commit or cancel', 'No follow; fade after release'),
    R('All places', 'Snackbar stack and Undo', 'Any result with Undo', n('standard') + ' rise · ' + n('fade') + ' swap', 'Fade'),
    R('All places', 'Sheets, dialogs, menus', 'Open and close', n('standard') + ' sheet · ' + n('quick') + ' dialog and menu', 'Fade 150 ms'),
    R('All places', 'Sliding selection', 'Chips, tabs, segmented rows', n('standard'), 'Jump; colour fade'),
    R('All places', 'Theme crossfade', 'Theme or look change', n('fade') + ' 350 ms', 'Instant'),
    R('Navigation bar', 'Fade through, indicator expands', 'Tap a place', n('emphasized') + ' curve 300 ms', 'Fade'),
    R('Today', 'Week pill slides, day title swaps, open-task count rolls, task strike', 'Day tap; tick', n('standard') + ' · ' + n('quick'), 'Fade; strike shown'),
    R('Notes (Library)', 'Kind pill, tile to page, first frame on tiles', 'Chip; tile tap; load', n('standard') + ' · ' + n('emphasized') + ' · ' + n('fade'), 'Fade; sharp at once'),
    R('Search', 'Results stagger, count roll, tab underline', 'Query settles; tab', '35 ms stagger · ' + n('quick') + ' · ' + n('standard'), 'Fade'),
    R('Tasks', 'Strike from the reading start, fold, Undo', 'Tick', '250 ms · ' + n('standard') + ' after 600 ms', 'Shown at once'),
    R('Sync', 'Status swap, glow breathes while syncing, state pill', 'Sync now; state change', n('fade') + ' · ' + n('breathe'), 'Still glow'),
    R('Settings', 'Theme cards crossfade, rows push', 'Theme card; row', n('fade') + ' 350 ms · ' + n('standard'), 'Instant'),
    R('FirstRun', 'Step pages along the axis, promises stagger, pen line written', 'Continue; Back', n('standard') + ' · ' + n('emphasized') + ' 1.2 s', 'Written line; fade'),
    R('Import', 'Progress text swaps, result reveals', 'Import running; done', n('fade') + ' · 320 ms reveal', 'Fade'),
    R('More (Extras)', 'Restored trash row folds, Undo brings it back', 'Restore', n('standard'), 'Row leaves at once'),
    R('Study', 'Card turns over, rated card leaves, next comes up', 'Show answer; rate', n('standard') + ' · 220 ms leave', 'Fade'),
    R('Voice', 'Recording orb (level, breathe when paused), timer digits roll', 'Record; Pause', n('breathe') + ' · ' + n('quick'), 'Still glow; digits change'),
    R('Notebook, PDF, ePub, Slides, Scan', 'Page number rolls; pen tray springs to its dock', 'Page turn; tray drag', n('quick') + ' · ' + n('standard'), 'Instant; tray jumps'),
    R('Markdown', 'Checklist strike from the reading start', 'Tick', '320 ms', 'Shown at once'),
    R('Math', 'Result swaps in', 'New result', n('fade'), 'Fade'),
    R('Reading and writing surfaces', 'Nothing moves on the page while reading or writing', '', '', ''),
  ];
  const t = tbl(['Place', 'What moves', 'Trigger', 'Token', 'Remove animations'], rows);
  // Tablet rows (landscape drawer and portrait rail): moves that only exist where two panes share the screen.
  const tabRows = [
    R('Tablet · all places', 'Detail pane changes in place: sub-page pushes (30 dp, old fades first), sibling fades through, back reverses', 'Row in the list pane; back', n('standard') + ' · ' + n('emphasized') + ' from a card', 'Fade 150 ms'),
    R('Tablet portrait', 'Modal drawer slides in from the start edge, scrim fades; closes faster than it opens', 'Menu button; scrim or place', n('standard') + ' open · ' + n('fade') + ' close', 'Fade'),
    R('Tablet · lists', 'Selected row colour fades to the new row', 'Row tap', n('fade'), 'Instant'),
    R('Settings (tablet)', 'Category page fades through; sub-pages push', 'Category; row', n('standard'), 'Fade'),
    R('Tasks (tablet)', 'Status ring slides between filters, list fades through', 'Filter row; list', n('standard'), 'Jump; fade'),
    R('Knowledge (tablet)', 'Tab underline slides, tab body fades through, tag name swaps', 'Tab; tag', n('standard') + ' · ' + n('fade'), 'Fade'),
    R('Voice (tablet)', 'Player and chat panes fade through, title swaps', 'Recording in the list', n('standard') + ' · ' + n('fade'), 'Fade'),
    R('PDF and Markdown (tablet)', 'Thumbnail and outline panels slide in from their edge; the page re-centres', 'Panel button', n('standard'), 'Fade; page jumps'),
    R('Whiteboard (tablet)', 'Minimap grows from its corner', 'Minimap button', n('quick'), 'Fade'),
  ];
  const tt = tbl(['Place', 'What moves', 'Trigger', 'Token', 'Remove animations'], tabRows);
  const tokens = tbl(['Catalog', 'Android token', 'Spring', 'Apple', 'CSS stand-in'], T.motionCatalog.map(([c, a, d, st, ap]) => [n(c), n(a), n(d == null ? `${st} ms loop` : `${d} · ${st}`), n(ap), n(MO.TOKENS[c].ms + ' ms')]), { mono: [0, 1, 2, 3, 4] });
  const rules = ul([tl('Pages stay still.', 'Nothing on a page moves while it is read or written on.'), tl('One thing at a time.', 'A move ends before the next starts; nothing moves while the pen is down.'), tl('No overshoot on content.', 'Only controls (tray, FAB menu) use expressive springs; content uses the standard ones.'), tl('One light.', 'The blue glow appears only where something is live: recording, syncing, AI working.'), tl('Done before the next read.', 'No move is longer than 500 ms, except the ink mark.')]);
  const body = `${card('Tokens', 'Catalog names are aliases of the Android spring tokens, not a third set.', tokens)}${card('Every screen motion', 'Phone boards. Tablet boards add rows here.', t)}${card('Tablet', 'Tablet boards add these moves; every phone row above also applies.', tt)}${card('Rules', '', rules)}`;
  return build('DS-Motion-Map.dc.html', { title: 'Lumen Android · Motion map', h: 2900, logic: 'vals() { return {}; }', extraCss: CSS, body: board({ title: 'Motion map', intro: 'What moves on each screen, what starts it, its token and what happens when animations are removed.', body }) });
}

const ALL = [['DS-Motion-OpenNotebook.dc.html', 'Motion · Open notebook', openNotebook], ['DS-Motion-PenTray.dc.html', 'Motion · Pen tray', penTray], ['DS-Motion-SheetPresent.dc.html', 'Motion · Sheets', sheetPresent],
  ['DS-Motion-CardFlip.dc.html', 'Motion · Card flip', cardFlip], ['DS-Motion-Recording.dc.html', 'Motion · Recording', recording], ['DS-Motion-SearchResults.dc.html', 'Motion · Search results', searchResults],
  ['DS-Motion-SyncState.dc.html', 'Motion · Sync state', syncState], ['DS-Motion-ThemeSwitch.dc.html', 'Motion · Theme switch', themeSwitch], ['DS-Motion-NumberRoll.dc.html', 'Motion · Number roll', numberRoll],
  ['DS-Motion-ToastStack.dc.html', 'Motion · Snackbar stack', toastStack], ['DS-Motion-SelectionPill.dc.html', 'Motion · Sliding selection', selectionPill], ['DS-Motion-StrikeUndo.dc.html', 'Motion · Strike and undo', strikeUndo],
  ['DS-Motion-InkMark.dc.html', 'Motion · Ink mark', inkMark], ['DS-Motion-FirstFrame.dc.html', 'Motion · First frame', firstFrame], ['DS-Motion-PredictiveBack.dc.html', 'Motion · Predictive back', predictiveBack],
  ['DS-Motion-TabSwitch.dc.html', 'Motion · Switching places', tabSwitch], ['DS-Motion-Map.dc.html', 'Motion map', map]];

module.exports = { ALL };
