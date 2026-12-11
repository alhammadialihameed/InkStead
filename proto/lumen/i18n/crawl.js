// Tap crawler for the language pass.
// node crawl.js <board.dc.html> <outPrefix> <w> <h> [--shots] [--max N]
// Loads the board, records visible UI text and (with --shots) a screenshot, then for every visible control:
// fresh reload, one tap, record again. Writes <outPrefix>.json { strings: {text: level}, errors, taps } and
// <outPrefix>-NN.png. Content areas (pages, readers, Markdown bodies, tiles' drawings) are left out.
'use strict';
const puppeteer = require('/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render/node_modules/puppeteer-core');
const path = require('path'), fs = require('fs'), http = require('http');
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const RT = path.join(R, 'dc-runtime.js');
const SKIP = '.page,.pageink,.epage,.espread,.pdf-pg,.pdf-page,.pdf-stage,.t-read,.hand,.scrollbook,[class*="md-"],.mdl,svg,.tile-inner,.no-tr,[translate=no]';
(async () => {
  const args = process.argv.slice(2);
  const [file, out, w, h] = args; const shots = args.includes('--shots');
  const max = args.includes('--max') ? +args[args.indexOf('--max') + 1] : 80;
  const dir = path.dirname(path.resolve(file));
  const server = http.createServer((req, res) => {
    const p = decodeURIComponent(req.url.split('?')[0]);
    const f = p.endsWith('/support.js') ? RT : path.join(dir, p);
    fs.readFile(f, (e, d) => { if (e) { res.writeHead(404); return res.end(); } res.writeHead(200, { 'content-type': f.endsWith('.js') ? 'text/javascript' : 'text/html' }); res.end(d); });
  }).listen(0);
  const url = `http://127.0.0.1:${server.address().port}/` + path.basename(file);
  const browser = await puppeteer.launch({ executablePath: path.join(R, 'chrome/chrome-headless-shell-linux64/chrome-headless-shell'), args: ['--no-sandbox', '--font-render-hinting=none'], env: { ...process.env, LD_LIBRARY_PATH: path.join(R, 'libs') } });
  const page = await browser.newPage();
  const errs = new Set();
  page.on('pageerror', e => errs.add('pageerror: ' + e.message));
  page.on('console', m => { if (m.type() === 'error') errs.add('console: ' + m.text().slice(0, 200)); });
  await page.setViewport({ width: +w, height: +h, deviceScaleFactor: 1 });
  const load = async () => { await page.goto(url, { waitUntil: 'networkidle0', timeout: 60000 }); await page.evaluate(() => document.fonts && document.fonts.ready); await new Promise(r => setTimeout(r, 450)); };
  const strings = {}; const taps = [];
  const collect = async (level) => {
    const found = await page.evaluate((SKIP) => {
      const out = new Set(); const W = innerWidth, H = innerHeight;
      const vis = el => { if (!el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) return false; const r = el.getBoundingClientRect(); return r.width > 0 && r.height > 0 && r.right > 0 && r.bottom > 0 && r.left < W && r.top < H; };
      const tw = document.createTreeWalker(document.querySelector('.lm') || document.body, NodeFilter.SHOW_TEXT);
      let n; while ((n = tw.nextNode())) { const t = n.nodeValue.replace(/\s+/g, ' ').trim(); if (!t || !/\p{L}/u.test(t)) continue; const el = n.parentElement; if (!el || el.closest(SKIP) || el.closest('style,script')) continue; if (vis(el)) out.add(t); }
      document.querySelectorAll('[placeholder]').forEach(el => { if (!el.closest(SKIP) && vis(el)) out.add(el.getAttribute('placeholder').trim()); });
      return [...out];
    }, SKIP);
    for (const s of found) if (strings[s] === undefined || strings[s] > level) strings[s] = level;
  };
  let shot = 0; const snap = async (label) => { if (!shots) return; await page.screenshot({ path: `${out}-${String(shot++).padStart(2, '0')}.png` }); taps.push(label); };
  await load(); await collect(0); await snap('first frame');
  const controls = await page.evaluate(() => {
    const W = innerWidth, H = innerHeight; const seen = new Set(); const list = [];
    document.querySelectorAll('.lm button, .lm a:not([href]), .lm [role=tab], .lm input[type=checkbox], .lm label').forEach(el => {
      if (el.disabled || !el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) return;
      const r = el.getBoundingClientRect(); if (r.width < 6 || r.height < 6 || r.right < 0 || r.bottom < 0 || r.left > W || r.top > H) return;
      const x = Math.round(r.left + r.width / 2), y = Math.round(r.top + r.height / 2); const k = Math.round(x / 8) + ':' + Math.round(y / 8);
      if (seen.has(k) || x < 0 || y < 0 || x > W || y > H) return; seen.add(k);
      list.push({ x, y, label: (el.getAttribute('aria-label') || el.textContent || '').replace(/\s+/g, ' ').trim().slice(0, 40) });
    });
    return list;
  });
  for (const c of controls.slice(0, max)) {
    try { await load(); await page.mouse.click(c.x, c.y); await new Promise(r => setTimeout(r, 520)); await collect(1); await snap(c.label || `${c.x},${c.y}`); }
    catch (e) { errs.add('tap ' + c.label + ': ' + e.message); }
  }
  fs.writeFileSync(out + '.json', JSON.stringify({ strings, errors: [...errs], taps, controls: controls.length }, null, 0));
  console.log(path.basename(out), 'strings', Object.keys(strings).length, 'controls', controls.length, 'errors', errs.size);
  await browser.close(); server.close();
})().catch(e => { console.error(e); process.exit(1); });
