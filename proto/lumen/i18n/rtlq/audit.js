// RTL quality audit. node audit.js <outDir> [--crawl N] [--boards a,b] [--devices ipad,iphone] [--lang AR] [--dark] [--shots]
// Per frame: Arabic text laid out left to right, Arabic in a paragraph whose first strong letter is Latin
// (plaintext/auto holes), left-aligned Arabic blocks, italic/tracking/caps on Arabic, ink clipped by a box,
// Arabic optically off-centre in pills and buttons, Latin words left in UI text, unflipped arrows.
'use strict';
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const puppeteer = require(R + '/node_modules/puppeteer-core');
const path = require('path'), fs = require('fs'), http = require('http');
const P = path.resolve(__dirname, '..', '..', 'project');
const RT = path.join(R, 'dc-runtime.js');
const args = process.argv.slice(2);
const out = path.resolve(args[0]); fs.mkdirSync(out, { recursive: true });
const opt = (k, d) => args.includes(k) ? args[args.indexOf(k) + 1] : d;
const crawlN = +opt('--crawl', 0); const devices = opt('--devices', 'ipad,iphone').split(','); const only = opt('--boards', null); const lang = opt('--lang', 'AR');
const dark = args.includes('--dark'), shots = args.includes('--shots');
const SIZE = { ipad: [1180, 820], iphone: [402, 874] };
const server = http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x'); const p = decodeURIComponent(u.pathname);
  if (p.endsWith('/support.js')) return fs.readFile(RT, (e, d) => { res.writeHead(200, { 'content-type': 'text/javascript' }); res.end(d); });
  fs.readFile(path.join(P, p), 'utf8', (e, d) => {
    if (e) { res.writeHead(404); return res.end(); }
    const l = u.searchParams.get('lang'); if (l) d = d.replace(/("language":\{"editor":"enum","options":\["EN","NL","AR","Pseudo"\],"default":")[A-Za-z]+"/, `$1${l}"`);
    if (u.searchParams.get('dark')) d = d.replace('"dark":{"editor":"boolean","default":false}', '"dark":{"editor":"boolean","default":true}');
    res.writeHead(200, { 'content-type': 'text/html' }); res.end(d);
  });
}).listen(0);

const probe = () => {
  const SKIP = '.page,.pageink,.epage,.espread,.pdf-pg,.pdf-page,.pdf-stage,.hand,.scrollbook,.mdl,svg,.tile-inner,.no-tr,[translate=no],.sl,.sc-page,.ink-surface,.no-mirror,pre,code,.md-code,.md-math,.md-mm';
  const W = innerWidth, H = innerHeight; const root = document.querySelector('.lm') || document.body;
  const AR = /[؀-ۿݐ-ݿﭐ-﷿ﹰ-﻿]/, LAT = /[A-Za-z]/;
  const strong = s => { for (const ch of s) { if (ch === '‏' || ch === '؜') return 'R'; if (ch === '‎') return 'L'; if (AR.test(ch)) return 'R'; if (LAT.test(ch) || /\p{L}/u.test(ch)) return 'L'; } return null; };
  const vis = el => { if (!el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) return false; const r = el.getBoundingClientRect(); return r.width > 0 && r.height > 0 && r.right > 0 && r.bottom > 0 && r.left < W && r.top < H; };
  const issues = []; const latin = {}; const seen = new Set();
  const cv = document.createElement('canvas').getContext('2d');
  const add = (kind, el, t, extra) => { const r = el.getBoundingClientRect(); const key = kind + '|' + t.slice(0, 50); if (seen.has(key)) return; seen.add(key); issues.push({ kind, t: t.slice(0, 80), cls: (typeof el.className === 'string' ? el.className : '').slice(0, 50), r: [r.x | 0, r.y | 0, r.width | 0, r.height | 0], ...extra }); };
  const tw = document.createTreeWalker(root, NodeFilter.SHOW_TEXT); let n;
  while ((n = tw.nextNode())) {
    const raw = n.nodeValue; const t = raw.replace(/\s+/g, ' ').trim(); if (!t || !/\p{L}/u.test(t)) continue;
    const el = n.parentElement; if (!el || el.closest(SKIP) || el.closest('style,script,textarea,input') || !vis(el)) continue;
    const cs = getComputedStyle(el); const hasAr = AR.test(t);
    // Latin words left in interface text
    const lw = t.match(/[A-Za-z][A-Za-z'’.-]+(?: [A-Za-z][A-Za-z'’.-]+)*/g); if (lw) lw.forEach(w => { latin[w] = (latin[w] || 0) + 1; });
    if (!hasAr) continue;
    if (cs.direction === 'ltr') add('ltr-dir', el, t);
    // paragraph direction of plaintext / dir=auto containers
    for (let e = el, d = 0; e && e !== root && d < 4; e = e.parentElement, d++) {
      const c = getComputedStyle(e);
      if (c.unicodeBidi === 'plaintext' || e.tagName === 'BDI' || e.getAttribute('dir') === 'auto' || c.unicodeBidi === 'isolate' && e.getAttribute('dir') === 'auto') {
        if (strong(e.textContent) === 'L') add('first-strong-latin', e, e.textContent.replace(/\s+/g, ' ').trim());
        break;
      }
      if (c.display !== 'inline') break;
    }
    if (cs.fontStyle === 'italic') add('italic', el, t);
    if (cs.letterSpacing !== 'normal' && parseFloat(cs.letterSpacing) !== 0) add('tracking', el, t, { ls: cs.letterSpacing });
    if (cs.textTransform !== 'none') add('caps', el, t);
    // ink box of this text node
    const rg = document.createRange(); rg.selectNodeContents(n); const rects = [...rg.getClientRects()].filter(r => r.width > 0); if (!rects.length) continue;
    cv.font = `${cs.fontStyle} ${cs.fontWeight} ${cs.fontSize} ${cs.fontFamily}`; const m = cv.measureText(t);
    const fs = parseFloat(cs.fontSize);
    let inkTop = Infinity, inkBot = -Infinity, txL = Infinity, txR = -Infinity;
    rects.forEach(r => { const base = r.top + m.fontBoundingBoxAscent * (r.height / (m.fontBoundingBoxAscent + m.fontBoundingBoxDescent)); inkTop = Math.min(inkTop, base - m.actualBoundingBoxAscent); inkBot = Math.max(inkBot, base + m.actualBoundingBoxDescent); txL = Math.min(txL, r.left); txR = Math.max(txR, r.right); });
    // clipped by an overflow box
    for (let e = el, d = 0; e && e !== root && d < 5; e = e.parentElement, d++) {
      const c = getComputedStyle(e); if (c.overflowY === 'visible' && c.overflowX === 'visible') continue;
      if (/auto|scroll/.test(c.overflowY)) break;
      const br = e.getBoundingClientRect(); const top = br.top + parseFloat(c.borderTopWidth), bot = br.bottom - parseFloat(c.borderBottomWidth);
      if (inkTop < top - 0.5 || inkBot > bot + 0.5) add('ink-clipped', el, t, { over: [+(top - inkTop).toFixed(1), +(inkBot - bot).toFixed(1)], fs });
      break;
    }
    // optical centre in small pills and buttons
    let pill = null; for (let e = el, d = 0; e && e !== root && d < 3; e = e.parentElement, d++) { const c = getComputedStyle(e); const r = e.getBoundingClientRect();
      if (r.height <= 52 && r.height >= 14 && (c.backgroundColor !== 'rgba(0, 0, 0, 0)' || parseFloat(c.borderTopWidth) > 0 || c.backdropFilter !== 'none') && parseFloat(c.borderTopLeftRadius) >= 6 && /flex|grid|block|inline-block|inline-flex/.test(c.display)) { pill = e; break; } }
    if (pill && rects.length === 1) { const pr = pill.getBoundingClientRect(); // x-height-ish body of Arabic: use the ink box without dots: approximate by ink centre
      const off = ((inkTop + inkBot) / 2) - (pr.top + pr.height / 2); if (Math.abs(off) > 1.5) add('off-centre', el, t, { off: +off.toFixed(1), h: pr.height | 0 }); }
    // alignment: Arabic text inside a block noticeably wider than the text, sitting on the left
    if (rects.length >= 1) { let blk = el; while (blk && getComputedStyle(blk).display === 'inline') blk = blk.parentElement;
      if (blk && blk.childElementCount <= 1 || blk && [...blk.childNodes].filter(x => x.nodeType === 3 && x.nodeValue.trim()).length) {
        const c = getComputedStyle(blk); const br = blk.getBoundingClientRect(); const L = br.left + parseFloat(c.paddingLeft) + parseFloat(c.borderLeftWidth), Rr = br.right - parseFloat(c.paddingRight) - parseFloat(c.borderRightWidth);
        const gapL = txL - L, gapR = Rr - txR;
        if (Rr - L - (txR - txL) > 14 && !/flex|grid/.test(c.display)) { if (gapL < 3 && gapR > 10) add('left-aligned', blk, t, { ta: c.textAlign, dir: c.direction }); else if (gapL > 6 && gapR > 6 && Math.abs(gapL - gapR) < 4 && blk.getBoundingClientRect().width > 160) add('centered', blk, t, { ta: c.textAlign }); }
      } }
  }
  // icons: arrows/chevrons that point the English way
  const svgs = [...root.querySelectorAll('svg')].filter(s => vis(s) && !s.closest('.page,.pageink,.pdf-stage,.sl,.ink-surface,.no-mirror,.epage,.espread'));
  const icons = { dir: 0, dirFlipped: 0, chevRightUnflipped: [] };
  svgs.forEach(s => { const d = s.querySelector('path') && s.querySelector('path').getAttribute('d') || ''; const sc = getComputedStyle(s).scale; const flipped = sc && sc.startsWith('-1');
    if (s.classList.contains('ic-dir')) { icons.dir++; if (flipped) icons.dirFlipped++; }
    if (/^M9 5.5l6.5 6.5L9 18.5$|^M15 5.5L8.5 12l6.5 6.5$/.test(d.trim()) && !flipped) { const r = s.getBoundingClientRect(); icons.chevRightUnflipped.push([d.trim().slice(0, 12), r.x | 0, r.y | 0]); } });
  return { issues, latin, icons };
};

(async () => {
  const browser = await puppeteer.launch({ executablePath: path.join(R, 'chrome/chrome-headless-shell-linux64/chrome-headless-shell'), args: ['--no-sandbox', '--font-render-hinting=none'], env: { ...process.env, LD_LIBRARY_PATH: path.join(R, 'libs') } });
  const page = await browser.newPage(); let errs = [];
  page.on('pageerror', e => errs.push('pageerror: ' + e.message.slice(0, 200)));
  page.on('console', m => { if (m.type() === 'error' && !/404/.test(m.text())) errs.push('console: ' + m.text().slice(0, 200)); });
  const report = {}; const port = server.address().port;
  for (const dev of devices) {
    await page.setViewport({ width: SIZE[dev][0], height: SIZE[dev][1], deviceScaleFactor: 1 });
    const boards = fs.readdirSync(path.join(P, dev)).filter(f => f.endsWith('.dc.html') && !f.startsWith('_')).map(f => f.replace('.dc.html', '')).filter(b => !only || only.split(',').includes(b));
    for (const b of boards) {
      const tag = `${dev}-${b}-${lang}${dark ? '-dark' : ''}`; const url = `http://127.0.0.1:${port}/${dev}/${b}.dc.html?lang=${lang}${dark ? '&dark=1' : ''}`;
      const load = async () => { await page.goto(url, { waitUntil: 'networkidle0', timeout: 60000 }); await page.evaluate(() => document.fonts && document.fonts.ready); await new Promise(r => setTimeout(r, 400)); };
      errs = []; const rec = { frames: [] };
      try {
        await load(); if (shots) await page.screenshot({ path: `${out}/${tag}.png` }); rec.frames.push({ tap: 'first', ...(await page.evaluate(probe)) });
        if (crawlN) {
          const controls = await page.evaluate(() => { const W = innerWidth, H = innerHeight, seen = new Set(), list = [];
            document.querySelectorAll('.lm button, .lm a:not([href]), .lm [role=tab], .lm label').forEach(el => { if (el.disabled || !el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) return;
              const r = el.getBoundingClientRect(); if (r.width < 6 || r.height < 6) return; const x = Math.round(r.left + r.width / 2), y = Math.round(r.top + r.height / 2); const k = Math.round(x / 8) + ':' + Math.round(y / 8);
              if (seen.has(k) || x < 0 || y < 0 || x > W || y > H) return; seen.add(k); list.push({ x, y, label: (el.getAttribute('aria-label') || el.textContent || '').replace(/\s+/g, ' ').trim().slice(0, 30) }); }); return list; });
          let i = 0;
          for (const c of controls.slice(0, crawlN)) { try { await load(); await page.mouse.click(c.x, c.y); await new Promise(r => setTimeout(r, 500)); ++i;
            if (shots) await page.screenshot({ path: `${out}/${tag}-t${String(i).padStart(2, '0')}.png` }); rec.frames.push({ tap: c.label, ...(await page.evaluate(probe)) }); } catch (e) { errs.push('tap ' + c.label + ': ' + e.message.slice(0, 100)); } }
        }
      } catch (e) { errs.push('load: ' + e.message.slice(0, 200)); }
      rec.errors = [...new Set(errs)]; report[tag] = rec;
      const ni = rec.frames.reduce((a, f) => a + f.issues.length, 0); console.log(tag, 'frames', rec.frames.length, 'issues', ni, 'errors', rec.errors.length);
    }
  }
  fs.writeFileSync(path.join(out, 'audit.json'), JSON.stringify(report));
  await browser.close(); server.close();
})().catch(e => { console.error(e); process.exit(1); });
