// _KitProof: an iPad Library shell built only from the kit, plus a drawable strip.
'use strict';
const path = require('path');
const KIT = path.join(__dirname, '../../kit');
const { artboard, write } = require(KIT + '/page');
const S = require(KIT + '/shell');
const Th = require(KIT + '/tiles');
const K = require(KIT + '/ink');
const C = require(KIT + '/content');
const { icon } = require(KIT + '/icons');

const CX = 304, CW = 852;
const RH = 172, LW = Math.round(RH * 1180 / 820);
const lecture = K.lecturePage(3, 'ipad');
const recent = [
  Th.tileCell(LW, RH, Th.scaled(lecture, 1180, 820, LW, RH, { paper: 'lined' }), 'Lecture 14 — Thermodynamics', 'Physics 201 · Edited 9:41', { href: S.href('ipad', 'Notebook') }),
  Th.tileCell(133, RH, Th.pdfPage(133, RH, { ink: true }), 'Ch. 3 — Kinetic theory', 'PDF · Page 12 of 38', { cell: 152, href: S.href('ipad', 'PDF') }),
  Th.tileCell(117, RH, Th.epubCover(117, RH), 'The Overstory', '41% · Part two, Trunk', { cell: 134, href: S.href('ipad', 'ePub') }),
  Th.tileCell(132, RH, Th.journalPage(132, RH), 'Morning pages', 'Journal · 7:12', { href: S.href('ipad', 'Notebook') }),
  Th.tileCell(132, RH, Th.mdPage(132, RH, Th.MD.thesis), 'Thesis outline', 'Thesis · Yesterday', { href: S.href('ipad', 'Markdown') }),
].join('');

const SW = CW, SH = 316;
const strip = `<section aria-label="Practice strip" style="position:absolute;left:${CX}px;top:452px;width:${SW}px">
<div style="display:flex;align-items:baseline;justify-content:space-between;height:28px"><h2 class="t-title3" style="font-weight:700">Try the pen</h2><span class="sec t-footnote"><span class="num">{{ ink.count }}</span> strokes</span></div>
<div class="page paper-lined card-shadow" style="position:relative;margin-top:12px;width:${SW}px;height:${SH}px;border-radius:20px;overflow:hidden;--gap:36px;--top:34px">
<div style="position:absolute;inset:0" ${K.INK_SURFACE_ATTRS('ink')}>${K.INK_SVG(SW, SH, 'ink')}${S.inkSelBar('ink', 'bar')}</div>
${S.inkBar({ v: 'bar', clear: true, style: 'position:absolute;left:50%;transform:translateX(-50%);bottom:12px;z-index:30' })}
<sc-if value="{{ ink.empty }}" hint-placeholder-val="{{ true }}"><div class="hand sec" style="position:absolute;left:40px;top:44px;font-size:28px;pointer-events:none">Write anything here</div></sc-if>
</div>
</section>`;

const body = `${S.sidebarEcho()}
${S.statusBar('ipad')}
${S.ipadSidebar({ active: 'all' })}
<main style="position:absolute;left:${CX}px;top:0;width:${CW}px;height:820px">
<div style="position:absolute;left:0;top:86px"><h1 class="t-large">All notes</h1><div class="sec t-subhead" style="margin-top:2px"><span class="num">${C.counts.all}</span> notebooks, notes, PDFs and books</div></div>
<div style="position:absolute;left:0;right:0;top:158px"><div style="display:flex;align-items:baseline;justify-content:space-between;height:28px"><h2 class="t-title3" style="font-weight:700">Recent</h2><a class="tint" href="${S.href('ipad', 'Library')}" style="font:600 14px Inter;height:44px;display:flex;align-items:center">Show all</a></div>
<div style="display:flex;align-items:flex-start;justify-content:space-between;margin-top:12px">${recent}</div></div>
</main>
${strip}
${S.ipadToolbar([[{ icon: 'grid', label: 'View as grid' }, { icon: 'sort', label: 'Sort' }, { icon: 'more', label: 'More', onClick: 'openMenu' }], `<button class="gbtn glass" onClick="{{ flipTheme }}" aria-label="Switch light or dark" style="width:52px;height:52px">${icon('moon', 22)}</button>`, S.glassBtn({ icon: 'plus', label: 'New', tint: true, size: 52, onClick: 'openNew' })], { right: 24 })}
<sc-if value="{{ menuOn }}" hint-placeholder-val="{{ false }}"><div style="position:absolute;inset:0;z-index:80" onClick="{{ close }}"></div>${S.menu({ style: 'right:84px;top:88px;z-index:90', items: [{ head: 'View' }, { label: 'Grid', icon: 'grid', check: true, onClick: 'close' }, { label: 'List', icon: 'list', check: false, onClick: 'close' }, { sep: true }, { label: 'Select', icon: 'checkCircle', onClick: 'close' }, { label: 'Move to Trash', icon: 'trash', danger: true, onClick: 'close' }] })}</sc-if>
<sc-if value="{{ sheetOn }}" hint-placeholder-val="{{ false }}">${S.sheet({ device: 'ipad', title: 'New', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Create', bold: true, onClick: 'close' }, onDismiss: 'close', width: 540, body: S.list([S.listRow({ icon: 'notebook', title: 'Notebook', sub: 'Lined, white, A4', chevron: true, onClick: 'close' }), S.listRow({ icon: 'note', iconBg: '#7E9C7A', title: 'Note', sub: 'Markdown', chevron: true, onClick: 'close' }), S.listRow({ icon: 'whiteboard', iconBg: '#E8772E', title: 'Whiteboard', chevron: true, onClick: 'close' })], { style: 'margin:8px 20px 24px' }) })}</sc-if>
`;

const html = artboard({
  title: 'Lumen · iPad · Kit proof', w: 1180, h: 820, ink: true,
  state: { menuOn: false, sheetOn: false },
  body,
  logic: `
  vals() {
    return {
      ink: this.inkVals('strip'), bar: this.inkBar('strip'),
      menuOn: this.state.menuOn, sheetOn: this.state.sheetOn,
      openMenu: this.on({ menuOn: true }), openNew: this.on({ sheetOn: true }),
      close: this.on({ menuOn: false, sheetOn: false }),
      flipTheme: this.on((s) => ({ theme: this.themeName() === 'dark' ? 'light' : 'dark' })),
    };
  }`,
});
write(path.join(__dirname, '../../project/ipad/_KitProof.dc.html'), html);
