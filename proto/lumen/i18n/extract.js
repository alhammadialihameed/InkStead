// Collect candidate UI strings from generated device boards: text nodes, label attributes, and logic literals.
'use strict';
const fs = require('fs'), path = require('path');
const P = path.join(__dirname, '..');
const files = [];
for (const d of ['ipad', 'iphone']) for (const f of fs.readdirSync(P + '/project/' + d)) if (f.endsWith('.dc.html') && !f.startsWith('_')) files.push(d + '/' + f);
const text = new Map(), attr = new Map(), lit = new Map();
const add = (m, s, f) => { s = s.replace(/\s+/g, ' ').trim(); if (!s || !/\p{L}/u.test(s) || /\{\{/.test(s)) return; const e = m.get(s) || new Set(); e.add(f); m.set(s, e); };
for (const f of files) {
  const html = fs.readFileSync(P + '/project/' + f, 'utf8');
  let x = html.slice(html.indexOf('<x-dc>'), html.indexOf('</x-dc>'));
  x = x.replace(/<helmet>[\s\S]*?<\/helmet>/, '').replace(/<svg[\s\S]*?<\/svg>/g, '<svg/>');
  const re = />([^<]+)</g; let m;
  while ((m = re.exec(x))) add(text, m[1].replace(/&amp;/g, '&').replace(/&nbsp;/g, ' ').replace(/&#39;/g, "'").replace(/&quot;/g, '"'), f);
  const ra = /\b(aria-label|placeholder|title)="([^"]*)"/g;
  while ((m = ra.exec(x))) add(attr, m[2], f);
  const scr = html.slice(html.indexOf('data-dc-script'));
  const rl = /'((?:[^'\\\n]|\\.){2,160})'|"((?:[^"\\\n]|\\.){2,160})"|`([^`$\n]{2,160})`/g;
  while ((m = rl.exec(scr))) { const s = m[1] || m[2] || m[3]; if (/^[A-Z0-9][^;{}<>=]*[a-z][^;{}<>=]*$/.test(s) && !/^[A-Z][a-zA-Z]+$/.test(s) || /^[A-Z][a-z]+$/.test(s)) add(lit, s, f); }
}
const dump = (m, n) => { const a = [...m.entries()].map(([s, fs]) => ({ s, n: fs.size, f: [...fs].slice(0, 3) })); fs.writeFileSync(__dirname + '/cand-' + n + '.json', JSON.stringify(a, null, 0)); console.log(n, a.length, a.reduce((t, x) => t + x.s.length, 0) + ' chars'); };
dump(text, 'text'); dump(attr, 'attr'); dump(lit, 'lit');
const all = new Set([...text.keys(), ...attr.keys(), ...lit.keys()]); console.log('union', all.size, [...all].reduce((t, s) => t + s.length, 0) + ' chars');
