// Compares two compare.js reports: lists issues present now that were not in the baseline (per render, per tap).
'use strict';
const fs = require('fs');
const [a, b] = process.argv.slice(2).map(f => JSON.parse(fs.readFileSync(f, 'utf8')));
const key = i => `${i.kind}|${i.k}|${i.t || ''}`;
let added = 0, removed = 0, errs = 0;
for (const r of Object.keys(b)) {
  const fa = (a[r] || { frames: [] }).frames, fb = b[r].frames;
  errs += (b[r].errors || []).length;
  for (const f of fb) {
    const base = fa.find(x => x.tap === f.tap); const old = new Set((base ? base.issues : []).map(key));
    const now = new Set(f.issues.map(key));
    for (const i of f.issues) if (!old.has(key(i))) { added++; console.log('NEW', r, f.tap, JSON.stringify(i)); }
    for (const k of old) if (!now.has(k)) removed++;
  }
}
console.log(`renders ${Object.keys(b).length} new ${added} gone ${removed} page errors ${errs}`);
