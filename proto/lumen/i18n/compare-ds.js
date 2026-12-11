// Layout compare: English is the baseline; Dutch and Arabic must keep the same boxes.
// node compare.js <outDir> [--crawl N] [--boards a,b] [--devices ipad,iphone] [--langs NL,AR] [--shots]
// Per board and device: renders EN and each language (first frame, then the same first N controls tapped one level
// deep, matched by DOM path), measures every visible element inside .lm and flags:
//   lines  a text element whose line count changed (EN vs lang)
//   size   an element whose height changed beyond the Arabic +15% line-height allowance, or a control (button, chip,
//          tab, segment, toolbar item) whose width changed although it has no text of its own (icon controls)
//   move   an icon control or a row that moved (Arabic compared mirrored)
//   over   text that spills out of its control or is cut by an ellipsis or a hidden overflow it did not have in EN
// Only root causes are listed: an element is skipped when its parent shows the same change.
// Report: <outDir>/compare.json and a one-line summary per render.
'use strict';
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const puppeteer = require(R + '/node_modules/puppeteer-core');
const path = require('path'), fs = require('fs'), http = require('http');
const P = path.resolve(__dirname, '..', 'project');
const RT = path.join(R, 'dc-runtime.js');
const args = process.argv.slice(2);
const out = path.resolve(args[0]); fs.mkdirSync(out, { recursive: true });
const opt = k => args.includes(k) ? args[args.indexOf(k) + 1].split(',') : null;
const crawlN = args.includes('--crawl') ? +args[args.indexOf('--crawl') + 1] : 0;
const devices = opt('--devices') || ['ipad', 'iphone'];
const langs = opt('--langs') || ['NL', 'AR'];
const only = opt('--boards'); const shots = args.includes('--shots');
const SIZE = { ipad: [1180, 820], iphone: [402, 874] };
const sizeOf = (dev, b) => { if (SIZE[dev]) return SIZE[dev]; const m = /"\$preview":\{"width":(\d+),"height":(\d+)/.exec(fs.readFileSync(path.join(P, dev, b + '.dc.html'), 'utf8')); return [+m[1], +m[2]]; };

const server = http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x'); const p = decodeURIComponent(u.pathname);
  if (p.endsWith('/support.js')) return fs.readFile(RT, (e, d) => { res.writeHead(200, { 'content-type': 'text/javascript' }); res.end(d); });
  const f = path.join(P, p); if (!f.startsWith(P)) { res.writeHead(403); return res.end(); }
  fs.readFile(f, 'utf8', (e, d) => {
    if (e) { res.writeHead(404); return res.end(); }
    const lang = u.searchParams.get('lang'); if (lang) d = d.replace(/("language":\{"editor":"enum","options":\["EN","NL","AR","Pseudo"\],"default":")[A-Za-z]+"/, `$1${lang}"`);
    res.writeHead(200, { 'content-type': 'text/html' }); res.end(d);
  });
}).listen(0);

// Runs in the page: every visible element with its box, own-text line count and clipping.
const measure = () => {
  const W = innerWidth, H = innerHeight; const root = document.querySelector('.lm'); if (!root) return {};
  const CONTENT = '.page,.pageink,.epage,.espread,.pdf-pg,.pdf-page,.pdf-stage,.t-read,.hand,.scrollbook,.md-col,.mdl,svg,.tile-inner,.no-tr,[translate=no],canvas,.sl,textarea,input';
  const CTRL = 'button,a,[role=tab],.chip,.tab,.seg>*,.row,.sb-row,.menu-item,.btn';
  const key = el => { const p = []; for (let e = el; e && e !== root; e = e.parentElement) { let i = 0; for (let s = e.previousElementSibling; s; s = s.previousElementSibling) i++; p.push(i); } return p.reverse().join('.'); };
  const res = {};
  for (const el of root.querySelectorAll('*')) {
    if (el.closest(CONTENT) && !el.matches(CONTENT)) continue;
    if (!el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) continue;
    const r = el.getBoundingClientRect(); if (r.width < 1 || r.height < 1 || r.bottom < 0 || r.right < 0 || r.left > W || r.top > H) continue;
    // own text: direct text nodes
    let lines = 0, txt = '', tr = null;
    for (const n of el.childNodes) if (n.nodeType === 3 && n.nodeValue.trim()) {
      txt += n.nodeValue.trim() + ' ';
      const rg = document.createRange(); rg.selectNodeContents(n);
      const tops = new Set(); for (const q of rg.getClientRects()) if (q.width > 1) tops.add(Math.round(q.top / 4));
      lines = Math.max(lines, tops.size); const b = rg.getBoundingClientRect();
      tr = tr ? [Math.min(tr[0], b.left), Math.min(tr[1], b.top), Math.max(tr[2], b.right), Math.max(tr[3], b.bottom)] : [b.left, b.top, b.right, b.bottom];
    }
    const cs = getComputedStyle(el);
    const hidden = cs.overflowX === 'hidden' || cs.overflowX === 'clip';
    const cut = (hidden && el.scrollWidth > el.clientWidth + 1) || (cs.webkitLineClamp !== 'none' && el.scrollHeight > el.clientHeight + 1);
    let spill = false;
    if (tr) { const c = el.closest(CTRL); if (c && c !== root) { const cr = c.getBoundingClientRect(); spill = tr[0] < cr.left - 1 || tr[2] > cr.right + 1 || tr[1] < cr.top - 2 || tr[3] > cr.bottom + 2; } }
    res[key(el)] = { x: r.left, y: r.top, w: r.width, h: r.height, lines, t: txt.trim().slice(0, 40), cut, spill,
      ctrl: el.matches(CTRL), icon: el.matches(CTRL) && !el.textContent.trim(), ltr: cs.direction === 'ltr', lh: parseFloat(cs.lineHeight) || 0, cls: (typeof el.className === 'string' ? el.className : '').slice(0, 30) };
  }
  return res;
};

function diff(en, xx, lang, W) {
  const issues = []; const ar = lang === 'AR';
  const parentOf = k => k.includes('.') ? k.slice(0, k.lastIndexOf('.')) : null;
  const dOf = (a, b) => {
    if (!a || !b) return null;
    const mx = ar ? W - (b.x + b.w) : b.x; // Arabic: mirrored, or kept physical on purpose (pen tray, pages)
    return { dx: Math.min(Math.abs(mx - a.x), Math.abs(b.x - a.x)), dy: b.y - a.y, dw: b.w - a.w, dh: b.h - a.h };
  };
  for (const k in en) {
    const a = en[k], b = xx[k]; if (!b) continue;
    const d = dOf(a, b);
    const allow = ar ? Math.max(2, Math.ceil(a.h * 0.16)) : 1.5;
    const pk = parentOf(k); const pd = pk ? dOf(en[pk], xx[pk]) : null;
    const t = (b.t || a.t || b.cls || a.cls);
    if (a.lines && b.lines && a.lines !== b.lines) issues.push({ k, kind: 'lines', t, en: a.lines, xx: b.lines, cls: b.cls });
    if (b.cut && !a.cut && b.t) issues.push({ k, kind: 'over', how: 'cut', t, cls: b.cls });
    if (b.spill && !a.spill) issues.push({ k, kind: 'over', how: 'spill', t, cls: b.cls });
    const sameAsParent = pd && Math.abs(pd.dh - d.dh) < 1.5 && Math.abs(pd.dy - d.dy) < 1.5;
    if (Math.abs(d.dh) > allow && !sameAsParent && !(a.lines && b.lines && a.lines !== b.lines)) issues.push({ k, kind: 'size', t, dh: Math.round(d.dh), h: Math.round(a.h), cls: b.cls });
    if (a.icon && (d.dx > 2 || Math.abs(d.dw) > 2) && !(pd && Math.abs(pd.dw) > 2)) issues.push({ k, kind: 'move', t: b.cls || 'icon', dx: Math.round(d.dx), dw: Math.round(d.dw) });
  }
  return issues;
}

(async () => {
  const browser = await puppeteer.launch({ executablePath: path.join(R, 'chrome/chrome-headless-shell-linux64/chrome-headless-shell'), args: ['--no-sandbox', '--font-render-hinting=none'], env: { ...process.env, LD_LIBRARY_PATH: path.join(R, 'libs') } });
  const page = await browser.newPage(); let errs = [];
  page.on('pageerror', e => errs.push('pageerror: ' + e.message.slice(0, 160)));
  page.on('console', m => { if (m.type() === 'error' && !/404|ERR_/.test(m.text())) errs.push('console: ' + m.text().slice(0, 160)); });
  const port = server.address().port; const report = {};
  const rp = path.join(out, 'compare.json'); let prev = {}; try { prev = JSON.parse(fs.readFileSync(rp, 'utf8')); } catch (e) {}
  for (const dev of devices) {
    const boards = fs.readdirSync(path.join(P, dev)).filter(f => f.endsWith('.dc.html') && !f.startsWith('_')).map(f => f.replace('.dc.html', '')).filter(b => !only || only.includes(b));
    for (const b of boards) {
      const [W, H] = sizeOf(dev, b); await page.setViewport({ width: W, height: H, deviceScaleFactor: 1 });
      const load = async (lang) => { await page.goto(`http://127.0.0.1:${port}/${dev}/${b}.dc.html?lang=${lang}`, { waitUntil: 'networkidle0', timeout: 60000 }); await page.evaluate(() => document.fonts && document.fonts.ready); await new Promise(r => setTimeout(r, 400)); };
      const tapKey = async (k) => page.evaluate((k) => { let e = document.querySelector('.lm'); for (const i of k.split('.')) { e = e && e.children[+i]; } if (!e) return null; const r = e.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; }, k);
      errs = [];
      // English baseline and the control list (by DOM path)
      await load('EN'); const base = [await page.evaluate(measure)];
      const ctrls = Object.entries(base[0]).filter(([k, v]) => v.ctrl && v.w >= 6 && v.h >= 6).map(([k]) => k);
      const picks = []; const seenPos = new Set();
      for (const k of ctrls) { const v = base[0][k]; const pk = Math.round((v.x + v.w / 2) / 10) + ':' + Math.round((v.y + v.h / 2) / 10); if (seenPos.has(pk)) continue; seenPos.add(pk); picks.push(k); if (picks.length >= crawlN) break; }
      for (const k of picks) { await load('EN'); const c = await tapKey(k); if (!c) { base.push(null); continue; } await page.mouse.click(c[0], c[1]); await new Promise(r => setTimeout(r, 500)); base.push(await page.evaluate(measure)); }
      for (const lang of langs) {
        const tag = `${dev}-${b}-${lang}`; const frames = [];
        await load(lang); if (shots) { await page.screenshot({ path: `${out}/${tag}.png`, fullPage: true }); if (lang === langs[0]) { await load('EN'); await page.screenshot({ path: `${out}/${dev}-${b}-EN.png`, fullPage: true }); await load(lang); } }
        frames.push({ tap: 'first', issues: diff(base[0], await page.evaluate(measure), lang, W) });
        for (let i = 0; i < picks.length; i++) {
          if (!base[i + 1]) continue;
          try { await load(lang); const c = await tapKey(picks[i]); if (!c) continue; await page.mouse.click(c[0], c[1]); await new Promise(r => setTimeout(r, 500));
            if (shots) await page.screenshot({ path: `${out}/${tag}-t${String(i + 1).padStart(2, '0')}.png` });
            frames.push({ tap: picks[i] + ' ' + (base[0][picks[i]].t || base[0][picks[i]].cls), issues: diff(base[i + 1], await page.evaluate(measure), lang, W) });
          } catch (e) { errs.push('tap: ' + e.message.slice(0, 100)); }
        }
        report[tag] = { frames, errors: [...new Set(errs)] };
        const n = frames.reduce((a, f) => a + f.issues.length, 0);
        console.log(tag, 'frames', frames.length, 'issues', n, 'errors', report[tag].errors.length);
      }
    }
  }
  fs.writeFileSync(rp, JSON.stringify(Object.assign(prev, report)));
  await browser.close(); server.close();
})().catch(e => { console.error(e); process.exit(1); });
