// Optical centering of text in pills and buttons: ink centre minus box centre (px, + = ink sits high), per language.
'use strict';
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const puppeteer = require(R + '/node_modules/puppeteer-core');
const path = require('path'), fs = require('fs'), http = require('http');
const P = path.resolve(__dirname, '..', 'project'); const RT = path.join(R, 'dc-runtime.js');
const [file, langs] = process.argv.slice(2);
const server = http.createServer((req, res) => { const u = new URL(req.url, 'http://x'); const p = decodeURIComponent(u.pathname);
  if (p.endsWith('/support.js')) return fs.readFile(RT, (e, d) => { res.writeHead(200, { 'content-type': 'text/javascript' }); res.end(d); });
  fs.readFile(path.join(P, p), 'utf8', (e, d) => { if (e) { res.writeHead(404); return res.end(); } const l = u.searchParams.get('lang'); d = d.replace(/("language":\{"editor":"enum","options":\["EN","NL","AR","Pseudo"\],"default":")[A-Za-z]+"/, `$1${l}"`); res.writeHead(200, { 'content-type': 'text/html' }); res.end(d); }); }).listen(0);
(async () => {
  const b = await puppeteer.launch({ executablePath: path.join(R, 'chrome/chrome-headless-shell-linux64/chrome-headless-shell'), args: ['--no-sandbox'], env: { ...process.env, LD_LIBRARY_PATH: R + '/libs' } });
  const page = await b.newPage(); await page.setViewport({ width: 1440, height: 1000 });
  for (const l of (langs || 'EN,AR').split(',')) {
    await page.goto(`http://127.0.0.1:${server.address().port}/${file}?lang=${l}`, { waitUntil: 'networkidle0' }); await page.evaluate(() => document.fonts.ready);
    const r = await page.evaluate(() => {
      const cv = document.createElement('canvas').getContext('2d'); const out = {};
      for (const el of document.querySelectorAll('.btn,.chip,.tab,.seg>button,.ds-sc-tag,.badge-cv,.tile-badge')) {
        if (el.closest('.ds-mini')) continue;
        const tn = [...el.childNodes].find((n) => n.nodeType === 3 && n.nodeValue.trim()) || [...el.querySelectorAll('span')].map((s) => s.firstChild).find((n) => n && n.nodeType === 3 && n.nodeValue.trim());
        if (!tn) continue; const host = tn.parentElement; const cs = getComputedStyle(host);
        cv.font = `${cs.fontWeight} ${cs.fontSize} ${cs.fontFamily}`; const m = cv.measureText(tn.nodeValue.trim());
        const rg = document.createRange(); rg.selectNodeContents(tn); const tr = rg.getClientRects()[0]; if (!tr) continue; const er = el.getBoundingClientRect();
        // baseline inside the text line box: half-leading + font ascent
        const lh = tr.height; const fa = m.fontBoundingBoxAscent, fd = m.fontBoundingBoxDescent; const base = tr.top + (lh - (fa + fd)) / 2 + fa;
        const ink = base - (m.actualBoundingBoxAscent - m.actualBoundingBoxDescent) / 2; const off = (er.top + er.height / 2) - ink;
        const k = el.className.split(' ')[0]; (out[k] = out[k] || []).push(Math.round(off * 10) / 10);
      }
      return Object.fromEntries(Object.entries(out).map(([k, v]) => [k, { n: v.length, mean: Math.round(v.reduce((a, b) => a + b, 0) / v.length * 10) / 10, min: Math.min(...v), max: Math.max(...v) }]));
    });
    console.log(l, JSON.stringify(r));
  }
  await b.close(); server.close();
})();
