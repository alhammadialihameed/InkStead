// node untr.js <pairDir> : interface text that is identical in EN and AR and holds Latin words (candidates for
// missing translation rows). Content (pages, ink, code) and decoration are left out; names show up too, judge by eye.
'use strict';
const fs = require('fs'), path = require('path');
const dir = process.argv[2]; const seen = new Map();
for (const f of fs.readdirSync(dir).filter(f => f.endsWith('.json') && !f.startsWith('.'))) {
  const j = JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8')); if (!j.frames || !j.frames.AR) continue;
  j.frames.AR.forEach((ar, i) => { const en = j.frames.EN[i] || {};
    for (const [k, a] of Object.entries(ar)) {
      if (!a.t || a.content || a.decor || !a.lines) continue;
      if (!/[A-Za-z]{3,}/.test(a.t) || /[؀-ۿ]/.test(a.t)) continue;
      if (!en[k] || en[k].t !== a.t) continue;
      const key = a.t.slice(0, 80); const s = seen.get(key) || new Set(); s.add(j.dev + '/' + j.b); seen.set(key, s);
    }
  });
}
[...seen].sort((a, b) => b[1].size - a[1].size).forEach(([t, s]) => console.log(`${t}\t${[...s].slice(0, 4).join(',')}${s.size > 4 ? ' +' + (s.size - 4) : ''}`));
