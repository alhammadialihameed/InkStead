// node dbg.js <file> <w> <h> <stepsJSON> <expr> : runs steps (click selector/text/drag/wait) then evaluates expr in page
const puppeteer = require('/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render/node_modules/puppeteer-core');
const path = require('path'), fs = require('fs'), http = require('http');
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
(async () => {
  const [file, w, h, steps, expr] = process.argv.slice(2); const dir = path.dirname(path.resolve(file));
  const server = http.createServer((req, res) => { const p = decodeURIComponent(req.url.split('?')[0]); const f = p.endsWith('/support.js') ? R + '/dc-runtime.js' : path.join(dir, p); fs.readFile(f, (e, d) => { if (e) { res.writeHead(404); return res.end(); } res.writeHead(200, { 'content-type': f.endsWith('.js') ? 'text/javascript' : 'text/html' }); res.end(d); }); }).listen(0);
  const browser = await puppeteer.launch({ executablePath: R + '/chrome/chrome-headless-shell-linux64/chrome-headless-shell', args: ['--no-sandbox'], env: { ...process.env, LD_LIBRARY_PATH: R + '/libs' } });
  const page = await browser.newPage(); await page.setViewport({ width: +w, height: +h }); page.on('pageerror', e => console.log('ERR', e.message));
  await page.goto(`http://127.0.0.1:${server.address().port}/` + path.basename(file), { waitUntil: 'networkidle0' }); await new Promise(r => setTimeout(r, 1500));
  for (const s of JSON.parse(steps)) {
    if (s.click) await page.click(s.click); else if (s.drag) { await page.mouse.move(...s.drag[0]); await page.mouse.down(); for (const q of s.drag.slice(1)) await page.mouse.move(q[0], q[1], { steps: 5 }); await page.mouse.up(); }
    else if (s.text) { const ok = await page.evaluate(t => { const el = [...document.querySelectorAll('button,a,[role],label,div,span')].find(e => e.offsetParent !== null && (e.getAttribute('aria-label') === t || e.textContent.trim() === t)); if (el) el.click(); return !!el; }, s.text); if (!ok) console.log('miss', s.text); }
    await new Promise(r => setTimeout(r, s.wait || 400));
  }
  console.log(await page.evaluate(expr));
  await browser.close(); server.close();
})();
