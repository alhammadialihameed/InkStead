// Close-up shots of the first buttons on a board, in English and Arabic (optical centering check).
'use strict';
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const puppeteer = require(R + '/node_modules/puppeteer-core');
const path = require('path'), fs = require('fs'), http = require('http');
const P = path.resolve(__dirname, '..', 'project'); const RT = path.join(R, 'dc-runtime.js');
const [file, out] = process.argv.slice(2);
const server = http.createServer((req, res) => { const u = new URL(req.url, 'http://x'); const p = decodeURIComponent(u.pathname);
  if (p.endsWith('/support.js')) return fs.readFile(RT, (e, d) => { res.writeHead(200, { 'content-type': 'text/javascript' }); res.end(d); });
  fs.readFile(path.join(P, p), 'utf8', (e, d) => { if (e) { res.writeHead(404); return res.end(); } const l = u.searchParams.get('lang'); d = d.replace(/("language":\{"editor":"enum","options":\["EN","NL","AR","Pseudo"\],"default":")[A-Za-z]+"/, `$1${l}"`); res.writeHead(200, { 'content-type': 'text/html' }); res.end(d); }); }).listen(0);
(async () => {
  const b = await puppeteer.launch({ executablePath: path.join(R, 'chrome/chrome-headless-shell-linux64/chrome-headless-shell'), args: ['--no-sandbox'], env: { ...process.env, LD_LIBRARY_PATH: R + '/libs' } });
  const page = await b.newPage(); await page.setViewport({ width: 1440, height: 1000, deviceScaleFactor: 3 });
  for (const l of ['EN', 'AR']) {
    await page.goto(`http://127.0.0.1:${server.address().port}/${file}?lang=${l}`, { waitUntil: 'networkidle0' }); await page.evaluate(() => document.fonts.ready);
    const els = await page.$$('.btn'); for (let i = 0; i < Math.min(4, els.length); i++) await els[i].screenshot({ path: `${out}-${l}-${i}.png` });
  }
  await b.close(); server.close();
})();
