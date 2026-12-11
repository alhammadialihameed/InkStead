// node fonts.js <dir> [--on] : flags text drawn with a serif it did not ask for; with --on also Latin text not drawn
// in the first family it declares (a weight the web font does not ship resolving to another face).
const fs = require('fs'), path = require('path'); const dir = process.argv[2]; const on = process.argv.includes('--on');
const SERIF = /DejaVu Serif|Nimbus Roman|Liberation Serif|Times|C059|P052|Noto Serif|Tinos|URW Bookman|Z003/i;
const rows = {};
for (const f of fs.readdirSync(dir).filter(f => f.endsWith('.json'))) {
  const r = JSON.parse(fs.readFileSync(path.join(dir, f)));
  for (const [lang, list] of Object.entries(r.fonts || {})) for (const s of list) {
    const [, fam, w, st, sc, txt] = s.sig.split('|'); const first = fam.split(',')[0].trim().replace(/"/g, '');
    const wantsSerif = /cursive\s*$/.test(fam) || /Source Serif|Georgia|serif$|Markazi|Naskh|Arabic Read/.test(first) || /(^|,)\s*serif\s*$/.test(fam);
    let bad = s.used.filter(u => SERIF.test(u) && !wantsSerif);
    if (on && sc.includes('L') && !/Inkstead|SF Mono|ui-monospace|monospace|system-ui|-apple-system/.test(first)) {
      const lat = s.used.filter(u => !/Noto Sans Arabic|Markazi|Naskh/.test(u));
      if (!lat.some(u => u.split('*')[0] === first)) bad = bad.concat(lat.map(u => 'not ' + first + ': ' + u));
    }
    if (!bad.length) continue;
    const k = `${fam} ${w} ${st} ${sc} -> ${[...new Set(bad)].join(' ')}`; (rows[k] = rows[k] || new Set()).add(`${lang}:${r.dev}/${r.b} "${txt}"`);
  }
}
for (const [k, v] of Object.entries(rows)) console.log(k, '\n   ', [...v].slice(0, 6).join(' | '), v.size > 6 ? `(+${v.size - 6})` : '');
console.log('font fallbacks:', Object.keys(rows).length);
