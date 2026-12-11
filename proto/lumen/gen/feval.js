// node feval.js <file> <w> <h> '<steps json>' '<js expression>' : runs play.js-style steps, then prints the expression's JSON value.
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const puppeteer = require(R + '/node_modules/puppeteer-core');
const path = require('path'), fs = require('fs'), http = require('http');
(async () => {
  const [file, w, h, stepsArg, expr] = process.argv.slice(2); const dir = path.dirname(path.resolve(file));
  const server = http.createServer((req, res) => { const p = decodeURIComponent(req.url.split('?')[0]); const f = p.endsWith('/support.js') ? R + '/dc-runtime.js' : path.join(dir, p); fs.readFile(f, (e, d) => { if (e) { res.writeHead(404); return res.end(); } res.writeHead(200, { 'content-type': f.endsWith('.js') ? 'text/javascript' : 'text/html' }); res.end(d); }); }).listen(0);
  const browser = await puppeteer.launch({ executablePath: R + '/chrome/chrome-headless-shell-linux64/chrome-headless-shell', args: ['--no-sandbox'], env: { ...process.env, LD_LIBRARY_PATH: R + '/libs' } });
  const page = await browser.newPage(); await page.setViewport({ width: +w, height: +h }); const errs = [];
  page.on('pageerror', e => errs.push('pageerror: ' + e.message)); page.on('console', m => { if (m.type() === 'error') errs.push(m.text()); });
  await page.goto(`http://127.0.0.1:${server.address().port}/` + path.basename(file), { waitUntil: 'networkidle0' }); await new Promise(r => setTimeout(r, 900));
  for (const s of JSON.parse(stepsArg || '[]')) {
    if (s.click) await page.click(s.click).catch(e => errs.push('miss ' + s.click));
    else if (s.text) { const ok = await page.evaluate(t => { const els = [...document.querySelectorAll('button,a,[role],input,label,summary,li,div,span')]; const el = els.find(e => e.offsetParent !== null && (e.getAttribute('aria-label') === t || e.textContent.trim() === t)) || els.find(e => e.offsetParent !== null && e.textContent.trim().startsWith(t)); if (!el) return false; el.scrollIntoView({ block: 'nearest' }); const r = el.getBoundingClientRect(); window.__pt = [r.x + r.width / 2, r.y + r.height / 2]; return true; }, s.text); if (!ok) { errs.push('text not found: ' + s.text); continue; } const [x, y] = await page.evaluate(() => window.__pt); await page.mouse.click(x, y); }
    else if (s.drag) { const p = s.drag; await page.mouse.move(p[0][0], p[0][1]); await page.mouse.down(); for (const q of p.slice(1)) await page.mouse.move(q[0], q[1], { steps: 6 }); await page.mouse.up(); }
    else if (s.down) { await page.mouse.move(s.down[0], s.down[1]); await page.mouse.down(); } else if (s.move) await page.mouse.move(s.move[0], s.move[1], { steps: 8 }); else if (s.up) await page.mouse.up();
    else if (s.type) await page.keyboard.type(s.type); else if (s.key) await page.keyboard.press(s.key);
    await new Promise(r => setTimeout(r, s.wait || 450));
  }
  const v = await page.evaluate(expr); console.log(JSON.stringify(v, null, 1)); if (errs.length) console.log('ERR', errs.join('\n'));
  await browser.close(); server.close();
})();
