// SPDX-License-Identifier: GPL-3.0-or-later
// Design system boards: the device / orientation tweak and the layout rules that let every DS board read on
// iPad (landscape, portrait) and iPhone (portrait, landscape) as well as on the 1440 canvas.
// Only boards built with artboard({ ds: true }) get this; the screen boards are untouched.
//
// Canvas: the board as before (1440 wide, absolute header and main column).
// A device: the same board, reflowed inside a viewport of that device's width that scrolls; the canvas around it
// stays the artboard. Width classes follow iOS: iPad is regular in both orientations, iPhone is compact in both
// (the 402 pt iPhone has a compact width in landscape too). Container queries on .ds-doc do the reflow, so a
// specimen reacts to the width it really gets.
'use strict';

const DEVICES = {
  'Canvas': { id: 'canvas' },
  'iPad landscape': { id: 'ipad-l', w: 1180, h: 820, sc: 'regular' },
  'iPad portrait': { id: 'ipad-p', w: 820, h: 1180, sc: 'regular' },
  'iPhone portrait': { id: 'iphone-p', w: 402, h: 874, sc: 'compact' },
  'iPhone landscape': { id: 'iphone-l', w: 874, h: 402, sc: 'compact' },
  // iPhone Duo: Apple publishes no point sizes (Device Hub in Xcode 27.1 has them). Plausible frames, shown as
  // approximate; layout goes by size class only. Outer: compact width. Inner: regular width and height.
  'iPhone Duo outer': { id: 'duo-o', w: 470, h: 760, sc: 'compact', approx: true },
  'iPhone Duo open': { id: 'duo-i', w: 940, h: 780, sc: 'regular', approx: true },
  'iPhone Duo half folded': { id: 'duo-h', w: 940, h: 780, sc: 'regular', approx: true, fold: 28 },
};
const OPTIONS = Object.keys(DEVICES);

// Tweaks every DS board carries (the Android DS has the same set, with e-ink instead of Reduce Transparency).
const PROPS = {
  device: { editor: 'enum', options: OPTIONS, default: 'Canvas' },
  increaseContrast: { editor: 'boolean', default: false },
  reduceMotion: { editor: 'boolean', default: false },
  reduceTransparency: { editor: 'boolean', default: false },
};

// Runtime: device attributes for the root, and the board's own control row. Kept out of the screens' BASE_LOGIC.
// The row writes state (dsLang, dsDev, thSel, warm, moreContrast, reduceMotion, reduceTransparency); the tweaks
// stay as defaults, so the board opens the way its tweaks say and the row changes it live.
const LOGIC = `
  langId() { const l = this.state.dsLang || this.props.language || 'EN'; return l === 'NL' || l === 'AR' || l === 'Pseudo' ? l : 'EN'; }
  themeName() { const s = this.state; if (s.theme) return s.theme; const dark = s.thSel === 'dark' || (s.thSel !== 'light' && !!this.props.dark); return dark ? 'dark' : s.warm ? 'paper' : 'light'; }
  dsDevName() { return this.state.dsDev || this.props.device || 'Canvas'; }
  dsApprox() { return ${JSON.stringify(OPTIONS.filter((k) => DEVICES[k].approx))}.includes(this.dsDevName()); }
  dsDevice() { const m = ${JSON.stringify(Object.fromEntries(OPTIONS.map((k) => [k, DEVICES[k].id])))}; return m[this.dsDevName()] || 'canvas'; }
  dsCtl() { const s = this.state; const sel = s.thSel || (this.props.dark ? 'dark' : 'light'); const l = this.langId(); const dn = this.dsDevName();
    const on = (k, p) => !!(this.props[p] || s[k]); const o = (b) => b ? 'on' : '';
    const c = { thLight: o(sel === 'light'), thDark: o(sel === 'dark'), thAuto: o(sel === 'auto'),
      setLight: () => this.setState({ thSel: 'light', theme: null }), setDark: () => this.setState({ thSel: 'dark', theme: null }), setAuto: () => this.setState({ thSel: 'auto', theme: null }),
      warm: o(s.warm), warmP: s.warm ? 'true' : 'false', flipWarm: () => this.setState({ warm: !s.warm, theme: null }),
      mc: o(on('moreContrast', 'increaseContrast')), mcP: on('moreContrast', 'increaseContrast') ? 'true' : 'false', flipMc: () => this.setState({ moreContrast: !s.moreContrast }),
      rm: o(on('reduceMotion', 'reduceMotion')), rmP: on('reduceMotion', 'reduceMotion') ? 'true' : 'false', flipRm: () => this.setState({ reduceMotion: !s.reduceMotion }),
      rt: o(on('reduceTransparency', 'reduceTransparency')), rtP: on('reduceTransparency', 'reduceTransparency') ? 'true' : 'false', flipRt: () => this.setState({ reduceTransparency: !s.reduceTransparency }),
      lgEN: o(l === 'EN'), lgNL: o(l === 'NL'), lgAR: o(l === 'AR'),
      setEN: () => this.setState({ dsLang: 'EN' }), setNL: () => this.setState({ dsLang: 'NL' }), setAR: () => this.setState({ dsLang: 'AR' }) };
    ${JSON.stringify(OPTIONS)}.forEach((n, i) => { c['devOn' + i] = o(n === dn); c['dev' + i] = () => this.setState({ dsDev: n }); });
    return c; }
  dsVals() { const d = this.dsDevice(); const sc = d === 'canvas' ? 'canvas' : d.startsWith('ipad') || d === 'duo-i' || d === 'duo-h' ? 'regular' : 'compact';
    const on = (k) => !!(this.props[k] || this.state[k === 'increaseContrast' ? 'moreContrast' : k]);
    return { devAttr: d, scAttr: sc, ctl: this.dsCtl(),
      motionAttr: on('reduceMotion') ? 'reduced' : 'full', rtAttr: on('reduceTransparency') ? 'on' : 'off', contrastAttr: on('increaseContrast') ? 'more' : 'normal',
      ds: { framed: d !== 'canvas', regular: sc !== 'compact', compact: sc === 'compact', devName: this._tf(this.dsDevName()),
        devSize: ${JSON.stringify(Object.fromEntries(OPTIONS.map((k) => [k, DEVICES[k].w ? DEVICES[k].w + ' × ' + DEVICES[k].h + ' pt' : ''])))}[this.dsDevName()] || '',
        approx: this.dsApprox(), approxName: 'approximate', folded: d === 'duo-h',
        scName: sc === 'compact' ? this._tf('Compact width') : this._tf('Regular width') } }; }`;

// The frame: the canvas mode is two transparent absolute layers; a device mode turns the outer one into a centred,
// scrolling viewport and the inner one into a flowing page.
function wrap(body) {
  return `<div class="ds-frame"><div class="ds-doc">${body}</div></div>
<sc-if value="{{ ds.framed }}" hint-placeholder-val="{{ false }}"><div class="ds-devcap" aria-hidden="true"><b>{{ ds.devName }}</b><span class="num">{{ ds.devSize }}</span><sc-if value="{{ ds.approx }}" hint-placeholder-val="{{ false }}"><span>{{ ds.approxName }}</span></sc-if><span>{{ ds.scName }}</span></div></sc-if>
<sc-if value="{{ ds.folded }}" hint-placeholder-val="{{ false }}"><div class="ds-fold" aria-hidden="true"></div></sc-if>`;
}

const CSS = `
/* the control row: one line under the title on the canvas, wrapping on a device */
.lm .ds-ctl{flex:1 0 100%;display:flex;flex-wrap:wrap;align-items:center;gap:8px 10px}
.lm .ds-ctl .seg{width:auto}
.lm .ds-ctl .ds-tg{gap:5px}
.lm .ds-ctl .ds-tg:not(.on){background:transparent;box-shadow:inset 0 0 0 1px var(--sep-strong)}
.lm .ds-dev{display:flex;align-items:center;gap:8px;width:270px;max-width:100%;color:var(--label2)}
.lm .ds-dev .seg-fit{flex:1;min-width:0}
/* size classes: a specimen that only one size class uses hides on a device of the other (the canvas shows both) */
.lm[data-sc=compact] .ds-reg,.lm[data-sc=regular] .ds-cmp{display:none !important}
/* canvas: the row takes one line, so the board under the header moves down by that much */
.lm[data-dev=canvas] .ds-main{translate:0 56px}
.lm .ds-frame{position:absolute;inset:0}
.lm .ds-doc{position:absolute;inset:0;container:ds / inline-size}
.lm[data-dev=ipad-l]{--dev-w:1180px;--dev-h:820px;--g:32px}
.lm[data-dev=ipad-p]{--dev-w:820px;--dev-h:1180px;--g:28px}
.lm[data-dev=iphone-p]{--dev-w:402px;--dev-h:874px;--g:16px}
.lm[data-dev=iphone-l]{--dev-w:874px;--dev-h:402px;--g:62px}
.lm[data-dev=duo-o]{--dev-w:470px;--dev-h:760px;--g:18px}
.lm[data-dev=duo-i]{--dev-w:940px;--dev-h:780px;--g:28px}
.lm[data-dev=duo-h]{--dev-w:940px;--dev-h:780px;--g:24px;--fold:28px}
.lm[data-dev]:not([data-dev=canvas]) .ds-frame{inset:96px 0 auto 0;margin-inline:auto;width:var(--dev-w);height:min(var(--dev-h),calc(100% - 136px));border-radius:28px;overflow:hidden auto;background:var(--bg);box-shadow:0 0 0 10px #101114,0 24px 60px rgba(10,14,30,.28)}
.lm[data-dev]:not([data-dev=canvas]) .ds-doc{position:relative;inset:auto;min-height:100%;padding-bottom:48px}
.lm[data-dev]:not([data-dev=canvas]) .ds-doc>.ds-bg{position:absolute;inset:0}
.lm[data-dev]:not([data-dev=canvas]) .ds-doc>header{position:relative !important;inset:auto !important;margin:var(--g) var(--g) 0 !important;flex-wrap:wrap}
.lm[data-dev]:not([data-dev=canvas]) .ds-main{position:relative !important;inset:auto !important;margin:36px var(--g) 0 !important;width:auto !important}
.lm .ds-devcap{position:absolute;top:36px;inset-inline:0;display:flex;justify-content:center;align-items:baseline;gap:12px;font:600 15px Inter;color:var(--label)}
.lm .ds-devcap span{font:500 13px Inter;color:var(--label2)}
/* iPhone Duo half folded: the fold region runs down the middle. Scrolling content may cross it, controls never:
   the page becomes two equal panes, one per half, and each section sits in one pane. */
.lm .ds-fold{position:absolute;top:96px;height:min(var(--dev-h),calc(100% - 136px));inset-inline:0;margin-inline:auto;width:var(--fold);pointer-events:none;
  background:repeating-linear-gradient(135deg,rgba(255,90,60,.16) 0 6px,transparent 6px 12px);border-inline:1px dashed rgba(220,60,40,.5)}
.lm[data-dev=duo-h] .ds-doc>header{width:calc(50% - var(--fold) / 2 - 2 * var(--g)) !important}
.lm[data-dev=duo-h] .ds-main{display:grid !important;grid-template-columns:minmax(0,1fr) minmax(0,1fr) !important;column-gap:calc(var(--fold) + 2 * var(--g)) !important;row-gap:28px !important;align-items:start !important}
.lm[data-dev=duo-h] .ds-main>*{grid-column:auto !important;min-width:0 !important;width:auto !important;container:ds / inline-size}
.lm[data-dev=duo-h] .ds-main>.ds-span{grid-column:1 / -1 !important}
/* a display:contents wrapper cannot be a container, so its children are the panes that size their content */
.lm[data-dev=duo-h] .ds-main>.ds-contents{container:none !important}
.lm[data-dev=duo-h] .ds-main>.ds-contents>*{min-width:0 !important;container:ds / inline-size}
/* Overview: the absolute hero blocks flow one under the other */
.lm[data-dev]:not([data-dev=canvas]) .ds-ov>div>*{position:relative !important;inset:auto !important;width:auto !important;margin-top:32px}
/* wide specimens scroll sideways inside their card instead of pushing the page wider */
.lm .ds-scroll{max-width:100%}
.lm[data-dev]:not([data-dev=canvas]) .ds-scroll{overflow-x:auto;overflow-y:hidden}
/* size-class variants: the one this device uses is marked */
.lm .ds-sc{position:relative}
.lm .ds-sc-tag{display:none;font:600 11px Inter;color:var(--tint-text);background:var(--tint-soft);border-radius:999px;padding:2px 8px;white-space:nowrap}
.lm[data-sc=regular] .ds-sc[data-for=regular] .ds-sc-tag,.lm[data-sc=compact] .ds-sc[data-for=compact] .ds-sc-tag{display:inline-block}
.lm[data-sc=regular] .ds-sc[data-for=regular] .ds-sc-box,.lm[data-sc=compact] .ds-sc[data-for=compact] .ds-sc-box{box-shadow:0 0 0 2px var(--tint),var(--sh-tile)}
/* reflow by the width the page really gets */
@container ds (max-width: 1240px){
  .lm .ds-doc header>div:first-child{max-width:none !important;flex:1 1 420px}
  .lm .ds-split{flex-wrap:wrap !important}
  .lm .ds-split>*{flex:1 1 0 !important;min-width:min(100%,520px) !important;width:auto !important}
}
@container ds (max-width: 1000px){
  .lm .ds-doc header{flex-direction:column;gap:20px !important}
  .lm .ds-doc header>div:first-child{flex:none !important}
  .lm .ds-doc header>div:last-child{align-items:flex-start !important}
  .lm .ds-doc header nav{justify-content:flex-start !important}
  .lm .ds-grid2{grid-template-columns:minmax(0,1fr) !important}
  .lm .ds-grid2>*{grid-column:auto !important}
  .lm .ds-wrap{flex-wrap:wrap !important}
  .lm .ds-stack{flex-direction:column !important;align-items:stretch !important}
  .lm .ds-stack>*{width:auto !important;max-width:100% !important}
  .lm .ds-fluid{width:auto !important;max-width:100% !important;flex:1 1 auto}
}
@container ds (max-width: 700px){
  .lm .ds-doc header h1{font-size:34px !important;line-height:40px !important;letter-spacing:-.8px !important}
  .lm .ds-doc header p{font-size:15px !important;line-height:22px !important}
  .lm .ds-narrow-stack{flex-direction:column !important;align-items:stretch !important}
  .lm .ds-narrow-stack>*{width:auto !important;max-width:100% !important}
  .lm .ds-narrow-hide{display:none !important}
  .lm .ds-panel{padding:18px 14px !important;border-radius:22px !important}
}
/* the hero page keeps its proportions and scales to the pane instead of scrolling sideways */
@container ds (max-width: 720px){ .lm .ds-fitpage{zoom:.6} }
@container ds (max-width: 404px){ .lm .ds-fitpage{zoom:.55} }
`;

module.exports = { DEVICES, OPTIONS, PROPS, LOGIC, CSS, wrap };
