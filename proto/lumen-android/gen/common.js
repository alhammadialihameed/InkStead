// SPDX-License-Identifier: GPL-3.0-or-later
// Shared helpers for the Android design-system boards.
'use strict';
const P = require('../kit/paths');
const T = require('../kit/tokens');
const S = require('../kit/shell');
const DS = require('../kit/ds');
const { artboard, write } = require('../kit/page');

// Board frame: header, one control row the whole board follows (theme, look, e-ink, contrast, motion, language,
// device), then a flowing body. Same model as the Apple DS boards; Arabic mirrors the whole board as one.
function controls(o = {}) {
  const g = (items, label) => `<div class="m-cbg" role="group"${label ? ` aria-label="${label}"` : ''}>${items.map(([l, on, click]) => `<button class="m-btn tonal xs {{ ${on} }}" onClick="{{ ${click} }}">${l}</button>`).join('')}</div>`;
  const c = (l, on, click, icon) => `<button class="m-chip lead {{ ${on} }}" onClick="{{ ${click} }}">${S.ms(icon, 18)}<span>${l}</span></button>`;
  const dev = `<div class="ds-dev">${S.ms('devices', 18)}${g(DS.OPTIONS.map((n, i) => [n, `devOn${i}`, `dev${i}`]), 'Device')}</div>`;
  return `<div class="ds-tw" role="group" aria-label="Board settings" style="margin-top:20px">${g([['Light', 'thLight', 'setLight'], ['Dark', 'thDark', 'setDark'], ['Automatic', 'thAuto', 'setAuto']], 'Theme')}
${o.look === false ? '' : g([['Lumen blue', 'lookLumen', 'setLumen'], ['Warm paper', 'lookWarm', 'setWarm'], ['Dynamic colour', 'lookDyn', 'setDyn']], 'Look')}
${c('E-ink', 'einkCls', 'flipEink', 'chrome_reader_mode')}${c('More contrast', 'mcCls', 'flipMc', 'contrast')}${c('Reduce motion', 'rmCls', 'flipRm', 'animation')}
<div class="no-tr" translate="no">${g([['EN', 'lgEN', 'setEN'], ['NL', 'lgNL', 'setNL'], ['AR', 'lgAR', 'setAR']], 'Language')}</div>${o.extra || ''}</div>
<div class="ds-tw" style="margin-top:10px">${dev}</div>`;
}
function board(o) {
  const inner = `<div class="ds-body" style="position:absolute;inset-inline:56px;top:40px;display:flex;flex-direction:column;gap:24px">
<header class="ds-h"><div class="kick">Lumen on Android · Design system</div><h1 data-ctx="ds">${o.title}</h1>${o.intro ? `<p>${o.intro}</p>` : ''}${o.controls === false ? '' : controls(o.ctl)}</header>
${o.body}</div>`;
  return `<div class="ds"${o.wordsOk ? ' data-words-ok' : ''}>${DS.wrap(inner)}</div>`;
}
const card = (title, cap, inner, style, cls) => `<section class="ds-card${cls ? ' ' + cls : ''}"${style ? ` style="${style}"` : ''}>${title ? `<h2 class="ds-sec">${title}</h2>` : ''}${cap ? `<p class="ds-cap">${cap}</p>` : ''}${inner}</section>`;
// Grids reflow on a device: two columns become one under 1000 dp, three become two (then one with ds-g3-1).
function grid(cols, inner, gap = 24, cls) {
  const n = /^1fr 1fr$|^1\.\d+fr 1fr$|^1fr 1\.\d+fr$/.test(cols) ? 'ds-g2' : /repeat\(3/.test(cols) ? 'ds-g3' : /repeat\(6/.test(cols) ? 'ds-g6' : 'ds-g2';
  return `<div class="${n}${cls ? ' ' + cls : ''}" style="display:grid;grid-template-columns:${cols};gap:${gap}px;align-items:start">${inner}</div>`;
}
const lab = (t) => `<div class="ds-lab">${t}</div>`;
const ul = (a) => `<ul class="ds-ul">${a.map((x) => `<li>${x}</li>`).join('')}</ul>`;
// A bullet with a bold lead term: two text nodes, each a table row, so the sentence translates whole.
const tl = (term, text) => `<b>${term}</b> <span>${text}</span>`;
const tbl = (head, rows, o = {}) => `<div class="ds-scroll"><table class="ds-tbl"${o.style ? ` style="${o.style}"` : ''}><thead><tr>${head.map((x) => `<th>${x}</th>`).join('')}</tr></thead><tbody>${rows.map((r) => `<tr>${r.map((x, i) => `<td${o.mono && o.mono.includes(i) ? ' class="ds-mono"' : ''}>${x}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`;
// A device frame. attrs can pin a theme for comparison strips (data-theme="dark" etc.).
function frame(w, h, inner, o = {}) {
  return `<div class="${o.an ? 'an ' : ''}m-frame${o.cls ? ' ' + o.cls : ''}"${o.attrs ? ' ' + o.attrs : ''} style="position:relative;width:${w}px;height:${h}px;flex:none${o.style ? ';' + o.style : ''}">${inner}</div>`;
}
// A fixed-size frame shown at scale s, and smaller still when the card is narrower (device boards).
const scaled = (w, h, s, inner, o) => DS.fit(w, h, s, inner, o);

function build(file, o) {
  const html = artboard(Object.assign({ w: 1440 }, o));
  return write(`${P.PROJECT}/${file}`, html);
}

module.exports = { T, S, DS, board, card, grid, lab, ul, tl, tbl, frame, scaled, controls, build };
