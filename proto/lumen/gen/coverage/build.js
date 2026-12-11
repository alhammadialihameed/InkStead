// SPDX-License-Identifier: GPL-3.0-or-later
// Coverage board: every core module from briefs/core-features.md with the places in Lumen where its
// capabilities live, read from every coverage/*.json at generation time. Rerun after any worker updates
// its JSON: `node gen/coverage/build.js`. Missing JSON files are listed on the board, not fatal.
'use strict';
const fs = require('fs');
const path = require('path');
const { page, S, icon, OUT, header, THEME_VALS } = require('../foundation/common');

const ROOT = path.join(__dirname, '../..');
const BRIEF = path.join(ROOT, '../../briefs/core-features.md');
const COV = path.join(ROOT, 'coverage');
const AREAS = [['places', 'Places'], ['ink', 'Ink'], ['read', 'Read'], ['foundation', 'Foundation']];
const W = 1440, H = 1500;

const esc = (t) => String(t == null ? '' : t).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/\{/g, '&#123;').replace(/\}/g, '&#125;');
const plain = (t) => t.replace(/\*\*|`/g, '').replace(/\s+/g, ' ').trim();

// ---- core modules from the brief ----
function modules() {
  const md = fs.readFileSync(BRIEF, 'utf8');
  const sec1 = md.slice(md.indexOf('## 1.'), md.indexOf('\n## 2.'));
  const out = [];
  sec1.split('\n### ').slice(1).forEach((block) => {
    const lines = block.split('\n');
    const head = lines[0].trim();
    const id = head.split(/[\s(]/)[0];
    const note = (/\(([^)]*)\)/.exec(head) || [])[1] || '';
    const bullets = lines.filter((l) => l.startsWith('- ')).map((l) => plain(l.slice(2)));
    let first = bullets[0] || '';
    if (first.length > 170) first = first.slice(0, first.lastIndexOf(' ', 166)) + '…';
    out.push({ id, note, first, bullets: bullets.length });
  });
  return out;
}

// Map a row's free-text `core` field to the modules it names. A row that names two modules ("ink, canvas")
// counts for both; the totals count each row once.
const ALIAS = { fsrs: 'study', pdf: 'document', epub: 'document', scan: 'document', storage: 'library', markdown: 'library', e2ee: 'encryption',
  crypto: 'encryption', secretstore: 'secrets', share: 'collab', tts: 'ai', transcription: 'speech', yrs: 'sync', templates: 'knowledge',
  formats: 'paper', tidy: 'canvas', aids: 'canvas', arbiter: 'touch', transcribe: 'speech', lan: 'transport', export: 'exchange' };
function modulesOf(core, ids) {
  const toks = String(core || '').toLowerCase().split(/[^a-z_]+/).filter(Boolean);
  const out = [];
  for (const t of toks) { const m = ids.has(t) ? t : ALIAS[t] && ids.has(ALIAS[t]) ? ALIAS[t] : null; if (m && !out.includes(m)) out.push(m); }
  return out.length ? out : ['shell'];
}
const where = (a) => {
  if (!a) return '';
  const [dev, name] = String(a).split('/');
  const d = dev === 'ipad|iphone' ? 'iPad + iPhone' : dev === 'ipad' ? 'iPad' : dev === 'iphone' ? 'iPhone' : dev === 'system' ? 'System' : dev === 'motion' ? 'Motion' : dev;
  return `${name || ''} · ${d}`;
};
const linkOf = (a) => {
  if (!a) return null;
  const [dev, name] = String(a).split('/');
  const d = dev === 'ipad|iphone' ? 'ipad' : dev;
  return /^[A-Za-z_]+$/.test(name || '') && ['ipad', 'iphone', 'system', 'motion'].includes(d) ? `/${d}/${name}.dc.html` : null;
};

function build() {
  const mods = modules();
  const ids = new Set(mods.map((m) => m.id));
  const rows = [], missing = [];
  AREAS.forEach(([k]) => {
    const f = path.join(COV, k + '.json');
    if (!fs.existsSync(f)) { missing.push(k); return; }
    let a; try { a = JSON.parse(fs.readFileSync(f, 'utf8')); } catch (e) { missing.push(k + ' (unreadable)'); return; }
    (Array.isArray(a) ? a : []).forEach((r) => rows.push(Object.assign({}, r, { area: k, mods: modulesOf(r.core, ids) })));
  });
  const all = mods.concat([{ id: 'shell', note: 'platform shell', first: 'Navigation, sheets, toasts, motion and other parts of the app shell that no core module owns.', bullets: 0 }]);
  const by = {}; all.forEach((m) => { by[m.id] = []; }); rows.forEach((r) => r.mods.forEach((m) => by[m].push(r)));

  // Pre-computed counts and empty-combination classes for the CSS filters.
  const COMBOS = [];
  ['all'].concat(AREAS.map((a) => a[0])).forEach((a) => ['all', 'placed', 'gap'].forEach((s) => COMBOS.push([a, s])));
  const fits = (r, a, s) => (a === 'all' || r.area === a) && (s === 'all' || (s === 'gap' ? !r.artboard : !!r.artboard));
  const counts = {}; COMBOS.forEach(([a, s]) => { const rr = rows.filter((r) => fits(r, a, s)); counts[a + '_' + s] = { n: rr.length, mods: all.filter((m) => by[m.id].some((r) => fits(r, a, s))).length }; });
  const unplaced = mods.filter((m) => !by[m.id].some((r) => r.artboard));

  const rowHtml = (r) => {
    const href = linkOf(r.artboard);
    const place = r.artboard ? (href ? `<a class="cv-where no-tr" lang="en" dir="auto" href="${href}">${esc(where(r.artboard))}</a>` : `<span class="cv-where no-tr" lang="en" dir="auto">${esc(where(r.artboard))}</span>`) : '<span class="cv-where gap">Not placed</span>';
    return `<div class="cvr a-${r.area}${r.artboard ? '' : ' gap'}"><span class="cv-dot"></span><div class="cv-main no-tr" lang="en" dir="auto"><div class="cv-cap">${esc(r.capability)}</div><div class="cv-how">${esc(r.how)}</div></div><div class="cv-side">${place}<span class="cv-area">${AREAS.find((a) => a[0] === r.area)[1]}</span></div></div>`;
  };
  const modHtml = (m) => {
    const list = by[m.id];
    const empty = COMBOS.filter(([a, s]) => !list.some((r) => fits(r, a, s))).map(([a, s]) => `e-${a}-${s}`).join(' ');
    const placed = list.filter((r) => r.artboard).length, gaps = list.length - placed;
    const status = !list.length ? '<span class="badge-cv warn">No place yet</span>' : !placed ? '<span class="badge-cv warn">Only gaps</span>' : gaps ? `<span class="badge-cv"><span class="amt"><span class="num">${placed}</span> <span>placed</span></span> · <span class="amt"><span class="num">${gaps}</span> <span>open</span></span></span>` : `<span class="badge-cv ok"><span class="amt"><span class="num">${placed}</span> <span>placed</span></span></span>`;
    return `<section class="cvm ${m.id === 'shell' || list.length ? '' : 'cv-none'} ${empty}" id="m-${m.id}"><header class="cvm-h"><div><div class="cvm-name no-tr" lang="en" dir="auto">${esc(m.id)}<span class="sec">${esc(m.note)}</span></div><div class="cvm-desc no-tr" lang="en" dir="auto">${esc(m.first)}</div></div>${status}</header>
${list.length ? `<div class="cvm-rows">${list.map(rowHtml).join('')}</div>` : '<div class="cvm-none">No coverage row names this module yet.</div>'}</section>`;
  };

  const chips = (key, items) => S.segmented(items.map(([v, l]) => ({ label: l, on: key + '_' + v, onClick: 'set_' + key + '_' + v })), { small: true });
  const filterBar = `<div class="cv-bar">
<div class="cv-stats"><div><b class="num">{{ nRows }}</b><span>capabilities</span></div><div><b class="num">{{ nMods }}</b><span>core modules</span></div><div><b class="num ok">${rows.filter((r) => r.artboard).length}</b><span>placed in total</span></div><div><b class="num warn">${rows.filter((r) => !r.artboard).length}</b><span>open, with a reason</span></div></div>
<div class="cv-filters"><span class="t-over sec">Area</span>${chips('ar', [['all', 'All']].concat(AREAS))}<span class="t-over sec" style="margin-left:14px">Status</span>${chips('st', [['all', 'All'], ['placed', 'Placed'], ['gap', 'Open']])}</div></div>
${missing.length ? `<div class="cv-missing">${icon('hourglass', 17)}<span>Not read yet: ${missing.map((m) => `coverage/${m}.json`).join(', ')}. Run <b>node gen/coverage/build.js</b> again when it exists.</span></div>` : ''}
${unplaced.length ? `<div class="cv-missing soft">${icon('info', 17)}<span>Core modules without a placed row: <b>${unplaced.map((m) => esc(m.id)).join(', ')}</b>.</span></div>` : ''}`;

  // Filter CSS: rows by area and status, module cards hidden when empty for the active combination.
  const fcss = AREAS.map(([a]) => `.cv.f-${a} .cvr:not(.a-${a}){display:none}`).join('\n') + `
.cv.s-placed .cvr.gap{display:none}.cv.s-gap .cvr:not(.gap){display:none}
${COMBOS.map(([a, s]) => `.cv.f-${a}.s-${s} .cvm.e-${a}-${s}`).join(',')}{display:none}
.cv.f-all.s-all .cvm.cv-none{display:block}`;
  const css = `
.cv-scroll{position:absolute;left:0;right:0;top:236px;bottom:0;overflow-y:auto;padding:0 64px 60px}
/* canvas: the scroll area starts under the header control row and still ends at the board edge */
.lm[data-dev=canvas] .cv-scroll.ds-main{translate:none;top:292px}
.cv-bar{position:sticky;top:0;z-index:5;background:var(--bg);padding:14px 0 16px;display:flex;align-items:center;justify-content:space-between;gap:24px;border-bottom:.5px solid var(--sep)}
.cv-stats{display:flex;gap:30px}.cv-stats>div{display:flex;flex-direction:column}.cv-stats b{font:700 26px/30px 'Inter Tight'!important;letter-spacing:-.6px}.cv-stats span{font:500 12px Inter;color:var(--label2)}
.cv-stats b.ok{color:var(--success)}.cv-stats b.warn{color:var(--warn)}
.cv-filters{display:flex;align-items:center;gap:8px}
.cv-missing{display:flex;gap:10px;align-items:center;margin-top:14px;padding:12px 16px;border-radius:16px;background:color-mix(in srgb,var(--warn) 12%,var(--card));font:500 13.5px/19px Inter}
.cv-missing.soft{background:var(--fill)}
.cv-grid{columns:2;column-gap:24px;margin-top:20px}
.cvm{break-inside:avoid;background:var(--card);border-radius:22px;box-shadow:var(--sh-tile);margin-bottom:24px;overflow:hidden;display:block}
.cvm-h{display:flex;align-items:flex-start;justify-content:space-between;gap:14px;padding:16px 18px 12px}
.cvm-name{font:700 17px Inter;letter-spacing:-.3px;display:flex;align-items:baseline;gap:8px}.cvm-name .sec{font:500 12px Inter}
.cvm-desc{font:400 12.5px/17px Inter;color:var(--label2);margin-top:4px;max-width:470px}
.badge-cv{flex-shrink:0;height:24px;padding:0 9px;border-radius:999px;background:var(--fill);font:600 11.5px/24px Inter;color:var(--label2);white-space:nowrap}
.badge-cv.ok{background:color-mix(in srgb,var(--success) 15%,transparent);color:var(--success)}
.badge-cv.warn{background:color-mix(in srgb,var(--warn) 16%,transparent);color:var(--warn)}
.cvr{display:flex;gap:10px;padding:9px 18px;border-top:.5px solid var(--sep)}
.cv-dot{width:7px;height:7px;border-radius:50%;background:var(--success);margin-top:6px;flex-shrink:0}.cvr.gap .cv-dot{background:var(--warn)}
.cv-main{flex:1;min-width:0}.cv-cap{font:500 13.5px/18px Inter}.cv-how{font:400 12px/16px Inter;color:var(--label2);margin-top:2px}
.cv-side{width:150px;flex-shrink:0;display:flex;flex-direction:column;align-items:flex-end;gap:3px;text-align:right}
.cv-where{font:600 12px/16px Inter;color:var(--tint-text)}.cv-where.gap{color:var(--warn)}
.cv-area{font:500 11px Inter;color:var(--label3)}
.cvm-none{padding:4px 18px 16px;font:500 12.5px Inter;color:var(--warn)}
${fcss}
.cv-note{font:500 12.5px/17px Inter;margin:12px 0 0}
.cv-filters{flex-wrap:wrap}
@container ds (max-width: 1000px){.cv-grid{columns:1}.cv-bar{flex-wrap:wrap;position:relative}}
@container ds (max-width: 700px){.cv-stats{gap:18px;flex-wrap:wrap}.cvr{flex-wrap:wrap}.cv-side{width:auto;flex:1 0 100%;flex-direction:row;align-items:baseline;gap:8px;text-align:start;padding-inline-start:17px}}
.lm[data-dev=duo-h] .cvr{flex-wrap:wrap}.lm[data-dev=duo-h] .cv-side{width:auto;flex:1 0 100%;flex-direction:row;align-items:baseline;gap:8px;text-align:start;padding-inline-start:17px}
.lm[data-dev=duo-h] .cv-scroll{display:block !important}
.lm[data-dev=duo-h] .cv-grid{columns:2;column-gap:calc(var(--fold) + 2 * var(--g))}
.lm[data-dev=duo-h] .cv-bar,.lm[data-dev=duo-h] .cv-missing,.lm[data-dev=duo-h] .cv-note{width:calc(50% - var(--fold) / 2 - var(--g));flex-wrap:wrap}`;

  const body = `<div class="ds-bg" style="position:absolute;inset:0;background:var(--bg)"></div>${header('Coverage', 'Every module of the Inkstead core and where its capabilities live in Lumen. Built from the coverage files of all four roles each time it is generated. Filter by area or status.')}
<div class="cv-scroll ds-main"><div class="cv {{ fcls }}">${filterBar}<p class="cv-note sec">Rows come from the coverage files and the core spec, so they stay in English.</p><div class="cv-grid">${all.map(modHtml).join('')}</div></div></div>`;

  const keys = { ar: ['all'].concat(AREAS.map((a) => a[0])), st: ['all', 'placed', 'gap'] };
  const logic = `${THEME_VALS}
  vals() {
    const s = this.state, a = s.ar || 'all', st = s.st || 'all', C = ${JSON.stringify(counts)}, c = C[a + '_' + st];
    const v = Object.assign(this.themeVals(), { fcls: 'f-' + a + ' s-' + st, nRows: c.n, nMods: c.mods });
    const K = ${JSON.stringify(keys)};
    K.ar.forEach((k) => { v['ar_' + k] = a === k ? 'on' : ''; v['set_ar_' + k] = this.on({ ar: k }); });
    K.st.forEach((k) => { v['st_' + k] = st === k ? 'on' : ''; v['set_st_' + k] = this.on({ st: k }); });
    return v;
  }`;
  const html = page.artboard({ ds: true, title: 'Lumen · System · Coverage', w: W, h: H, body, logic, state: { ar: 'all', st: 'all' }, extraCss: css });
  page.write(path.join(OUT, 'system', 'Coverage.dc.html'), html);
  console.log('coverage board:', rows.length, 'rows,', mods.length, 'modules,', unplaced.length, 'without a placed row', missing.length ? '; missing ' + missing.join(', ') : '');
}

build();
