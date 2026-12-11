// Lists visible Latin text in the Arabic (or Dutch) render of each DS board that equals the English render:
// candidates for untranslated UI. node latin.js <lang> [boards] [device]
'use strict';
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const puppeteer = require(R + '/node_modules/puppeteer-core');
const path = require('path'), fs = require('fs'), http = require('http');
const P = path.resolve(__dirname, '../..', 'project'); const RT = path.join(R, 'dc-runtime.js');
const LANG = process.argv[2] || 'AR';
const boards = process.argv[3] ? process.argv[3].split(',') : fs.readdirSync(P + '/system').filter((f) => f.endsWith('.dc.html')).map((f) => f.replace('.dc.html', ''));
const dev = process.argv[4] || 'Canvas';
const server = http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x'); const p = decodeURIComponent(u.pathname);
  if (p.endsWith('/support.js')) return fs.readFile(RT, (e, d) => { res.writeHead(200, { 'content-type': 'text/javascript' }); res.end(d); });
  fs.readFile(path.join(P, p), 'utf8', (e, d) => { if (e) { res.writeHead(404); return res.end(); }
    const lang = u.searchParams.get('lang');
    d = d.replace(/("language":\{"editor":"enum","options":\["EN","NL","AR","Pseudo"\],"default":")[A-Za-z]+"/, `$1${lang}"`);
    d = d.replace(/("device":\{"editor":"enum","options":\[[^\]]*\],"default":")[^"]+"/, `$1${dev}"`);
    res.writeHead(200, { 'content-type': 'text/html' }); res.end(d); });
}).listen(0);
const grab = () => { const out = []; const tw = document.createTreeWalker(document.querySelector('.lm'), NodeFilter.SHOW_TEXT);
  let n; while ((n = tw.nextNode())) { const t = n.data.trim(); if (!/[A-Za-z]{3,}/.test(t)) continue; const el = n.parentElement;
    if (!el.checkVisibility({ visibilityProperty: true, opacityProperty: true })) continue; if (el.closest('svg')) continue;
    const r = el.getBoundingClientRect(); if (r.width < 1) continue;
    const anc = []; for (let e = el; e && anc.length < 4; e = e.parentElement) if (typeof e.className === 'string' && e.className) anc.push(e.className.split(' ').slice(0, 2).join('.'));
    out.push([t.slice(0, 70), anc.join(' < ')]); } return out; };
(async () => {
  const browser = await puppeteer.launch({ executablePath: path.join(R, 'chrome/chrome-headless-shell-linux64/chrome-headless-shell'), args: ['--no-sandbox'], env: { ...process.env, LD_LIBRARY_PATH: path.join(R, 'libs') } });
  const page = await browser.newPage(); await page.setViewport({ width: 1440, height: 1000 }); const port = server.address().port;
  for (const b of boards) {
    const get = async (l) => { await page.goto(`http://127.0.0.1:${port}/system/${b}.dc.html?lang=${l}`, { waitUntil: 'networkidle0' }); await new Promise((r) => setTimeout(r, 300)); return page.evaluate(grab); };
    const en = new Set((await get('EN')).map((x) => x[0])); const xx = await get(LANG);
    const seen = new Set();
    for (const [t, a] of xx) if (en.has(t) && !seen.has(t)) { seen.add(t); console.log(`${b}\t${t}\t${a}`); }
  }
  await browser.close(); server.close();
})();
