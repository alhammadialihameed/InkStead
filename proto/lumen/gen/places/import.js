// Import: "Bring your notes along" with source cards, a source page per app (OneNote with Microsoft
// sign-in or a file, Inkstead .zip with the encryption password), options (keep folders, keep ink,
// recordings), progress with "Continue in background", the "already here" duplicate prompt and the
// result summary with every problem kind.
'use strict';
const L = require('./lib');
const { S, icon, btn } = L;
const PDF = require('./pdfchoice');

const SRC = [
  ['apple', 'Apple Notes', 'note', '#E3AE2A', 'Notes, folders, checklists, drawings', 'Share notes from Apple Notes to Inkstead, or choose the folder you exported on a Mac.'],
  ['onenote', 'OneNote', 'notebook', '#8E4EC6', 'Sign in with Microsoft or pick a file', 'Sign in to bring whole notebooks, or choose a .onepkg file.'],
  ['goodnotes', 'GoodNotes and Notability', 'pencilTip', '#1F5EFF', 'Notebooks with handwriting', 'Choose .goodnotes or .note files. Handwriting comes in as editable ink where the file keeps strokes.'],
  ['pdfs', 'Noteful, StarNote and other PDFs', 'pdf', '#E5484D', 'Exported PDF notebooks', 'Choose the PDFs you exported. Pages stay as they are; you can write on them.'],
  ['obsidian', 'Obsidian or a Markdown folder', 'note', '#6E56CF', 'A vault or any folder of .md files', 'Choose the vault folder. Links, tags and front matter come along. Plugins are not run.'],
  ['evernote', 'Evernote', 'archive', '#30A46C', '.enex export', 'Choose one or more .enex files exported from Evernote.'],
  ['zip', 'Inkstead archive', 'archive', '#1B2547', '.zip or encrypted .zip.age', 'Choose an archive made with Export. Encrypted archives ask for their password.'],
  ['office', 'Word, PowerPoint and Excel', 'slides', '#2F6FDB', '.docx, .pptx, .xlsx', 'Each file becomes a note or a slide notebook you can write on.'],
  ['files', 'Other files', 'folder', '#8B8D98', 'Pictures, audio, ePub, text', 'Anything else goes into the library as it is.'],
];
const ISSUES = [
  ['link', 'Links that point to missing notes', 4, 'Kept as text with a mark'],
  ['puzzle', 'Obsidian plugin blocks not run', 5, 'Dataview and Templater blocks kept as code'],
  ['image', 'Handwriting kept as a picture', 2, 'The file stored pixels, not strokes'],
  ['lock', 'Password-protected PDF skipped', 1, 'Open it with its password to import'],
  ['attach', 'Attachments not found', 1, 'Paper scan.jpg in “Lab week 3”'],
  ['font', 'Fonts replaced', 2, 'Avenir Next became Inter'],
  ['note', 'Embedded files not supported', 3, 'Visio drawings kept as a picture'],
  ['encrypted', 'Encrypted Evernote text not imported', 1, 'Decrypt it in Evernote first'],
  ['pageSplit', 'Very long pages split', 1, 'Into 3 pages'],
  ['copy', 'Already here, skipped', 1, 'Lecture 14 — Thermodynamics.pdf'],
];

function build(device) {
  const A = L.area(device); const P = A.ipad; const me = P ? 'iPad' : 'iPhone';
  A.home = 'home';
  A.h('closeAll', { menu: null, sheet: null, alert: null });
  const go = (id, extra) => P ? A.x(Object.assign({ view: id, menu: null }, extra || {})) : A.x(Object.assign({ $push: id, menu: null }, extra || {}));
  const tog = (key, title, sub) => { const h = A.h('t_' + key, { $toggle: key }); return `<label class="row" for="sw-${key}"><span class="row-main"><span class="row-title">${title}</span>${sub ? `<span class="row-sub" style="white-space:normal">${sub}</span>` : ''}</span><input id="sw-${key}" type="checkbox" class="switch" checked="{{ S.${key} }}" onChange="{{ ${h} }}"></label>`; };
  const ic = (n) => ({ puzzle: 'base', attach: 'image', pageSplit: 'pages', copy: 'copy' }[n] || n);

  const cards = `<div style="display:grid;grid-template-columns:repeat(${P ? 3 : 1},1fr);gap:${P ? 12 : 8}px">${SRC.map(([k, n, i, c, sub]) => `<button class="pl-choice anim-stagger" onClick="{{ ${go('src', { src: k, picked: false, pw: 'ask' })} }}" style="${P ? 'flex-direction:column;align-items:flex-start;gap:10px;padding:16px;min-height:132px' : 'padding:12px 14px'}"><span class="pl-ic" style="background:${c};color:#fff">${icon(i, 22)}</span><span class="grow" style="min-width:0"><b style="font:600 16px Inter;display:block">${n}</b><span class="sec t-footnote">${sub}</span></span>${P ? '' : icon('chevRight', 15, { color: 'var(--label3)', sw: 2.2 })}</button>`).join('')}</div>`;
  const home = `<div class="sec t-subhead" style="margin:-10px 0 18px;max-width:600px">Pick where your notes are now. Nothing is changed there. You can import again later; notes that are already here are noticed.</div>${cards}
${L.label('Earlier imports', { pad: '26px 18px 7px' })}<div class="list">${S.listRow({ icon: 'note', iconBg: '#6E56CF', title: 'Obsidian vault “Uni”', sub: '3 Dec · 212 notes · 14 things to look at', chevron: true, onClick: go('done') })}${S.listRow({ icon: 'pdf', iconBg: '#E5484D', title: '6 PDFs from Noteful', sub: '28 Nov · all fine' })}</div>
<sc-if value="{{ S.bg }}" hint-placeholder-val="{{ false }}"><div class="pl-ban info anim-rise" style="margin-top:16px">${icon('sync', 18, { cls: 'anim-spin', color: 'var(--tint)' })}<span class="grow">Importing in the background · {{ progLine }}</span>${btn('Show', { s: true, onClick: go('run') })}</div></sc-if>`;

  // source page
  const srcHead = SRC.map(([k, n, i, c, , d]) => `<sc-if value="{{ ${A.is('src', k)} }}" hint-placeholder-val="{{ ${k === 'onenote'} }}"><div class="pl-card" style="padding:20px;display:flex;gap:16px;align-items:center"><span class="pl-ic" style="width:56px;height:56px;border-radius:16px;background:${c};color:#fff">${icon(i, 28)}</span><span class="grow"><b style="font:700 20px Inter;display:block">${n}</b><span class="sec t-subhead">${d}</span></span></div></sc-if>`).join('');
  const pick = `<sc-if value="{{ ${A.is('src', 'onenote')} }}" hint-placeholder-val="{{ true }}"><div class="list" style="margin-top:14px">${S.listRow({ icon: 'people', iconBg: '#2F6FDB', title: 'Sign in with Microsoft', sub: 'A Microsoft page opens. Inkstead only reads notebooks.', chevron: true, onClick: A.x({ sheet: 'ms' }) })}${S.listRow({ icon: 'folder', iconBg: '#8B8D98', title: 'Choose a .onepkg file', chevron: true, onClick: A.x({ picked: true }) })}</div></sc-if>
<sc-if value="{{ notOneNote }}" hint-placeholder-val="{{ false }}"><div style="margin-top:14px">${btn('Choose files…', { kind: 'filled', icon: 'folderOpen', onClick: A.h('choose', { $call: 'choose' }) })}</div></sc-if>
<sc-if value="{{ S.picked }}" hint-placeholder-val="{{ false }}"><div class="anim-rise">${L.label('Ready to import', { pad: '22px 18px 7px' })}<div class="list"><sc-for list="{{ files }}" as="f" hint-placeholder-count="3"><div class="row"><span class="row-icon" style="background:var(--fill)">${icon('note', 17, { color: 'var(--label2)' })}</span><span class="row-main"><span class="row-title">{{ f.n }}</span><span class="row-sub">{{ f.s }}</span></span></div></sc-for></div>
<sc-if value="{{ ${A.is('src', 'pdfs')} }}" hint-placeholder-val="{{ false }}">${L.label('Open these PDFs as', { pad: '22px 18px 9px' })}${PDF.cards(A)}${PDF.allRow(A)}</sc-if>${L.label('Options', { pad: '22px 18px 7px' })}<div class="list">${tog('keepFolders', 'Keep the folders', 'Otherwise everything goes into one new folder.')}${tog('keepInk', 'Keep handwriting as ink', 'Strokes stay editable. Off: pages come in as pictures.')}${tog('recordings', 'Bring recordings', 'Audio stays linked to the ink it was written with.')}${tog('tagsIn', 'Bring tags', '')}${S.listRow({ title: 'Put into', value: '{{ intoLabel }}', chevron: true, onClick: A.x({ menu: 'into' }) })}</div>
<div style="display:flex;gap:10px;margin-top:18px">${btn('Import', { kind: 'filled', l: true, onClick: A.h('start', { $call: 'start' }) })}</div></div></sc-if>`;

  // running
  const run = `<div class="pl-card" style="padding:26px;text-align:center"><span class="anim-spin" style="color:var(--tint);display:inline-flex">${icon('sync', 34)}</span><div style="font:700 21px Inter;margin-top:12px">{{ runTitle }}</div><div class="sec t-subhead" style="margin-top:4px">{{ progLine }}</div><div class="pl-bar" style="margin:18px auto 0;max-width:520px"><i style="width:{{ S.prog }}%;transition:width 500ms"></i></div>
<div class="list" style="margin:18px auto 0;max-width:520px;text-align:left;box-shadow:none;background:var(--bg2)"><sc-for list="{{ stepsList }}" as="st" hint-placeholder-count="4"><div class="row" style="min-height:42px"><span style="display:flex;color:{{ st.c }}">${icon('checkCircle', 18)}</span><span class="row-main"><span class="row-title" style="font-size:15px">{{ st.t }}</span></span><span class="sec t-footnote">{{ st.v }}</span></div></sc-for></div>
<div style="display:flex;gap:10px;justify-content:center;margin-top:18px">${btn('Continue in background', { onClick: P ? A.x({ view: 'home', bg: true }) : A.x({ view: 'home', stack: [], bg: true }) })}${btn('Stop', { kind: 'plain', onClick: A.x({ alert: 'stop' }) })}</div><div class="sec t-footnote" style="margin-top:10px">You can keep writing. A notification says when it is done.</div></div>`;

  // done
  const done = `<div class="pl-card" style="padding:22px;display:flex;gap:16px;align-items:center"><span class="pl-ic" style="width:56px;height:56px;border-radius:28px;background:var(--success);color:#fff">${icon('check', 30, { sw: 2.6 })}</span><span class="grow"><b style="font:700 21px Inter;display:block">212 notes are in your library</b><span class="sec t-subhead">41 PDFs · 6 recordings · 18 folders · 2 min 10 s</span></span></div>
<div style="display:grid;grid-template-columns:repeat(${P ? 4 : 2},1fr);gap:10px;margin-top:12px">${[['212', 'Notes'], ['41', 'PDFs'], ['1,904', 'Ink pages'], ['6', 'Recordings']].map(([v, l]) => `<div class="pl-card" style="padding:14px 16px"><div class="num" style="font:700 24px Inter">${v}</div><div class="sec t-footnote">${l}</div></div>`).join('')}</div>
${L.label('21 things to look at', { pad: '24px 18px 7px' })}<div class="list">${ISSUES.map(([i, t, n, d], k) => `<button class="row" onClick="{{ ${A.x({ iss: k })} }}"><span class="row-icon" style="background:${k < 2 ? '#E8772E' : '#8B8D98'}">${icon(ic(i), 17, { color: '#fff' })}</span><span class="row-main"><span class="row-title">${t}</span><span class="row-sub">${d}</span></span><span class="badge" style="background:var(--fill);color:var(--label2)">${n}</span><span class="row-chev">${icon('chevRight', 15, { sw: 2.2 })}</span></button>`).join('')}</div>${L.foot('Nothing was changed in the original files. This report is saved with the import.')}
<div style="display:flex;gap:10px;margin-top:16px;flex-wrap:wrap">${btn('Open the imported folder', { kind: 'filled', href: A.href('Library') })}${btn('Save report', { onClick: A.x({ $toast: 'Report saved as Import 9 Dec.md' }) })}${btn('Undo import…', { kind: 'plain', onClick: A.x({ alert: 'undo' }) })}</div>`;

  const SCR = [
    { id: 'home', title: 'Bring your notes along', first: true, grouped: true, body: home, leadingRoot: P ? undefined : [{ icon: 'back', label: 'Back', href: A.href('Settings') }] },
    { id: 'src', title: 'Import', back: 'home', short: 'Bring your notes along', grouped: true, body: srcHead + pick },
    { id: 'run', title: 'Importing', back: 'home', short: 'Bring your notes along', grouped: true, body: run },
    { id: 'done', title: 'Import finished', back: 'home', short: 'Bring your notes along', grouped: true, body: done },
  ];

  // overlays
  const sh = (k, body) => `<sc-if value="{{ ${A.is('sheet', k)} }}" hint-placeholder-val="{{ false }}">${body}</sc-if>`;
  const ms = S.sheet({ device, title: 'login.microsoftonline.com', leading: { label: 'Cancel', onClick: 'H.closeAll' }, onDismiss: 'H.closeAll', width: 540, detent: 'large', height: P ? 600 : undefined,
    body: `<sc-if value="{{ msWait }}" hint-placeholder-val="{{ true }}"><div class="pl-card" style="padding:26px;text-align:center"><span class="pl-ic" style="margin:0 auto;background:#2F6FDB;color:#fff">${icon('people', 22)}</span><div style="font:700 19px Inter;margin-top:12px">Sign in to your Microsoft account</div><div class="sec t-subhead" style="margin:6px 0 16px">This is Microsoft's own page. Inkstead never sees your password.</div><div class="input" style="text-align:left;height:48px;display:flex;align-items:center">sam.rivera@outlook.com</div><div style="margin-top:14px">${btn('Sign in and allow reading notebooks', { kind: 'filled', wide: true, onClick: A.x({ msOk: true }) })}</div></div></sc-if>
<sc-if value="{{ S.msOk }}" hint-placeholder-val="{{ false }}"><div class="anim-fade">${L.label('Choose notebooks', { pad: '4px 4px 8px' })}<div class="list">${[['Uni 2024', '86 pages'], ['Lab', '41 pages'], ['Personal', '19 pages']].map(([n, p], i) => `<label class="row" for="nb${i}"><span class="row-main"><span class="row-title">${n}</span><span class="row-sub">${p}</span></span><input id="nb${i}" type="checkbox" class="switch" ${i < 2 ? 'checked="{{ true }}"' : ''}></label>`).join('')}</div><div style="margin-top:14px">${btn('Continue', { kind: 'filled', wide: true, onClick: A.x({ sheet: null, picked: true }) })}</div><div class="list-foot">The sign-in is kept in the Keychain and removed after the import.</div></div></sc-if>` });
  const pw = S.sheet({ device, title: 'Encrypted archive', leading: { label: 'Cancel', onClick: A.x({ sheet: null, picked: false }) }, onDismiss: A.x({ sheet: null }), width: 500, detent: 'medium',
    body: `<div style="text-align:center;padding:6px 0 14px"><span class="pl-ic" style="margin:0 auto;background:#1B2547;color:#fff">${icon('encrypted', 22)}</span><div style="font:700 18px Inter;margin-top:10px">Inkstead library 2025-11.zip.age</div><div class="sec t-subhead">Type the password you chose when you exported it.</div></div>
<div class="list {{ pwShake }}"><div class="row"><input class="grow" type="password" placeholder="Password" aria-label="Archive password" onInput="{{ H.pwIn }}" style="font:400 17px Inter;height:44px"></div></div>
<sc-if value="{{ ${A.is('pw', 'bad')} }}" hint-placeholder-val="{{ false }}"><div class="pl-ban bad anim-rise" style="margin-top:10px">${icon('warning', 18, { color: 'var(--danger)' })}<span>That password does not open this archive. Nothing was imported.</span></div></sc-if>
<div style="margin-top:14px">${btn('Open archive', { kind: 'filled', wide: true, onClick: A.h('pwGo', { $call: 'pwGo' }) })}</div><div class="list-foot">Try the prototype with any password, then with “ink”.</div>` });
  const dup = `<sc-if value="{{ ${A.is('alert', 'dup')} }}" hint-placeholder-val="{{ false }}">${S.alert({ title: '“Lecture 14 — Thermodynamics.pdf” is already here', message: 'Same file, same pages. The copy in Physics 201 has your notes on it.', actions: [{ label: 'Keep both', onClick: A.h('dupBoth', { $call: 'dupGo' }) }, { label: 'Replace', onClick: A.h('dupRep', { $call: 'dupGo' }) }, { label: 'Skip this file', kind: 'filled', onClick: A.h('dupSkip', { $call: 'dupGo' }) }] })}</sc-if>`;
  const alerts = `<sc-if value="{{ ${A.is('alert', 'stop')} }}" hint-placeholder-val="{{ false }}">${S.alert({ title: 'Stop importing?', message: 'Notes already imported stay. You can import the rest later.', actions: [{ label: 'Keep going', onClick: A.x({ alert: null }) }, { label: 'Stop', kind: 'danger', onClick: A.h('stopRun', { $call: 'stopRun' }) }] })}</sc-if>
<sc-if value="{{ ${A.is('alert', 'undo')} }}" hint-placeholder-val="{{ false }}">${S.alert({ title: 'Undo this import?', message: '212 notes move to Trash. Notes you changed since then stay.', actions: [{ label: 'Cancel', onClick: A.x({ alert: null }) }, { label: 'Move to Trash', kind: 'danger', onClick: A.x({ alert: null, $toast: '212 notes moved to Trash' }) }] })}</sc-if>`;
  const issueSheet = `<sc-if value="{{ issOn }}" hint-placeholder-val="{{ false }}">${S.sheet({ device, title: '{{ issTitle }}', leading: { label: 'Done', onClick: A.x({ iss: -1 }) }, onDismiss: A.x({ iss: -1 }), width: 520, detent: 'medium', body: `<div class="sec t-subhead" style="padding:0 4px 12px">{{ issDesc }}</div><div class="list"><sc-for list="{{ issNotes }}" as="n" hint-placeholder-count="3"><div class="row"><span class="row-icon" style="background:var(--fill)">${icon('note', 17, { color: 'var(--label2)' })}</span><span class="row-main"><span class="row-title">{{ n }}</span></span><span class="row-chev">${icon('chevRight', 15, { sw: 2.2 })}</span></div></sc-for></div>` })}</sc-if>`;
  const intoMenu = `<sc-if value="{{ ${A.is('menu', 'into')} }}" hint-placeholder-val="{{ false }}"><div style="position:absolute;inset:0;z-index:91" onClick="{{ ${A.x({ menu: null })} }}"></div>${S.menu({ items: [{ head: 'Put into' }].concat([['new', 'A new folder “Imported”'], ['top', 'The top of My library'], ['thesis', 'Thesis']].map(([k, n]) => ({ label: n, check: A.is('into', k), onClick: A.x({ into: k, menu: null }) }))), style: P ? 'right:60px;bottom:140px;z-index:92' : 'right:16px;bottom:180px;z-index:92' })}</sc-if>`;
  const overlay = sh('ms', ms) + sh('pw', pw) + dup + alerts + issueSheet + intoMenu;

  const body = P ? L.ipadFrame(A, { active: 'none', grouped: true, mainStyle: 'background:var(--bg2)', top: 70, body: L.screens(A, SCR, { grouped: true }), overlay })
    : L.phoneFrame(A, { body: L.screens(A, SCR, { grouped: true }), overlay });
  const initial = { view: 'home', src: 'onenote', picked: false, keepFolders: true, keepInk: true, recordings: true, tagsIn: true, into: 'new', msOk: false, pw: 'ask', pwv: '', prog: 0, phase: 0, bg: false, iss: -1, menu: null, sheet: null, alert: null };
  const FILES = {
    apple: [['Notes export', '134 notes · 18 folders']], onenote: [['Uni 2024', '86 pages'], ['Lab', '41 pages']], goodnotes: [['Physics.goodnotes', '64 pages · ink'], ['Ideas.note', '12 pages · 2 recordings']],
    pdfs: [['Noteful export', '6 PDFs · 210 pages'], ['StarNote Lab.pdf', '18 pages']], obsidian: [['Uni', '212 notes · 18 folders · 41 PDFs']], evernote: [['Recipes.enex', '96 notes'], ['Work.enex', '40 notes']],
    zip: [['Inkstead library 2025-11.zip.age', 'Encrypted · 1.3 GB']], office: [['Seminar.pptx', '24 slides'], ['Draft.docx', '12 pages']], files: [['3 pictures, 1 ePub', '18 MB']],
  };
  return L.build('Import', A, { title: 'Import', state: Object.assign(initial, PDF.STATE), body, css: PDF.css(A),
    logic: `
  choose() { if (this.state.src === 'zip') this.setState({ sheet: 'pw', pw: 'ask' }); else this.setState({ picked: true }); }
  pwGo() { if ((this.state.pwv || '').trim().toLowerCase() === 'ink') this.setState({ sheet: null, picked: true, pw: 'ok' }); else { this.setState({ pw: 'bad' }); } }
  start() { this.setState({ view: 'run', prog: 4, phase: 0, bg: false, stack: (this.state.stack || []).concat([this.state.view]) }); this.runTo(58, 1, () => this.setState({ alert: 'dup' })); }
  runTo(to, ph, done) { clearInterval(this._iv); this._iv = setInterval(() => { const p = Math.min(to, this.state.prog + 6); this.setState({ prog: p, phase: p > 30 ? Math.max(ph, 1) : 0 }); if (p >= to) { clearInterval(this._iv); done && done(); } }, 160); }
  dupGo() { this.setState({ alert: null, phase: 2 }); this.runTo(100, 3, () => { this.setState({ phase: 3 }); setTimeout(() => { if (this.state.view === 'run') this.setState({ view: 'done' }); this.setState({ bg: false, toast: 'Import finished · 212 notes' }); clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }, 600); }); }
  stopRun() { clearInterval(this._iv); this.setState({ alert: null, view: 'home', stack: [], bg: false, toast: 'Import stopped · 88 notes kept' }); clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
  componentWillUnmount() { clearInterval(this._iv); }
  more(s, base) {
    base.H.pwIn = (e) => { this.setState({ pwv: e.target.value }); };
    const F = ${JSON.stringify(FILES)};
    const n = Math.round(212 * s.prog / 100);
    const ISS = ${JSON.stringify(ISSUES.map(([, t, c, d]) => [t, d]))};
    const NOTES = [['Week 3 · Entropy', 'Index of formulas', 'Reading notes', 'Seminar plan'], ['Dataview · Open tasks', 'Templater · Daily', 'Course overview', 'Weekly review', 'Exam plan'], ['Physics p. 12', 'Ideas p. 3'], ['Old exam 2022.pdf'], ['Lab week 3'], ['Seminar.pptx', 'Draft.docx'], ['Process map', 'Lab layout', 'Wiring'], ['Bank details'], ['Lecture 2 full transcript'], ['Lecture 14 — Thermodynamics.pdf']];
    const ph = s.phase;
    const stepsList = [['Reading files', ph >= 1 || s.prog > 20 ? 'Done' : 'Now'], ['Notes and folders', ph >= 1 ? n + ' of 212' : 'Waiting'], ['PDFs and ink pages', ph >= 2 ? (s.prog >= 100 ? '41 of 41' : Math.round(41 * s.prog / 100) + ' of 41') : 'Waiting'], ['Links and tags', ph >= 3 ? 'Done' : 'Waiting']].map(([t, v]) => ({ t, v, c: v === 'Done' || /^(212|41) of/.test(v) ? 'var(--success)' : v === 'Waiting' ? 'var(--label4)' : 'var(--tint)' }));
    return { files: (F[s.src] || []).map(([n, s2]) => ({ n, s: s2 })), notOneNote: s.src !== 'onenote',
      intoLabel: { new: 'New folder “Imported”', top: 'My library', thesis: 'Thesis' }[s.into],
      msWait: !s.msOk, pwShake: s.pw === 'bad' ? 'pl-shake' : '',
      runTitle: s.alert === 'dup' ? 'Waiting for you' : s.prog >= 100 ? 'Finishing' : 'Importing ' + (s.src === 'obsidian' ? 'your vault' : 'your notes'),
      progLine: n + ' of 212 notes · about ' + Math.max(1, Math.round((100 - s.prog) / 30)) + ' min left',
      stepsList, issOn: s.iss >= 0, issTitle: s.iss >= 0 ? ISS[s.iss][0] : '', issDesc: s.iss >= 0 ? ISS[s.iss][1] : '', issNotes: s.iss >= 0 ? NOTES[s.iss] : [] };
  }` });
}

const coverage = L.cov([
  ['Import entry “Bring your notes along” with source cards', 'import', 'Import'],
  ['Apple Notes import (share or exported folder)', 'import (apple notes)', 'Import > Apple Notes'],
  ['OneNote import with Microsoft sign-in (notebook choice) or .onepkg file', 'import (onenote)', 'Import > OneNote > Sign in sheet'],
  ['GoodNotes / Notability import with ink kept', 'import (goodnotes, notability)', 'Import > GoodNotes and Notability'],
  ['Noteful / StarNote / other PDFs', 'import (pdf)', 'Import > PDFs'],
  ['Obsidian vault / Markdown folder (links, tags, front matter; plugins not run)', 'import (markdown)', 'Import > Obsidian'],
  ['Evernote .enex', 'import (enex)', 'Import > Evernote'],
  ['Inkstead .zip / encrypted .zip.age with password prompt and wrong-password state', 'import (archive), encryption', 'Import > Inkstead archive'],
  ['Word / PowerPoint / Excel files', 'import (office)', 'Import > Word, PowerPoint and Excel'],
  ['Other files (pictures, audio, ePub, text)', 'import', 'Import > Other files'],
  ['Import options: keep folders, keep ink, recordings, tags, destination', 'import', 'Import > Options'],
  ['Progress with steps, Continue in background, stop', 'import', 'Importing'],
  ['Duplicate “already here” prompt: keep both, replace, skip', 'import (dedupe)', 'Importing > alert at 58%'],
  ['Result summary with 10 problem kinds and affected notes, save report, undo import', 'import (report)', 'Import finished'],
], 'Import');
module.exports = { build, coverage };
if (require.main === module) { build('ipad'); build('iphone'); }
