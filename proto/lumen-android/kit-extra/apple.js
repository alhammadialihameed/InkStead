// SPDX-License-Identifier: GPL-3.0-or-later
// Read-only loader for the Apple Lumen generators (proto/lumen/gen/<role>/<area>.js). The Android boards reuse their
// data, content markup (pages, spreads, slides) and content CSS so both platforms show the same notes. The source is
// compiled in memory with its trailing build calls removed and every top-level name exported; nothing is written.
'use strict';
const fs = require('fs');
const path = require('path');
const Module = require('module');
const APPLE_GEN = path.resolve(__dirname, '../../lumen/gen');
const cache = new Map();
function apple(rel) {
  if (cache.has(rel)) return cache.get(rel);
  const file = path.join(APPLE_GEN, rel + '.js');
  let src = fs.readFileSync(file, 'utf8');
  { const i = src.lastIndexOf("\nfor (const dev of"); if (i > 0 && src.length - i < 3000 && /\nfor \(const dev of[^\n]*\{\s*$/m.test(src.slice(i, i + 200))) src = src.slice(0, i); }
  src = src.replace(/^build\('(ipad|iphone)'\);\s*$/gm, '').replace(/^for \(const dev of \[[^\]]*\]\)[^\n]*$/gm, '');
  const names = new Set();
  for (const m of src.matchAll(/^(?:async\s+)?(?:function\*?|const|let|class)\s+([A-Za-z_$][\w$]*)/gm)) names.add(m[1]);
  for (const m of src.matchAll(/^const \{([^}]*)\}\s*=/gm)) m[1].split(',').forEach((x) => { const n = x.split(':').pop().trim(); if (/^[A-Za-z_$][\w$]*$/.test(n)) names.add(n); });
  src += `\nmodule.exports = { ${[...names].join(', ')} };\n`;
  const m = new Module(file, module);
  m.filename = file; m.paths = Module._nodeModulePaths(path.dirname(file));
  m._compile(src, file);
  cache.set(rel, m.exports);
  return m.exports;
}
module.exports = { apple, APPLE_GEN };
