// SPDX-License-Identifier: GPL-3.0-or-later
// Import (Android): "Bring your notes along" with source cards, a source page per app, files chosen through the
// Android file picker (ACTION_OPEN_DOCUMENT, several at once; no Google Drive API, Drive works as a picker root),
// options, progress that continues in the background with a progress notification, "already here" duplicates,
// the PDF read-or-write choice, and the result with every problem kind.
'use strict';
const L = require('./lib');
const { SC, S, ms } = L;

const SRC = [['onenote', 'OneNote', '.one files or a OneNote export', '#7719AA', 'menu_book'], ['goodnotes', 'GoodNotes', '.goodnotes or PDF export', '#2F6FDB', 'edit_note'], ['samsung', 'Samsung Notes', '.sdocx export from Samsung Notes', '#E8772E', 'stylus'], ['obsidian', 'Obsidian or Markdown', 'A folder of .md files', '#6A4BD8', 'folder'], ['pdfs', 'PDFs', 'Lecture slides, papers, books', '#E5484D', 'picture_as_pdf'], ['zip', 'Inkstead archive', '.zip from another Inkstead', '#12A594', 'folder_zip']];

function build(dev) {
  const A = SC.area(dev, 'Import'); A.home = 'home';
  const go = (id) => SC.go(A, id);
  const home = `<p class="m-bodyL m-v" style="margin:0 0 16px">Pick where your notes are now. Inkstead copies them; the originals stay where they are.</p>
<div class="im-grid">${SRC.map(([id, n, s, c, ic]) => `<button class="m-card im-src" onClick="{{ ${id === 'pdfs' ? A.x({ sheet: 'pick' }) : go(id === 'samsung' ? 'samsung' : 'samsung')} }}"><span class="sc-cic" style="background:${c}">${ms(ic, 24, { c: '#fff' })}</span><b class="m-titleM">${n}</b><span class="m-bodyS m-v">${s}</span></button>`).join('')}</div>
${SC.sec('Earlier imports')}${S.list([{ icon: 'folder', iconBg: '#6A4BD8', iconC: '#fff', title: 'Obsidian vault “Uni”', sub: '3 Dec · 212 notes · 14 things to look at', chevron: true, onClick: A.x({ view: 'result' }) }, { icon: 'picture_as_pdf', iconBg: '#E5484D', iconC: '#fff', title: '6 PDFs from Noteful', sub: '28 Nov · all fine' }])}`;
  const src = `<div class="m-card" style="padding:14px 16px;margin-bottom:12px"><b class="m-titleS">In Samsung Notes</b><ol class="m-bodyM" style="margin:6px 0 0;padding-inline-start:20px"><li>Open a note, tap ⋮ › Save as file › Samsung Notes file.</li><li>Save to Downloads, then pick the files here.</li></ol></div>
${S.btn('Choose files', { icon: 'upload_file', onClick: A.x({ sheet: 'pick' }) })}
${SC.sec('Options')}${S.list([{ title: 'Keep folders', toggle: true }, { title: 'Keep ink as ink (not images)', toggle: true }, { title: 'Bring recordings', toggle: true }, { title: 'Put into', value: 'Imported › Samsung Notes', chevron: true }])}`;
  const prog = `<div class="im-prog">${S.wavyRing(0.58, 96)}<b class="m-titleL" data-roll="swap">{{ imText }}</b><span class="m-bodyM m-v">Physics notes.sdocx · converting ink</span>${S.wavy(0.58, A.phone ? 300 : 420, { id: 'im', label: 'Importing' })}
<div class="sc-chips" style="justify-content:center">${S.btn('Continue in background', { kind: 'tonal', onClick: A.x({ view: 'home', notif: true, $toast: 'Import continues. Follow it in the notification.' }) })}${S.btn('Stop', { kind: 'text', onClick: A.x({ view: 'home', $toast: 'Stopped. 14 items kept.' }) })}</div></div>`;
  const result = `<div class="m-card im-res mo-reveal">${ms('check_circle', 32, { c: 'var(--m-ok)', f: 1 })}<span class="sc-grow"><b class="m-titleL" style="display:block">22 of 24 imported</b><span class="m-bodyM m-v">In Imported › Samsung Notes</span></span></div>
${SC.sec('2 need a look')}${S.list([{ icon: 'content_copy', title: 'Lecture 3.sdocx', sub: 'Already here (same content). Skipped.' }, { icon: 'lock', title: 'Diary.sdocx', sub: 'Locked in Samsung Notes. Unlock it there and export again.' }, { icon: 'image', title: 'Sketch 4', sub: 'Ink imported as an image: the pen type is unknown' }, { icon: 'audio_file', title: 'Lecture 7 audio', sub: 'Format not supported (.3ga). Kept as an attachment.' }])}
<div class="sc-chips" style="margin-top:14px">${S.btn('Open imported notes', { onClick: A.toast('Opens Imported › Samsung Notes') })}${S.btn('Import more', { kind: 'tonal', onClick: A.x({ view: 'home' }) })}</div>`;
  const screens = SC.screens(A, [{ id: 'home', first: true, lead: S.ib('arrow_back', 'Back', { onClick: A.toast('Opens Settings') }), title: 'Bring your notes along', body: home }, { id: 'samsung', back: 'home', title: 'Samsung Notes', body: src }, { id: 'prog', back: 'home', title: 'Importing', body: prog }, { id: 'result', back: 'home', title: 'Import finished', body: result }]);
  const content = SC.stateSwitch(A, { normal: `<sc-if value="{{ S.notif }}" hint-placeholder-val="{{ false }}"><div class="im-notif m-a-rise">${ms('downloading', 20)}<span class="sc-grow"><b>Inkstead · Importing 14 of 24</b>${S.linear(0.58)}</span>${S.btn('Show', { kind: 'text', onClick: A.x({ notif: false, view: 'result' }) })}</div></sc-if>${screens}`,
    loading: SC.loadingBlock('Reading 24 files'),
    error: SC.emptyBlock({ icon: 'error', tone: 'err', title: 'Archive password is wrong', body: 'Inkstead archive.zip is encrypted. Try the password again; nothing was imported yet.', actions: [{ label: 'Try again', onClick: A.x({ st: 'normal' }) }] }),
    offline: SC.banner('cloud_off', 'Offline. Files on this device import fine; cloud folders wait.', { tone: 'mute' }),
    denied: SC.emptyBlock({ icon: 'notifications_off', tone: 'mute', title: 'Long imports need a notification', body: 'Android shows a notification while Inkstead works in the background. Without it, keep the app open until the import ends.', actions: [{ label: 'Allow notifications', onClick: A.toast('Opens Android app settings › Notifications') }, { label: 'Keep the app open', onClick: A.x({ st: 'normal', view: 'prog' }) }] }) });
  const overlay = `${SC.SY.picker(A, { key: 'pick', mode: 'doc', multi: true, title: 'Select files', path: ['Downloads'], rootOn: 2, items: [['Physics notes.sdocx', '2.1 MB'], ['Lecture 3.sdocx', '840 KB'], ['Diary.sdocx', '120 KB'], ['Lab manual v3.pdf', '8.4 MB']].map(([n, s], i) => ({ name: n, sub: s + ' · Mon', icon: /pdf$/.test(n) ? 'picture_as_pdf' : 'draft', on: A.on('pk' + i, true), pick: A.h('pk' + i, { $toggle: 'pk' + i }) })), useLabel: 'Select', onUse: A.x({ sheet: null, dlg: 'pdf' }) })}
${SC.dialog(A, { key: 'pdf', title: 'Open these PDFs as', body: `<div style="display:flex;flex-direction:column;gap:10px">${SC.radio('Read as PDF', 'Highlights and notes in the margin.', A.on('pdfas', 'read'), A.x({ pdfas: 'read' }), { icon: 'chrome_reader_mode' })}${SC.radio('Write on them like notebooks', 'Pages become notebook pages you can ink on.', A.on('pdfas', 'write'), A.x({ pdfas: 'write' }), { icon: 'stylus' })}</div>`, actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Import', onClick: A.x({ dlg: null, view: 'prog', imN: 14, $seq: [[700, { imN: 17 }], [1400, { imN: 21 }], [2000, { imN: 24 }], [2600, { view: 'result' }]] }) }] })}`;
  const body = A.phone ? SC.frame(A, { active: 'none', overlay, raw: `<div class="sc-main" style="inset:32px 0 100px 0">${content}</div>` }) : SC.frame(A, { active: 'none', overlay, body: content });
  const logic = `areaMore(s) { const n = [0, 1, 2, 3].filter((i) => s['pk' + i]).length; return { pickCount: n + ' selected', imText: 'Importing ' + (s.imN || 14) + ' of 24' }; }`;
  const css = L.CSS + `
.im-grid{display:grid;grid-template-columns:repeat(${A.phone ? 2 : 3},minmax(0,1fr));gap:12px}
.im-src{display:flex;flex-direction:column;align-items:flex-start;gap:6px;padding:16px;text-align:start}
.im-prog{display:flex;flex-direction:column;align-items:center;gap:12px;text-align:center;padding:24px 0}
.im-res{display:flex;gap:14px;padding:16px 18px;align-items:center}
.im-notif{position:relative;display:flex;align-items:center;gap:12px;margin:${A.phone ? '0 12px 8px' : '0 0 12px'};padding:10px 8px 10px 16px;border-radius:20px;background:var(--m-s3);box-shadow:0 2px 8px rgba(0,0,0,.12);z-index:10}
.im-notif b{display:block;font-size:13px;margin-bottom:6px}`;
  return SC.build(A, { title: 'Import', body, logic, css, state: { pk0: true, pk1: true, pk2: true, pk3: true, pdfas: 'read', notif: false } });
}

const coverage = L.cov('Import', [
  ['Bring your notes along: source cards', 'import', 'Import home'],
  ['Source page with steps and options (keep folders, ink as ink, recordings)', 'import (sources), onenote', 'Import › Samsung Notes'],
  ['Pick several files through the Android file picker', 'import (SAF)', 'Import › Choose files → picker with checkboxes'],
  ['Choose how imported PDFs open', 'pdf (companion notebook)', 'Import › Open these PDFs as dialog'],
  ['Progress, continue in background with a progress notification, stop', 'import (jobs)', 'Import › Importing → notification'],
  ['Result with already-here duplicates and every problem kind', 'import (report)', 'Import › Import finished'],
  ['Wrong archive password', 'import (archive)', 'Import › state Error', 'error'],
  ['Notifications off for long imports', 'platform (foreground work)', 'Import › state No permission', 'denied'],
]);
module.exports = { build, coverage, portrait: false };
