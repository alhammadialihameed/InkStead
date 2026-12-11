// SPDX-License-Identifier: GPL-3.0-or-later
// Android design-system boards: the device tweak and the reflow rules, same model as the Apple kit (vendor/lumen-kit/ds.js).
// Canvas: the board as before (1440 wide). A device: the same board reflowed inside a scrolling viewport of that
// device's width in dp. Width classes follow Jetpack WindowSizeClass: compact < 600, medium 600-839, expanded >= 840.
// A phone in landscape has an expanded width but a compact height, and compact height wins for navigation (rail).
// Container queries on .ds-doc do the reflow, so a specimen reacts to the width it really gets.
'use strict';
const T = require('./tokens');
const F = T.family;

const DEVICES = {
  'Canvas': { id: 'canvas' },
  'Phone portrait': { id: 'phone-p', w: 412, h: 915, wc: 'compact', g: 16 },
  'Phone landscape': { id: 'phone-l', w: 915, h: 412, wc: 'expanded', hc: 'compact', g: 24 },
  'Tablet portrait': { id: 'tab-p', w: 800, h: 1280, wc: 'medium', g: 24 },
  'Tablet landscape': { id: 'tab-l', w: 1280, h: 800, wc: 'expanded', g: 32 },
};
const OPTIONS = Object.keys(DEVICES);
const WC_NAME = { compact: 'Compact width', medium: 'Medium width', expanded: 'Expanded width' };

const PROPS = { device: { editor: 'enum', options: OPTIONS, default: 'Canvas' } };

const LOGIC = `
  // ---- device (kit/ds.js) ----
  dsDevName() { return this.state.dsDev || this.props.device || 'Canvas'; }
  dsDevice() { const m = ${JSON.stringify(Object.fromEntries(OPTIONS.map((k) => [k, DEVICES[k].id])))}; return m[this.dsDevName()] || 'canvas'; }
  dsVals() { const n = this.dsDevName(); const d = this.dsDevice();
    const wc = ${JSON.stringify(Object.fromEntries(OPTIONS.map((k) => [DEVICES[k].id, DEVICES[k].wc || 'canvas'])))}[d] || 'canvas';
    const o = { devAttr: d, wcAttr: wc, hcAttr: d === 'phone-l' ? 'compact' : 'regular',
      ds: { framed: d !== 'canvas', devName: n,
        devSize: ${JSON.stringify(Object.fromEntries(OPTIONS.map((k) => [k, DEVICES[k].w ? DEVICES[k].w + ' × ' + DEVICES[k].h + ' dp' : ''])))}[n] || '',
        wcName: ${JSON.stringify(WC_NAME)}[wc] || '', hcName: d === 'phone-l' ? 'Compact height' : '', hcOn: d === 'phone-l' } };
    ${JSON.stringify(OPTIONS)}.forEach((k, i) => { o['devOn' + i] = k === n ? 'on' : ''; o['dev' + i] = () => this.setState({ dsDev: k }); });
    return o; }`;

// The frame: canvas mode is two transparent absolute layers; a device turns the outer one into a centred,
// scrolling viewport and the inner one into a flowing page.
function wrap(body) {
  return `<div class="ds-frame"><div class="ds-doc">${body}</div></div>
<sc-if value="{{ ds.framed }}" hint-placeholder-val="{{ false }}"><div class="ds-devcap" aria-hidden="true"><b>{{ ds.devName }}</b><span class="num" dir="ltr">{{ ds.devSize }}</span><span>{{ ds.wcName }}</span><sc-if value="{{ ds.hcOn }}" hint-placeholder-val="{{ false }}"><span>{{ ds.hcName }}</span></sc-if></div></sc-if>`;
}

// Fit a fixed-size specimen (a phone or tablet frame) to the width it gets, in zoom steps. Pure CSS: the wrapper is
// a named size container, and each step under the natural width lowers the zoom. Returns the markup; css() lists
// every wrapper size used so far.
const FITS = new Map();
const STEPS = [1, 0.92, 0.84, 0.76, 0.68, 0.6, 0.54, 0.48, 0.42, 0.36, 0.3, 0.26];
function fit(w, h, s, inner, o = {}) {
  const key = `${w}-${Math.round(s * 100)}`; FITS.set(key, { w, s });
  return `<div class="ds-fitw ds-fit-${key}"${o.style ? ` style="${o.style}"` : ''}><div class="ds-fitc" style="width:${w}px;height:${h}px">${inner}</div></div>`;
}
function fitCss() {
  let out = '';
  for (const [key, { w, s }] of FITS) {
    out += `.ds-fit-${key}{container:fit${key.replace('-', 'x')} / inline-size;max-width:${Math.ceil(w * s)}px}.ds-fit-${key}>.ds-fitc{zoom:${s}}\n`;
    const steps = STEPS.map((z) => z * s);
    for (let i = 1; i < steps.length; i++) out += `@container fit${key.replace('-', 'x')} (max-width: ${Math.floor(w * steps[i - 1]) - 1}px){.ds-fit-${key}>.ds-fitc{zoom:${steps[i].toFixed(3)}}}\n`;
  }
  return out;
}

const CSS = () => `
/* Latin note titles inside an Arabic layout: direction from the title itself, so the ellipsis lands at its end. */
.lm[dir=rtl] .tile-title,.lm[dir=rtl] .tile-meta{unicode-bidi:plaintext;text-align:right}
.lm[dir=rtl] .ds-typerow .ds-mono{text-align:right}
/* frame */
.lm .ds-frame{position:absolute;inset:0}
.lm .ds-doc{position:absolute;inset:0;container:ds / inline-size}
.lm[data-dev=phone-p]{--dev-w:412px;--dev-h:915px;--g:16px}
.lm[data-dev=phone-l]{--dev-w:915px;--dev-h:412px;--g:24px}
.lm[data-dev=tab-p]{--dev-w:800px;--dev-h:1280px;--g:24px}
.lm[data-dev=tab-l]{--dev-w:1280px;--dev-h:800px;--g:32px}
.lm[data-dev]:not([data-dev=canvas]) .ds{background:var(--m-s4)}
.lm[data-dev]:not([data-dev=canvas]) .ds-frame{inset:96px 0 auto 0;margin-inline:auto;width:var(--dev-w);height:min(var(--dev-h),calc(100% - 136px));border-radius:28px;overflow:hidden auto;background:var(--m-s2);box-shadow:0 0 0 10px #101114,0 24px 60px rgba(10,14,30,.28)}
.lm[data-dev]:not([data-dev=canvas]) .ds-doc{position:relative;inset:auto;min-height:100%;padding-bottom:48px}
.lm[data-dev]:not([data-dev=canvas]) .ds-body{position:relative !important;inset:auto !important;margin:var(--g) var(--g) 0 !important;gap:20px !important}
.lm .ds-devcap{position:absolute;top:36px;inset-inline:0;display:flex;justify-content:center;align-items:baseline;gap:12px;font:600 15px/20px ${F.ui};color:var(--m-on)}
.lm .ds-devcap span{font:500 13px/18px ${F.ui};color:var(--m-onv)}
/* the device row */
.lm .ds-dev{display:flex;align-items:center;gap:8px;flex-wrap:wrap;color:var(--m-onv);max-width:100%}
.lm .ds-dev .m-cbg,.lm[data-dev]:not([data-dev=canvas]) .m-cbg{flex-wrap:wrap;row-gap:4px;max-width:100%}
/* width classes: a specimen another class uses hides on a device of this class (the canvas shows all) */
.lm[data-wc=compact] .ds-hide-cmp,.lm[data-wc=medium] .ds-hide-med,.lm[data-wc=expanded] .ds-hide-exp{display:none !important}
.lm[data-wc=canvas] .ds-dev-only{display:none !important}
/* fitted specimens */
.lm .ds-nowrap{white-space:nowrap}
.lm .ds-fitw{width:100%;min-width:0}
.lm .ds-fitc{position:relative;flex:none}
/* wide specimens (tables) scroll sideways inside their card on a device instead of pushing the page wider */
.lm .ds-scroll{max-width:100%}
.lm[data-dev]:not([data-dev=canvas]) .ds-scroll{overflow-x:auto;overflow-y:hidden}
/* reflow by the width the page really gets */
@container ds (max-width: 1240px){
  .lm .ds-g6{grid-template-columns:repeat(4,minmax(0,1fr)) !important}
}
@container ds (max-width: 1000px){
  .lm .ds-g2{grid-template-columns:minmax(0,1fr) !important}
  .lm .ds-g3{grid-template-columns:repeat(2,minmax(0,1fr)) !important}
  .lm .ds-g6{grid-template-columns:repeat(3,minmax(0,1fr)) !important}
  .lm .ds-stack{flex-direction:column !important;align-items:stretch !important}
  .lm .ds-stack>*{width:auto !important;max-width:100% !important;min-width:0 !important;flex:none !important}
  .lm .ds-h h1{font-size:34px !important;line-height:42px !important}
  .lm .ds-card{padding:22px 22px !important}
  .lm .ds-typerow{grid-template-columns:180px minmax(0,1fr) minmax(0,1fr) !important}
  .lm .ds-typerow .ds-ts{white-space:normal !important;text-overflow:clip !important}
}
@container ds (max-width: 640px){
  .lm .ds-g3,.lm .ds-g6{grid-template-columns:repeat(2,minmax(0,1fr)) !important}
  .lm .ds-g3.ds-g3-1{grid-template-columns:minmax(0,1fr) !important}
  .lm .ds-h h1{font-size:30px !important;line-height:38px !important}
  .lm .ds-h p{font-size:15px !important;line-height:22px !important}
  .lm .ds-card{padding:18px 14px !important;border-radius:24px !important}
  .lm .ds-sec{font-size:20px !important;line-height:26px !important}
  .lm .ds-tbl{font-size:13px !important;line-height:18px !important}
  .lm .ds-tbl td,.lm .ds-tbl th{padding:8px 8px !important}
  .lm .ds-typerow{grid-template-columns:minmax(0,1fr) !important}
  .lm .ds-typerow .ds-ts{white-space:normal !important;overflow:visible !important;text-overflow:clip !important}
  .lm .ds-narrow-stack{flex-direction:column !important;align-items:stretch !important}
}
`;

module.exports = { DEVICES, OPTIONS, PROPS, LOGIC, CSS, wrap, fit, fitCss, FITS };
