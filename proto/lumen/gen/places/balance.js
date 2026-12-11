// Review helper: reports unbalanced tags in the <x-dc> markup of built artboards.
const fs = require('fs');
const VOID = new Set(['br', 'img', 'input', 'hr', 'meta', 'link', 'source', 'col', 'area', 'base', 'wbr', 'path', 'rect', 'circle', 'line', 'polyline', 'polygon', 'ellipse', 'stop', 'use']);
for (const f of process.argv.slice(2)) {
  const src = fs.readFileSync(f, 'utf8'); const m = src.match(/<x-dc[^>]*>([\s\S]*)<\/x-dc>/); const html = m ? m[1] : src;
  const st = []; const re = /<(\/?)([a-zA-Z][\w-]*)([^>]*?)(\/?)>/g; let r, bad = 0;
  while ((r = re.exec(html))) { const [, close, tag0, , self] = r; const tag = tag0.toLowerCase();
    if (self || (VOID.has(tag) && !close)) continue; if (VOID.has(tag) && close) continue;
    if (!close) st.push([tag, r.index]); else { const top = st.pop(); if (!top || top[0] !== tag) { console.log(f.split('/').slice(-2).join('/'), 'mismatch </' + tag + '> vs <' + (top && top[0]) + '> at', r.index, JSON.stringify(html.slice(Math.max(0, r.index - 160), r.index + 20))); bad++; if (top) st.push(top); if (bad > 2) break; } } }
  if (!bad) console.log(f.split('/').slice(-2).join('/'), st.length ? 'unclosed ' + st.map((x) => x[0]).slice(-4).join(',') : 'ok');
}
