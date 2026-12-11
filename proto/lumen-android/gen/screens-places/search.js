// SPDX-License-Identifier: GPL-3.0-or-later
// Search (Android): search view with recent and saved searches, source tabs (all, typed, handwriting, PDF,
// scans, spoken), filter chips with menus, operators and their help, results with handwriting crops and
// highlighted text, save as a smart folder, no results, not searchable yet, locked notes, all libraries,
// voice search with the microphone permission (on-device speech), and the Ctrl+K quick switcher on tablets.
'use strict';
const L = require('./lib');
const { SC, S, ms } = L;
const K = require(L.P.LUMEN_KIT + '/ink');

const TABS = [['all', 'All', 38], ['typed', 'Typed', 12], ['hand', 'Handwriting', 9], ['pdf', 'PDF', 11], ['scan', 'Scans', 2], ['spoken', 'Spoken', 4]];

function build(dev) {
  const A = SC.area(dev, 'Search'); A.home = 'home';
  const W = A.wide;
  const hit = (t) => `<mark class="se-hit">${t}</mark>`;
  const crop = (w) => `<span class="page paper-lined se-crop" style="width:${w}px;--gap:26px"><span class="hand ic-a" style="position:absolute;inset:6px auto auto 8px;font-size:22px;line-height:26px;white-space:nowrap"><span class="se-ink">Carnot</span>: η = 1 − Tc / Th</span></span>`;
  const res = (src, icon, title, where, inner, c) => `<button class="m-card se-res" onClick="{{ ${A.toast('Opens ' + title)} }}"><span class="sc-row" style="gap:10px"><span class="se-kic" style="background:${c}">${ms(icon, 18, { c: '#fff' })}</span><b class="m-titleS sc-grow sc-ell">${title}</b><span class="m-bodyS m-v">${where}</span></span><span class="se-src">${src}</span>${inner}</button>`;
  const results = `<div class="se-list mo-stagger">
${res('Handwriting', 'menu_book', 'Lecture 14 — Thermodynamics', 'Page 3 · handwriting', crop(W ? 300 : 280) + '<span class="m-bodyS m-v">Matched a likely reading</span>', '#E8772E')}
${res('PDF', 'picture_as_pdf', 'Ch. 3 — Kinetic theory', 'Page 14 · your highlight', `<span class="m-bodyM">…the efficiency of a ${hit('Carnot')} engine depends only on the temperatures of the two reservoirs…</span>`, '#E8772E')}
${res('Typed', 'description', 'Thesis outline', 'Section 2', `<span class="m-bodyM">2.3 Finite-time ${hit('Carnot')} engines and the optical trap</span>`, '#2F6FDB')}
${res('Spoken', 'graphic_eq', 'Lecture 14 audio', '31:05', `<span class="m-bodyM">“…so the ${hit('Carnot')} cycle is the upper bound, nothing beats it…”</span>`, 'var(--m-err)')}
<div class="sc-ban mute">${ms('lock', 20)}<span class="t">2 matches in locked notes. Unlock to see them.</span>${S.btn('Unlock', { kind: 'text', onClick: A.toast('Asks for your screen lock') })}</div>
<div class="sc-ban mute">${ms('hourglass_top', 20)}<span class="t">3 pages are not searchable yet.</span>${S.btn('Details', { kind: 'text', onClick: A.h('nsy', { sheet: 'nsy' }) })}</div>
${S.btn('Search all libraries', { kind: 'tonal', icon: 'travel_explore', onClick: A.toast('Searching My library and Lab group') })}</div>`;
  const tabs = `<div class="se-tabs sc-scroll" role="tablist" data-pill="line">${TABS.map(([k, l, n]) => `<button role="tab" class="se-tab {{ ${A.on('tab', k)} }}" onClick="{{ ${A.x({ tab: k })} }}">${l} <span class="num">${n}</span></button>`).join('')}</div>`;
  const filters = SC.chips([['Kind', 'kind'], ['Folder', 'folder'], ['Tag', 'tag'], ['Date', 'date']].map(([l, k]) => `<button class="m-chip {{ FC.${k} }}" onClick="{{ ${A.x({ menu: 'f' + k })} }}"><span>{{ FL.${k} }}</span>${ms('arrow_drop_down', 18)}</button>`).join('') + S.chip('Has audio', { on: A.on('audio', true), onClick: A.h('aud', { $toggle: 'audio' }) }), 'flex-wrap:nowrap;width:max-content');
  const toks = `<div class="sc-chips" style="margin:8px 0 4px">${['"exact words"', 'OR', '-leave', 'tag:#exam', 'in:Physics', 'title:'].map((t) => `<button class="se-tok no-tr" translate="no" dir="ltr" onClick="{{ ${A.x({ q: 'carnot ' + t.replace(/"/g, '') })} }}">${t}</button>`).join('')}${S.ib('help', 'Search operators', { onClick: A.h('ops', { sheet: 'ops' }) })}</div>`;
  const home = `<div class="se-home"><p class="m-bodyM m-v" style="margin:4px 0 16px">Search finds typed text, handwriting, PDF text, scans and spoken words, in every note.</p>
${SC.sec('Recent searches', S.btn('Clear', { kind: 'text', onClick: A.x({ recentGone: true, $toast: 'Recent searches cleared' }) }), 'margin-top:4px')}
<sc-if value="{{ recentShown }}" hint-placeholder-val="{{ true }}">${S.list(['carnot', 'tag:#exam entropy', 'optical trap', 'sourdough hydration'].map((q) => ({ icon: 'history', title: `<span class="no-tr" translate="no" dir="auto">${q}</span>`, onClick: A.x({ q, typed: true }), trail: S.ib('north_west', 'Use ' + q) })), { segmented: false })}</sc-if>
${SC.sec('Saved searches')}${S.list([{ icon: 'saved_search', title: 'Exam topics', sub: 'tag:#exam · 23 results', chevron: true, onClick: A.x({ q: 'tag:#exam', typed: true }) }, { icon: 'saved_search', title: 'Carnot everywhere', sub: 'carnot · 38 results', chevron: true, onClick: A.x({ q: 'carnot', typed: true }) }])}
${SC.sec('Search with operators')}${toks}</div>`;
  const noRes = SC.emptyBlock({ icon: 'search_off', tone: 'mute', title: 'No results for “carnto”', body: 'Check the spelling, try another source tab, or remove a filter.', actions: [{ label: 'Search for “carnot”', onClick: A.x({ q: 'carnot' }) }, { label: 'Clear filters', onClick: A.x({ fkind: null, ffolder: null, ftag: null, fdate: null }) }] });
  const resultsBlock = `<div class="se-fbar sc-scroll">${filters}</div>${tabs}<sc-if value="{{ isMiss }}" hint-placeholder-val="{{ false }}">${noRes}</sc-if><sc-if value="{{ isHit }}" hint-placeholder-val="{{ true }}">${SC.sec('<span class="num" data-roll>{{ resN }}</span> results', S.btn('Save search', { kind: 'text', icon: 'bookmark_add', onClick: A.h('save', { dlg: 'save' }) }), 'margin-top:12px')}${results}</sc-if>`;
  const listen = `<sc-if value="{{ S.listening }}" hint-placeholder-val="{{ false }}"><div class="se-listen m-a-fade">${S.loading(72)}<b class="m-titleL">Listening…</b><span class="m-bodyM m-v">Speech is recognised on this ${A.phone ? 'phone' : 'tablet'}. Nothing is sent anywhere.</span>${S.btn('Stop', { kind: 'tonal', onClick: A.x({ listening: false, q: 'carnot', typed: true }) })}</div></sc-if>`;
  const field = `<div class="m-search se-field">${S.ib('arrow_back', 'Back', { onClick: A.x({ typed: false, q: '' }) })}<input class="se-in" value="{{ S.q }}" placeholder="Search notes and handwriting" aria-label="Search" onInput="{{ H.qIn }}">${S.ib('close', 'Clear', { onClick: A.x({ q: '', typed: false }) })}${S.ib('mic', 'Search by voice', { onClick: A.h('mic', { $call: 'micTap' }) })}</div>`;
  A.h('qIn', { $call: 'noop' });

  const main = SC.stateSwitch(A, {
    normal: `<sc-if value="{{ S.typed }}" hint-placeholder-val="{{ true }}">${resultsBlock}</sc-if><sc-if value="{{ notTyped }}" hint-placeholder-val="{{ false }}">${home}</sc-if>`,
    empty: `${SC.emptyBlock({ icon: 'manage_search', tone: 'mute', title: 'Nothing to search yet', body: 'Once you write, type or import, everything becomes searchable here, handwriting included.' })}`,
    loading: `<div class="se-fbar sc-scroll">${filters}</div>${tabs}${SC.loadingBlock('Searching 48 items')}<div style="display:flex;justify-content:center">${S.wavy(0.55, 220, { id: 'se', label: 'Searching' })}</div>`,
    error: SC.emptyBlock({ icon: 'build', tone: 'err', title: 'The search index needs a rebuild', body: 'It was interrupted while the phone shut down. Your notes are fine; only search is affected. Rebuilding takes about a minute.', actions: [{ label: 'Rebuild index', onClick: A.x({ st: 'loading', $seq: [[1600, { st: 'normal', $toast: 'Search index rebuilt' }]] }) }] }),
    offline: SC.banner('cloud_off', 'Offline. Search works on this device; Search all libraries waits for a connection.', { tone: 'mute' }),
    denied: SC.emptyBlock({ icon: 'mic_off', tone: 'mute', title: 'Microphone is off for Inkstead', body: 'Voice search needs the microphone. Type your search, or turn the microphone on in Android settings.', actions: [{ label: 'Open Android settings', onClick: A.toast('Opens Android app settings › Permissions') }, { label: 'Type instead', onClick: A.x({ st: 'normal' }) }] }),
  });
  const pane = (inner) => `<div class="se-wrap">${field}<div class="se-scroll sc-scroll"><div class="sc-zoom {{ bigCls }}">${inner}</div></div>${listen}</div>`;

  const kindItems = [['', 'All kinds'], ['notebook', 'Notebooks'], ['note', 'Notes'], ['pdf', 'PDFs'], ['recording', 'Recordings']];
  const fm = (key, items, start) => SC.menu(A, { key: 'f' + key, top: A.phone ? 150 : 150, start: A.phone ? 16 + start : (A.tab ? 296 : 96) + 32 + start, items: items.map(([v, l]) => ({ label: l, on: A.on('f' + key, v || null), onClick: A.x({ ['f' + key]: v || null, menu: null }) })) });
  const overlay = `${fm('kind', kindItems, 0)}${fm('folder', [['', 'All folders'], ['Physics 201', 'Physics 201'], ['Thesis', 'Thesis'], ['Journal', 'Journal']], 80)}${fm('tag', [['', 'All tags'], ['#exam', '#exam'], ['#physics', '#physics'], ['#idea', '#idea']], 170)}${fm('date', [['', 'Any time'], ['Opened, 7 days', 'Opened in the last 7 days'], ['Created, 7 days', 'Created in the last 7 days'], ['Created, 30 days', 'Created in the last 30 days']], 240)}
${SC.sheet(A, { key: 'ops', title: 'Search operators', body: `<p class="m-bodyM m-v" style="margin-top:0">Type them in the field, or tap one to add it. Title matches rank first.</p>${S.list([['"exact words"', 'Words in this order'], ['carnot OR entropy', 'Either word'], ['-draft', 'Leave out a word'], ['therm*', 'Words that start with'], ['tag:#exam', 'Has a tag (and its children)'], ['in:Physics', 'Inside a folder (also path:)'], ['title:carnot', 'Only in titles']].map(([c, t]) => ({ title: t, sub: `<span class="no-tr" translate="no" dir="ltr" style="font-family:monospace">${c}</span>` })), { segmented: false })}` })}
${SC.sheet(A, { key: 'nsy', title: 'Not searchable yet', body: `<p class="m-bodyM m-v" style="margin-top:0">Handwriting is read in the background while the ${A.phone ? 'phone' : 'tablet'} is idle or charging.</p>${S.list([{ icon: 'menu_book', title: 'Lecture 14 — Thermodynamics', sub: 'Pages 11 and 12' }, { icon: 'menu_book', title: 'Studio sketches', sub: 'Page 7' }])}`, actions: [{ label: 'Close', onClick: 'H.closeAll' }, { label: 'Recognize now', kind: 'filled', onClick: A.x({ sheet: null, $toast: 'Reading 3 pages now' }) }] })}
${SC.dialog(A, { key: 'save', title: 'Save search', body: `${SC.field('Name', 'Carnot everywhere')}<p class="m-bodyS m-v">It shows up as a smart folder in the drawer, under Saved searches.</p>`, actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Save', onClick: A.x({ dlg: null, $toast: 'Saved “Carnot everywhere”' }) }] })}
${SC.SY.permission(A, { key: 'mic', icon: 'mic', ask: 'Allow Inkstead to record audio?', api: 'Android system dialog · RECORD_AUDIO', allowLabel: 'While using the app', allow: { micOk: true, listening: true, $seq: [[2200, { listening: false, q: 'carnot', typed: true }]] }, once: { listening: true, $seq: [[2200, { listening: false, q: 'carnot', typed: true }]] }, deny: { st: 'denied' } })}
${W ? `<sc-if value="{{ ${A.is('dlg', 'qs')} }}" hint-placeholder-val="{{ false }}"><div class="sc-ov"><div class="m-scrim m-a-fade" style="z-index:90" onClick="{{ H.closeAll }}"></div><div class="se-qs m-a-pop" role="dialog" aria-label="Quick switcher"><div class="m-search" style="background:transparent">${ms('search', 24)}<span class="q no-tr" translate="no">lec</span><span class="sc-kbd no-tr" translate="no" dir="ltr">Ctrl K</span></div>${S.list([{ icon: 'menu_book', title: 'Lecture 14 — Thermodynamics', sub: 'Physics 201', on: true }, { icon: 'menu_book', title: 'Lecture 13', sub: 'Physics 201' }, { icon: 'folder', title: 'Physics 201 › Lectures' }, { icon: 'add', title: 'Create note “lec”' }, { icon: 'settings', title: 'Open Settings' }, { icon: 'auto_awesome', title: 'Ask about your notes', ai: true }].map((r) => Object.assign(r, { onClick: A.x({ dlg: null, $toast: 'Opens ' + r.title.replace(/<[^>]+>/g, '') }) })), { segmented: false })}<div class="m-bodyS m-v" style="padding:8px 16px;display:flex;gap:16px"><span>↑↓ Move</span><span>Enter Open</span><span>Esc Close</span></div></div></div></sc-if>` : ''}`;

  const qsBtn = W ? `<div class="se-hint">${S.btn('Quick switcher', { kind: 'text', icon: 'keyboard_command_key', onClick: A.x({ dlg: 'qs' }) })}<span class="sc-kbd no-tr" translate="no" dir="ltr">Ctrl K</span></div>` : '';
  const body = SC.frame(A, { active: 'search', handlers: { notes: A.toast('Opens Notes') }, overlay, raw: `<div class="sc-main" style="inset:32px 0 ${A.phone ? 100 : 0}px ${A.tab ? 296 : A.tabP ? 96 : 0}px">${pane(main + qsBtn)}</div>` });
  const logic = `
  micTap() { if (this.state.micOk) this.setState(this.applyPatch({ listening: true, $seq: [[2200, { listening: false, q: 'carnot', typed: true }]] })); else this.setState({ dlg: 'mic' }); }
  areaMore(s) { const q = (s.q || '').trim(); const F = { kind: s.fkind, folder: s.ffolder, tag: s.ftag, date: s.fdate };
    const N = { kind: 'Kind', folder: 'Folder', tag: 'Tag', date: 'Date' }; const FL = {}, FC = {};
    Object.keys(N).forEach((k) => { FL[k] = F[k] || N[k]; FC[k] = F[k] ? 'on' : ''; });
    return { FL, FC, resN: (${JSON.stringify(Object.fromEntries(TABS.map(([k, , n]) => [k, n])))})[s.tab || 'all'] || 38, notTyped: !s.typed, isMiss: q === 'carnto', isHit: q !== 'carnto', recentShown: !s.recentGone }; }`;
  const css = L.CSS + `
.se-wrap{position:absolute;inset:0;display:flex;flex-direction:column;${W ? 'padding:12px 28px 0' : 'padding:8px 16px 0'}}
.se-field{background:var(--m-s3);padding:0 4px;flex:none}
.se-in{flex:1;min-width:0;border:0;background:transparent;font:inherit;font-size:16px;color:var(--m-on);outline:none;height:100%}
.se-scroll{flex:1;min-height:0;padding:8px 0 24px;${A.phone ? 'margin:0 -16px;padding-inline:16px' : ''}}
.se-fbar{overflow-x:auto;margin:4px 0 8px;${A.phone ? 'margin-inline:-16px;padding-inline:16px' : ''}}
.se-tabs{display:flex;gap:4px;overflow-x:auto;border-bottom:1px solid var(--m-olv);${A.phone ? 'margin:0 -16px;padding:0 16px' : ''}}
.se-tab{height:48px;padding:0 14px;font-weight:600;font-size:14px;color:var(--m-onv);white-space:nowrap;position:relative;flex:none}
.se-tab .num{font-weight:400}
.se-tab.on{color:var(--m-tt)}
.se-tab.on::after{content:'';position:absolute;inset:auto 10px 0 10px;height:3px;border-radius:3px 3px 0 0;background:var(--m-p)}
.se-list{display:flex;flex-direction:column;gap:10px}
.se-res{display:flex;flex-direction:column;gap:8px;padding:14px 16px;text-align:start;width:100%}
.se-kic{width:28px;height:28px;border-radius:8px;display:grid;place-items:center;flex:none}
.an[data-eink=on] .se-kic{background:var(--m-s3)!important}.an[data-eink=on] .se-kic .m-ms{color:var(--m-on)!important}
.se-src{font-size:11px;font-weight:700;letter-spacing:.4px;color:var(--m-tt);text-transform:uppercase}
.se-hit{background:color-mix(in srgb,#F5C84B 60%,transparent);color:inherit;border-radius:3px;padding:0 1px}
.se-crop{display:block;position:relative;height:40px;border-radius:6px;overflow:hidden;--top:0;max-width:100%}
.se-ink{background:color-mix(in srgb,#F5C84B 55%,transparent);border-radius:4px}
.se-tok{height:32px;padding:0 10px;border-radius:8px;background:var(--m-sc);color:var(--m-onsc);font-family:monospace;font-size:13px}
.se-listen{position:absolute;inset:0;z-index:50;background:var(--m-s);display:flex;flex-direction:column;align-items:center;justify-content:center;gap:12px;text-align:center;padding:24px}
.se-hint{display:flex;align-items:center;gap:8px;margin-top:20px}
.se-qs{position:absolute;z-index:91;top:96px;inset-inline:0;margin:0 auto;width:560px;max-width:calc(100% - 48px);background:var(--m-s3);border-radius:28px;padding:8px;box-shadow:0 12px 40px -8px rgba(0,0,0,.4)}`;
  return SC.build(A, { title: 'Search', body, logic, css, state: { typed: true, q: 'carnot', tab: 'all', audio: false, listening: false, micOk: false, fkind: null, ffolder: null, ftag: null, fdate: null } });
}

const coverage = L.cov('Search', [
  ['Search typed text, handwriting, PDF text, scans and spoken words', 'search (FTS5, handwriting index)', 'Search › results with source labels and handwriting crops'],
  ['Source tabs with counts', 'search', 'Search › All, Typed, Handwriting, PDF, Scans, Spoken'],
  ['Filters: kind, folder, tag, date, has audio', 'search (filters)', 'Search › filter chips with menus'],
  ['Operators and help', 'search (query parser)', 'Search › tokens; help sheet'],
  ['Recent and saved searches; save as smart folder', 'search (saved)', 'Search home; Save search dialog'],
  ['No results with a spelling suggestion', 'search', 'Search › query “carnto”'],
  ['Not searchable yet and recognize now', 'search (index), handwriting', 'Search › Details sheet'],
  ['Matches in locked notes stay hidden until unlock', 'crypto (vault)', 'Search › locked notes banner'],
  ['Search all libraries', 'share (libraries)', 'Search › Search all libraries'],
  ['Voice search with the microphone permission and on-device speech', 'audio.transcribe', 'Search › mic → RECORD_AUDIO dialog → Listening'],
  ['Microphone denied', 'platform (permissions)', 'Search › state No permission', 'denied'],
  ['Quick switcher Ctrl+K (ChromeOS keyboard)', 'search (quick switch)', 'Search (tablet) › Quick switcher'],
  ['Index damaged: rebuild', 'search (index)', 'Search › state Error', 'error'],
]);
module.exports = { build, coverage, portrait: true };
