// Search (iPad + iPhone): live field, source tabs (all, typed, handwriting, PDF, scans, spoken), filter
// chips with menus (kind, folder, tag, date), operator tokens and a help sheet, results with handwriting
// hit crops and highlighted text, recent and saved searches, save as smart folder, no-results state,
// not-searchable-yet pages, locked notes notice, search all libraries, quick switcher, system search hint.
'use strict';
const L = require('./lib');
const { S, Th, K, C, icon, btn, chip, sec, card } = L;

const SOURCES = [['all', 'All', 5], ['typed', 'Typed', 2], ['hand', 'Handwriting', 1], ['pdf', 'PDFs', 1], ['scan', 'Scans', 0], ['spoken', 'Spoken', 1]];
const RESULTS = [
  { id: 'r1', doc: 'lec14', src: 'hand', where: 'Page 3 · handwriting', hand: 'Carnot: η = 1 − Tc / Th', note: 'Matched a likely reading', area: 'Notebook' },
  { id: 'r2', doc: 'ch3', src: 'pdf', where: 'Page 14 · your highlight', text: '…no engine operating between two reservoirs can be more efficient than a <mark class="pl-hit">Carnot</mark> engine…', area: 'PDF' },
  { id: 'r3', doc: 'thesisOutline', src: 'typed', where: '## Background', text: '<mark class="pl-hit">Carnot</mark> bound, finite time. Why the bound only holds on average for one bead.', area: 'Markdown' },
  { id: 'r4', doc: 'labmeeting', src: 'spoken', where: '12:04 · Dr. Okafor said', text: '…so the <mark class="pl-hit">Carnot</mark> limit only holds on average for one bead…', area: 'Voice' },
  { id: 'r5', doc: 'slides', src: 'typed', where: 'Title · Slide 1', text: 'Finite-time <mark class="pl-hit">Carnot</mark> engines', area: 'Slides' },
];
const OPS = [['"exact phrase"', 'Words in this order'], ['carnot OR entropy', 'Either word'], ['-draft', 'Leave out a word'], ['therm*', 'Words that start with'], ['tag:physics', 'Has a tag (and its children)'], ['folder:Thesis', 'Inside a folder (also path:)'], ['kind:notebook', 'note, notebook, file, md, ink'], ['title:lecture', 'Only in titles']];

function build(device) {
  const A = L.area(device); const P = A.ipad;
  A.home = 'search';
  A.h('closeAll', { menu: null, sheet: null });
  const field = `<div class="search pl-sfield" style="height:${P ? 52 : 46}px;padding:0 8px 0 16px">${icon('search', 20, { sw: 1.9 })}<input placeholder="Search, also handwriting" value="{{ S.q }}" onInput="{{ H.typed }}" aria-label="Search">
<sc-if value="{{ hasQ }}" hint-placeholder-val="{{ true }}"><button class="gbtn" style="width:36px;height:36px" onClick="{{ ${A.h('clearQ', { q: '' })} }}" aria-label="Clear search">${icon('closeCircle', 19)}</button></sc-if><button class="gbtn" style="width:36px;height:36px" onClick="{{ ${A.h('dictate', { q: 'carnot', $toast: 'Dictation: “carnot”' })} }}" aria-label="Search by voice">${icon('mic', 19)}</button></div>`;
  A.h('typed', { $call: 'noop' });
  const tokens = `<sc-if value="{{ S.opTag }}" hint-placeholder-val="{{ false }}"><span class="pl-tok anim-pop">tag:physics<button aria-label="Remove tag filter" onClick="{{ ${A.h('rmTag', { opTag: false })} }}" style="display:flex">${icon('close', 13, { sw: 2.4 })}</button></span></sc-if>
<sc-if value="{{ S.opKind }}" hint-placeholder-val="{{ false }}"><span class="pl-tok anim-pop">kind:notebook<button aria-label="Remove kind filter" onClick="{{ ${A.h('rmKind', { opKind: false })} }}" style="display:flex">${icon('close', 13, { sw: 2.4 })}</button></span></sc-if>`;
  const filters = `<div class="pl-chips pl-scroll" style="flex-wrap:nowrap;overflow-x:auto;${P ? '' : 'margin:0 -16px;padding:0 16px'}">${tokens}
${chip('All folders', { s: true, chev: true, onClick: A.h('mFolder', { menu: 'folder' }) })}${chip('All tags', { s: true, chev: true, onClick: A.h('mTag', { menu: 'tag' }) })}${chip('{{ dateChip }}', { s: true, chev: true, on: 'dateOn', onClick: A.h('mDate', { menu: 'date' }) })}
${chip('Has audio', { s: true, icon: 'waveform', on: A.on('hasAudio', true), onClick: A.h('tAud', { $toggle: 'hasAudio' }) })}${chip('Titles only', { s: true, on: A.on('titles', true), onClick: A.h('tTit', { $toggle: 'titles' }) })}</div>`;
  // Type filter chips (owner round 1): All, then only the kinds in the results. Saved searches and
  // tag lists (More › Tags › Show notes) open here, so they get the same chips.
  const KCH = [['any', 'All'], ['notebook', 'Notebooks'], ['note', 'Notes'], ['pdf', 'PDFs'], ['recording', 'Recordings']];
  const typeChips = `<div class="pl-chips pl-scroll" role="toolbar" aria-label="Show only" style="flex-wrap:nowrap;overflow-x:auto;${P ? '' : 'margin:0 -16px;padding:0 16px'}">${KCH.map(([k, n]) => chip(n, { s: true, on: A.on('kind', k), onClick: A.h('kc_' + k, { kind: k, $toggle: 'kflip' }) })).join('')}</div>`;
  const srcTabs = `<div class="pl-stabs" role="tablist">${SOURCES.map(([k, n, c]) => `<button role="tab" class="{{ ${A.on('src', k)} }}" onClick="{{ ${A.x({ src: k })} }}">${n}${c ? ` <span class="num">${c}</span>` : ''}</button>`).join('')}</div>`;

  const crop = (txt) => `<span class="pl-crop page paper-lined" style="--gap:22px;--top:4px"><span class="hand ic-a" style="font-size:22px;line-height:26px;white-space:nowrap;position:absolute;left:10px;top:6px"><span class="pl-hbox">Carnot</span>: η = 1 − T<sub style="font-size:13px">c</sub> / T<sub style="font-size:13px">h</sub></span></span>`;
  const result = (r) => {
    const d = C.doc(r.doc);
    return `<a class="pl-res {{ RV.${r.id} }}" href="${A.href(r.area)}"><span class="row-icon" style="background:${d.folder ? L.folderColor(d.folder) : '#5B6B8C'};margin-top:2px">${icon(L.kindIcon[d.kind], 17, { color: '#fff', sw: 1.9 })}</span>
<span class="grow" style="min-width:0"><span style="display:flex;align-items:baseline;gap:8px"><b class="ellip" style="font:600 15.5px Inter;letter-spacing:-.2px">${(d.short || d.title).replace(/Carnot/, '<mark class="pl-hit">Carnot</mark>')}</b><span class="sec" style="font:500 12.5px Inter;white-space:nowrap">${r.where}</span></span>
${r.hand ? `${crop()}<span class="pl-tag" style="margin-top:6px">${icon('handwriting', 14)}${r.note} · “Carnot: n = 1 - Tc/Th”</span>` : `<span class="pl-snip">${r.text}</span>`}</span></a>`;
  };
  const results = `<div class="pl-card {{ kAnim }}" style="padding:4px 0">${RESULTS.map(result).join('')}</div>
<div class="pl-ban warn" style="margin-top:14px">${icon('hourglass', 18)}<span class="grow"><b>3 pages are not searchable yet.</b> Handwriting in Lecture 14, pages 10–12 is still being read.</span><button class="btn btn-s btn-gray" onClick="{{ ${A.h('nsy', { sheet: 'pending' })} }}">Show</button></div>
<div class="pl-ban info" style="margin-top:10px">${icon('lock', 18, { color: 'var(--tint-text)' })}<span class="grow">2 locked notes were skipped. Unlock them to search inside.</span></div>`;
  const noRes = S.emptyState({ art: S.emptyArt('search', 96), title: 'No results for “{{ S.q }}”', body: 'Check the spelling, try another source tab, or remove a filter.', actions: [{ label: 'Search all libraries', icon: 'library', onClick: A.h('allLibs', { allLibs: true, $toast: 'Searching My library and Lab group' }) }, { label: 'Clear filters', onClick: A.h('clrF', { opTag: false, opKind: false, kind: 'any', date: 'any', hasAudio: false, titles: false, src: 'all' }) }], style: 'padding-top:30px' });
  const emptyPrompt = `<div class="anim-fade">
<div class="sec t-subhead" style="margin:6px 2px 4px">Search finds typed text, handwriting, PDF text, scans and spoken words, in every note.</div>
${sec('Recent searches', `<button class="tint" style="font:600 14px Inter;height:40px" onClick="{{ ${A.h('clrRecent', { $toast: 'Recent searches cleared' })} }}">Clear</button>`, { style: 'margin-top:18px' })}
<div class="pl-chips">${C.search.recent.concat(['carnot']).map((q) => chip(q, { icon: 'recent', onClick: A.x({ q }) })).join('')}</div>
${sec('Saved searches', '', { style: 'margin-top:24px' })}
${S.list(C.search.saved.map((s, i) => S.listRow({ icon: 'smartFolder', iconBg: ['#8E4EC6', '#12A594'][i], title: s.name, sub: ['tag:exam OR tag:physics', 'kind:pdf -tag:read'][i], value: String(s.count), chevron: true, onClick: A.x({ q: 'carnot', kind: ['any', 'pdf'][i], src: 'all' }) })))}
${sec('Search with operators', `<button class="tint" style="font:600 14px Inter;height:40px" onClick="{{ ${A.h('ops', { sheet: 'ops' })} }}">All operators</button>`, { style: 'margin-top:24px' })}
<div class="pl-card" style="padding:14px 16px;display:grid;grid-template-columns:repeat(${P ? 4 : 2},1fr);gap:10px 14px">${OPS.slice(0, P ? 8 : 6).map(([o, d]) => `<button style="text-align:left" onClick="{{ ${A.x({ q: o.replace(/carnot OR entropy/, 'carnot') })} }}"><span class="pl-op">${o}</span><span class="sec" style="display:block;font:500 12px/16px Inter;margin-top:2px">${d}</span></button>`).join('')}</div>
<a class="pl-ban info" href="${A.href('Settings')}" style="margin-top:18px">${icon('search', 18, { color: 'var(--tint-text)' })}<span class="grow">Titles also show in ${P ? 'Spotlight' : 'Spotlight'} search. Encrypted and locked notes never do.</span><span class="tint w6" style="font-size:14px">Settings</span></a></div>`;

  const main = `${field}<div style="height:12px"></div>${filters}
<sc-if value="{{ hasQ }}" hint-placeholder-val="{{ true }}"><div style="height:14px"></div>${srcTabs}<div style="height:12px"></div>${typeChips}<div style="height:14px"></div>
<sc-if value="{{ anyRes }}" hint-placeholder-val="{{ true }}"><div class="anim-rise"><div style="display:flex;align-items:center;justify-content:space-between;margin:0 2px 10px"><span class="sec t-footnote"><b class="num" data-roll style="color:var(--label)">{{ resCount }}</b> results · titles first · accents and case ignored</span>${btn('Save search', { s: true, kind: 'tinted', icon: 'smartFolder', onClick: A.h('saveS', { alert: 'save' }) })}</div>${results}</div></sc-if>
<sc-if value="{{ noRes }}" hint-placeholder-val="{{ false }}">${noRes}</sc-if></sc-if>
<sc-if value="{{ noQ }}" hint-placeholder-val="{{ false }}">${emptyPrompt}</sc-if>`;

  const menuAt = (items, left) => `<div style="position:absolute;inset:0;z-index:58" onClick="{{ H.closeAll }}"></div>${S.menu({ items, style: P ? `left:${left}px;top:${A.ipad ? 214 : 0}px;z-index:60` : `left:16px;top:${300}px;z-index:60`, origin: 'top left' })}`;
  const menus = `<sc-if value="{{ ${A.is('menu', 'folder')} }}" hint-placeholder-val="{{ false }}">${menuAt([{ head: 'Folder' }, { label: 'All folders', check: true, onClick: 'H.closeAll' }].concat(C.folders.map((f) => ({ label: f.name, check: false, onClick: A.x({ menu: null, $toast: 'Only in ' + f.name }) }))), 420)}</sc-if>
<sc-if value="{{ ${A.is('menu', 'tag')} }}" hint-placeholder-val="{{ false }}">${menuAt([{ head: 'Tag' }, { label: 'All tags', check: true, onClick: 'H.closeAll' }].concat(C.tags.map((t) => ({ label: t.name, value: String(t.count), check: t.name === '#physics' ? 'S.opTag' : false, onClick: t.name === '#physics' ? A.h('pickTag', { opTag: true, menu: null }) : 'H.closeAll' }))), 540)}</sc-if>
<sc-if value="{{ ${A.is('menu', 'date')} }}" hint-placeholder-val="{{ false }}">${menuAt([{ head: 'Date' }].concat([['any', 'Any date'], ['open7', 'Opened in the last 7 days'], ['new7', 'Created in the last 7 days'], ['new30', 'Created in the last 30 days']].map(([k, n]) => ({ label: n, check: A.is('date', k), onClick: A.x({ date: k, menu: null }) }))).concat([{ sep: true }, { label: 'Choose dates…', icon: 'calendar', onClick: 'H.closeAll' }]), 640)}</sc-if>`;

  const opsSheet = S.sheet({ device, title: 'Search operators', leading: { label: 'Done', onClick: 'H.closeAll' }, onDismiss: 'H.closeAll', width: 560, detent: 'large', height: P ? 620 : undefined,
    body: `<div class="sec t-footnote" style="padding:6px 4px 12px">Type them in the field, or tap one to add it. Title matches rank first.</div><div class="list">${OPS.map(([o, d]) => `<button class="row" onClick="{{ ${A.x({ q: 'carnot', sheet: null, opTag: o.startsWith('tag') ? true : false })} }}"><span class="row-main"><span class="pl-op" style="font-size:15px">${o}</span><span class="row-sub">${d}</span></span>${icon('plusCircle', 20, { color: 'var(--tint-text)' })}</button>`).join('')}</div>` });
  const pendingSheet = S.sheet({ device, title: 'Not searchable yet', leading: { label: 'Done', onClick: 'H.closeAll' }, onDismiss: 'H.closeAll', width: 520, detent: 'medium',
    body: `<div class="sec t-footnote" style="padding:6px 4px 12px">Handwriting is read in the background while the iPad is idle or charging.</div><div class="list">${[10, 11, 12].map((n, i) => S.listRow({ icon: 'notebook', iconBg: '#E8772E', title: `Lecture 14 — Thermodynamics, page ${n}`, sub: i ? 'Waiting' : 'Reading now…', right: i ? '' : `<span class="anim-spin" style="display:flex">${icon('sync', 18, { color: 'var(--tint-text)' })}</span>` })).join('')}</div>
<div class="list" style="margin-top:14px">${S.listRow({ title: 'Recognize now', tint: true, onClick: A.h('recNow', { sheet: null, $toast: 'Reading 3 pages now' }) })}</div>` });
  const saveAlert = `<div class="scrim anim-scrim" onClick="{{ H.closeAll }}"></div><div class="alert anim-alert" role="alertdialog" aria-label="Save search"><div class="alert-title">Save search</div><div class="alert-msg">It shows up as a smart folder in the sidebar, under Saved searches.</div><input class="input" style="margin-top:14px;height:40px;font-size:15px" value="Carnot everywhere" aria-label="Smart folder name"><div class="alert-actions">${btn('Cancel', { onClick: A.h('closeAlert', { alert: null }) })}${btn('Save', { kind: 'filled', onClick: A.h('saveOk', { alert: null, $toast: 'Saved “Carnot everywhere”' }) })}</div></div>`;
  // quick switcher (Cmd-K)
  const qs = `<div class="scrim anim-scrim" onClick="{{ H.closeAll }}"></div><div class="pl-qs anim-pop" role="dialog" aria-label="Quick switcher" style="${P ? 'left:50%;top:120px;width:620px;transform:translateX(-50%)' : 'left:12px;right:12px;top:60px'}">
<div class="search" style="height:52px;border-radius:18px;padding:0 14px">${icon('search', 20)}<input value="lec" aria-label="Go to a note, notebook or folder" placeholder="Go to a note, notebook or folder">${P ? '<span class="pl-kbd">esc</span>' : ''}</div>
<div class="menu-head" style="padding:12px 10px 4px">Notes</div>
${[['lec14', 'Lecture 14 — Thermodynamics', 'Physics 201'], ['lec13', 'Lecture 13', 'Physics 201'], ['labbook', 'Lab book', 'Thesis · locked']].map(([id, t, f], i) => `<a class="menu-item${i === 0 ? ' hover' : ''}" href="${A.href(C.doc(id).area)}">${icon(L.kindIcon[C.doc(id).kind], 20)}<span class="grow"><b style="font-weight:600">${t.replace(/Lec/, '<u>Lec</u>')}</b> <span class="sec" style="font-size:13px">${f}</span></span>${i === 0 && P ? '<span class="pl-kbd">↵</span>' : ''}</a>`).join('')}
<div class="menu-head" style="padding:12px 10px 4px">Folders</div><button class="menu-item" onClick="{{ H.closeAll }}">${L.folderDot('#E8772E', 20)}<span class="grow">Physics 201 › Lectures</span></button>
<div class="menu-head" style="padding:12px 10px 4px">Commands</div>
<a class="menu-item" href="${A.href('Library')}">${icon('plus', 20)}<span class="grow">Create note “lec”</span></a><a class="menu-item" href="${A.href('Settings')}">${icon('gear', 20)}<span class="grow">Open Settings</span>${P ? '<span class="pl-kbd">⌘ ,</span>' : ''}</a><a class="menu-item" href="${A.href('AI')}">${icon('sparkle', 20)}<span class="grow">Ask about your notes</span></a></div>`;
  const overlay = `${menus}<sc-if value="{{ ${A.is('sheet', 'ops')} }}" hint-placeholder-val="{{ false }}">${opsSheet}</sc-if><sc-if value="{{ ${A.is('sheet', 'pending')} }}" hint-placeholder-val="{{ false }}">${pendingSheet}</sc-if><sc-if value="{{ ${A.is('alert', 'save')} }}" hint-placeholder-val="{{ false }}">${saveAlert}</sc-if><sc-if value="{{ ${A.is('sheet', 'qs')} }}" hint-placeholder-val="{{ false }}">${qs}</sc-if>`;
  const qsBtn = A.h('qs', { sheet: 'qs' });
  let body;
  if (P) {
    body = L.ipadFrame(A, { active: 'search', body: `<div style="display:flex;align-items:flex-end;justify-content:space-between;margin-bottom:18px"><h1 class="t-large">Search</h1><div style="display:flex;gap:8px;align-items:center">${chip('{{ libChip }}', { s: true, icon: 'library', onClick: A.h('tLibs', { $toggle: 'allLibs' }) })}<button class="btn btn-s btn-gray" onClick="{{ ${qsBtn} }}">${icon('command', 15)}Quick switcher <span class="pl-kbd" style="margin-left:4px">⌘K</span></button></div></div>${main}`, overlay });
  } else {
    body = L.phoneFrame(A, { tab: 'notes', body: L.phonePage(A, { title: 'Search', leading: [{ icon: 'back', label: 'Notes', href: A.href('Library') }], trailing: [{ icon: 'command', label: 'Quick switcher', onClick: qsBtn }], body: main }), overlay });
  }
  const css = `
.pl-sfield{background:var(--card);box-shadow:0 0 0 1px var(--sep),0 6px 16px -10px rgba(10,14,30,.25)}
.pl-sfield input{font-size:${P ? 18 : 16}px}
.pl-stabs{display:flex;gap:4px;border-bottom:.5px solid var(--sep);overflow-x:auto;scrollbar-width:none}
.pl-stabs>button{height:40px;padding:0 12px;font:600 14px Inter;color:var(--label2);border-bottom:2px solid transparent;white-space:nowrap;margin-bottom:-.5px}
.pl-stabs>button.on{color:var(--label);border-bottom-color:var(--label)}
.pl-stabs .num{font:600 12px 'Inter Tight',Inter,system-ui,sans-serif;color:var(--label3)}
.pl-res{display:flex;gap:12px;padding:12px 16px;position:relative}
.pl-res+.pl-res::before{content:'';position:absolute;top:0;left:58px;right:0;height:.5px;background:var(--sep)}
.pl-res.pl-hide{display:none}
.pl-snip{display:block;font:400 14.5px/20px Inter;color:var(--label2);margin-top:3px}
.pl-snip mark,.pl-res mark{color:var(--label)}
.pl-crop{display:block;position:relative;margin-top:8px;width:${P ? 330 : 250}px;height:44px;border-radius:10px;overflow:hidden;box-shadow:0 0 0 .5px var(--sep-strong)}
.pl-hbox{background:color-mix(in srgb,var(--hl-y) 65%,transparent);border-radius:4px;padding:0 3px;box-shadow:0 0 0 1.5px color-mix(in srgb,var(--warn) 60%,transparent)}
.pl-ka>*{animation:pl-ka 260ms cubic-bezier(.2,.8,.2,1) both}
.pl-kb>*{animation:pl-kb 260ms cubic-bezier(.2,.8,.2,1) both}
@keyframes pl-ka{from{opacity:0;transform:translateY(8px)}}
@keyframes pl-kb{from{opacity:0;transform:translateY(8px)}}
/* Motion-SearchResults: results arrive one after another in 40 ms steps (stagger token), top first. */
${[1, 2, 3, 4, 5, 6, 7, 8].map((i) => `.pl-ka>*:nth-child(${i + 1}),.pl-kb>*:nth-child(${i + 1}){animation-delay:${i * 40}ms}`).join('')}
[data-motion=reduced] .pl-ka>*,[data-motion=reduced] .pl-kb>*{animation:pl-kfade 160ms linear both}
@media (prefers-reduced-motion:reduce){.pl-ka>*,.pl-kb>*{animation:pl-kfade 160ms linear both}}
@keyframes pl-kfade{from{opacity:0}}
.pl-qs{position:absolute;z-index:80;background:var(--g-thick);backdrop-filter:var(--g-blur);-webkit-backdrop-filter:var(--g-blur);border-radius:28px;padding:10px;box-shadow:var(--sh-pop)}
`;
  const state = { view: 'search', q: 'carnot', src: 'all', kind: 'any', date: 'any', hasAudio: false, titles: false, opTag: false, opKind: false, allLibs: false, kflip: false, menu: null, sheet: null, alert: null };
  return L.build('Search', A, { title: 'Search', state, body, css,
    logic: `
  noop() {}
  more(s, base) {
    base.H.typed = (e) => this.setState({ q: e.target.value });
    const q = (s.q || '').trim().toLowerCase();
    const hit = q.length > 0 && 'carnot'.startsWith(q.slice(0, 6)) || /carnot|tag:|kind:|"|\\*|title:/.test(q);
    const R = ${JSON.stringify(RESULTS.map((r) => ({ id: r.id, src: r.src, kind: { lec14: 'notebook', ch3: 'pdf', thesisOutline: 'note', labmeeting: 'recording', slides: 'slides' }[r.doc] })))};
    const RV = {}; let n = 0;
    R.forEach((r) => { let ok = s.src === 'all' || r.src === s.src; if (s.kind !== 'any' && r.kind !== s.kind) ok = false; if (s.opKind && r.kind !== 'notebook') ok = false; if (s.hasAudio && r.id !== 'r4' && r.id !== 'r1') ok = false; if (s.titles && r.id !== 'r5') ok = false; RV[r.id] = ok ? '' : 'pl-hide'; if (ok) n++; });
        const dn = { any: 'Any date', open7: 'Opened, 7 days', new7: 'Created, 7 days', new30: 'Created, 30 days' }[s.date];
    return { hasQ: q.length > 0, noQ: q.length === 0, anyRes: hit && n > 0, noRes: q.length > 0 && !(hit && n > 0), resCount: n, RV,
      kAnim: s.kflip ? 'pl-ka' : 'pl-kb', dateChip: dn, dateOn: s.date !== 'any' ? 'on' : '', libChip: s.allLibs ? 'All libraries' : 'My library' };
  }` });
}

const coverage = L.cov([
  ['Full-text search of typed text, titles, handwriting, scans, PDF text, transcripts with hit source', 'search (search_all, HitSource)', 'Search field; source tabs All/Typed/Handwriting/PDFs/Scans/Spoken'],
  ['Handwriting hit crops, "Matched a likely reading"', 'search, recognize', 'First result shows the page crop with the matched word boxed'],
  ['Search operators: "phrase", OR, -word, prefix*, tag:, folder:/path:, kind:, title:', 'library (search syntax)', 'Search with operators card, All operators sheet, removable operator tokens'],
  ['Filters: kind, folder, tag, date, has audio, titles only', 'library (saved search filters)', 'Type chips above the results (All, Notebooks, Notes, PDFs, Recordings); folder, tag and date chips with menus'],
  ['Recent searches and clear', 'library (recents)', 'Empty prompt > Recent searches'],
  ['Saved searches (smart folders) and Save search', 'library (saved searches)', 'Saved searches list; Save search alert'],
  ['No results state', 'search', 'Type a word that is not in the library'],
  ['Pages still waiting for recognition (not searchable yet)', 'recognize, search (pending pages)', 'Banner > Show > Not searchable yet sheet, Recognize now'],
  ['Locked notes skipped notice', 'encryption, search', 'Banner under results'],
  ['Search all libraries', 'search, collab', 'Library chip in header; No results > Search all libraries'],
  ['Quick switcher (fuzzy, recent, commands, create note)', 'library (quick switch)', 'Quick switcher button / ⌘K (iPad), nav button (iPhone)'],
  ['System search hint (Spotlight titles)', 'system_search', 'Banner in the empty prompt, links to Settings'],
], 'Search');
module.exports = { build, coverage };
if (require.main === module) { build('ipad'); build('iphone'); }
