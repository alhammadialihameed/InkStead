// node peek.js out dev board lang tapKey|first key1,key2 : screenshot + text/box of keys (and their parent row)
'use strict';
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const puppeteer = require(R + '/node_modules/puppeteer-core');
const path = require('path'), fs = require('fs'), http = require('http');
const P = path.resolve(__dirname, '..', 'project'); const RT = path.join(R, 'dc-runtime.js');
const [out, dev, board, lang, tap, keys] = process.argv.slice(2);
const SIZE = { ipad: [1180, 820], iphone: [402, 874] };
const server = http.createServer((req, res) => { const u = new URL(req.url, 'http://x'); const p = decodeURIComponent(u.pathname);
  if (p.endsWith('/support.js')) return fs.readFile(RT, (e, d) => { res.writeHead(200, { 'content-type': 'text/javascript' }); res.end(d); });
  fs.readFile(path.join(P, p), 'utf8', (e, d) => { if (e) { res.writeHead(404); return res.end(); } const l = u.searchParams.get('lang'); if (l) d = d.replace(/("language":\{"editor":"enum","options":\["EN","NL","AR","Pseudo"\],"default":")[A-Za-z]+"/, `$1${l}"`); res.writeHead(200, { 'content-type': 'text/html' }); res.end(d); }); }).listen(0);
(async () => {
  const exe = path.join(R, 'chrome/chrome-headless-shell-linux64/chrome-headless-shell');
  const b = await puppeteer.launch({ executablePath: exe, args: ['--no-sandbox', '--font-render-hinting=none'], env: { ...process.env, LD_LIBRARY_PATH: R + '/libs' } });
  const page = await b.newPage(); page.on('console', async m => { if (m.type() === 'error') console.log('CONSOLE', m.text(), (await Promise.all(m.args().map(a => a.evaluate(x => x && x.stack ? x.stack : String(x)).catch(() => '')))).join(' ').slice(0, 400)); }); page.on('pageerror', e => console.log('PAGEERR', e.message)); const [w, h] = SIZE[dev]; await page.setViewport({ width: w, height: h, deviceScaleFactor: 2 });
  for (const lg of lang.split(',')) {
    await page.goto(`http://127.0.0.1:${server.address().port}/${dev}/${board}.dc.html?lang=${lg}`, { waitUntil: 'networkidle0' }); await page.evaluate(() => document.fonts.ready); await new Promise(r => setTimeout(r, 400));
    if (tap !== 'first') { const c = await page.evaluate(k => { let e = document.querySelector('.lm'); for (const i of k.split('.')) e = e && e.children[+i]; const r = e.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; }, tap); await page.mouse.click(c[0], c[1]); await new Promise(r => setTimeout(r, 600)); }
    await page.screenshot({ path: `${out}-${lg}.png` });
    if (keys && keys.startsWith("JS:")) console.log(lg, JSON.stringify(await page.evaluate(keys.slice(3))));
    else if (keys) console.log(lg, JSON.stringify(await page.evaluate(ks => ks.split(",").map(k => { let e = document.querySelector(".lm"); for (const i of k.split(".")) e = e && e.children[+i]; if (!e) return null; const r = e.getBoundingClientRect(); return { k, cls: e.className, w: Math.round(r.width), h: Math.round(r.height), t: e.innerText.slice(0, 160), html: e.outerHTML.slice(0, 600) }; }), keys)));
  }
  await b.close(); server.close();
})();
