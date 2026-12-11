// Read role helpers (Markdown, PDF, ePub, Study, Voice, Knowledge). Builds on the Lumen kit only.
'use strict';
const path = require('path');
const KIT = path.join(__dirname, '../../kit');
const page = require(KIT + '/page');
const S = require(KIT + '/shell');
const Th = require(KIT + '/tiles');
const K = require(KIT + '/ink');
const C = require(KIT + '/content');
const T = require(KIT + '/tokens');
const { icon } = require(KIT + '/icons');

const PROJECT = path.join(__dirname, '../../project');

// <sc-if> and <sc-for> wrappers. `hole` is a dotted lookup.
const when = (hole, inner, ph = false) => `<sc-if value="{{ ${hole} }}" hint-placeholder-val="{{ ${ph} }}">${inner}</sc-if>`;
const each = (hole, as, inner, n = 3) => `<sc-for list="{{ ${hole} }}" as="${as}" hint-placeholder-count="${n}">${inner}</sc-for>`;

// Turn a real class (checked by Node) into DCLogic method source. `data` is exposed as this.D.
function logicFrom(cls, data) {
  const src = cls.toString().replace(/^class\s+\w+\s*\{/, '').replace(/\}\s*$/, '');
  return `\n  get D() { return this._D || (this._D = ${JSON.stringify(data || {})}); }\n${READ_NAV}\n${src}`;
}

// Navigation shared by every Read artboard: a screen stack (scr + hist) and one overlay (ov) at a time.
class ReadNav {
  go(scr, extra) { return () => { const s = this.state; this.setState(Object.assign({ scr, ov: null, hist: (s.hist || []).concat([s.scr]).slice(-12) }, extra || {})); }; }
  swap(scr, extra) { return () => this.setState(Object.assign({ scr, ov: null }, extra || {})); }
  back() { return () => { const h = (this.state.hist || []).slice(); const scr = h.pop() || this.state.home || 'home'; this.setState({ scr, hist: h, ov: null }); }; }
  open(ov, extra) { return () => this.setState(Object.assign({ ov }, extra || {})); }
  close(extra) { return () => this.setState(Object.assign({ ov: null }, extra || {})); }
  flags(list, cur) { const o = {}; list.forEach((k) => { o[k] = k === cur; }); return o; }
  cls(list, cur, on) { const o = {}; list.forEach((k) => { o[k] = k === cur ? (on || 'on') : ''; }); return o; }
  // Toast with auto hide (keeps the latest one).
  toastShow(text) { clearTimeout(this._toastT); this.setState({ toast: text }); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
  toastH(text, extra) { return () => { if (extra) this.setState(extra); this.toastShow(text); }; }
  renderVals() { const b = this.baseVals(); const v = this.vals ? this.vals(b) : {}; return Object.assign(b, { toastOn: !!this.state.toast, toast: this.state.toast || '' }, v); }
}
const READ_NAV = ReadNav.toString().replace(/^class\s+\w+\s*\{/, '').replace(/\}\s*$/, '');

// Write one artboard for a device.
function out(device, area, html) { return page.write(path.join(PROJECT, device, area + '.dc.html'), html); }

// The AI label used everywhere an AI feature appears.
const ai = (txt = 'AI') => `<span class="badge-ai">${icon('sparkle', 12, { sw: 2 })}${txt}</span>`;

// A plain glass toolbar button (icon), hole handler or link.
const gb = (ic, label, onClick, o = {}) => S.control(Object.assign({ label, onClick }, o), icon(ic, o.size || 21, { sw: o.sw || 1.7 }), 'gbtn' + (o.on ? ` {{ ${o.on} }}` : ''), o.style || '');

// Section heading inside content (Lumen title3 with a trailing link/button).
const sectHead = (title, right = '', style = '') => `<div style="display:flex;align-items:baseline;justify-content:space-between;height:28px;${style}"><h2 class="t-title3" style="font-weight:700">${title}</h2>${right}</div>`;

// Toast slot: every artboard puts this near the end of the body.
const toastSlot = (bottom = 110) => when('toastOn', `<div class="toast anim-toast" role="status" style="bottom:${bottom}px;padding-right:18px;z-index:400">${icon('checkCircle', 18)}<span>{{ toast }}</span></div>`);

// Transparent click-catcher behind menus and popovers.
const catcher = (onClick, z = 80) => `<div style="position:absolute;inset:0;z-index:${z}" onClick="{{ ${onClick} }}"></div>`;

// Grouped section label + list, the Settings look used in sheets.
const group = (label, rows, foot) => `${label ? `<div class="list-label">${label}</div>` : ''}${S.list(rows)}${foot ? `<div class="list-foot sec">${foot}</div>` : ''}`;

// A simple row with a trailing control markup.
const rowCtl = (title, ctl, sub) => `<div class="row"><span class="row-main"><span class="row-title" style="display:block">${title}</span>${sub ? `<span class="row-sub">${sub}</span>` : ''}</span>${ctl}</div>`;

// A labelled stepper bound to holes: value text hole, minus and plus handlers.
const stepper = (val, minus, plus) => `<span class="num" style="font:600 15px Inter;min-width:44px;text-align:right;margin-right:10px">{{ ${val} }}</span><span class="stepper"><button onClick="{{ ${minus} }}" aria-label="Less">${icon('minus', 16, { sw: 2.2 })}</button><i></i><button onClick="{{ ${plus} }}" aria-label="More">${icon('plus', 16, { sw: 2.2 })}</button></span>`;

// A switch row bound to a boolean hole and a handler hole.
const sw = (title, hole, handler, sub) => S.listRow({ title, sub, toggle: hole, onToggle: handler });

// Waveform bars as static SVG (decorative), w x h with n bars.
function bars(n, w, h, o = {}) {
  const r = K.rng(o.seed ?? 7); const bw = w / n; let s = '';
  for (let i = 0; i < n; i++) {
    const a = 0.16 + Math.abs(Math.sin(i * 0.61 + (o.seed || 0)) * 0.55 + Math.sin(i * 0.19) * 0.3) * 0.85 + r() * 0.2;
    const bh = Math.max(2, Math.min(1, a) * h);
    s += `<rect x="${(i * bw).toFixed(1)}" y="${((h - bh) / 2).toFixed(1)}" width="${(bw * 0.56).toFixed(1)}" height="${bh.toFixed(1)}" rx="${(bw * 0.28).toFixed(1)}"/>`;
  }
  return `<svg width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" aria-hidden="true" style="display:block;fill:${o.color || 'currentColor'}">${s}</svg>`;
}

module.exports = { KIT, page, S, Th, K, C, T, icon, PROJECT, when, each, logicFrom, out, ai, gb, sectHead, toastSlot, catcher, group, rowCtl, stepper, sw, bars, READ_NAV, path };
