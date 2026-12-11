// node measure.js <file> <w> <h> : opens each tray panel and prints the panel content height
const puppeteer = require('/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render/node_modules/puppeteer-core');
const path = require('path'), fs = require('fs'), http = require('http');
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
(async () => {
  const [file, w, h, sel, ...tools] = process.argv.slice(2); const dir = path.dirname(path.resolve(file));
  const server = http.createServer((req, res) => { const p = decodeURIComponent(req.url.split('?')[0]); const f = p.endsWith('/support.js') ? R + '/dc-runtime.js' : path.join(dir, p); fs.readFile(f, (e, d) => { if (e) { res.writeHead(404); return res.end(); } res.writeHead(200, { 'content-type': f.endsWith('.js') ? 'text/javascript' : 'text/html' }); res.end(d); }); }).listen(0);
  const browser = await puppeteer.launch({ executablePath: R + '/chrome/chrome-headless-shell-linux64/chrome-headless-shell', args: ['--no-sandbox'], env: { ...process.env, LD_LIBRARY_PATH: R + '/libs' } });
  const page = await browser.newPage(); await page.setViewport({ width: +w, height: +h });
  await page.goto(`http://127.0.0.1:${server.address().port}/` + path.basename(file), { waitUntil: 'networkidle0' }); await new Promise(r => setTimeout(r, 1500));
  for (const t of tools) {
    const [label, clicks] = t.split(':');
    for (let i = 0; i < +(clicks || 2); i++) { await page.click(`[aria-label="${label}"]`).catch(e => console.log('miss', label)); await new Promise(r => setTimeout(r, 350)); }
    const hgt = await page.evaluate((sel) => { const el = document.querySelector(sel); return el ? Math.round(el.getBoundingClientRect().height) : -1; }, sel);
    console.log(label, hgt);
    await page.click(`[aria-label="${label}"]`).catch(() => {}); await new Promise(r => setTimeout(r, 300));
  }
  await browser.close(); server.close();
})();
