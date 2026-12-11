// SPDX-License-Identifier: GPL-3.0-or-later
// Places helpers on top of kit/screen.js: document art, wave bars, coverage rows and the build loop.
'use strict';
const path = require('path');
const P = require('../../kit/paths');
const SC = require('../../kit/screen');
const S = require('../../kit/shell');
const T = require('../../kit/tokens');
const Th = require(P.LUMEN_KIT + '/tiles');
const K = require(P.LUMEN_KIT + '/ink');
const C = require(P.LUMEN_KIT + '/content');

const ms = S.ms, ico = S.ico;
const folderColor = (id) => (C.folder(id) || { color: '#8E8E93' }).color;
const folderName = (id) => (C.folder(id) || { name: 'Library' }).name;
const dot = (c, s = 10) => `<span style="display:inline-block;width:${s}px;height:${s}px;border-radius:50%;background:${c};flex:none"></span>`;

function waveBars(n, w, h, o = {}) {
  const r = K.rng(o.seed ?? 42); const bw = w / n; const bars = [];
  for (let i = 0; i < n; i++) {
    const a = 0.18 + Math.abs(Math.sin(i * 0.7) * 0.5 + Math.sin(i * 0.23) * 0.3) * 0.9 + r() * 0.25;
    const bh = Math.max(2, Math.min(1, a) * h); const played = i / n < (o.played ?? 0);
    bars.push(`<rect x="${(i * bw).toFixed(1)}" y="${((h - bh) / 2).toFixed(1)}" width="${(bw * 0.55).toFixed(1)}" height="${bh.toFixed(1)}" rx="${(bw * 0.27).toFixed(1)}" style="fill:${played ? (o.on || 'var(--m-p)') : 'var(--m-olv)'}"/>`);
  }
  return `<svg width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" aria-hidden="true" style="display:block">${bars.join('')}</svg>`;
}
function recordingTile(w, h) {
  return `<div style="position:absolute;inset:0;background:var(--m-s2)"><div style="position:absolute;left:12px;right:12px;top:${(h * 0.3).toFixed(0)}px">${waveBars(24, w - 24, h * 0.32, { played: 0.38 })}</div><div style="position:absolute;left:10px;bottom:9px;font:600 11px/1 sans-serif;color:var(--m-on)" class="num">42:18</div></div>`;
}
function todoTile() {
  const rows = ['(A) Problem set 6 +physics', 'Email Dr. Okafor +thesis', 'Feed starter @home rec:1d', 'Read Ch. 3.4 due:2026-12-10'];
  return `<div style="position:absolute;inset:0;background:var(--m-s1);padding:9px 8px;font:500 7.5px/11px monospace;color:var(--m-on)"><div style="font-weight:700;margin-bottom:5px">todo.txt</div>${rows.map((r) => `<div style="white-space:nowrap;overflow:hidden">${r}</div>`).join('')}</div>`;
}
function docArt(id, w, h) {
  switch (id) {
    case 'lec14': return Th.coverFor(w, h, 'physics', 'Lecture 14', 'Thermodynamics');
    case 'lec14page': return Th.scaled(K.lecturePage(3, 'ipad'), 1180, 820, w, h, { paper: 'lined' });
    case 'ch3': return Th.pdfPage(w, h, { ink: true });
    case 'ch2': return Th.pdfPage(w, h, { v: 3 });
    case 'overstory': return Th.epubCover(w, h);
    case 'rovelli': return Th.epubCover2(w, h);
    case 'arBook': return Th.epubCoverAr(w, h);
    case 'morning': return Th.journalPage(w, h);
    case 'thesis': return Th.mdPage(w, h, Th.MD.thesis);
    case 'sourdough': return Th.mdPage(w, h, Th.MD.sourdough);
    case 'reading': return Th.mdPage(w, h, Th.MD.reading);
    case 'labmeeting': return recordingTile(w, h);
    case 'orgchem': return Th.deckTile(w, h);
    case 'pset6': return Th.psetPage(w, h);
    case 'thesisPlan': return Th.whiteboardTile(w, h);
    case 'invoice': return Th.scanTile(w, h);
    case 'slides': return Th.slidesTile(w, h);
    case 'todo': return todoTile(w, h);
    case 'lec13': return Th.coverFor(w, h, 'physics', 'Lecture 13', 'Physics 201');
    case 'studio': return Th.coverFor(w, h, 'studio', 'Studio', 'sketches');
    case 'labbook': return Th.coverFor(w, h, 'thesis', 'Lab book', 'Thesis');
    default: return Th.scribblePage(w, h, { seed: 5 });
  }
}
const tile = (id, w, h, title, meta, o = {}) => `<button class="sc-tile" style="width:${o.cell || w}px" onClick="{{ ${o.onClick} }}" aria-label="${title}">${Th.tile(w, h, docArt(id, w, h))}<span class="sc-tt sc-ell">${title}</span>${meta ? `<span class="sc-tm sc-ell">${meta}</span>` : ''}</button>`;

const CSS = `
.sc-tile{display:flex;flex-direction:column;align-items:flex-start;gap:2px;text-align:start;flex:none}
.sc-tile .tile{margin-bottom:6px}
.sc-tt{font-weight:600;font-size:13px;line-height:18px;max-width:100%;display:block}
.sc-tm{font-size:12px;line-height:16px;color:var(--m-onv);max-width:100%;display:block}
.lm[dir=rtl] .sc-tt,.lm[dir=rtl] .sc-tm{unicode-bidi:plaintext;text-align:right}
`;

// coverage rows: [capability, core, how] -> { capability, core, device, board, how }
const cov = (area, rows, device = 'phone|tablet') => rows.map(([capability, core, how, state]) => ({ capability, core, device, board: `${area}`, state: state || 'normal', how }));

const DEVICES = (portrait) => ['phone', 'tablet'].concat(portrait ? ['tabletP'] : []);

module.exports = { P, SC, S, T, Th, K, C, ms, ico, folderColor, folderName, dot, waveBars, docArt, tile, CSS, cov, DEVICES };
