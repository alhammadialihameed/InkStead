// node regress.js <baseDir> <nowDir> [--langs EN,NL] [--tol 0.6] : per board, frame and language, the elements whose
// box moved or resized between two pair.js runs (same DOM path), and whether the screenshot changed.
const fs = require('fs'), path = require('path'); const { execFileSync } = require('child_process');
const [A, B] = process.argv.slice(2, 4); const args = process.argv.slice(4);
const langs = (args.includes('--langs') ? args[args.indexOf('--langs') + 1] : 'EN,NL').split(',');
const tol = args.includes('--tol') ? +args[args.indexOf('--tol') + 1] : 0.6; const px = args.includes('--px');
let tot = 0, boards = 0, frames = 0, pxd = 0; const out = [];
for (const f of fs.readdirSync(B).filter(f => f.endsWith('.json'))) {
  if (!fs.existsSync(path.join(A, f))) continue; boards++;
  const a = JSON.parse(fs.readFileSync(path.join(A, f))), b = JSON.parse(fs.readFileSync(path.join(B, f)));
  for (const l of langs) (b.frames[l] || []).forEach((fb, i) => {
    const fa = (a.frames[l] || [])[i]; if (!fa || !fb) return; frames++;
    const moved = [];
    for (const k in fa) { const x = fa[k], y = fb[k]; if (!y) { moved.push(k + ' gone'); continue; }
      const d = Math.max(Math.abs(x.x - y.x), Math.abs(x.y - y.y), Math.abs(x.w - y.w), Math.abs(x.h - y.h));
      if (d > tol) { const p = k.slice(0, k.lastIndexOf('.')); const xp = fa[p], yp = fb[p];
        if (xp && yp && Math.abs((y.x - x.x) - (yp.x - xp.x)) < tol && Math.abs((y.y - x.y) - (yp.y - xp.y)) < tol && Math.abs(x.w - y.w) <= tol && Math.abs(x.h - y.h) <= tol && Math.max(Math.abs(xp.x - yp.x), Math.abs(xp.y - yp.y), Math.abs(xp.w - yp.w), Math.abs(xp.h - yp.h)) > tol) continue;
        moved.push(`${k} ${x.t || x.cls} d${d.toFixed(1)}`); } }
    for (const k in fb) if (!fa[k]) moved.push(k + ' new ' + (fb[k].t || fb[k].cls));
    let ae = '';
    if (px) { const ia = `${A}/${a.dev}-${a.b}-${l}-t${i}.png`, ib = `${B}/${b.dev}-${b.b}-${l}-t${i}.png`;
      if (fs.existsSync(ia) && fs.existsSync(ib)) { try { execFileSync('compare', ['-metric', 'AE', '-fuzz', '6%', ia, ib, 'null:'], { stdio: 'pipe' }); ae = 0; } catch (e) { ae = parseFloat(String(e.stderr)) || -1; } if (ae) pxd++; } }
    if (moved.length || ae) { tot += moved.length; out.push(`${a.dev}/${a.b} ${l} t${i}: ${moved.length} box changes${ae !== '' ? ', ' + ae + ' px differ' : ''}${moved.length ? '\n     ' + moved.slice(0, 8).join('\n     ') : ''}`); }
  });
}
console.log(out.join('\n')); console.log(`boards ${boards} frames ${frames} box changes ${tot}${px ? ' frames with pixel change ' + pxd : ''}`);
