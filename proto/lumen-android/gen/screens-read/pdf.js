// SPDX-License-Identifier: GPL-3.0-or-later
// PDF on Android (phone, tablet, tablet portrait): "Ch. 3 — Kinetic theory.pdf" with the Apple pages and ink,
// Read / Write like a notebook, annotate with the shared pen tray, text selection toolbar, contents / pages / notes,
// own outline, page labels, form fill, OCR, export through the system picker, the Android share sheet, open another
// PDF through the system picker (ACTION_OPEN_DOCUMENT, application/pdf), predictive back and Ctrl shortcuts.
'use strict';
const R = require('../../kit-extra/read');
const { S, when, each } = R;
const P = require('../../kit/paths');
const K = require(P.LUMEN_KIT + '/ink');
const A = R.apple('read/pdf');
const PW = 600, PH = 830;
const W = (t) => t; // marks visible text in templates (no-op)

const PAGES = [['p12', '12', A.page12, A.page12ink], ['p13', '13', A.page13, A.page13ink], ['p14', '14', A.page14, A.page14ink]];
const SCALE = { phone: 0.62, tablet: 0.82, tabletP: 1.08 };

function page(dev) {
  const s = SCALE[dev];
  const surf = (id, v, inner, ink) => `<div class="pdf-pg{{ marginCls }}">${when('isWrite', '<div class="pdf-bound" data-tr><i></i>Bound to PDF page {{ pgN }}</div>')}${inner()}${ink()}
${when('annot', `<div style="position:absolute;inset:0;z-index:3" ${K.INK_SURFACE_ATTRS(v)}>${K.INK_SVG(PW + 200, PH, v)}</div>`)}
${when('notAnnot', `<div style="position:absolute;inset:0;z-index:1;pointer-events:none">${K.INK_SVG(PW + 200, PH, v)}</div>`, true)}</div>`;
  return `<div class="rp-wrap no-mirror" style="width:${PW}px;height:${PH}px;transform:translate(-50%,0) scale(${s})">
${PAGES.map(([id, , f, ink]) => when('pg.' + id, `<div class="anim-page">${surf(id, 'ink' + id, f, ink)}</div>`, id === 'p12')).join('')}</div>`;
}

// Text selection: the Android floating text toolbar (Copy, Highlight, Note, Flashcard, Look up, Ask AI, Share, overflow).
function selBar(dev) {
  const items = [['Copy', 'copySel'], ['Highlight', 'hlSel'], ['Note', 'noteSel'], ['Flashcard', 'cardSel'], ['Look up', 'lookSel']];
  return when('selOn', `<div class="rp-sel m-a-pop" role="toolbar" aria-label="Selection">${items.slice(0, dev === 'phone' ? 3 : 5).map(([t, h]) => `<button onClick="{{ ${h} }}">${t}</button>`).join('')}
<button onClick="{{ askSel }}" class="ai">${S.ms('auto_awesome', 16)}Ask AI</button>${S.ib('more_vert', 'More', { onClick: 'selMore' })}</div>`);
}

function sidePanel(dev) {
  const tabs = S.tabs([{ label: 'Contents', on: 'sbC.toc', onClick: 'sbT.toc' }, { label: 'Pages', on: 'sbC.pages', onClick: 'sbT.pages' }, { label: 'Notes', on: 'sbC.notes', onClick: 'sbT.notes' }]);
  const toc = [['3 Kinetic theory', 'p12', 'l0', '11'], ['3.1 Molecules in a box', 'p12', 'l1', '11'], ['3.2 The pressure of an ideal gas', 'p12', 'l1', '12'], ['3.3 Equipartition', 'p13', 'l1', '13'], ['Start of the derivation', 'p13', 'lo2', '13'], ['3.4 Reversible engines', 'p14', 'l1', '14']];
  const thumbs = PAGES.map(([id, n]) => `<button class="rp-th {{ thC.${id} }}" onClick="{{ goP.${id} }}"><span class="tp">${[18, 26, 34, 42, 50, 70, 78, 86, 94, 102].map((y) => `<span class="tl" style="top:${y}px"></span>`).join('')}${when('bm.' + id, `<span class="bm">${S.ms('bookmark', 18, { f: 1 })}</span>`)}</span><span>${n}</span></button>`).join('');
  return `<div class="rp-sb-in">${tabs}<div class="rp-sb-body">
${when('sb.toc', `${toc.map(([t, p, c, n]) => `<button class="rp-toc ${c}" onClick="{{ goP.${p} }}"><span>${t}</span><small>${n}</small></button>`).join('')}
${S.btn('Add a heading on this page', { kind: 'text', icon: 'add', onClick: 'ownAdd' })}<p class="m-bodyS m-v rp-foot">Blue entries are your own outline. They are kept with your annotations; the PDF is not changed.</p>`, true)}
${when('sb.pages', `<div class="m-chips" style="margin:4px 0 14px">${S.chip('All', { on: 'pfC.all', onClick: 'pf.all' })}${S.chip('Annotated', { on: 'pfC.ann', onClick: 'pf.ann' })}${S.chip('Bookmarked', { on: 'pfC.bm', onClick: 'pf.bm' })}</div><div class="rp-thumbs">${thumbs}</div>`)}
${when('sb.notes', `<div class="nt"><small>PAGE 12 · HIGHLIGHT</small><div class="nq" dir="auto"><i class="y">The pressure a gas exerts on the walls of its container arises from countless molecular collisions.</i></div></div>
<div class="nt"><small>PAGE 12 · INK</small><span style="font:500 19px Caveat" class="ic-r">cf. Lecture 14, page 2</span></div>
<div class="nt"><small>PAGE 14 · NOTE</small><div class="nq" dir="auto"><i class="y">no engine operating between two reservoirs can be more efficient than a Carnot engine</i></div></div>
${S.btn('Export annotations as Markdown', { kind: 'tonal', icon: 'description', onClick: 'exportMd', style: 'width:100%;margin-top:6px' })}`)}</div></div>`;
}

// A two-state Read / Write connected button group, shared by both layouts.
const modeGroup = `<div class="m-cbg rp-mode" role="group" aria-label="Mode"><button class="m-btn tonal xs {{ mdC.read }}" onClick="{{ setRead }}">Read</button><button class="m-btn tonal xs {{ mdC.write }}" onClick="{{ setWrite }}">Write</button></div>`;

function body(dev) {
  const phone = dev === 'phone';
  const bar = S.topBar({ nav: { label: 'Back', onClick: 'peekBack' }, title: 'Ch. 3 — Kinetic theory.pdf', sub: 'Page {{ pgLabel }} of 38 · Physics 201',
    actions: phone ? [{ icon: 'search', label: 'Find in PDF', onClick: 'openFind' }, { icon: 'more_vert', label: 'More', onClick: 'openMore' }]
      : [{ icon: 'view_sidebar', label: 'Contents and pages', onClick: 'sbFlip', on: 'sbOnCls' }, { icon: 'search', label: 'Find in PDF', onClick: 'openFind' }, { icon: 'bookmark', label: 'Bookmark this page', onClick: 'bmFlip', on: 'bmCls' }, { icon: 'share', label: 'Share', onClick: 'openShare' }, { icon: 'more_vert', label: 'More', onClick: 'openMore' }] });
  const stage = `<div class="rp-stage {{ sbStage }}" onContextMenu="{{ openCtx }}">${page(dev)}${selBar(dev)}</div>`;
  const side = phone ? '' : dev === 'tabletP' ? when('sbOn', `<div class="m-scrim m-a-fade" onClick="{{ sbFlip }}"></div><aside class="rp-sb modal">${sidePanel(dev)}</aside>`) : when('sbOn', `<aside class="rp-sb">${sidePanel(dev)}</aside>`, true);
  const tray = when('annot', `${S.trayDock({ v: 'pt', dev: phone ? 'phone' : 'tablet', kinds: phone ? ['fountain', 'highlighter', 'eraser', 'lasso'] : ['fountain', 'ballpoint', 'pencil', 'highlighter', 'eraser', 'lasso', 'shapes'], colors: phone ? ['a', 'r'] : ['a', 'r', 'b', 'n'], more: !phone })}`);
  const ftb = when('notAnnot', `<div class="rp-ftb" role="toolbar" aria-label="Page">${phone ? S.ib('view_sidebar', 'Pages', { onClick: 'openPages' }) : ''}${S.ib('chevron_left', 'Previous page', { onClick: 'prevP' })}<span class="rp-pgchip no-tr" translate="no" dir="ltr"><span data-roll>{{ pgLabel }}</span> / 38</span>${S.ib('chevron_right', 'Next page', { onClick: 'nextP' })}<span class="rp-sep"></span>${phone ? '' : modeGroup}${S.ib('stylus', 'Annotate', { onClick: 'annotOn', f: 1 })}${phone ? S.ib('bookmark', 'Bookmark this page', { onClick: 'bmFlip', on: 'bmCls' }) : ''}</div>`, true);
  const done = when('annot', `<div class="rp-done">${modeGroup}${S.btn('Done', { kind: 'filled', size: 's', onClick: 'annotOff' })}</div>`);
  const states = `${when('st.opening', R.stateView({ loading: true, title: 'Opening “Ch. 2 — Ideal gases.pdf”', text: '48 pages · 6.1 MB' }))}
${when('st.locked', `<div class="rd-state">${`<span class="rd-state-ic">${S.ms('lock', 32)}</span>`}<div class="m-titleL">“Lab safety.pdf” is locked</div><p class="m-bodyM m-v">Enter the password to open it. Any four characters work here.</p><label class="rp-field"><span>Password</span><input type="password" aria-label="Password" value="{{ pw }}" onInput="{{ pwIn }}"></label><div class="rd-state-acts">${S.btn('Open', { onClick: 'unlock' })}${S.btn('Cancel', { kind: 'text', onClick: 'stClear' })}</div></div>`)}
${when('st.broken', R.stateView({ icon: 'error', title: '“Scan 0412.pdf” can\'t be opened', text: 'The file is damaged or not a PDF. The copy on your other devices may still be fine.', actions: [{ label: 'Open another PDF', icon: 'folder_open', onClick: 'pickPdf' }, { label: 'Close', kind: 'text', onClick: 'stClear' }] }))}
${when('st.offline', R.stateView({ icon: 'cloud_off', title: 'This PDF is not on this device yet', text: 'It is in your library on another device. It downloads when you are back online; nothing is lost.', actions: [{ label: 'Download when online', onClick: 'stClear' }, { label: 'Open another PDF', kind: 'text', icon: 'folder_open', onClick: 'pickPdf' }] }))}`;
  return `${S.statusBar(phone)}<div class="rp-bar">${bar}</div>${side}${stage}${ftb}${tray}${done}${states}${phone ? '<div class="m-gh"></div>' : ''}`;
}

function overlays(dev) {
  const phone = dev === 'phone';
  const R1 = phone ? 'inset-inline-end:8px;top:92px' : 'inset-inline-end:16px;top:92px';
  const more = S.menu([{ label: '{{ modeLabel }}', icon: 'edit_note', onClick: 'modeFlip' }, { label: 'Pen, page and info', icon: 'tune', onClick: 'openInsp' }, { gap: true },
    { label: 'Open another PDF…', icon: 'folder_open', onClick: 'pickPdf', key: 'Ctrl+O' }, { label: 'Go to page…', icon: 'find_in_page', onClick: 'openGoto', key: 'Ctrl+G' }, { label: 'Recognize text…', icon: 'document_scanner', onClick: 'ocrRun' },
    { label: 'Export as PDF…', icon: 'ios_share', onClick: 'exportPdf', key: 'Ctrl+E' }, { label: 'Insert page after', icon: 'note_add', onClick: 'insertAfter' }, { label: 'Page labels…', icon: 'label', onClick: 'openLabels' }, { label: 'Fill in form', icon: 'edit_document', onClick: 'openForm' },
    { gap: true }, { head: 'AI · turn off in Settings' }, { label: 'Listen', icon: 'headphones', onClick: 'listen' }, { label: 'Make cards', icon: 'style', onClick: 'makeCards' }, { gap: true },
    { label: 'Document info', icon: 'info', onClick: 'openInfo' }, { label: 'Draw with finger', icon: 'touch_app', on: 'fingerOn', onClick: 'fingerFlip' }].map((x) => phone ? Object.assign({}, x, { key: undefined }) : x), { cls: 'm-a-pop', style: R1 + ';position:absolute;z-index:45;width:290px;max-height:calc(100% - 120px);overflow:auto' });
  const find = R.sheet(dev, { title: 'Find in PDF', onDismiss: 'closeOv', w: 380, body: `<div style="padding:0 16px 16px">${S.searchBar({ query: 'mean free path', trailing: [{ icon: 'close', label: 'Clear' }] })}<p class="m-labelM m-v" style="margin:14px 4px 6px">3 results · text layer</p>
${[['p12', 'Page 12', 'The <b>mean free path</b> is about 68 nm at room temperature'], ['p13', 'Page 13', 'so the <b>mean free path</b> grows as the pressure falls'], ['p14', 'Page 14', 'compare the <b>mean free path</b> with the box size']].map(([p, t, x]) => `<button class="rp-res" onClick="{{ findGo.${p} }}"><small>${t}</small><span class="no-tr">${x}</span></button>`).join('')}</div>` });
  const insp = R.sheet(dev, { title: 'Pen, page and info', onDismiss: 'closeOv', w: 380, body: `<div style="padding:0 16px 16px">${S.tabs([{ label: 'Pen', on: 'inC.pen', onClick: 'inT.pen' }, { label: 'Page', on: 'inC.page', onClick: 'inT.page' }, { label: 'Info', on: 'inC.info', onClick: 'inT.info' }])}
${when('in.pen', `${S.list([{ title: 'Width', value: '0.5 mm' }, { title: 'Opacity', value: '100%' }, { title: 'Pressure', value: 'Natural' }, { title: 'Stylus button', sub: 'S Pen, USI and BOOX pens', value: 'Hold to erase' }, { title: 'Palm rejection', sub: 'Decided in the core for every platform', value: 'On' }])}`, true)}
${when('in.page', `${S.list([{ title: 'Write like a notebook', sub: 'Your pages sit between the PDF pages', toggle: 'writeCls', onToggle: 'modeFlip' }, { title: 'Template for your pages', value: '{{ tplName }}', chevron: true, onClick: 'tplNext' }, { title: 'Extra margin', sub: 'Room for notes beside the page', toggle: 'marginOn', onToggle: 'marginFlip' }])}`)}
${when('in.info', `${S.list([{ title: 'Pages', value: '38, plus {{ addedN }} of yours' }, { title: 'Size', value: '4.2 MB' }, { title: 'Text layer', value: 'Yes' }, { title: 'Saved in', sub: 'Ch. 3 — Kinetic theory.pdf.ink/' }])}`)}</div>` });
  const gotoD = R.modal({ title: 'Go to page', onDismiss: 'closeOv', body: `<label class="rp-field"><span>Page number</span><input inputmode="numeric" value="{{ gotoV }}" onInput="{{ gotoIn }}" aria-label="Page number"></label><p class="m-bodyS m-v" style="margin:8px 0 0">Page labels from the file: xii, 1 to 38.</p>`, actions: [{ label: 'Cancel', onClick: 'closeOv' }, { label: 'Go', onClick: 'gotoDo' }] });
  const labels = R.sheet(dev, { title: 'Page labels', onDismiss: 'closeOv', body: `<div style="padding:0 16px 16px">${S.list([{ title: 'Use the labels from the file', sub: 'Roman numerals for the front matter', toggle: 'labelsOn', onToggle: 'labelsFlip' }, { title: 'Pages i to xii', value: 'i, ii, iii' }, { title: 'Pages 13 to 50', value: '1, 2, 3' }])}</div>` });
  const form = R.sheet(dev, { title: 'Fill in form', onDismiss: 'closeOv', body: `<div style="padding:0 16px 16px"><p class="m-bodyM m-v" style="margin:0 0 12px">Problem set 6 has 4 fields and 2 checkboxes. {{ formN }} of 6 filled.</p>${S.list([{ title: 'Name', value: 'Sam Rivera' }, { title: 'Student number', value: '{{ formNum }}', onClick: 'formFill' }, { title: 'Show working', toggle: 'formChk', onToggle: 'formFlip' }])}<p class="m-bodyS m-v">Saved with your annotations. Export as PDF to send the filled form.</p></div>` });
  const info = R.sheet(dev, { title: 'Document info', onDismiss: 'closeOv', body: `<div style="padding:0 16px 16px">${S.list([{ title: 'Title', value: 'Kinetic theory' }, { title: 'Pages', value: '38' }, { title: 'Size', value: '4.2 MB' }, { title: 'Copying text', value: 'Allowed' }, { title: 'Highlights', value: '3' }, { title: 'Ink pages', value: '2' }])}</div>` });
  const ocr = when('ocrOn', `<div class="rp-ocr m-a-rise" role="status"><div class="m-titleS">Recognizing text on 38 pages</div><div class="m-bodyS m-v">{{ ocrN }} of 38 · on this device</div>${S.wavy(0.5, 300, { id: 'ocr', label: 'Recognizing text' })}</div>`);
  const ctx = R.ctxMenu([{ label: 'Copy', icon: 'content_copy', key: 'Ctrl+C', onClick: 'copySel' }, { label: 'Highlight', icon: 'ink_highlighter', onClick: 'hlSel' }, { label: 'Add note', icon: 'sticky_note_2', onClick: 'noteSel' }, { gap: true }, { label: 'Bookmark this page', icon: 'bookmark', key: 'Ctrl+D', onClick: 'bmFlip' }, { label: 'Share', icon: 'share', onClick: 'openShare' }], 'inset-inline-start:42%;top:38%');
  const pagesSheet = R.sheet(dev, { title: 'Ch. 3 — Kinetic theory', onDismiss: 'closeOv', body: `<div style="padding:0 16px 16px">${sidePanel(dev)}</div>` });
  return `${when('ovIs.more', `<div class="rd-ctx-scrim" onClick="{{ closeOv }}"></div>${more}`)}${when('ovIs.find', find)}${when('ovIs.insp', insp)}${when('ovIs.goto', gotoD)}${when('ovIs.labels', labels)}${when('ovIs.form', form)}${when('ovIs.info', info)}${phone ? when('ovIs.pages', pagesSheet) : ''}${ocr}${ctx}`;
}

const CSS = A.CSS + `
/* A quote in the language of the document inside a panel in another one (a Latin passage in an Arabic panel): its own
   direction, isolated from the label above, start-aligned in that direction, lines of even length. */
.nq{unicode-bidi:isolate;text-align:start;text-wrap:balance;overflow-wrap:anywhere}
.rp-bar{position:absolute;inset-inline:0;top:32px;z-index:22;background:var(--m-s)}
.rp-stage{position:absolute;inset:96px 0 0 0;background:color-mix(in srgb,var(--m-s2) 90%,#000 10%);overflow:hidden}
.rd[data-dev=tablet] .rp-stage.sbon{inset-inline-start:332px}
/* tablet motion: the pane slides in from its start edge with the standard token (mirrored in RTL); remove animations: fade */
.an .rp-sb{animation:rp-sbin 350ms cubic-bezier(.05,.7,.1,1) backwards}
@keyframes rp-sbin{from{transform:translateX(-100%)}}
.lm[dir=rtl] .rp-sb{animation-name:rp-sbinr}
@keyframes rp-sbinr{from{transform:translateX(100%)}}
.an[data-motion=reduced] .rp-sb{animation:m-fade 150ms linear backwards}
.an[data-eink=on] .rp-sb{animation:none}
.an .rd[data-dev=tablet] .rp-stage{transition:inset 350ms cubic-bezier(.2,0,0,1)}
.an[data-motion=reduced] .rd .rp-stage,.an[data-eink=on] .rd .rp-stage{transition:none}
.rp-wrap{position:absolute;left:50%;top:20px;transform-origin:top center}
.rd[data-dev=phone] .rp-wrap{top:14px}
.rp-sb{position:absolute;inset-inline-start:0;top:96px;bottom:0;width:332px;z-index:21;background:var(--m-s1);border-inline-end:1px solid var(--m-olv);display:flex;flex-direction:column}
.rp-sb.modal{z-index:41;width:340px;top:0;padding-top:32px;border-radius:0 28px 28px 0}
.rp-sb-in{display:flex;flex-direction:column;min-height:0;flex:1}
.rp-sb-body{flex:1;overflow:auto;padding:12px 16px 24px}
.rp-toc{display:flex;align-items:center;gap:8px;width:100%;border:0;background:none;min-height:44px;padding:0 12px;border-radius:22px;color:var(--m-on);font:inherit;font-size:14.5px;text-align:start;cursor:pointer}
.rp-toc:hover{background:color-mix(in srgb,var(--m-on) 6%,transparent)}.rp-toc small{margin-inline-start:auto;color:var(--m-onv);font-size:12.5px}
.rp-toc.l1,.rp-toc.lo2{padding-inline-start:28px}.rp-toc.l0{font-weight:600}.rp-toc.lo2{color:var(--m-p)}
.rp-foot{margin:8px 4px 0}
.rp-thumbs{display:grid;grid-template-columns:1fr 1fr;gap:14px 12px}
.rp-th{border:0;background:none;padding:0;display:flex;flex-direction:column;align-items:center;gap:6px;cursor:pointer;color:var(--m-onv);font:inherit;font-size:12px}
.rp-th .tp{width:112px;height:145px;border-radius:6px;background:var(--pdf-page,#fff);box-shadow:0 1px 3px rgba(0,0,0,.18);position:relative;overflow:hidden}
.rp-th.on .tp{box-shadow:0 0 0 3px var(--m-p)}.rp-th .bm{position:absolute;inset-inline-end:6px;top:0;color:var(--m-err)}
.rp-ftb{position:absolute;bottom:24px;left:50%;transform:translateX(-50%);z-index:22;display:flex;align-items:center;gap:2px;padding:6px 10px;border-radius:32px;background:var(--m-s3);box-shadow:0 6px 18px rgba(10,14,30,.18);white-space:nowrap}
.rd[data-dev=phone] .rp-ftb{bottom:30px;padding:4px 6px}
.rp-pgchip{min-width:62px;text-align:center;font-weight:500;font-size:14px;font-variant-numeric:tabular-nums}
.rp-sep{width:1px;height:24px;background:var(--m-olv);margin:0 6px}
.rp-mode .m-btn{min-width:64px}
.rp-done{position:absolute;inset-inline-end:16px;top:104px;z-index:23;display:flex;gap:8px;align-items:center}
.rp-sel{position:absolute;left:50%;transform:translateX(-50%);top:46%;z-index:24;display:flex;align-items:center;gap:0;padding:4px;border-radius:12px;background:var(--m-s3);box-shadow:0 4px 14px rgba(0,0,0,.2);white-space:nowrap}
.rp-sel button:not(.m-ib){border:0;background:none;color:var(--m-on);font:inherit;font-size:14px;font-weight:500;min-height:40px;padding:0 12px;border-radius:8px;display:flex;align-items:center;gap:6px;cursor:pointer}
.rp-sel button.ai{color:var(--m-tt)}
.rp-field{display:flex;flex-direction:column;align-items:stretch;gap:2px;border:1px solid var(--m-ol);border-radius:8px;padding:6px 14px 8px;min-width:260px;text-align:start}
.rp-field span{font-size:12px;color:var(--m-p)}.rp-field input{border:0;outline:0;background:none;color:var(--m-on);font:inherit;font-size:16px}
.rp-res{display:flex;flex-direction:column;gap:2px;width:100%;border:0;background:none;text-align:start;padding:10px 12px;border-radius:16px;color:var(--m-on);cursor:pointer;font:inherit;font-size:14px}
.rp-res:hover{background:color-mix(in srgb,var(--m-on) 6%,transparent)}.rp-res small{color:var(--m-onv);font-size:12px}.rp-res b{background:rgba(255,214,51,.55);font-weight:600}
.rp-ocr{position:absolute;inset-inline-end:16px;top:104px;z-index:30;padding:14px 18px;border-radius:20px;background:var(--m-s3);box-shadow:0 6px 18px rgba(10,14,30,.18);display:flex;flex-direction:column;gap:6px}
.rd[data-dev=phone] .rp-ocr{inset-inline:16px}
.lm[data-eink=on] .rp-stage{background:#fff}.lm[data-eink=on] .rp-ftb,.lm[data-eink=on] .rp-sel,.lm[data-eink=on] .rp-ocr{box-shadow:none;border:2px solid #000}
`;

class PdfAndroid {
  get OVS() { return ['more', 'find', 'insp', 'goto', 'labels', 'form', 'info', 'pages']; }
  get BACK_TO() { return 'Library'; }
  vals(b) {
    const s = this.state; const pg = s.pg || 'p12'; const ids = ['p12', 'p13', 'p14']; const i = ids.indexOf(pg);
    const st = this.rdState; const stId = st === 'Opening' ? 'opening' : st === 'Locked PDF' ? 'locked' : st === 'Cannot open' ? 'broken' : st === 'Not downloaded' ? 'offline' : '';
    const go = (p) => () => this.setState({ pg: p, ov: null, sel: null });
    const goP = {}, thC = {}, findGo = {}; ids.forEach((p) => { goP[p] = go(p); thC[p] = p === pg ? 'on' : ''; findGo[p] = go(p); });
    const sb = s.sbt || 'pages'; const inT = s.inT || 'pen'; const mode = s.mode || 'read'; const pf = s.pf || 'all';
    const bm = Object.assign({ p12: true }, s.bm || {});
    const sel = s.sel || null; const marks = s.marks || {};
    const selCls = {}, selPick = {}; ['mfp', 'rms', 'equi', 'rev'].forEach((k) => { selCls[k] = (sel === k ? 'on ' : '') + (marks[k] ? 'hl-' + marks[k] : ''); selPick[k] = () => this.setState({ sel: sel === k ? null : k, ov: null }); });
    const ocrN = s.ocrN || 0;
    const o = Object.assign(this.rdVals(), this.trayVals ? { pt: this.trayVals('pdf', { top: 104, bottom: 28, key: 'ch3' }) } : {}, {
      pg: { p12: pg === 'p12', p13: pg === 'p13', p14: pg === 'p14' }, pgN: pg.slice(1), pgLabel: pg.slice(1), goP, thC, findGo,
      prevP: () => i > 0 && this.setState({ pg: ids[i - 1], sel: null }), nextP: () => i < ids.length - 1 && this.setState({ pg: ids[i + 1], sel: null }),
      sbOn: s.sbOn !== false, sbOnCls: s.sbOn !== false ? 'on' : '', sbStage: s.sbOn !== false ? 'sbon' : '', sbFlip: () => this.setState({ sbOn: s.sbOn === false }),
      sb: this.is(['toc', 'pages', 'notes'], sb), sbC: this.cls(['toc', 'pages', 'notes'], sb), sbT: { toc: this.on({ sbt: 'toc' }), pages: this.on({ sbt: 'pages' }), notes: this.on({ sbt: 'notes' }) },
      pfC: this.cls(['all', 'ann', 'bm'], pf), pf: { all: this.on({ pf: 'all' }), ann: this.on({ pf: 'ann' }), bm: this.on({ pf: 'bm' }) },
      bm, bmCls: bm[pg] ? 'on' : '', bmFlip: () => { this.setState({ bm: Object.assign({}, bm, { [pg]: !bm[pg] }), ctx: false }); this.toastShow(bm[pg] ? 'Bookmark removed' : 'Page ' + pg.slice(1) + ' bookmarked'); },
      mdC: this.cls(['read', 'write'], mode), isWrite: mode === 'write', writeCls: mode === 'write' ? 'on' : '', modeLabel: mode === 'write' ? 'Read only' : 'Write like a notebook',
      setRead: () => this.setState({ mode: 'read' }), setWrite: () => { this.setState({ mode: 'write' }); this.toastShow('Write mode: your pages sit between the PDF pages'); },
      modeFlip: () => this.setState({ mode: mode === 'write' ? 'read' : 'write', ov: null }),
      annot: !!s.annot, notAnnot: !s.annot, annotOn: () => this.setState({ annot: true, sel: null }), annotOff: () => this.setState({ annot: false, trayMini: false }),
      selOn: !!sel, selCls, selPick,
      copySel: this.toastH('Copied'), hlSel: () => { if (sel) this.setState({ marks: Object.assign({}, marks, { [sel]: 'y' }), sel: null, ctx: false }); this.toastShow('Highlighted'); },
      noteSel: this.toastH('Note added to page ' + pg.slice(1), { sel: null }), cardSel: this.toastH('Card added to Physics 201', { sel: null }), lookSel: this.toastH('Look up: mean free path', { sel: null }),
      askSel: this.toastH('Ask AI opens with the selection', { sel: null }), selMore: this.toastH('Translate, Search the web, Share', { sel: null }),
      openMore: this.open('more'), openFind: this.open('find'), openInsp: this.open('insp'), openGoto: this.open('goto'), openLabels: this.open('labels'), openForm: this.open('form'), openInfo: this.open('info'), openPages: this.open('pages'),
      inT: { pen: this.on({ inT: 'pen' }), page: this.on({ inT: 'page' }), info: this.on({ inT: 'info' }) }, inC: this.cls(['pen', 'page', 'info'], inT), in: this.is(['pen', 'page', 'info'], inT),
      tplName: ['Lined', 'Dotted', 'Grid', 'Blank'][s.tpl || 0], tplNext: () => this.setState({ tpl: ((s.tpl || 0) + 1) % 4 }),
      marginOn: s.margin ? 'on' : '', marginCls: s.margin ? ' margin' : '', marginFlip: () => this.setState({ margin: !s.margin }),
      addedN: String(s.added || 0), insertAfter: () => { this.setState({ added: (s.added || 0) + 1, ov: null }); this.toastShow('Your page added after page ' + pg.slice(1)); },
      gotoV: s.gotoV || '14', gotoIn: (e) => this.setState({ gotoV: e.target.value }), gotoDo: () => { const n = parseInt(s.gotoV || '14', 10); this.setState({ pg: n <= 12 ? 'p12' : n === 13 ? 'p13' : 'p14', ov: null }); },
      labelsOn: s.labels === false ? '' : 'on', labelsFlip: () => this.setState({ labels: s.labels === false }),
      formN: String(2 + (s.formNum ? 1 : 0) + (s.formChk ? 1 : 0)), formNum: s.formNum ? '4471023' : 'Tap to fill', formFill: () => this.setState({ formNum: true }), formChk: s.formChk ? 'on' : '', formFlip: () => this.setState({ formChk: !s.formChk }),
      ocrOn: ocrN > 0 && ocrN < 38, ocrN: String(ocrN), ocrW: 'width:300px',
      ocrRun: () => { this.setState({ ov: null, ocrN: 1 }); clearInterval(this._ocr); this._ocr = setInterval(() => { const n = (this.state.ocrN || 0) + 5; if (n >= 38) { clearInterval(this._ocr); this.setState({ ocrN: 38 }); this.toastShow('Text recognized. The PDF is now searchable.'); } else this.setState({ ocrN: n }); }, 350); },
      exportPdf: () => this.setState({ ov: null, pick: 'create' }), exportMd: () => this.setState({ ov: null, pick: 'create' }), pickPdf: () => this.setState({ ov: null, pick: 'open', st: null }),
      pickDone: () => { const k = this.state.pick; this.setState({ pick: null, st: k === 'open' ? 'Reading' : this.state.st }); this.toastShow(k === 'open' ? 'Opened “Ch. 4 — Entropy.pdf”. Your notes are saved next to it.' : 'Saved to Files › Inkstead'); },
      listen: this.toastH('Listening from page ' + pg.slice(1) + ' · AI voice'), makeCards: this.toastH('5 cards drafted from page ' + pg.slice(1) + ' · AI'),
      fingerOn: s.finger ? 'on' : '', fingerFlip: () => this.setState({ finger: !s.finger, ov: null }),
      ownAdd: this.toastH('Heading added to your outline on page ' + pg.slice(1)),
      st: { opening: stId === 'opening', locked: stId === 'locked', broken: stId === 'broken', offline: stId === 'offline' }, stClear: () => this.setState({ st: 'Reading' }),
      pw: s.pw || '', pwIn: (e) => this.setState({ pw: e.target.value }), unlock: () => { if ((this.state.pw || '').length >= 4) { this.setState({ st: 'Reading', pw: '' }); this.toastShow('Unlocked'); } else this.toastShow('Enter at least four characters'); },
    });
    return o;
  }
}

const KEYS = [['Reading', [['Next page', 'Page Down'], ['Previous page', 'Page Up'], ['Go to page', 'Ctrl+G'], ['Find in PDF', 'Ctrl+F'], ['Bookmark this page', 'Ctrl+D']]],
  ['Annotate', [['Annotate', 'Ctrl+Shift+A'], ['Undo', 'Ctrl+Z'], ['Redo', 'Ctrl+Shift+Z'], ['Copy', 'Ctrl+C']]], ['File', [['Open another PDF', 'Ctrl+O'], ['Export as PDF', 'Ctrl+E'], ['Keyboard shortcuts', 'Ctrl+/']]]];

const STATES = ['Reading', 'Opening', 'Locked PDF', 'Cannot open', 'Not downloaded'];
for (const dev of ['phone', 'tablet', 'tabletP']) {
  R.board({ dev, area: 'PDF', body: body(dev), overlays: overlays(dev), logic: R.classSrc(PdfAndroid) + '\n  componentWillUnmount() { clearInterval(this._ocr); }', state: { pg: 'p12', sbOn: dev === 'tablet', annot: false, dock: 'bottom', margin: dev === 'tablet' },
    states: STATES, extraCss: CSS, ink: true, tray: true, back: 'Library', keys: KEYS,
    picker: { kind: 'pdf', filter: 'PDF files' }, pickerCreate: { kind: 'pdf', filter: 'Save as PDF', fileName: 'Ch. 3 — Kinetic theory (annotated).pdf' },
    share: { title: 'Ch. 3 — Kinetic theory.pdf', sub: 'PDF with your annotations · 4.4 MB', icon: 'picture_as_pdf' } });
}

R.cover('PDF', [
  { capability: 'PDF annotation uses the notebook tray, pen card and inspector', core: 'ink, pdf', board: 'PDF', state: 'Annotate', how: 'Floating toolbar › Annotate (stylus) › pen tray; More › Pen, page and info' },
  { capability: 'PDF Read or Write like a notebook', core: 'pdf, ink', board: 'PDF', state: 'Reading', how: 'Read / Write connected button group in the floating toolbar' },
  { capability: 'Write mode: pages bound to PDF pages, your pages between them, page templates', core: 'pdf, paper', board: 'PDF', state: 'Write', how: 'Write; More › Insert page after; Pen, page and info › Page › Template' },
  { capability: 'Write mode keeps the PDF text selectable and searchable', core: 'pdf', board: 'PDF', state: 'Write', how: 'Tap the highlighted sentence in Write mode; Find in PDF' },
  { capability: 'PDF inspector Pen / Page / Info', core: 'pdf, ink', board: 'PDF', state: 'Reading', how: 'More › Pen, page and info (side sheet on tablet, bottom sheet on phone)' },
  { capability: 'PDF your outline: add a heading on this page, edit title and level, remove', core: 'pdf (own_outline)', board: 'PDF', state: 'Reading', how: 'Contents tab › Add a heading on this page (blue entries)' },
  { capability: 'PDF page labels from the file', core: 'pdf (page_labels)', board: 'PDF', state: 'Reading', how: 'More › Page labels' },
  { capability: 'PDF form fill: text fields and checkboxes, filled count', core: 'pdf (form_fields)', board: 'PDF', state: 'Reading', how: 'More › Fill in form' },
  { capability: 'Text selection: highlight, note, flashcard, look up, Ask AI', core: 'pdf', board: 'PDF', state: 'Reading', how: 'Tap the highlighted sentence › Android text selection toolbar; right-click on tablet' },
  { capability: 'Contents, page thumbnails (all, annotated, bookmarked), notes list, export annotations as Markdown', core: 'pdf', board: 'PDF', state: 'Reading', how: 'Tablet side panel tabs; phone floating toolbar › Pages' },
  { capability: 'Recognize text (OCR) with progress', core: 'recognize', board: 'PDF', state: 'Reading', how: 'More › Recognize text… (wavy progress card)' },
  { capability: 'Open a PDF from the system picker (ACTION_OPEN_DOCUMENT)', core: 'library (import)', board: 'PDF', state: 'Cannot open / Not downloaded', how: 'More › Open another PDF…; state actions' },
  { capability: 'Export as PDF through the system picker (ACTION_CREATE_DOCUMENT)', core: 'document (export)', board: 'PDF', state: 'Reading', how: 'More › Export as PDF…' },
  { capability: 'Share with the Android share sheet', core: 'exchange', board: 'PDF', state: 'Reading', how: 'Top bar › Share (tablet); right-click › Share' },
  { capability: 'Password-protected PDF, damaged PDF, opening progress, not downloaded yet', core: 'pdf', board: 'PDF', state: 'Locked PDF / Cannot open / Opening / Not downloaded', how: 'screen prop' },
]);
