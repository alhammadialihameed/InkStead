// Prints how tall each DS board's content really is on the canvas (EN), and the lowest elements.
'use strict';
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const puppeteer = require(R + '/node_modules/puppeteer-core');
const path = require('path'), fs = require('fs'), http = require('http');
const P = path.resolve(__dirname, '..', 'project'); const RT = path.join(R, 'dc-runtime.js');
const boards = process.argv.slice(2); const lang = process.env.LANG_ || 'EN';
const server = http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x'); const p = decodeURIComponent(u.pathname);
  if (p.endsWith('/support.js')) return fs.readFile(RT, (e, d) => { res.writeHead(200, { 'content-type': 'text/javascript' }); res.end(d); });
  fs.readFile(path.join(P, p), 'utf8', (e, d) => { if (e) { res.writeHead(404); return res.end(); }
    d = d.replace(/("language":\{"editor":"enum","options":\["EN","NL","AR","Pseudo"\],"default":")[A-Za-z]+"/, `$1${lang}"`);
    res.writeHead(200, { 'content-type': 'text/html' }); res.end(d); });
}).listen(0);
(async () => {
  const browser = await puppeteer.launch({ executablePath: path.join(R, 'chrome/chrome-headless-shell-linux64/chrome-headless-shell'), args: ['--no-sandbox'], env: { ...process.env, LD_LIBRARY_PATH: path.join(R, 'libs') } });
  const page = await browser.newPage(); await page.setViewport({ width: 1440, height: 1000 });
  for (const b of boards) {
    await page.goto(`http://127.0.0.1:${server.address().port}/system/${b}.dc.html`, { waitUntil: 'networkidle0' });
    await page.evaluate(() => document.fonts.ready); await new Promise((r) => setTimeout(r, 300));
    const r = await page.evaluate(() => { const root = document.querySelector('.lm'); const t = root.getBoundingClientRect().top; const H = root.getBoundingClientRect().height; const list = [];
      for (const el of root.querySelectorAll('.ds-main *')) { if (el.closest('.ds-mini,svg')) continue; const r = el.getBoundingClientRect(); if (r.height > 0) list.push([Math.round(r.bottom - t), (el.className && el.className.baseVal === undefined ? el.className : '').slice(0, 30) + ' ' + el.tagName + ' ' + (el.textContent || '').trim().slice(0, 30)]); }
      list.sort((a, b) => b[0] - a[0]); return { H, low: list.slice(0, 4) }; });
    console.log(b, 'artboard', r.H, 'content bottom', r.low[0] && r.low[0][0]); r.low.forEach((l) => console.log('   ', l.join(' | ')));
  }
  await browser.close(); server.close();
})();
