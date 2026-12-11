// Language sweep: one browser, every board x language (x dark), first frame and optional one-tap crawl.
// node sweep.js <outDir> <langs comma> [--dark] [--crawl N] [--boards a,b] [--devices ipad,iphone]
// For each render it writes <outDir>/<device>-<Board>-<lang>[-dark][-tNN].png and collects:
//   clipped text (ellipsis or line clamp hiding text, or text spilling out of a hidden-overflow box),
//   untranslated English UI words left in NL/AR, console errors. Report: <outDir>/report.json
'use strict';
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const puppeteer = require(R + '/node_modules/puppeteer-core');
const path = require('path'), fs = require('fs'), http = require('http');
const P = path.resolve(__dirname, '..', 'project');
const RT = path.join(R, 'dc-runtime.js');
const SKIP = '.page,.pageink,.epage,.espread,.pdf-pg,.pdf-page,.pdf-stage,.t-read,.hand,.scrollbook,[class*="md-"],.mdl,svg,.tile-inner,.no-tr,[translate=no]';
const args = process.argv.slice(2);
const out = path.resolve(args[0]); fs.mkdirSync(out, { recursive: true });
const langs = args[1].split(',');
const dark = args.includes('--dark');
const crawlN = args.includes('--crawl') ? +args[args.indexOf('--crawl') + 1] : 0;
const opt = k => args.includes(k) ? args[args.indexOf(k) + 1].split(',') : null;
const devices = opt('--devices') || ['ipad', 'iphone'];
const only = opt('--boards');
const SIZE = { ipad: [1180, 820], iphone: [402, 874] };

const server = http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x'); const p = decodeURIComponent(u.pathname);
  if (p.endsWith('/support.js')) return fs.readFile(RT, (e, d) => { res.writeHead(200, { 'content-type': 'text/javascript' }); res.end(d); });
  const f = path.join(P, p); if (!f.startsWith(P)) { res.writeHead(403); return res.end(); }
  fs.readFile(f, 'utf8', (e, d) => {
    if (e) { res.writeHead(404); return res.end(); }
    const lang = u.searchParams.get('lang'); if (lang) d = d.replace(/("language":\{"editor":"enum","options":\["EN","NL","AR","Pseudo"\],"default":")[A-Za-z]+"/, `$1${lang}"`);
    if (u.searchParams.get('dark')) d = d.replace('"dark":{"editor":"boolean","default":false}', '"dark":{"editor":"boolean","default":true}');
    res.writeHead(200, { 'content-type': 'text/html' }); res.end(d);
  });
}).listen(0);

const probe = (SKIP) => {
  const W = innerWidth, H = innerHeight; const clipped = [], english = new Set();
  const vis = el => { if (!el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) return false; const r = el.getBoundingClientRect(); return r.width > 0 && r.height > 0 && r.right > 0 && r.bottom > 0 && r.left < W && r.top < H; };
  const root = document.querySelector('.lm') || document.body; const lang = root.getAttribute('lang') || 'en';
  const seen = new Set();
  const tw = document.createTreeWalker(root, NodeFilter.SHOW_TEXT); let n;
  while ((n = tw.nextNode())) {
    const t = n.nodeValue.replace(/\s+/g, ' ').trim(); if (!t || !/\p{L}/u.test(t)) continue;
    let el = n.parentElement; if (!el || el.closest(SKIP) || el.closest('style,script') || !vis(el)) continue;
    if ((lang === 'nl' || lang === 'ar') && /^[A-Z][a-z]+( [a-z]+){0,3}$/.test(t) && !el.closest('.sc-interp')) english.add(t);
    // walk up to the nearest box that hides overflow
    for (let e = el, d = 0; e && e !== root && d < 4; e = e.parentElement, d++) {
      if (seen.has(e)) break; const cs = getComputedStyle(e);
      const hx = cs.overflowX !== 'visible', hy = cs.overflowY !== 'visible';
      if (!hx && !hy) continue;
      if (cs.overflowX === 'auto' || cs.overflowX === 'scroll' || cs.overflowY === 'auto' || cs.overflowY === 'scroll') break;
      const ox = hx && e.scrollWidth > e.clientWidth + 2, oy = hy && e.scrollHeight > e.clientHeight + 2;
      if (ox || oy) { seen.add(e); const r = e.getBoundingClientRect();
        clipped.push({ t: e.textContent.replace(/\s+/g, ' ').trim().slice(0, 70), how: ox ? (cs.textOverflow === 'ellipsis' ? 'ellipsis' : 'x') : (cs.webkitLineClamp !== 'none' ? 'clamp' : 'y'), cls: (e.className && e.className.baseVal === undefined ? e.className : '').slice(0, 40), r: [r.x | 0, r.y | 0, r.width | 0, r.height | 0] }); }
      break;
    }
  }
  return { clipped, english: [...english] };
};

(async () => {
  const browser = await puppeteer.launch({ executablePath: path.join(R, 'chrome/chrome-headless-shell-linux64/chrome-headless-shell'), args: ['--no-sandbox', '--font-render-hinting=none'], env: { ...process.env, LD_LIBRARY_PATH: path.join(R, 'libs') } });
  const page = await browser.newPage();
  let errs = [];
  page.on('pageerror', e => errs.push('pageerror: ' + e.message.slice(0, 200)));
  page.on('console', m => { if (m.type() === 'error' && !/404/.test(m.text())) errs.push('console: ' + m.text().slice(0, 200)); });
  const report = {};
  const port = server.address().port;
  for (const dev of devices) {
    await page.setViewport({ width: SIZE[dev][0], height: SIZE[dev][1], deviceScaleFactor: 1 });
    const boards = fs.readdirSync(path.join(P, dev)).filter(f => f.endsWith('.dc.html') && !f.startsWith('_')).map(f => f.replace('.dc.html', '')).filter(b => !only || only.includes(b));
    for (const b of boards) for (const lang of langs) {
      const tag = `${dev}-${b}-${lang}${dark ? '-dark' : ''}`;
      const url = `http://127.0.0.1:${port}/${dev}/${b}.dc.html?lang=${lang}${dark ? '&dark=1' : ''}`;
      const load = async () => { await page.goto(url, { waitUntil: 'networkidle0', timeout: 60000 }); await page.evaluate(() => document.fonts && document.fonts.ready); await new Promise(r => setTimeout(r, 450)); };
      errs = []; const rec = { frames: [] };
      try {
        await load(); await page.screenshot({ path: `${out}/${tag}.png` });
        rec.frames.push({ tap: 'first', ...(await page.evaluate(probe, SKIP)) });
        if (crawlN) {
          const controls = await page.evaluate(() => { const W = innerWidth, H = innerHeight, seen = new Set(), list = [];
            document.querySelectorAll('.lm button, .lm a:not([href]), .lm [role=tab], .lm label').forEach(el => {
              if (el.disabled || !el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) return;
              const r = el.getBoundingClientRect(); if (r.width < 6 || r.height < 6) return;
              const x = Math.round(r.left + r.width / 2), y = Math.round(r.top + r.height / 2); const k = Math.round(x / 8) + ':' + Math.round(y / 8);
              if (seen.has(k) || x < 0 || y < 0 || x > W || y > H) return; seen.add(k);
              list.push({ x, y, label: (el.getAttribute('aria-label') || el.textContent || '').replace(/\s+/g, ' ').trim().slice(0, 30) }); });
            return list; });
          let i = 0;
          for (const c of controls.slice(0, crawlN)) {
            try { await load(); await page.mouse.click(c.x, c.y); await new Promise(r => setTimeout(r, 500));
              const pr = await page.evaluate(probe, SKIP);
              const shot = `${out}/${tag}-t${String(++i).padStart(2, '0')}.png`; await page.screenshot({ path: shot });
              rec.frames.push({ tap: c.label, ...pr }); } catch (e) { errs.push('tap ' + c.label + ': ' + e.message.slice(0, 100)); }
          }
        }
      } catch (e) { errs.push('load: ' + e.message.slice(0, 200)); }
      rec.errors = [...new Set(errs)];
      report[tag] = rec;
      const nc = rec.frames.reduce((a, f) => a + f.clipped.length, 0);
      console.log(tag, 'frames', rec.frames.length, 'clipped', nc, 'errors', rec.errors.length);
    }
  }
  const rp = path.join(out, 'report.json'); let prev = {}; try { prev = JSON.parse(fs.readFileSync(rp, 'utf8')); } catch (e) {}
  fs.writeFileSync(rp, JSON.stringify(Object.assign(prev, report)));
  await browser.close(); server.close();
})().catch(e => { console.error(e); process.exit(1); });
