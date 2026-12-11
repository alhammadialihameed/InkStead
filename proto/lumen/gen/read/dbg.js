// node dbg.js file w h steps.json "js expr" : run play steps then evaluate an expression and print it.
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const puppeteer = require(R + '/node_modules/puppeteer-core'); const path = require('path'), fs = require('fs'), http = require('http');
(async () => {
  const [file, w, h, steps, expr] = process.argv.slice(2); const dir = path.dirname(path.resolve(file));
  const srv = http.createServer((q, r) => { const p = q.url.split('?')[0]; const f = p.endsWith('/support.js') ? R + '/dc-runtime.js' : path.join(dir, decodeURIComponent(p)); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); return r.end(); } r.writeHead(200, { 'content-type': f.endsWith('.js') ? 'text/javascript' : 'text/html' }); r.end(d); }); }).listen(0);
  const b = await puppeteer.launch({ executablePath: R + '/chrome/chrome-headless-shell-linux64/chrome-headless-shell', args: ['--no-sandbox'], env: { ...process.env, LD_LIBRARY_PATH: R + '/libs' } });
  const p = await b.newPage(); p.on('console', (m) => console.log('console:', m.text())); p.on('pageerror', (e) => console.log('err', e.message));
  await p.setViewport({ width: +w, height: +h }); await p.goto(`http://127.0.0.1:${srv.address().port}/` + path.basename(file), { waitUntil: 'networkidle0' }); await new Promise((r) => setTimeout(r, 700));
  for (const s of JSON.parse(steps)) {
    if (s.text) { const pt = await p.evaluate((t) => { const el = [...document.querySelectorAll('button,a,input,label')].find((e) => e.offsetParent && (e.getAttribute('aria-label') === t || e.textContent.trim() === t)); if (!el) return null; const r = el.getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2]; }, s.text); if (!pt) console.log('nf', s.text); else await p.mouse.click(pt[0], pt[1]); }
    if (s.hold) { await p.mouse.move(s.hold[0], s.hold[1]); await p.mouse.down(); await new Promise((r) => setTimeout(r, s.hold[2])); if (s.holdShot) await p.screenshot({ path: s.holdShot }); await p.mouse.up(); }
    if (s.drag) { await p.mouse.move(s.drag[0][0], s.drag[0][1]); await p.mouse.down(); for (const q of s.drag.slice(1)) await p.mouse.move(q[0], q[1], { steps: 6 }); await p.mouse.up(); }
    if (s.click) await p.click(s.click); if (s.type) await p.keyboard.type(s.type); await new Promise((r) => setTimeout(r, s.wait || 500)); if (s.shot) await p.screenshot({ path: s.shot });
  }
  console.log(await p.evaluate(expr)); if (process.env.SHOT) await p.screenshot({ path: process.env.SHOT }); await b.close(); srv.close();
})();
