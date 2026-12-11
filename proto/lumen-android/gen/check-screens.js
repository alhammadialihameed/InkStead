// SPDX-License-Identifier: GPL-3.0-or-later
// Screen boards: language x state check at the board's real size (gen/check.js does the DS boards).
// node gen/check-screens.js <outDir> [--boards Phone-Today,...] [--langs EN,NL,AR] [--states normal,empty,...]
//                           [--dark] [--eink] [--big] [--nofonts] [--noshots]
// Flags per render (English in the same state is the baseline):
//   wide     an element past the board edge that no scroll or clip container holds
//   cut      text cut by an ellipsis or hidden overflow that English does not cut at the same place
//   overlap  two visible text runs drawn on top of each other (visible part only, after scroll clipping)
//   english  NL/AR text identical to English that is not content (untranslated)
//   serif    (--nofonts) interface text drawn in a serif face when web fonts are blocked
'use strict';
const R = path0();
function path0() { return require('path').resolve(__dirname, '../../../render'); }
const puppeteer = require(R + '/node_modules/puppeteer-core');
const path = require('path'), fs = require('fs'), http = require('http');
const PR = path.resolve(__dirname, '..', 'out', 'project'); const RT = path.join(R, 'dc-runtime.js');
const args = process.argv.slice(2); const out = path.resolve(args[0]); fs.mkdirSync(out, { recursive: true });
const opt = (k, d) => args.includes(k) ? args[args.indexOf(k) + 1].split(',') : d;
const MINE = ['FirstRun', 'Library', 'Today', 'Search', 'Settings', 'Sync', 'Share', 'Import', 'Extras', 'AI', 'Tasks'];
const boards = opt('--boards', fs.readdirSync(PR).filter((f) => /^(Phone|Tablet)-/.test(f) && MINE.includes(f.replace(/^[A-Za-z]+-|(-Portrait)?\.dc\.html$/g, ''))).map((f) => f.replace('.dc.html', '')));
const langs = opt('--langs', ['EN', 'NL', 'AR']); const states = opt('--states', ['normal']);
const dark = args.includes('--dark'); const eink = args.includes('--eink'); const big = args.includes('--big'); const nofonts = args.includes('--nofonts'); const shots = !args.includes('--noshots');

const server = http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x'); const p = decodeURIComponent(u.pathname);
  if (p.endsWith('/support.js')) return fs.readFile(RT, (e, d) => { res.writeHead(200, { 'content-type': 'text/javascript' }); res.end(d); });
  fs.readFile(path.join(PR, p), 'utf8', (e, d) => {
    if (e) { res.writeHead(404); return res.end(); }
    const lang = u.searchParams.get('lang'), st = u.searchParams.get('st');
    if (lang) d = d.replace(/("language":\{"editor":"enum","options":\["EN","NL","AR","Pseudo"\],"default":")[A-Za-z]+"/, `$1${lang}"`);
    if (st) d = d.replace('"st":"normal"', `"st":"${st}"`);
    if (u.searchParams.get('big')) d = d.replace('"big":false', '"big":true');
    if (u.searchParams.get('dark')) d = d.replace('"dark":{"editor":"boolean","default":false}', '"dark":{"editor":"boolean","default":true}');
    if (u.searchParams.get('eink')) d = d.replace('"eink":{"editor":"boolean","default":false}', '"eink":{"editor":"boolean","default":true}');
    res.writeHead(200, { 'content-type': 'text/html' }); res.end(d);
  });
}).listen(0);

const measure = () => {
  const root = document.querySelector('.lm'); const fr = root.getBoundingClientRect();
  const key = (el) => { const p = []; for (let e = el; e && e !== root; e = e.parentElement) { let i = 0; for (let s = e.previousElementSibling; s; s = s.previousElementSibling) i++; p.push(i); } return p.reverse().join('.'); };
  const CONTENT = '.no-tr,[translate=no],[lang=en],.page,.hand,svg,code,pre,bdi,input,textarea,.m-ms,.sc-tile,.sc-av';
  // Visible box of an element after every clipping ancestor.
  const visible = (el, r) => { let [l, t, rr, b] = [r.left, r.top, r.right, r.bottom];
    for (let a = el.parentElement; a && a !== document.body; a = a.parentElement) { const cs = getComputedStyle(a); if (cs.overflowX !== 'visible' || cs.overflowY !== 'visible') { const q = a.getBoundingClientRect(); l = Math.max(l, q.left); t = Math.max(t, q.top); rr = Math.min(rr, q.right); b = Math.min(b, q.bottom); } }
    return rr - l > 1 && b - t > 1 ? [l, t, rr, b] : null; };
  const res = {}; const texts = [];
  for (const el of root.querySelectorAll('*')) {
    if (!el.checkVisibility || !el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) continue;
    const r = el.getBoundingClientRect(); if (r.width < 1 || r.height < 1) continue;
    const vis = visible(el, r); if (!vis) continue;
    let own = ''; const rects = []; const ecs = getComputedStyle(el);
    // Arabic faces report glyph boxes taller than the line; clamp each run to its line box around the centre.
    const lh = parseFloat(ecs.lineHeight) || parseFloat(ecs.fontSize) * 1.25;
    for (const n of el.childNodes) if (n.nodeType === 3 && n.nodeValue.trim()) {
      own += n.nodeValue.trim() + ' '; const rg = document.createRange(); rg.selectNodeContents(n);
      for (const q of rg.getClientRects()) if (q.width > 1 && rects.length < 40) { const cy = (q.top + q.bottom) / 2, hh = Math.min(q.height, lh) / 2; const l = Math.max(q.left, vis[0]), t = Math.max(cy - hh, vis[1]), rr = Math.min(q.right, vis[2]), b = Math.min(cy + hh, vis[3]); if (rr - l > 1 && b - t > 1) rects.push([l, t, rr, b]); }
    }
    own = own.trim(); const cs = getComputedStyle(el); const k = key(el);
    // Wide: past the board edge and not held by a clipping ancestor inside the board.
    let held = false; if (r.left < fr.left - 1 || r.right > fr.right + 1) for (let a = el.parentElement; a && a !== root; a = a.parentElement) { const ac = getComputedStyle(a); if (ac.overflowX !== 'visible') { const ar = a.getBoundingClientRect(); if (ar.left >= fr.left - 1 && ar.right <= fr.right + 1) { held = true; break; } } }
    const wide = !held && cs.position !== 'fixed' && (r.left < fr.left - 1 || r.right > fr.right + 1) && !el.closest('svg,[aria-hidden=true]');
    const hidden = cs.overflowX === 'hidden' || cs.overflowX === 'clip';
    const cut = !!own && ((hidden && el.scrollWidth > el.clientWidth + 1) || (cs.webkitLineClamp !== 'none' && el.scrollHeight > el.clientHeight + 1));
    res[k] = { c: (typeof el.className === 'string' ? el.className : 'svg').slice(0, 40) + ' ' + el.tagName, t: own.slice(0, 70), cut, wide, x: Math.round(r.left - fr.left), w: Math.round(r.width), content: !!el.closest(CONTENT) };
    if (own && rects.length && !el.closest('svg,[aria-hidden=true],.page,.hand,.m-ms')) texts.push([k, rects, own.slice(0, 40)]);
  }
  const overlaps = [];
  for (let i = 0; i < texts.length; i++) for (let j = i + 1; j < texts.length; j++) {
    const [ka, ra, ta] = texts[i], [kb, rb, tb] = texts[j];
    if (kb.startsWith(ka + '.') || ka.startsWith(kb + '.')) continue;
    let hit = false;
    for (const a of ra) { for (const b of rb) { const ix = Math.min(a[2], b[2]) - Math.max(a[0], b[0]), iy = Math.min(a[3], b[3]) - Math.max(a[1], b[1]); if (ix > 3 && iy > Math.max(4, 0.3 * Math.min(a[3] - a[1], b[3] - b[1]))) { hit = true; break; } } if (hit) break; }
    if (hit) overlaps.push([ta, tb]);
  }
  return { res, overlaps: overlaps.slice(0, 20), fw: Math.round(fr.width) };
};

const SERIF = /serif/i;
(async () => {
  const browser = await puppeteer.launch({ executablePath: path.join(R, 'chrome/chrome-headless-shell-linux64/chrome-headless-shell'), args: ['--no-sandbox', '--font-render-hinting=none'], env: { ...process.env, LD_LIBRARY_PATH: path.join(R, 'libs') } });
  const page = await browser.newPage(); let errs = [];
  page.on('pageerror', (e) => errs.push('pageerror: ' + e.message.slice(0, 160)));
  page.on('console', (m) => { if (m.type() === 'error' && !/404|ERR_|net::/.test(m.text())) errs.push('console: ' + m.text().slice(0, 160)); });
  if (nofonts) { await page.setRequestInterception(true); page.on('request', (r) => (/fonts\.(googleapis|gstatic)\.com/.test(r.url()) ? r.abort() : r.continue())); }
  const cdp = nofonts ? await page.target().createCDPSession() : null; if (cdp) { await cdp.send('DOM.enable'); await cdp.send('CSS.enable'); }
  const port = server.address().port; const report = {}; const rp = path.join(out, 'check.json'); let prev = {}; try { prev = JSON.parse(fs.readFileSync(rp, 'utf8')); } catch (e) {}
  for (const b of boards) {
    const html = fs.readFileSync(path.join(PR, b + '.dc.html'), 'utf8');
    const [, w, h] = /"\$preview":\{"width":(\d+),"height":(\d+)/.exec(html) || [0, 1280, 800];
    await page.setViewport({ width: +w, height: +h, deviceScaleFactor: 1 });
    for (const st of states) {
      let base = null;
      for (const lang of langs) {
        errs = [];
        await page.goto(`http://127.0.0.1:${port}/${b}.dc.html?lang=${lang}&st=${st}${dark ? '&dark=1' : ''}${eink ? '&eink=1' : ''}${big ? '&big=1' : ''}`, { waitUntil: 'networkidle0', timeout: 60000 });
        await page.evaluate(() => document.fonts.ready); await new Promise((r) => setTimeout(r, 500));
        const m = await page.evaluate(measure);
        const tag = `${b}-${st}-${lang}${dark ? '-dark' : ''}${eink ? '-eink' : ''}${big ? '-big' : ''}${nofonts ? '-nofonts' : ''}`;
        if (shots) await page.screenshot({ path: `${out}/${tag}.png` });
        const issues = [];
        for (const k in m.res) { const v = m.res[k]; const e = base && base[k];
          if (v.wide && !(m.res[k.slice(0, k.lastIndexOf('.'))] || {}).wide) issues.push({ kind: 'wide', t: v.t || v.c, x: v.x, w: v.w, fw: m.fw });
          if (v.cut && !(e && e.cut)) issues.push({ kind: 'cut', t: v.t || v.c });
          if (lang !== 'EN' && e && v.t && v.t === e.t && /[A-Za-z]{3,}/.test(v.t) && !v.content) issues.push({ kind: 'english', t: v.t });
        }
        m.overlaps.forEach((o) => issues.push({ kind: 'overlap', t: o.join(' / ') }));
        if (cdp) {
          const { root } = await cdp.send('DOM.getDocument', { depth: -1 });
          const { nodeIds } = await cdp.send('DOM.querySelectorAll', { nodeId: root.nodeId, selector: '.lm *:not(svg):not(svg *)' });
          const seen = new Map(); let n = 0;
          for (const id of nodeIds) {
            if (n > 500) break;
            let f; try { f = await cdp.send('CSS.getPlatformFontsForNode', { nodeId: id }); } catch (e) { continue; }
            if (!f.fonts || !f.fonts.length) continue; n++;
            const { node } = await cdp.send('DOM.describeNode', { nodeId: id }); const cls = (node.attributes || []).join(' ');
            if (/\b(m-read|hand|page|no-tr)\b|Markazi|Naskh|Source Serif/.test(cls)) continue;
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
  }
  fs.writeFileSync(rp, JSON.stringify(Object.assign(prev, report), null, 0));
  await browser.close(); server.close();
})().catch((e) => { console.error(e); process.exit(1); });
