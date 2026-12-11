// SPDX-License-Identifier: GPL-3.0-or-later
// Build the Places screen boards. node gen/screens-places/all.js [Area ...]
'use strict';
const fs = require('fs'), path = require('path');
const AREAS = ['firstrun', 'library', 'today', 'search', 'settings', 'sync', 'share', 'import', 'extras', 'ai', 'tasks'];
const pick = process.argv.slice(2).map((s) => s.toLowerCase());
let rows = []; const built = [];
for (const a of AREAS) {
  if (!fs.existsSync(path.join(__dirname, a + '.js'))) { console.log('missing area', a); continue; }
  const m = require('./' + a + '.js');
  if (!pick.length || pick.includes(a)) for (const d of ['phone', 'tablet'].concat(m.portrait ? ['tabletP'] : [])) { m.build(d); built.push([a, d]); }
  rows = rows.concat(m.coverage);
}
const out = path.join(__dirname, '../../out/coverage-places.json');
if (!pick.length) fs.writeFileSync(out, JSON.stringify(rows, null, 1));
console.log('boards', built.length, 'coverage rows', rows.length);
