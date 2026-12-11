// SPDX-License-Identifier: GPL-3.0-or-later
// Android coverage board: every core module from briefs/core-features.md with the places on Android where its
// capabilities live, read from out/coverage-places.json (Places) and out/coverage-read.json (Ink and Read) each
// time it is generated. Same scheme as the Apple Coverage board (proto/lumen/gen/coverage/build.js). A missing
// file is named on the board, not fatal. Rows stay in English: they come from the core spec and the coverage files.
'use strict';
const fs = require('fs');
const path = require('path');
const { S, board, build } = require('./common');
const P = require('../kit/paths');

const BRIEF = path.join(__dirname, '../../../briefs/core-features.md');
const SRC = [['places', 'Places', 'coverage-places.json'], ['read', 'Ink and Read', 'coverage-read.json']];
const esc = (t) => String(t == null ? '' : t).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/\{/g, '&#123;').replace(/\}/g, '&#125;');
const plain = (t) => t.replace(/\*\*|`/g, '').replace(/\s+/g, ' ').trim();

function modules() {
  const md = fs.readFileSync(BRIEF, 'utf8');
  const sec1 = md.slice(md.indexOf('## 1.'), md.indexOf('\n## 2.'));
  return sec1.split('\n### ').slice(1).map((block) => {
    const lines = block.split('\n'); const head = lines[0].trim();
    const bullets = lines.filter((l) => l.startsWith('- ')).map((l) => plain(l.slice(2)));
    let first = bullets[0] || ''; if (first.length > 170) first = first.slice(0, first.lastIndexOf(' ', 166)) + '…';
    return { id: head.split(/[\s(]/)[0], note: (/\(([^)]*)\)/.exec(head) || [])[1] || '', first };
  });
}
// Free-text `core` field to module ids; the same aliases as the Apple board plus the Android rows' words.
const ALIAS = { fsrs: 'study', pdf: 'document', epub: 'document', scan: 'document', storage: 'library', markdown: 'library', e2ee: 'encryption',
  crypto: 'encryption', vault: 'encryption', secretstore: 'secrets', keystore: 'secrets', share: 'collab', members: 'collab', invite: 'collab', join: 'collab',
  presence: 'collab', libraries: 'collab', tts: 'ai', transcription: 'speech', transcribe: 'speech', yrs: 'sync', routes: 'transport', pair: 'transport',
  templates: 'knowledge', links: 'knowledge', bases: 'knowledge', journal: 'knowledge', daily_note: 'knowledge', formats: 'paper', tidy: 'canvas',
  aids: 'canvas', arbiter: 'touch', handedness: 'touch', lan: 'transport', export: 'exchange', interop: 'exchange', todotxt: 'tasks', calendar_txt: 'tasks',
  reminders: 'tasks', saf: 'library', root: 'library', tags: 'library', folders: 'library', recent: 'library', notebook: 'ink', notebookaccess: 'encryption',
  biometricprompt: 'applock', diagnostics: 'crash', fts: 'search', handwriting: 'recognize', theme: 'looks', look: 'looks', icon: 'looks', versions: 'history', companion: 'sync' };
function modulesOf(core, ids) {
  const out = [];
  for (const t of String(core || '').toLowerCase().split(/[^a-z_]+/).filter(Boolean)) {
    const m = ids.has(t) ? t : ALIAS[t] && ids.has(ALIAS[t]) ? ALIAS[t] : null; if (m && !out.includes(m)) out.push(m);
  }
  // The library module and the library core (lib) are one place on screen.
  if (out.includes('library') && ids.has('lib')) out.push('lib');
  return out.length ? out : ['shell'];
}
const devName = (d) => (d || 'phone|tablet').split('|').map((x) => (x === 'phone' ? 'Phone' : x === 'tablet' ? 'Tablet' : x)).join(' + ');

function coverage() {
  const mods = modules(); const ids = new Set(mods.map((m) => m.id));
  const rows = []; const missing = [];
  for (const [k, , file] of SRC) {
    const f = path.join(P.OUT, file);
    if (!fs.existsSync(f)) { missing.push(file); continue; }
    let a; try { a = JSON.parse(fs.readFileSync(f, 'utf8')); } catch (e) { missing.push(file + ' (unreadable)'); continue; }
    const list = Array.isArray(a) ? a : [].concat(...Object.values(a).filter(Array.isArray));
    list.forEach((r) => rows.push(Object.assign({}, r, { area: k, mods: modulesOf(r.core, ids) })));
  }
  const all = mods.concat([{ id: 'shell', note: 'platform shell', first: 'Navigation, sheets, permissions, system pickers and other parts of the Android shell that no core module owns.' }]);
  const by = {}; all.forEach((m) => { by[m.id] = []; }); rows.forEach((r) => r.mods.forEach((m) => by[m].push(r)));
  const unplaced = mods.filter((m) => !by[m.id].length);
  const areaName = (k) => SRC.find((s) => s[0] === k)[1];
  const rowHtml = (r) => `<div class="cvr"><span class="cv-dot"></span><div class="cv-main"><div class="cv-cap">${esc(r.capability)}</div><div class="cv-how">${esc(r.how)}${r.state && r.state !== 'normal' ? ` · state ${esc(r.state)}` : ''}</div></div><div class="cv-side"><span class="cv-where">${esc(r.board)} · ${devName(r.device)}</span><span class="cv-area">${areaName(r.area)}</span></div></div>`;
  const modHtml = (m) => {
    const list = by[m.id];
    const status = list.length ? `<span class="cv-badge ok"><span class="num">${list.length}</span> placed</span>` : '<span class="cv-badge warn">No place yet</span>';
    return `<section class="cvm"><header class="cvm-h"><div style="min-width:0"><div class="cvm-name">${esc(m.id)}<span class="m-v">${esc(m.note)}</span></div><div class="cvm-desc">${esc(m.first)}</div></div>${status}</header>${list.length ? list.map(rowHtml).join('') : '<div class="cvm-none">No coverage row names this module yet.</div>'}</section>`;
  };
  const stats = `<div class="cv-stats"><div><b class="num">${rows.length}</b><span>capabilities</span></div><div><b class="num">${mods.length - unplaced.length}</b><span>core modules placed</span></div><div><b class="num">${unplaced.length}</b><span>core modules without a place</span></div><div><b class="num">${new Set(rows.map((r) => r.board)).size}</b><span>areas</span></div></div>
${missing.length ? `<div class="cv-note warn">${S.ms('hourglass_empty', 18)}<span>Not read yet: ${missing.join(', ')}. Run <b>node gen/coverage.js</b> again when it exists.</span></div>` : ''}
${unplaced.length ? `<div class="cv-note">${S.ms('info', 18)}<span>Core modules without a place on Android: <b>${unplaced.map((m) => esc(m.id)).join(', ')}</b>.</span></div>` : ''}`;
  const css = `
.cv-stats{display:flex;gap:32px;flex-wrap:wrap}.cv-stats>div{display:flex;flex-direction:column}.cv-stats b{font-size:28px;line-height:32px;font-weight:700}.cv-stats span{font-size:12.5px;color:var(--m-onv)}
.cv-note{display:flex;gap:10px;align-items:center;padding:12px 16px;border-radius:16px;background:var(--m-s2);font-size:13.5px;line-height:19px}
.cv-note.warn{background:color-mix(in srgb,var(--m-err) 12%,var(--m-s1))}
.cv-grid{columns:2;column-gap:24px}
.cvm{break-inside:avoid;background:var(--m-s1);border-radius:24px;margin-bottom:24px;overflow:hidden}
.cvm-h{display:flex;align-items:flex-start;justify-content:space-between;gap:14px;padding:16px 20px 12px}
.cvm-name{font-size:17px;font-weight:700;display:flex;align-items:baseline;gap:8px;flex-wrap:wrap}.cvm-name span{font-size:12px;font-weight:500}
.cvm-desc{font-size:12.5px;line-height:17px;color:var(--m-onv);margin-top:4px}
.cv-badge{flex:none;height:24px;padding:0 10px;border-radius:12px;font-size:11.5px;line-height:24px;font-weight:600;white-space:nowrap;background:color-mix(in srgb,var(--m-ok) 16%,transparent);color:var(--m-ok)}
.cv-badge.warn{background:color-mix(in srgb,var(--m-err) 14%,transparent);color:var(--m-err)}
.cvr{display:flex;gap:10px;padding:9px 20px;border-top:1px solid var(--m-olv)}
.cv-dot{width:7px;height:7px;border-radius:50%;background:var(--m-ok);margin-top:6px;flex:none}
.cv-main{flex:1;min-width:0}.cv-cap{font-size:13.5px;line-height:18px;font-weight:500}.cv-how{font-size:12px;line-height:16px;color:var(--m-onv);margin-top:2px}
.cv-side{width:160px;flex:none;display:flex;flex-direction:column;align-items:flex-end;gap:3px;text-align:end}
.cv-where{font-size:12px;line-height:16px;font-weight:600;color:var(--m-p)}.cv-area{font-size:11px;color:var(--m-onv)}
.cvm-none{padding:4px 20px 16px;font-size:12.5px;color:var(--m-err)}
@container ds (max-width: 1000px){.cv-grid{columns:1}}
@container ds (max-width: 700px){.cvr{flex-wrap:wrap}.cv-side{width:auto;flex:1 0 100%;flex-direction:row;align-items:baseline;gap:8px;text-align:start;padding-inline-start:17px}}`;
  const body = `${stats}<p class="m-bodyS m-v" style="margin:0">Rows come from the coverage files and the core spec, so they stay in English.</p><div class="cv-grid no-tr" translate="no" lang="en" dir="auto">${all.map(modHtml).join('')}</div>`;
  const h = process.env.COV_H ? +process.env.COV_H : 6000;
  build('DS-Coverage.dc.html', { title: 'Lumen Android · Coverage', h, extraCss: css, body: board({ wordsOk: true, title: 'Coverage', intro: 'Every module of the Inkstead core and where its capabilities live on Android phones and tablets. Built from the coverage files of both screen roles each time it is generated.', body }) });
  console.log('coverage board:', rows.length, 'rows,', mods.length, 'modules,', unplaced.length, 'without a place', missing.length ? '; missing ' + missing.join(', ') : '');
  return unplaced.map((m) => m.id);
}
module.exports = { coverage };
if (require.main === module) coverage();
