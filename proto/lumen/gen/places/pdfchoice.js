// SPDX-License-Identifier: GPL-3.0-or-later
// PDF import choice (owner round 2, item E), shared by Library, Import and Settings.
// A PDF can open in the reader ("Read as PDF") or as a notebook whose pages are the PDF pages
// ("Write on it like a notebook"). Core basis: the PDF companion notebook File.pdf.ink/ (pages bound to
// PDF pages, Background::Pdf, insert_page, handwriting indexed). The file stays a PDF either way, so the
// choice can be changed per file (Open as...) and as a default (Settings > PDF and ePub).
'use strict';
const L = require('./lib');
const { S, Th, K, icon } = L;

// One line under each choice, as the owner asked.
const MODES = {
  read: { title: 'Read as PDF', line: 'Opens in the reader. Highlight, write in the margins, fill forms.', short: 'a PDF' },
  write: { title: 'Write on it like a notebook', line: 'Every notebook tool. Stays a PDF, text stays searchable, you can add pages.', short: 'a notebook' },
};

// Small page drawings for the two cards (PDF pages stay white in every theme).
function art(mode, P) {
  const w = P ? 76 : 50, h = Math.round(w * 1.3);
  const page = (inner, style) => `<span class="pl-pdfpg" style="width:${w}px;height:${h}px;${style || ''}">${inner}</span>`;
  if (mode === 'read') {
    return `<span class="pl-pdfart" aria-hidden="true">${page(Th.pdfPage(w, h, { v: 3, hl: true }))}</span>`;
  }
  // The PDF page with ink, and an added lined page behind it.
  const added = `<span class="page paper-lined" style="position:absolute;inset:0;--gap:${P ? 9 : 7}px;--top:${P ? 10 : 8}px"></span><span class="pl-pdfadd">${icon('plus', P ? 14 : 11, { sw: 2.6 })}</span>`;
  return `<span class="pl-pdfart" aria-hidden="true">${page(added, `position:absolute;transform:translate(${P ? 22 : 14}px,${P ? -6 : -4}px) rotate(5deg);opacity:.96`)}${page(Th.pdfPage(w, h, { v: 3, hl: false, ink: true }), 'position:relative')}</span>`;
}

// The two choice cards. key is the state key holding 'read' | 'write'.
function cards(A, key = 'pdfAs') {
  const P = A.ipad;
  const card = (mode) => `<button class="pl-choice pl-pdfc {{ ${A.on(key, mode)} }}" onClick="{{ ${A.x({ [key]: mode })} }}" role="radio" aria-checked="{{ ${A.is(key, mode)} }}">
${art(mode, P)}<span class="pl-pdft"><span class="pl-pdfh"><span class="pl-radio"></span><b>${MODES[mode].title}</b></span><span class="pl-pdfl">${MODES[mode].line}</span></span></button>`;
  return `<div class="pl-pdfcards" role="radiogroup" aria-label="How this PDF opens">${card('read')}${card('write')}</div>`;
}

// "Use this for all PDFs" toggle row.
function allRow(A, key = 'pdfAll') {
  A.h('t_' + key, { $toggle: key });
  return `<div class="list" style="margin-top:14px"><label class="row" for="sw-${key}"><span class="row-main"><span class="row-title">Use this for all PDFs</span><span class="row-sub" style="white-space:normal">Change it later in Settings › PDF and ePub.</span></span><input id="sw-${key}" type="checkbox" class="switch" checked="{{ S.${key} }}" onChange="{{ H.t_${key} }}"></label></div><div class="list-foot">To switch one file later, choose Open as… in its menu. Your marks stay with the PDF.</div>`;
}

// The sheet asked once when a PDF comes in (New › PDF, a drop on the Library, Import).
function sheet(A) {
  const P = A.ipad;
  const done = A.h('pdfGo', { $call: 'pdfGo' });
  const cancel = A.h('pdfCancel', { sheet: null, pdfDrop: false });
  return S.sheet({ device: A.device, title: 'Open this PDF as', leading: { label: 'Cancel', onClick: cancel }, trailing: { label: 'Add', bold: true, onClick: done }, onDismiss: cancel, width: 620, detent: 'large', height: P ? 520 : undefined,
    body: `<div style="display:flex;align-items:center;gap:12px;padding:2px 4px 14px"><span class="pl-ic" style="background:#E5484D;color:#fff;width:40px;height:40px;border-radius:12px">${icon('pdf', 20)}</span><span style="min-width:0"><b class="ellip" style="display:block;font:600 15.5px Inter;letter-spacing:-.2px">{{ S.pdfFile }}</b><span class="sec t-footnote">24 pages · text you can search · into {{ S.pdfWhere }}</span></span></div>
${cards(A)}${allRow(A)}` });
}

// Logic for the areas that host the sheet. pdfIn(file, where) is called by a handler ($call).
const LOGIC = `
  pdfIncoming() {
    const s = this.state;
    if (s.pdfDef) { this.setState(this.applyPatch({ sheet: null, pdfDrop: false, toastAct: '', toast: '“' + s.pdfFile + '” added · opens as ' + (s.pdfDef === 'write' ? 'a notebook' : 'a PDF') + ', your default' })); return; }
    this.setState({ sheet: 'pdfChoice', pdfDrop: false, pdfAs: s.pdfAs || 'write' });
  }
  pdfGo() {
    const s = this.state, nb = s.pdfAs === 'write';
    const p = { sheet: null, pdfDrop: false, toastAct: '', toast: '“' + s.pdfFile + '” is in ' + s.pdfWhere + ' · opens as ' + (nb ? 'a notebook' : 'a PDF') };
    if (s.pdfAll) p.pdfDef = s.pdfAs;
    this.setState(this.applyPatch(p));
  }`;

const STATE = { pdfAs: 'write', pdfAll: false, pdfDef: null, pdfDrop: false, pdfFile: 'Lecture 15 slides.pdf', pdfWhere: 'All notes' };

const CSS = `
.pl-pdfcards{display:grid;grid-template-columns:1fr 1fr;gap:12px}
.pl-pdfc{flex-direction:column;align-items:stretch;gap:0;padding:0;overflow:hidden}
.pl-pdfart{position:relative;display:flex;align-items:center;justify-content:center;height:156px;background:var(--fill);transition:background-color 180ms}
.pl-pdfc.on .pl-pdfart{background:color-mix(in srgb,var(--tint) 12%,var(--fill))}
.pl-pdfpg{display:block;position:relative;border-radius:4px;overflow:hidden;background:#fff;box-shadow:0 0 0 .5px rgba(10,14,30,.14),0 8px 18px -8px rgba(10,14,30,.35)}
.pl-pdfadd{position:absolute;right:6px;bottom:6px;width:22px;height:22px;border-radius:50%;background:var(--tint);color:#fff;display:flex;align-items:center;justify-content:center}
.pl-pdft{display:flex;flex-direction:column;gap:4px;padding:14px 16px 16px}
.pl-pdfh{display:flex;align-items:center;gap:10px}
.pl-pdfh b{font:600 15.5px/20px Inter;letter-spacing:-.2px}
.pl-pdfl{font:400 13px/18px Inter;color:var(--label2);padding-left:32px}
.pl-pdfdrop{position:absolute;z-index:70;border-radius:28px;box-shadow:inset 0 0 0 2.5px var(--tint);background:color-mix(in srgb,var(--tint) 9%,var(--bg));display:flex;align-items:center;justify-content:center;pointer-events:none}
.pl-pdfdrop>div{display:flex;flex-direction:column;align-items:center;gap:10px;font:600 17px Inter;color:var(--tint-text)}
.pl-pdfghost{display:flex;align-items:center;gap:10px;height:52px;padding:0 16px 0 8px;border-radius:16px;background:var(--card);box-shadow:var(--sh-pop);color:var(--label);font:600 14px Inter;transform:rotate(-3deg)}
`;
const CSS_PHONE = `
.pl-pdfcards{grid-template-columns:1fr;gap:10px}
.pl-pdfc{flex-direction:row;align-items:center}
.pl-pdfart{width:96px;height:auto;align-self:stretch;flex-shrink:0;padding:14px 0}
.pl-pdft{padding:14px 14px 14px 12px;min-width:0}
.pl-pdfl{padding-left:0}
.pl-pdfadd{width:18px;height:18px;right:4px;bottom:4px}
`;
const css = (A) => CSS + (A.ipad ? '' : CSS_PHONE);

// Simulated drop of a PDF onto the Library content area (the drop target, then the choice).
function dropOverlay(A, rect) {
  return `<sc-if value="{{ S.pdfDrop }}" hint-placeholder-val="{{ false }}"><div class="pl-pdfdrop anim-fade" style="${rect}"><div>${icon('download', 34, { sw: 1.8 })}<span>Drop to add to {{ S.pdfWhere }}</span><span class="pl-pdfghost">${'<span class="pl-ic" style="width:36px;height:36px;border-radius:10px;background:#E5484D;color:#fff">' + icon('pdf', 18) + '</span>'}{{ S.pdfFile }}</span></div></div></sc-if>`;
}

module.exports = { MODES, cards, allRow, sheet, LOGIC, STATE, css, dropOverlay };
