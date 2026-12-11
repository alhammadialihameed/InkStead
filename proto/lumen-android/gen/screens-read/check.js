// SPDX-License-Identifier: GPL-3.0-or-later
// Android Ink and Read screen boards: language check per board at its own size (adapted from proto/lumen/i18n/ds-check.js). English on the same device
// is the baseline.
// node gen/check.js <outDir> [--boards Overview,Colors] [--devices canvas,phone-p,...] [--langs EN,NL,AR]
//                   [--dark] [--eink] [--nofonts] [--noshots]
// Flags per render:
//   wide     an element wider than the device frame (outside .ds-scroll): the page would scroll sideways
//   cut      text cut by an ellipsis or hidden overflow that English does not cut at the same place
//   overlap  two text elements drawn on top of each other (visible part only, after scroll clipping)
//   english  NL/AR text identical to English that is not content (untranslated)
//   serif    (--nofonts) interface text drawn in a serif face when web fonts are blocked
'use strict';
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const puppeteer = require(R + '/node_modules/puppeteer-core');
const path = require('path'), fs = require('fs'), http = require('http');
const PR = path.resolve(__dirname, '..', '..', 'out', 'project'); const RT = path.join(R, 'dc-runtime.js');
const args = process.argv.slice(2); const out = path.resolve(args[0]); fs.mkdirSync(out, { recursive: true });
const opt = (k, d) => args.includes(k) ? args[args.indexOf(k) + 1].split(',') : d;
const NAMES = { canvas: 'Canvas', 'phone-p': 'Phone portrait', 'phone-l': 'Phone landscape', 'tab-p': 'Tablet portrait', 'tab-l': 'Tablet landscape' };
const devices = ['own']; const langs = opt('--langs', ['EN', 'NL', 'AR']);
const AREAS = ['Notebook','Markdown','PDF','ePub','Study','Voice','Knowledge','Whiteboard','Scan','Math','Slides'];
const boards = opt('--boards', fs.readdirSync(PR).filter((f) => /^(Phone|Tablet)-/.test(f) && AREAS.includes(f.replace(/^(Phone|Tablet)-|(-Portrait)?\.dc\.html$/g, ''))).map((f) => f.replace('.dc.html', '')));
const dark = args.includes('--dark'); const eink = args.includes('--eink'); const nofonts = args.includes('--nofonts'); const shots = !args.includes('--noshots');

const server = http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x'); const p = decodeURIComponent(u.pathname);
  if (p.endsWith('/support.js')) return fs.readFile(RT, (e, d) => { res.writeHead(200, { 'content-type': 'text/javascript' }); res.end(d); });
  fs.readFile(path.join(PR, p), 'utf8', (e, d) => {
    if (e) { res.writeHead(404); return res.end(); }
    const lang = u.searchParams.get('lang'), dev = u.searchParams.get('dev');
    if (lang) d = d.replace(/("language":\{"editor":"enum","options":\["EN","NL","AR","Pseudo"\],"default":")[A-Za-z]+"/, `$1${lang}"`);
    if (dev && dev !== 'own') d = d.replace(/("device":\{"editor":"enum","options":\[[^\]]*\],"default":")[^"]+"/, `$1${dev}"`);
    if (u.searchParams.get('dark')) d = d.replace('"dark":{"editor":"boolean","default":false}', '"dark":{"editor":"boolean","default":true}');
    if (u.searchParams.get('eink')) d = d.replace('"eink":{"editor":"boolean","default":false}', '"eink":{"editor":"boolean","default":true}');
    res.writeHead(200, { 'content-type': 'text/html' }); res.end(d);
  });
}).listen(0);

// Full-length capture: the device viewport grows to its content so the whole page is checked and shot.
const EXPAND = `.lm[data-dev]:not([data-dev=canvas]) .ds-frame{height:auto !important;overflow:visible !important}
.lm[data-dev]:not([data-dev=canvas]){height:auto !important;min-height:100px;overflow:visible !important}
.lm[data-dev]:not([data-dev=canvas]) .ds{position:relative !important;padding-bottom:40px}
.lm[data-dev]:not([data-dev=canvas]) .ds-frame{position:relative !important;top:96px !important}`;

const measure = () => {
  const root = document.querySelector('.lm'); const frame = root.querySelector('.ds-frame');
  const framed = true;
  const fr = root.getBoundingClientRect();
  const key = (el) => { const p = []; for (let e = el; e && e !== root; e = e.parentElement) { let i = 0; for (let s = e.previousElementSibling; s; s = s.previousElementSibling) i++; p.push(i); } return p.reverse().join('.'); };
  const SKIPW = '[aria-hidden=true],svg,.page,.tile-inner,.m-frame,.pdf-pg,.rp-wrap,.no-mirror,.rd-pb-prev';
  const CONTENT = '.no-tr,[translate=no],[lang=en],.page,.hand,.tile-inner,svg,.t-read,code,pre,bdi,input,textarea,.ds-mono,.m-ms,.pdf-pg,.no-mirror,.rp-wrap,.espread,.epage,.sl,.sc-page,[class*=md-]';
  const res = {}; const texts = [];
  for (const el of root.querySelectorAll('*')) {
    if (!el.checkVisibility || !el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) continue;
    const r = el.getBoundingClientRect(); if (r.width < 1 || r.height < 1) continue;
    let own = ''; let lines = 0; let tr = null; const rects = []; const ocs = getComputedStyle(el); const clip = ocs.overflowX === 'hidden' || ocs.overflowX === 'clip';
    for (const n of el.childNodes) if (n.nodeType === 3 && n.nodeValue.trim()) {
      own += n.nodeValue.trim() + ' '; const rg = document.createRange(); rg.selectNodeContents(n);
      const tops = new Set(); for (const q of rg.getClientRects()) if (q.width > 1) { tops.add(Math.round(q.top / 4)); if (rects.length < 40) rects.push(clip ? [Math.max(q.left, r.left), q.top, Math.min(q.right, r.right), q.bottom] : [q.left, q.top, q.right, q.bottom]); } lines = Math.max(lines, tops.size);
      const b = rg.getBoundingClientRect(); tr = tr ? [Math.min(tr[0], b.left), Math.min(tr[1], b.top), Math.max(tr[2], b.right), Math.max(tr[3], b.bottom)] : [b.left, b.top, b.right, b.bottom];
    }
    own = own.trim();
    const cs = getComputedStyle(el);
    const k = key(el);
    let clipped = false; if (r.left < fr.left - 1 || r.right > fr.right + 1) for (let a = el.parentElement; a && a !== root; a = a.parentElement) { const ac = getComputedStyle(a); if (ac.overflowX !== 'visible') { const ar = a.getBoundingClientRect(); if (ar.left >= fr.left - 1 && ar.right <= fr.right + 1) { clipped = true; break; } } }
    const wide = framed && !clipped && !el.closest(SKIPW) && cs.position !== 'fixed' && (r.left < fr.left - 1 || r.right > fr.right + 1);
    const hidden = cs.overflowX === 'hidden' || cs.overflowX === 'clip';
    const cut = !!own && ((hidden && el.scrollWidth > el.clientWidth + 1) || (cs.webkitLineClamp !== 'none' && el.scrollHeight > el.clientHeight + 1));
    res[k] = { c: (typeof el.className === 'string' ? el.className : 'svg').slice(0, 40) + ' ' + el.tagName, t: own.slice(0, 70), lines, cut, wide, x: Math.round(r.left - fr.left), w: Math.round(r.width), content: !!el.closest(CONTENT) };
    // Only the visible part counts: text scrolled below a container's edge is not drawn over the bar beneath it.
    if (own && tr) { let [l, t, rr, b] = [-1e9, -1e9, 1e9, 1e9];
      for (let a = el.parentElement; a && a !== document.body; a = a.parentElement) { const ac = getComputedStyle(a); if (ac.overflowX !== 'visible' || ac.overflowY !== 'visible') { const q = a.getBoundingClientRect(); l = Math.max(l, q.left); t = Math.max(t, q.top); rr = Math.min(rr, q.right); b = Math.min(b, q.bottom); } }
      const cl = (q) => [Math.max(q[0], l), Math.max(q[1], t), Math.min(q[2], rr), Math.min(q[3], b)];
      const vis = rects.map(cl).filter((q) => q[2] - q[0] > 1 && q[3] - q[1] > 1); rects.length = 0; rects.push(...vis); tr = vis.length ? cl(tr) : null; }
    if (own && tr && !el.closest('svg,[aria-hidden=true],bdi,.page,.hand,.m-ms,.no-mirror,.pdf-pg,.espread,.epage,.sl,.rd-content')) texts.push([k, rects, own.slice(0, 40), tr]);
  }
  const overlaps = [];
  for (let i = 0; i < texts.length; i++) for (let j = i + 1; j < texts.length; j++) {
    const [ka, ra, ta, A] = texts[i], [kb, rb, tb, B] = texts[j];
    if (kb.startsWith(ka + '.') || ka.startsWith(kb + '.')) continue;
    // Bounding boxes first (cheap), then line by line so inline runs that share a paragraph are not flagged.
    if (Math.min(A[2], B[2]) - Math.max(A[0], B[0]) <= 3 || Math.min(A[3], B[3]) - Math.max(A[1], B[1]) <= 4) continue;
    let hit = false;
    for (const a of ra) { for (const b of rb) { const ix = Math.min(a[2], b[2]) - Math.max(a[0], b[0]), iy = Math.min(a[3], b[3]) - Math.max(a[1], b[1]); if (ix > 3 && iy > Math.max(4, 0.3 * Math.min(a[3] - a[1], b[3] - b[1]))) { hit = true; break; } } if (hit) break; }
    if (hit) overlaps.push([ta, tb]);
  }
  let below = 0;
  return { res, overlaps: overlaps.slice(0, 20), fw: Math.round(fr.width), below };
};

const SERIF = /serif/i; const SANS = /sans|roboto|inter|noto sans arabic|material|mono|dejavu sans$/i;
(async () => {
  const browser = await puppeteer.launch({ executablePath: path.join(R, 'chrome/chrome-headless-shell-linux64/chrome-headless-shell'), args: ['--no-sandbox', '--font-render-hinting=none'], env: { ...process.env, LD_LIBRARY_PATH: path.join(R, 'libs') } });
  const page = await browser.newPage(); let errs = [];
  page.on('pageerror', (e) => errs.push('pageerror: ' + e.message.slice(0, 160)));
  page.on('console', async (m) => { if (m.type() === 'error' && !/404|ERR_|net::/.test(m.text())) { let t = m.text(); try { const a = m.args()[0]; if (a) t = await a.evaluate((e) => (e && (e.stack || e.message)) || String(e)); } catch (x) {} errs.push('console: ' + String(t).slice(0, 300)); } });
  if (nofonts) { await page.setRequestInterception(true); page.on('request', (r) => (/fonts\.(googleapis|gstatic)\.com/.test(r.url()) ? r.abort() : r.continue())); }
  const cdp = nofonts ? await page.target().createCDPSession() : null; if (cdp) { await cdp.send('DOM.enable'); await cdp.send('CSS.enable'); }
  const port = server.address().port; const report = {}; const rp = path.join(out, 'check.json'); let prev = {}; try { prev = JSON.parse(fs.readFileSync(rp, 'utf8')); } catch (e) {}
  await page.setViewport({ width: 1440, height: 1000, deviceScaleFactor: 1 });
  for (const b of boards) for (const dv of devices) {
    let base = null;
    for (const lang of langs) {
      errs = [];
      const sz = /^Phone/.test(b) ? [412, 915] : /Portrait/.test(b) ? [800, 1280] : [1280, 800]; await page.setViewport({ width: sz[0], height: sz[1], deviceScaleFactor: 1 });
      await page.goto(`http://127.0.0.1:${port}/${b}.dc.html?lang=${lang}${dark ? '&dark=1' : ''}${eink ? '&eink=1' : ''}`, { waitUntil: 'networkidle0', timeout: 60000 }); await page.evaluate(() => document.fonts.ready); await new Promise((r) => setTimeout(r, 450));
      const m = await page.evaluate(measure);
      const tag = `${b}-${lang}${dark ? '-dark' : ''}${eink ? '-eink' : ''}${nofonts ? '-nofonts' : ''}`;
      if (shots) await page.screenshot({ path: `${out}/${tag}.png` });
      const issues = [];
      for (const k in m.res) { const v = m.res[k]; const e = base && base[k];
        if (v.wide && !(m.res[k.slice(0, k.lastIndexOf('.'))] || {}).wide) issues.push({ kind: 'wide', t: v.t || v.c, x: v.x, w: v.w, fw: m.fw });
        if (v.cut && !(e && e.cut)) issues.push({ kind: 'cut', t: v.t || v.c });
        if (lang !== 'EN' && e && v.t && v.t === e.t && /[A-Za-z]{3,}/.test(v.t) && !v.content && !/^#[0-9A-F]/i.test(v.t)) issues.push({ kind: 'english', t: v.t });
      }
      m.overlaps.forEach((o) => issues.push({ kind: 'overlap', t: o.join(' / ') }));
      if (m.below > 0) issues.push({ kind: 'below', t: m.below + 'px past the artboard' });
      if (cdp) {
        // Which platform fonts draw the interface text when web fonts are blocked.
        const { root } = await cdp.send('DOM.getDocument', { depth: -1 });
        const { nodeIds } = await cdp.send('DOM.querySelectorAll', { nodeId: root.nodeId, selector: '.rd *:not(svg):not(svg *)' });
        const seen = new Map(); let n = 0;
        for (const id of nodeIds) {
          if (n > 700) break;
          let f; try { f = await cdp.send('CSS.getPlatformFontsForNode', { nodeId: id }); } catch (e) { continue; }
          if (!f.fonts || !f.fonts.length) continue; n++;
          const { node } = await cdp.send('DOM.describeNode', { nodeId: id });
          const cls = (node.attributes || []).join(' ');
          if (/\b(m-read|hand|page|no-tr|ds-mono|pdf-pg|pp|pt|ph|peq|pcap|epage|espread|sl|nt|rp-res|t-read)\b|serif'|Markazi|Naskh|Source Serif|Caveat/.test(cls)) continue;
          { let a = node; }
          for (const ft of f.fonts) if (SERIF.test(ft.familyName) && !/sans/i.test(ft.familyName)) seen.set(ft.familyName + ' <' + node.localName + ' ' + cls.slice(0, 60) + '>', 1);
        }
        for (const k of seen.keys()) issues.push({ kind: 'serif', t: k });
      }
      if (lang === 'EN') base = m.res;
      report[tag] = { issues, errors: [...new Set(errs)] };
      const c = {}; issues.forEach((i) => { c[i.kind] = (c[i.kind] || 0) + 1; });
      console.log(tag, JSON.stringify(c), errs.length ? 'ERR ' + errs.length + ' ' + errs[0] : '');
    }
  }
  fs.writeFileSync(rp, JSON.stringify(Object.assign(prev, report), null, 0));
  await browser.close(); server.close();
})().catch((e) => { console.error(e); process.exit(1); });
