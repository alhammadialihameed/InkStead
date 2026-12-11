// node latin.js <out.tsv> [--crawl N] : every visible Latin text node in AR UI (outside content areas) with board, tap and class.
'use strict';
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const puppeteer = require(R + '/node_modules/puppeteer-core'); const path = require('path'), fs = require('fs'), http = require('http');
const P = path.resolve(__dirname, '..', '..', 'project'); const RT = path.join(R, 'dc-runtime.js');
const args = process.argv.slice(2); const outF = args[0]; const crawlN = args.includes('--crawl') ? +args[args.indexOf('--crawl') + 1] : 0;
const only = args.includes('--boards') ? args[args.indexOf('--boards') + 1].split(',') : null;
const SIZE = { ipad: [1180, 820], iphone: [402, 874] };
const server = http.createServer((req, res) => { const u = new URL(req.url, 'http://x'); const p = decodeURIComponent(u.pathname);
  if (p.endsWith('/support.js')) return fs.readFile(RT, (e, d) => { res.writeHead(200, { 'content-type': 'text/javascript' }); res.end(d); });
  fs.readFile(path.join(P, p), 'utf8', (e, d) => { if (e) { res.writeHead(404); return res.end(); } d = d.replace(/("language":\{"editor":"enum","options":\["EN","NL","AR","Pseudo"\],"default":")[A-Za-z]+"/, `$1AR"`); res.writeHead(200, { 'content-type': 'text/html' }); res.end(d); }); }).listen(0);
const probe = () => { const SKIP = '.page,.pageink,.epage,.espread,.pdf-pg,.pdf-page,.pdf-stage,.hand,.scrollbook,.mdl,svg,.tile-inner,.no-tr,[translate=no],.sl,.sc-page,.ink-surface,.no-mirror,pre,code,[class*="md-"],textarea,input,.t-read';
  const W = innerWidth, H = innerHeight; const root = document.querySelector('.lm'); const out = [];
  const tw = document.createTreeWalker(root, NodeFilter.SHOW_TEXT); let n;
  while ((n = tw.nextNode())) { const t = n.nodeValue.replace(/\s+/g, ' ').trim(); if (!/[A-Za-z]{2}/.test(t)) continue; const el = n.parentElement; if (!el || el.closest(SKIP)) continue;
    if (!el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) continue; const r = el.getBoundingClientRect(); if (!(r.width > 0 && r.bottom > 0 && r.top < H && r.left < W && r.right > 0)) continue;
    let c = el; let cls = ''; for (let i = 0; i < 3 && c; i++, c = c.parentElement) if (typeof c.className === 'string' && c.className) { cls = c.className.slice(0, 30); break; }
    out.push(t.slice(0, 90) + '\t' + cls); }
  return [...new Set(out)]; };
(async () => { const browser = await puppeteer.launch({ executablePath: path.join(R, 'chrome/chrome-headless-shell-linux64/chrome-headless-shell'), args: ['--no-sandbox'], env: { ...process.env, LD_LIBRARY_PATH: path.join(R, 'libs') } });
  const page = await browser.newPage(); const port = server.address().port; const rows = [];
  for (const dev of ['ipad', 'iphone']) { await page.setViewport({ width: SIZE[dev][0], height: SIZE[dev][1] });
    for (const b of fs.readdirSync(path.join(P, dev)).filter(f => f.endsWith('.dc.html') && !f.startsWith('_')).map(f => f.replace('.dc.html', '')).filter(b => !only || only.includes(b))) {
      const url = `http://127.0.0.1:${port}/${dev}/${b}.dc.html`; const load = async () => { await page.goto(url, { waitUntil: 'networkidle0' }); await new Promise(r => setTimeout(r, 300)); };
      await load(); (await page.evaluate(probe)).forEach(x => rows.push(`${dev}\t${b}\t0\t${x}`));
      if (crawlN) { const controls = await page.evaluate(() => { const W = innerWidth, H = innerHeight, seen = new Set(), list = [];
        document.querySelectorAll('.lm button, .lm a:not([href]), .lm [role=tab], .lm label').forEach(el => { if (el.disabled || !el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) return; const r = el.getBoundingClientRect(); if (r.width < 6 || r.height < 6) return; const x = Math.round(r.left + r.width / 2), y = Math.round(r.top + r.height / 2); const k = Math.round(x / 8) + ':' + Math.round(y / 8); if (seen.has(k) || x < 0 || y < 0 || x > W || y > H) return; seen.add(k); list.push({ x, y }); }); return list; });
        let i = 0; for (const c of controls.slice(0, crawlN)) { i++; try { await load(); await page.mouse.click(c.x, c.y); await new Promise(r => setTimeout(r, 450)); (await page.evaluate(probe)).forEach(x => rows.push(`${dev}\t${b}\t${i}\t${x}`)); } catch (e) {} } }
      process.stdout.write(b + ' ');
    } }
  fs.writeFileSync(outF, rows.join('\n')); await browser.close(); server.close(); })();
