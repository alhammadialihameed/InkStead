// SPDX-License-Identifier: GPL-3.0-or-later
// Slides on Android: the Markdown note "Finite-time Carnot engines" shown as slides, the same deck as Apple.
// Deck overview, split by (slide breaks, level 1 or level 2 headings, one scrolling slide), presenter view
// (previous / next, slide n of N, laser pointer, pen with colours and clear, speaker notes with text size, next
// slide, timer with pause and reset, end), the audience screen on a connected display through the Android
// Presentation API (USB-C, HDMI, wireless display; no Google Cast), presenter remotes and keyboard (Page Down,
// arrows, volume keys), export as PDF through the system picker with progress, Share, and the empty state.
'use strict';
const fs = require('fs');
const R = require('../../kit-extra/read');
const P = require('../../kit/paths');
const K = require(P.LUMEN_KIT + '/ink');
const { S, when } = R;
const A = R.apple('ink/slides');

const DECK = A.SL.map((_, i) => 'b' + i);
const N = DECK.length;
// The slide CSS, taken as-is from the Apple generator (only the rules that need no build-time values).
const SL_CSS = (() => {
  const src = fs.readFileSync(require('path').join(require('../../kit-extra/apple').APPLE_GEN, 'ink/slides.js'), 'utf8');
  const css = src.slice(src.indexOf('const css = INK_CSS + `') + 23);
  return css.split('\n').filter((l) => /^\.sl[\w-]*[\s{.:,]/.test(l) && l.indexOf('${') < 0).join('\n');
})();
const slide = (k, w, cls = '') => `<div class="sl-box ${cls}" style="width:${w}px;height:${Math.round(w * 9 / 16)}px"><div class="sl" style="transform:scale(${(w / 960).toFixed(5)})">${A.slideHtml(A.V[k])}</div></div>`;

function deck(dev) {
  const phone = dev === 'phone';
  const TW = phone ? 176 : dev === 'tablet' ? 200 : 220;
  const bar = S.topBar({ nav: { label: 'Back', onClick: 'peekBack' }, title: 'Finite-time Carnot engines', sub: phone ? `${N} slides · by {{ splitName }}` : `Slides from the note · ${N} slides · split by {{ splitName }}`, actions: [{ icon: 'splitscreen', label: 'Split slides by', onClick: 'openSplit' }].concat(phone ? [] : [{ icon: 'share', label: 'Share', onClick: 'openShare' }]).concat([{ icon: 'more_vert', label: 'More', onClick: 'openMore' }]) });
  const grid = `<div class="sd-grid" style="grid-template-columns:repeat(auto-fill,${TW}px)">${DECK.map((k, i) => `<button class="sd-th {{ thC.${k} }}" onClick="{{ pick.${k} }}" aria-label="Slide ${i + 1}">${slide(k, TW)}<span class="sd-cap"><b class="no-tr" translate="no">${i + 1}</b><span class="no-tr" translate="no" dir="auto">${A.TITLES[k]}</span></span></button>`).join('')}</div>`;
  const tip = `<div class="sd-tip">${S.ms('lightbulb', 20)}<span>Slides come from the note: --- starts a new slide, and a line that starts with “Note:” goes to the speaker notes. Edit the note and the slides follow.</span>${S.ib('close', 'Close tip', { onClick: 'tipOff' })}</div>`;
  return `<div class="sd-deck">${S.statusBar(phone)}${bar}<div class="sd-scroll">${when('tipOn', tip, true)}${grid}<div style="height:120px"></div></div>
${S.fab({ icon: 'slideshow', label: 'Present', kind: 'primary', onClick: 'present', style: 'position:absolute;inset-inline-end:20px;bottom:28px;z-index:10' })}</div>`;
}

function presenter(dev) {
  const phone = dev === 'phone'; const port = dev === 'tabletP';
  const CW = phone ? 380 : port ? 760 : 820; const NW = phone ? 150 : port ? 300 : 340;
  const cur = `<div class="pr-cur" onPointerMove="{{ laserMove }}" onPointerLeave="{{ laserOut }}">${DECK.map((k) => when(`curIs.${k}`, slide(k, CW, 'cur'))).join('')}
<div class="pr-ink" style="width:960px;height:540px;transform:scale(${(CW / 960).toFixed(5)});pointer-events:{{ penPE }}" ${K.INK_SURFACE_ATTRS('ink')}>${K.INK_SVG(960, 540, 'ink')}</div>
${when('laserOn', '<i class="pr-laser" style="{{ laserStyle }}"></i>')}</div>`;
  const next = `<div class="pr-next"><span class="m-labelM">Next</span>${DECK.map((k) => when(`nextIs.${k}`, slide(k, NW))).join('')}${when('atEnd', `<div class="pr-endc" style="width:${NW}px;height:${Math.round(NW * 9 / 16)}px">End of the deck</div>`)}</div>`;
  const notes = `<div class="pr-notes"><div class="sd-row"><span class="m-labelM">Speaker notes</span><span style="flex:1"></span>${S.ib('text_decrease', 'Smaller notes', { onClick: 'nSmaller' })}${S.ib('text_increase', 'Larger notes', { onClick: 'nLarger' })}</div>${DECK.map((k) => when(`curIs.${k}`, `<p class="no-tr" translate="no" dir="auto" style="{{ notesStyle }}">${A.NOTES[k]}</p>`)).join('')}</div>`;
  const tools = `<div class="pr-tools">${S.ib('chevron_left', 'Previous slide', { onClick: 'prev', cls: 'flip' })}<span class="pr-n no-tr" translate="no" data-roll>{{ slideN }}</span>${S.ib('chevron_right', 'Next slide', { onClick: 'next', cls: 'flip' })}<span class="pr-sep"></span>
${S.ib('ads_click', 'Laser pointer', { onClick: 'laserFlip', cls: '{{ laserC }}' })}${S.ib('stylus', 'Pen', { onClick: 'penFlip', cls: '{{ penC }}' })}${when('penOn', `${['r', 'b', 'y'].map((c) => `<button class="pr-dot {{ pc.${c} }}" style="background:var(--ink-${c},${{ r: '#D2352B', b: '#1F5EFF', y: '#F2C200' }[c]})" aria-label="${{ r: 'Red pen', b: 'Blue pen', y: 'Yellow pen' }[c]}" onClick="{{ pcSet.${c} }}"></button>`).join('')}${S.ib('ink_eraser', 'Clear the pen', { onClick: 'penClear' })}`)}<span class="pr-sep"></span>
<span class="pr-time no-tr" translate="no">{{ timeLabel }}</span>${S.ib('{{ pauseIcon }}', 'Pause or resume the timer', { onClick: 'pauseFlip' })}${S.ib('restart_alt', 'Reset the timer', { onClick: 'timeReset' })}<span style="flex:1"></span>${S.btn('End', { kind: 'tonal', size: 's', onClick: 'endShow', cls: 'pr-endb' })}</div>`;
  const screen = when('extOn', `<div class="pr-ext" role="status">${S.ms('cast_connected', 18)}<span>Audience screen: {{ extName }} · slide only</span></div>`);
  return `<div class="pr" data-dark="1">${S.statusBar(phone, { style: 'color:#fff' })}<div class="pr-grid">${cur}<div class="pr-side">${next}${notes}</div></div>${tools}${screen}</div>`;
}

function body(dev) {
  return `${when('viewIs.deck', deck(dev), true)}${when('viewIs.present', presenter(dev))}
${when('empty', `<div class="sd-empty">${S.statusBar(dev === 'phone')}${S.topBar({ nav: { label: 'Back', onClick: 'peekBack' }, title: 'Reading notes · week 6', sub: 'Slides from the note' })}${R.stateView({ icon: 'slideshow', title: 'No slides yet', text: 'This note has no slide breaks or headings. Add --- between parts, or split by headings, and the note becomes slides.', actions: [{ label: 'Split by level 2 headings', onClick: 'splitH2' }, { label: 'Show as one scrolling slide', kind: 'text', onClick: 'splitScroll' }] })}</div>`)}
${dev === 'phone' ? '<div class="m-gh"></div>' : ''}`;
}

function overlays(dev) {
  const split = R.sheet(dev, { title: 'Split slides by', onDismiss: 'closeOv', w: 400, body: `<div style="padding:0 12px 16px">${S.list([['breaks', 'Slide breaks (---)', '14 slides'], ['h1', 'Level 1 headings', '4 slides'], ['h2', 'Level 2 headings', '9 slides'], ['scroll', 'One scrolling slide', '1 slide']].map(([k, t, sub]) => ({ icon: { breaks: 'horizontal_rule', h1: 'title', h2: 'format_h2', scroll: 'swap_vert' }[k], title: t, sub, on: `spC.${k}`, onClick: `spSet.${k}` })))}<p class="m-bodyS m-v" style="margin:8px 4px 0">Saved in the note’s properties as slides: ${'breaks'}.</p></div>` });
  const more = S.menu([{ label: 'Present', icon: 'slideshow', key: 'Ctrl+Enter', onClick: 'present' }, { label: 'Present on a connected screen', icon: 'cast', onClick: 'openScreens' }, { label: 'Export as PDF…', icon: 'picture_as_pdf', onClick: 'expPdf' }, { label: 'Share', icon: 'share', onClick: 'openShare' }, { label: 'Open the note', icon: 'description', onClick: 'openNote' }], { cls: 'm-a-pop', style: 'position:absolute;inset-inline-end:12px;top:92px;z-index:45;width:290px' });
  const screens = R.sheet(dev, { title: 'Present on a connected screen', onDismiss: 'closeOv', w: 420, body: `<div style="padding:0 12px 16px">${S.list([{ icon: 'cable', title: 'USB-C display', sub: 'Connected · 1920 × 1080', onClick: 'extPick' }, { icon: 'connected_tv', title: 'Seminar room TV', sub: 'Wireless display', onClick: 'extPick' }])}<p class="m-bodyS m-v" style="margin:8px 4px 0">The audience sees the slide only. Notes, next slide and timer stay on this screen. Works with Android wireless display and cables; no Google Cast needed.</p></div>` });
  const exp = R.modal({ icon: 'picture_as_pdf', title: 'Exporting slides', text: 'Page {{ expPg }} of 14 · 16:9 · with speaker notes off', actions: [{ label: 'Cancel', onClick: 'expCancel' }] });
  return `${when('ovIs.split', split)}${when('ovIs.more', `<div class="rd-ctx-scrim" onClick="{{ closeOv }}"></div>${more}`)}${when('ovIs.screens', screens)}${when('ovIs.exp', exp)}`;
}

const CSS = SL_CSS + `
.sl{position:absolute;left:0;top:0;width:960px;height:540px;transform-origin:0 0;background:#FFFDF8;color:#1A1C22;overflow:hidden}
.sl-box{position:relative;overflow:hidden;border-radius:12px;box-shadow:0 0 0 1px var(--m-olv),0 6px 18px rgba(20,24,40,.10);flex:none}
.sd-deck,.sd-empty{position:absolute;inset:0;display:flex;flex-direction:column;background:var(--m-s)}
.sd-scroll{flex:1;overflow:auto;scrollbar-width:none;padding:8px 16px}
.sd-grid{display:grid;gap:24px 18px;justify-content:center}
.sd-th{display:flex;flex-direction:column;gap:8px;border:0;background:none;padding:4px;border-radius:16px;cursor:pointer;text-align:start;color:var(--m-on)}
.sd-th.on .sl-box{box-shadow:0 0 0 3px var(--m-p)}
.sd-cap{display:flex;gap:8px;font-size:13px;min-width:0;max-width:100%}.sd-cap span{min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.sd-cap b{color:var(--m-onv)}
.sd-tip{display:flex;align-items:center;gap:10px;max-width:760px;margin:0 auto 18px;padding:10px 6px 10px 16px;border-radius:20px;background:var(--m-sc);font-size:14px;line-height:20px}
.pr{position:absolute;inset:0;background:#101217;color:#E8EAF2;display:flex;flex-direction:column}
.pr .m-ib{color:#E8EAF2}.pr .m-ib.on{background:#3A5BD9;color:#fff}
.pr-grid{flex:1;display:flex;gap:20px;padding:16px 20px 0;min-height:0}
.rd[data-dev=phone] .pr-grid,.rd[data-dev=tabletP] .pr-grid{flex-direction:column;gap:14px;padding:12px 16px 0;align-items:center}
.pr-cur{position:relative;flex:none;align-self:flex-start}
.rd[data-dev=phone] .pr-cur,.rd[data-dev=tabletP] .pr-cur{align-self:center}
.pr-cur .sl-box{box-shadow:none;border-radius:14px}
.pr-ink{position:absolute;left:0;top:0;transform-origin:0 0}
.pr-laser{position:absolute;width:16px;height:16px;margin:-8px 0 0 -8px;border-radius:50%;background:#FF3B30;box-shadow:0 0 12px 4px rgba(255,59,48,.6);pointer-events:none}
.pr-side{flex:1;min-width:0;display:flex;flex-direction:column;gap:14px;overflow:hidden}
.rd[data-dev=phone] .pr-side,.rd[data-dev=tabletP] .pr-side{width:100%}
.rd[data-dev=phone] .pr-next{display:none}
.pr-next{display:flex;flex-direction:column;gap:6px}.pr-next .sl-box{box-shadow:none;opacity:.9}
.pr-endc{display:grid;place-items:center;border-radius:12px;background:#1C1F27;color:#9BA1B2;font-size:14px}
.pr-notes{flex:1;overflow:auto;padding:12px 14px;border-radius:20px;background:#1A1D25}.pr-notes p{margin:6px 0 0;color:#E8EAF2}
.pr-tools{display:flex;align-items:center;gap:4px;padding:10px 16px 26px;flex-wrap:wrap}
.pr-n{min-width:64px;text-align:center;font-variant-numeric:tabular-nums}.pr-time{font-variant-numeric:tabular-nums;font-size:18px;padding:0 6px}
.pr-sep{width:1px;height:26px;background:#3A3F4C;margin:0 6px}
.pr-dot{width:24px;height:24px;border:0;border-radius:50%;margin:0 3px;cursor:pointer}.pr-dot.on{box-shadow:0 0 0 2px #101217,0 0 0 4px #fff}
.pr-endb{background:#D2352B!important;color:#fff!important}
.pr-ext{position:absolute;inset-inline-end:16px;top:40px;display:flex;align-items:center;gap:8px;padding:6px 14px;border-radius:18px;background:#1F3A8A;color:#fff;font-size:13px}
.sd-row{display:flex;align-items:center;gap:8px}
.lm[data-eink=on] .pr{background:#fff;color:#000}.lm[data-eink=on] .pr .m-ib{color:#000}.lm[data-eink=on] .pr-notes{background:#fff;border:2px solid #000}.lm[data-eink=on] .pr-notes p{color:#000}
`;

class SlidesAndroid {
  get OVS() { return ['split', 'more', 'screens', 'exp']; }
  get BACK_TO() { return 'Thesis'; }
  get DECK() { return __DECK__; }
  componentDidMount() { this._tick = setInterval(() => { if (this.viewNow() === 'present' && !this.state.paused) this.setState({ tk: (this.state.tk || 0) + 1 }); }, 1000); }
  componentWillUnmount() { clearInterval(this._tick); clearInterval(this._exp); }
  viewNow() { const s = this.state; if (s.view) return s.view; return this.rdState === 'Presenting' ? 'present' : 'deck'; }
  vals(b) {
    const s = this.state; const D = this.DECK; const n = D.length; const i = Math.max(0, Math.min(n - 1, s.i || 0)); const view = this.viewNow(); const empty = this.rdState === 'No slides' && !s.split;
    const curIs = {}, nextIs = {}, thC = {}, pick = {};
    D.forEach((k, j) => { curIs[k] = j === i; nextIs[k] = j === i + 1; thC[k] = j === i ? 'on' : ''; pick[k] = () => this.setState({ i: j }); });
    const tk = s.tk || 0; const sp = s.split || 'breaks'; const fz = s.fz || 16; const pc = s.pc || 'r'; const num = {}; D.forEach((k, j) => { num[k] = String(j + 1); });
    return Object.assign(this.rdVals(), {
      ink: this.inkVals('sl'), num, viewIs: { deck: view === 'deck' && !empty, present: view === 'present' }, empty, curIs, nextIs, thC, pick, atEnd: i === n - 1,
      slideN: (i + 1) + ' / ' + n, prev: () => this.setState({ i: Math.max(0, i - 1) }), next: () => this.setState({ i: Math.min(n - 1, i + 1) }),
      present: () => this.setState({ view: 'present', ov: null, tk: 0, paused: false }), endShow: () => { this.setState({ view: 'deck', ext: null, laser: false, pen: false }); this.toastShow('Presented ' + (i + 1) + ' of ' + n + ' slides · ' + Math.floor(tk / 60) + ' min'); },
      timeLabel: Math.floor(tk / 60) + ':' + String(tk % 60).padStart(2, '0'), pauseIcon: s.paused ? 'play_arrow' : 'pause', pauseFlip: () => this.setState({ paused: !s.paused }), timeReset: () => this.setState({ tk: 0 }),
      laserOn: !!s.laser && !!s.lp, laserC: s.laser ? 'on' : '', laserFlip: () => this.setState({ laser: !s.laser, pen: false }), laserStyle: s.lp ? `left:${s.lp[0]}px;top:${s.lp[1]}px` : '',
      laserMove: (e) => { if (!this.state.laser) return; const r = e.currentTarget.getBoundingClientRect(); const k = r.width / e.currentTarget.offsetWidth || 1; this.setState({ lp: [Math.round((e.clientX - r.left) / k), Math.round((e.clientY - r.top) / k)] }); }, laserOut: () => this.setState({ lp: null }),
      penOn: !!s.pen, penC: s.pen ? 'on' : '', penFlip: () => { this.setState({ pen: !s.pen, laser: false }); if (!s.pen) { this.inkTool('fountain'); this.inkColor('#D2352B'); this.inkWidth && this.inkWidth(4); } }, penPE: s.pen ? 'auto' : 'none',
      pc: { r: pc === 'r' ? 'on' : '', b: pc === 'b' ? 'on' : '', y: pc === 'y' ? 'on' : '' }, pcSet: { r: () => { this.setState({ pc: 'r' }); this.inkColor('#D2352B'); }, b: () => { this.setState({ pc: 'b' }); this.inkColor('#1F5EFF'); }, y: () => { this.setState({ pc: 'y' }); this.inkColor('#F2C200'); } }, penClear: () => { this.inkClear ? this.inkClear() : null; this.toastShow('Pen cleared'); },
      notesStyle: `font-size:${fz}px;line-height:${Math.round(fz * 1.45)}px`, nSmaller: () => this.setState({ fz: Math.max(12, fz - 2) }), nLarger: () => this.setState({ fz: Math.min(28, fz + 2) }),
      extOn: !!s.ext, extName: s.ext || '', openScreens: this.open('screens'), extPick: () => this.setState({ ov: null, ext: 'USB-C display', view: 'present', tk: 0 }),
      splitName: { breaks: 'slide breaks', h1: 'level 1 headings', h2: 'level 2 headings', scroll: 'one scrolling slide' }[sp], openSplit: this.open('split'), openMore: this.open('more'),
      spC: this.cls(['breaks', 'h1', 'h2', 'scroll'], sp), spSet: { breaks: this.on({ split: 'breaks', ov: null }), h1: this.on({ split: 'h1', ov: null }), h2: this.on({ split: 'h2', ov: null }), scroll: this.on({ split: 'scroll', ov: null }) },
      splitH2: () => this.setState({ split: 'h2' }), splitScroll: () => this.setState({ split: 'scroll' }), tipOn: !s.tipOff, tipOff: this.on({ tipOff: true }),
      expPdf: () => this.setState({ ov: null, pick: 'create' }), expPg: String(s.expPg || 1), expCancel: () => { clearInterval(this._exp); this.setState({ ov: null }); },
      pickDone: () => { this.setState({ pick: null, ov: 'exp', expPg: 1 }); clearInterval(this._exp); this._exp = setInterval(() => { const p = (this.state.expPg || 1) + 2; if (p > 14) { clearInterval(this._exp); this.setState({ ov: null }); this.toastShow('Saved “Finite-time Carnot engines.pdf” to Files'); } else this.setState({ expPg: p }); }, 350); },
      openNote: this.toastH('Opening the note'),
    });
  }
}

const KEYS = [['Presenting', [['Next slide', '→ / Page Down / Space'], ['Previous slide', '← / Page Up'], ['Laser pointer', 'L'], ['Pen', 'P'], ['End', 'Esc']]], ['Deck', [['Present', 'Ctrl+Enter'], ['Split slides by', 'Ctrl+Shift+S']]], ['App', [['Keyboard shortcuts', 'Ctrl+/']]]];
for (const dev of ['phone', 'tablet', 'tabletP']) {
  R.board({ dev, area: 'Slides', body: body(dev), overlays: overlays(dev), logic: R.classSrc(SlidesAndroid).replace('__DECK__', JSON.stringify(DECK)), state: { dev, i: 0 },
    states: ['Slides', 'Presenting', 'No slides'], extraCss: CSS, ink: true, back: 'Thesis', keys: KEYS,
    picker: { kind: 'pdf', filter: 'PDF' }, pickerCreate: { kind: 'pdf', filter: 'PDF', fileName: 'Finite-time Carnot engines.pdf' },
    share: { title: 'Finite-time Carnot engines', sub: 'Slides · PDF', icon: 'slideshow' } });
}
R.cover('Slides', [
  { capability: 'A note shown as slides; deck overview', core: 'slides', board: 'Slides', state: 'Slides', how: 'Slides board; grid of slides' },
  { capability: 'Split by slide breaks, level 1 / level 2 headings, one scrolling slide', core: 'slides', board: 'Slides', state: 'Slides', how: 'Split slides by sheet' },
  { capability: 'Presenter view: slide n of N, next slide, speaker notes with text size, timer', core: 'slides', board: 'Slides', state: 'Presenting', how: 'Present' },
  { capability: 'Laser pointer and pen with colours and clear', core: 'slides, ink', board: 'Slides', state: 'Presenting', how: 'Presenter toolbar' },
  { capability: 'Audience screen on a connected display (Android Presentation API, no Google Cast)', core: 'slides (Android shell)', board: 'Slides', state: 'Presenting', how: 'More › Present on a connected screen' },
  { capability: 'Export slides as PDF with progress', core: 'export', board: 'Slides', state: 'Slides', how: 'More › Export as PDF (system picker)' },
  { capability: 'No slides state with split suggestions', core: 'slides', board: 'Slides', state: 'No slides', how: 'Screen prop No slides' },
]);
