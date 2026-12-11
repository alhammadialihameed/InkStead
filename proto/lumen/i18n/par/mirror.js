// node mirror.js <pairDir> [--boards a,b] [--json out.json] : Arabic vs English, element by element (same DOM path).
// Arabic is expected to be the horizontal mirror of English; content (pages, ink, PDF, ePub, code, math) keeps its
// own inside layout. Categories:
//   decor      decoration (no text, absolutely placed) neither at its English place nor at the mirrored one
//   place      UI element whose start, end or centre does not land on the mirrored English one
//   physical   UI element that stayed where it is in English instead of mirroring (expected only for the pen tray)
//   content    something inside content that got mirrored
//   vshift     element moved vertically against its parent by more than the Arabic line-height allowance
//   type       font size, weight or style differs
//   lines      wraps to another number of lines
//   clip       text cut by its box in Arabic only
//   latin      UI text left in Latin letters
'use strict';
const fs = require('fs'), path = require('path');
const dir = process.argv[2]; const args = process.argv.slice(3);
const only = args.includes('--boards') ? args[args.indexOf('--boards') + 1].split(',') : null;
const jout = args.includes('--json') ? args[args.indexOf('--json') + 1] : null;
const KEEP_LATIN = /Inkstead|iCloud|Nextcloud|WebDAV|Dropbox|Google|OneDrive|Apple|iPad|iPhone|BOOX|PDF|ePub|EPUB|Markdown|FSRS|Noteful|StarNote|GoodNotes|Notability|Obsidian|Zotero|Anki|OCR|Wi-?Fi|AirDrop|Pencil|LaTeX|JSON|CSV|ZIP|URL|SF |Inter|Caveat|Source Serif|Markazi|Naskh|Noto|AES|age|E2EE|\.md|\.pdf|\.ink|\.epub|EN|NL|AR|Lena|Tom|Vogel|Becker|Ali|Kinetic|Carnot|Thesis|Physics/;
const TABLE = require('../../kit/i18n.js').table();
const parentOf = k => k.includes('.') ? k.slice(0, k.lastIndexOf('.')) : null;
const all = []; const summary = {};
for (const f of fs.readdirSync(dir).filter(f => f.endsWith('.json')).sort()) {
  const r = JSON.parse(fs.readFileSync(path.join(dir, f))); if (only && !only.includes(r.b)) continue;
  const W = r.W;
  (r.frames.EN || []).forEach((en, fi) => {
    const ar = (r.frames.AR || [])[fi]; if (!en || !ar) return;
    const issues = [];
    const mir = b => ({ s: W - (b.x + b.w), e: W - b.x, c: W - (b.x + b.w / 2) }); // Arabic box seen in the mirror
    const off = (a, b) => { const m = mir(b); return { s: Math.abs(m.s - a.x), e: Math.abs(m.e - (a.x + a.w)), c: Math.abs(m.c - (a.x + a.w / 2)), ps: Math.abs(b.x - a.x), pe: Math.abs(b.x + b.w - a.x - a.w) }; };
    const flagged = new Set();
    // content roots: everything inside keeps its English inner layout
    const roots = Object.keys(en).filter(k => en[k].content && !(parentOf(k) && en[parentOf(k)] && en[parentOf(k)].content));
    for (const k in en) {
      const a = en[k], b = ar[k]; if (!b) continue;
      const t = (b.t || a.t || a.cls || a.tag).slice(0, 40);
      const pk = parentOf(k); const pa = pk && en[pk], pb = pk && ar[pk];
      if (a.content) {
        const rk = roots.find(x => k === x || k.startsWith(x + '.')); if (!rk || rk === k) continue;
        const ra = en[rk], rb = ar[rk]; if (!rb) continue;
        const relA = a.x - ra.x, relB = b.x - rb.x, relM = rb.x + rb.w - (b.x + b.w) ;
        if (Math.abs(relB - relA) > 3 && Math.abs(relM - relA) < 2 && a.w < ra.w - 4 && !flagged.has(rk)) { issues.push({ cat: 'content', k, t, d: Math.round(relB - relA), root: en[rk].cls }); flagged.add(rk); }
        continue;
      }
      const o = off(a, b); const best = Math.min(o.s, o.e, o.c); const phys = Math.min(o.ps, o.pe);
      // a parent that is off by the same amount explains its children
      let inherited = false;
      if (pa && pb) { const op = off(pa, pb); inherited = Math.abs(Math.min(op.s, op.e, op.c) - best) < 2 && Math.min(op.s, op.e, op.c) > 3 || flagged.has(pk); }
      if (a.decor) {
        if (best > 3 && phys > 3 && !inherited) { issues.push({ cat: 'decor', k, t: a.cls || a.tag, d: Math.round(Math.min(best, phys)), en: [a.x, a.y, a.w, a.h].map(Math.round), ar: [b.x, b.y, b.w, b.h].map(Math.round) }); flagged.add(k); }
      } else if (best > 6 && !inherited && a.w < W - 8) {
        if (phys <= 2 && Math.abs(a.x + a.w / 2 - W / 2) > 6) issues.push({ cat: 'physical', k, t, d: Math.round(best), cls: a.cls });
        else issues.push({ cat: 'place', k, t, d: Math.round(best), cls: a.cls, en: [a.x, a.w].map(Math.round), ar: [b.x, b.w].map(Math.round) });
        flagged.add(k);
      }
      if (pa && pb) {
        const dy = (b.y - pb.y) - (a.y - pa.y); const allow = Math.max(8, a.h * 0.25);
        if (a.h >= 16 && !/^(span|b|i|em|strong|small|svg)$/.test(a.tag) && Math.abs(dy) > allow && !(a.lines && b.lines && a.lines !== b.lines)) issues.push({ cat: 'vshift', k, t, d: Math.round(dy), h: Math.round(a.h) });
      }
      if (a.t && b.t) {
        if (a.fs && b.fs && Math.abs(a.fs - b.fs) > 0.2) issues.push({ cat: 'type', k, t, d: `size ${a.fs}->${b.fs}` });
        if (a.fw && b.fw && a.fw !== b.fw) issues.push({ cat: 'type', k, t, d: `weight ${a.fw}->${b.fw}` });
        if (a.fst !== b.fst) issues.push({ cat: 'type', k, t, d: `style ${a.fst}->${b.fst}` });
        if (a.lines && b.lines && a.lines !== b.lines) issues.push({ cat: 'lines', k, t, d: `${a.lines}->${b.lines}` });
        if (b.cut && !a.cut) issues.push({ cat: 'clip', k, t });
        const row = TABLE.get(b.t.replace(/\s+/g, ' ').trim());
        if (/[A-Za-z]{3}/.test(b.t) && b.t === a.t && !/[؀-ۿ]/.test(b.t) && (row && row[2] || a.ctrl && !KEEP_LATIN.test(b.t))) issues.push({ cat: 'latin', k, t: b.t, row: !!row });
      }
    }
    for (const i of issues) { i.board = `${r.dev}/${r.b}`; i.frame = fi; i.tap = fi ? (r.picks[fi - 1] || {}).t : 'first'; all.push(i); summary[i.cat] = (summary[i.cat] || 0) + 1; }
  });
}
if (jout) fs.writeFileSync(jout, JSON.stringify(all));
const by = {}; for (const i of all) { const k = i.board; (by[k] = by[k] || []).push(i); }
for (const [b, l] of Object.entries(by)) {
  const c = {}; l.forEach(i => c[i.cat] = (c[i.cat] || 0) + 1);
  console.log(b, JSON.stringify(c));
}
console.log('TOTAL', JSON.stringify(summary));
