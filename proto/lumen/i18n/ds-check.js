// DS boards: language x device check. English on the same device is the baseline.
// node ds-check.js <outDir> [--boards a,b] [--devices canvas,ipad-l,...] [--langs EN,NL,AR] [--dark] [--noshots]
// Flags per render:
//   wide     an element wider than the device frame (outside .ds-scroll), i.e. the page would scroll sideways
//   cut      text cut by an ellipsis or hidden overflow that English does not cut at the same place
//   overlap  two text elements drawn on top of each other
//   fold     a control on the iPhone Duo fold region (half folded)
//   lines    text that takes more lines than English (shrinking is fine)
//   english  NL/AR text identical to English that is not content (untranslated)
'use strict';
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const puppeteer = require(R + '/node_modules/puppeteer-core');
const path = require('path'), fs = require('fs'), http = require('http');
const P = path.resolve(__dirname, '..', 'project'); const RT = path.join(R, 'dc-runtime.js');
const args = process.argv.slice(2); const out = path.resolve(args[0]); fs.mkdirSync(out, { recursive: true });
const opt = (k, d) => args.includes(k) ? args[args.indexOf(k) + 1].split(',') : d;
const NAMES = { canvas: 'Canvas', 'ipad-l': 'iPad landscape', 'ipad-p': 'iPad portrait', 'iphone-p': 'iPhone portrait', 'iphone-l': 'iPhone landscape', 'duo-o': 'iPhone Duo outer', 'duo-i': 'iPhone Duo open', 'duo-h': 'iPhone Duo half folded' };
const devices = opt('--devices', Object.keys(NAMES)); const langs = opt('--langs', ['EN', 'NL', 'AR']);
const boards = opt('--boards', fs.readdirSync(P + '/system').filter((f) => f.endsWith('.dc.html')).map((f) => f.replace('.dc.html', '')));
const dark = args.includes('--dark'); const shots = !args.includes('--noshots');

const server = http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x'); const p = decodeURIComponent(u.pathname);
  if (p.endsWith('/support.js')) return fs.readFile(RT, (e, d) => { res.writeHead(200, { 'content-type': 'text/javascript' }); res.end(d); });
  fs.readFile(path.join(P, p), 'utf8', (e, d) => {
    if (e) { res.writeHead(404); return res.end(); }
    const lang = u.searchParams.get('lang'), dev = u.searchParams.get('dev');
    if (lang) d = d.replace(/("language":\{"editor":"enum","options":\["EN","NL","AR","Pseudo"\],"default":")[A-Za-z]+"/, `$1${lang}"`);
    if (dev) d = d.replace(/("device":\{"editor":"enum","options":\[[^\]]*\],"default":")[^"]+"/, `$1${dev}"`);
    if (u.searchParams.get('dark')) d = d.replace('"dark":{"editor":"boolean","default":false}', '"dark":{"editor":"boolean","default":true}');
    res.writeHead(200, { 'content-type': 'text/html' }); res.end(d);
  });
}).listen(0);

const EXPAND = `.lm[data-dev]:not([data-dev=canvas]) .ds-frame{height:auto !important;overflow:visible !important}
.lm[data-dev]:not([data-dev=canvas]){height:auto !important;min-height:100px;overflow:visible !important}`;

const measure = () => {
  const root = document.querySelector('.lm'); const frame = root.querySelector('.ds-frame');
  const framed = root.dataset.dev && root.dataset.dev !== 'canvas';
  const fr = (framed ? frame : root).getBoundingClientRect();
  const fold = root.querySelector('.ds-fold'); const fb = fold && fold.getBoundingClientRect();
  const key = (el) => { const p = []; for (let e = el; e && e !== root; e = e.parentElement) { let i = 0; for (let s = e.previousElementSibling; s; s = s.previousElementSibling) i++; p.push(i); } return p.reverse().join('.'); };
  const SKIPW = '.lm-screen,.ds-scroll,[aria-hidden=true],svg,.glow-bg,.gl-host>*:first-child,.ds-sc-box,.ds-fold,.ds-bg,.page,.tile-inner';
  const CONTENT = '.no-tr,[lang=en],.page,.hand,.tile-inner,svg,.t-read,code,pre,.well,.md-col,bdi,input,textarea';
  const res = {}; const texts = [];
  for (const el of root.querySelectorAll('*')) {
    if (!el.checkVisibility || !el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) continue;
    const r = el.getBoundingClientRect(); if (r.width < 1 || r.height < 1) continue;
    let own = ''; let lines = 0; let tr = null;
    for (const n of el.childNodes) if (n.nodeType === 3 && n.nodeValue.trim()) {
      own += n.nodeValue.trim() + ' '; const rg = document.createRange(); rg.selectNodeContents(n);
      const tops = new Set(); for (const q of rg.getClientRects()) if (q.width > 1) tops.add(Math.round(q.top / 4)); lines = Math.max(lines, tops.size);
      const b = rg.getBoundingClientRect(); tr = tr ? [Math.min(tr[0], b.left), Math.min(tr[1], b.top), Math.max(tr[2], b.right), Math.max(tr[3], b.bottom)] : [b.left, b.top, b.right, b.bottom];
    }
    own = own.trim();
    const cs = getComputedStyle(el);
    const k = key(el);
    let clipped = false; if (r.left < fr.left - 1 || r.right > fr.right + 1) for (let a = el.parentElement; a && a !== root; a = a.parentElement) { const ac = getComputedStyle(a); if (ac.overflowX !== 'visible') { const ar = a.getBoundingClientRect(); if (ar.left >= fr.left - 1 && ar.right <= fr.right + 1) { clipped = true; break; } } }
    const wide = !clipped && !el.closest(SKIPW) && cs.position !== 'fixed' && (r.left < fr.left - 1 || r.right > fr.right + 1) && !(el.parentElement && el.parentElement.closest(SKIPW));
    const hidden = cs.overflowX === 'hidden' || cs.overflowX === 'clip';
    const cut = !!own && ((hidden && el.scrollWidth > el.clientWidth + 1) || (cs.webkitLineClamp !== 'none' && el.scrollHeight > el.clientHeight + 1));
    const ctrl = el.matches('button,a,input,select,[role=tab],.chip,.seg>*,.btn,.gbtn,.switch,.slider,.swatch,.wbtn,.tab');
    const onFold = fb && ctrl && !el.closest('.ds-sc-box') && r.right > fb.left + 1 && r.left < fb.right - 1 && r.bottom > fb.top && r.top < fb.bottom;
    res[k] = { c: (typeof el.className === 'string' ? el.className : 'svg').slice(0, 40) + ' ' + el.tagName, t: own.slice(0, 60), lines, cut, wide, onFold, x: Math.round(r.left - fr.left), w: Math.round(r.width), y: Math.round(r.top), content: !!el.closest(CONTENT) };
    if (own && tr && !el.closest('svg,[aria-hidden=true],.ds-sc-box,bdi,.page,.hand,.no-tr')) texts.push([k, tr, own.slice(0, 40)]);
  }
  const overlaps = [];
  for (let i = 0; i < texts.length; i++) for (let j = i + 1; j < texts.length; j++) {
    const [ka, a, ta] = texts[i], [kb, b, tb] = texts[j];
    if (kb.startsWith(ka + '.') || ka.startsWith(kb + '.')) continue;
    const ix = Math.min(a[2], b[2]) - Math.max(a[0], b[0]), iy = Math.min(a[3], b[3]) - Math.max(a[1], b[1]);
    if (ix > 3 && iy > 4) overlaps.push([ta, tb]);
  }
  let below = 0;
  if (!framed) for (const el of root.querySelectorAll('.ds-main *')) { if (el.closest('.ds-mini,svg')) continue; const r = el.getBoundingClientRect(); if (r.height > 0 && r.bottom > fr.bottom) below = Math.max(below, Math.round(r.bottom - fr.bottom)); }
  return { res, overlaps: overlaps.slice(0, 20), fw: Math.round(fr.width), below };
};

(async () => {
  const browser = await puppeteer.launch({ executablePath: path.join(R, 'chrome/chrome-headless-shell-linux64/chrome-headless-shell'), args: ['--no-sandbox', '--font-render-hinting=none'], env: { ...process.env, LD_LIBRARY_PATH: path.join(R, 'libs') } });
  const page = await browser.newPage(); let errs = [];
  page.on('pageerror', (e) => errs.push('pageerror: ' + e.message.slice(0, 160)));
  page.on('console', (m) => { if (m.type() === 'error' && !/404|ERR_/.test(m.text())) errs.push('console: ' + m.text().slice(0, 160)); });
  const port = server.address().port; const report = {}; const rp = path.join(out, 'check.json'); let prev = {}; try { prev = JSON.parse(fs.readFileSync(rp, 'utf8')); } catch (e) {}
  await page.setViewport({ width: 1440, height: 1000, deviceScaleFactor: 1 });
  for (const b of boards) for (const dv of devices) {
    let base = null;
    for (const lang of langs) {
      errs = [];
      await page.goto(`http://127.0.0.1:${port}/system/${b}.dc.html?lang=${lang}&dev=${encodeURIComponent(NAMES[dv])}${dark ? '&dark=1' : ''}`, { waitUntil: 'networkidle0', timeout: 60000 });
      await page.addStyleTag({ content: EXPAND }); await page.evaluate(() => document.fonts.ready); await new Promise((r) => setTimeout(r, 450));
      const m = await page.evaluate(measure);
      const tag = `${b}-${dv}-${lang}${dark ? '-dark' : ''}`;
      if (shots) {
        const clip = await page.evaluate(() => { const r = document.querySelector('.lm'); const f = r.dataset.dev !== 'canvas' ? r.querySelector('.ds-frame') : r; const b = f.getBoundingClientRect(); return { x: Math.max(0, b.left - 4), y: Math.max(0, b.top - 4), width: b.width + 8, height: b.height + 8 }; });
        const vh = Math.min(9400, Math.ceil(clip.y + clip.height + 10));
        if (vh > 1000) { await page.setViewport({ width: 1440, height: vh, deviceScaleFactor: 1 }); await new Promise((r) => setTimeout(r, 600)); }
        await page.screenshot({ path: `${out}/${tag}.png`, clip });
        if (vh > 1000) await page.setViewport({ width: 1440, height: 1000, deviceScaleFactor: 1 });
      }
      const issues = [];
      for (const k in m.res) { const v = m.res[k]; const e = base && base[k];
        if (v.wide && !(m.res[k.slice(0, k.lastIndexOf('.'))] || {}).wide) issues.push({ kind: 'wide', t: v.t || v.c, x: v.x, w: v.w, fw: m.fw });
        if (v.onFold) issues.push({ kind: 'fold', t: v.t || k });
        if (v.cut && !(e && e.cut)) issues.push({ kind: 'cut', t: v.t });
        if (e && v.lines && e.lines && v.lines > e.lines) issues.push({ kind: 'lines', t: v.t, en: e.lines, xx: v.lines });
        if (lang !== 'EN' && e && v.t && v.t === e.t && /[A-Za-z]{3,}/.test(v.t) && !v.content && !/^#[0-9A-F]/i.test(v.t)) issues.push({ kind: 'english', t: v.t });
      }
      m.overlaps.forEach((o) => issues.push({ kind: 'overlap', t: o.join(' / ') }));
      if (m.below > 0) issues.push({ kind: 'below', t: m.below + 'px past the artboard' });
      if (lang === 'EN') base = m.res;
      report[tag] = { issues, errors: [...new Set(errs)] };
      const c = {}; issues.forEach((i) => { c[i.kind] = (c[i.kind] || 0) + 1; });
      console.log(tag, JSON.stringify(c), errs.length ? 'ERR ' + errs.length : '');
    }
  }
  fs.writeFileSync(rp, JSON.stringify(Object.assign(prev, report), null, 0));
  await browser.close(); server.close();
})().catch((e) => { console.error(e); process.exit(1); });
