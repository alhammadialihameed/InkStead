// node gen/missing.js : untranslated visible strings per board (text the localizer wrapped in <bdi> because the table
// has no row), so they can be added to kit/strings/*.txt. Names and codes are listed too; skip those by hand.
'use strict';
const fs = require('fs'); const path = require('path');
const dir = path.join(__dirname, '../out/project'); const all = new Map();
for (const f of fs.readdirSync(dir).filter((x) => x.endsWith('.dc.html'))) {
  const h = fs.readFileSync(path.join(dir, f), 'utf8'); const x = h.slice(h.indexOf('<x-dc>'), h.indexOf('</x-dc>')).replace(/<style>[\s\S]*?<\/style>/g, '');
  for (const m of x.matchAll(/<bdi>([^<]*)<\/bdi>/g)) { const t = m[1].replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#39;/g, "'").trim(); if (/[A-Za-z]{2}/.test(t)) { if (!all.has(t)) all.set(t, new Set()); all.get(t).add(f.replace(/^DS-|\.dc\.html$/g, '')); } }
}
const rows = [...all].map(([t, b]) => `${[...b].join(',')}\t${t}`).sort();
fs.writeFileSync(path.join(__dirname, '../out/missing.tsv'), rows.join('\n') + '\n');
console.log(rows.length + ' strings');
