// RTL parity renderer. English is the reference; Arabic must be its mirror image.
// node pair.js <outDir> <dev/Board>[,<dev/Board>...] [--taps N] [--langs EN,AR] [--block] [--fonts] [--noshots]
// Per board: first frame plus the first N controls one tap deep (matched by DOM path, same picks in every
// language; DS boards: first frame plus the iPhone size class from the board's own device switch).
// Writes <out>/<dev>-<Board>.json { W, H, picks, frames: { EN: [measure...], AR: [...] }, fonts, errors }
// and <out>/<dev>-<Board>-<LANG>-t<i>.png. --block aborts Google font requests (fallback check).
// --fonts records the platform font Chrome used for one sample per (family, weight, style, script).
'use strict';
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const puppeteer = require(R + '/node_modules/puppeteer-core');
const path = require('path'), fs = require('fs'), http = require('http');
const P = process.env.PAR_PROJECT || path.resolve(__dirname, '..', '..', 'project');
const RT = path.join(R, 'dc-runtime.js');
const args = process.argv.slice(2);
const out = path.resolve(args[0]); fs.mkdirSync(out, { recursive: true });
const boards = args[1].split(',');
const opt = (k, d) => args.includes(k) ? args[args.indexOf(k) + 1] : d;
const taps = +opt('--taps', 4); const langs = opt('--langs', 'EN,AR').split(',');
const still = args.includes('--still'); const block = args.includes('--block'), fonts = args.includes('--fonts'), noshots = args.includes('--noshots');

let curLang = null;
const server = http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x'); const p = decodeURIComponent(u.pathname);
  if (p.endsWith('/support.js')) return fs.readFile(RT, (e, d) => { res.writeHead(200, { 'content-type': 'text/javascript' }); res.end(d); });
  fs.readFile(path.join(P, p), 'utf8', (e, d) => {
    if (e) { res.writeHead(404); return res.end(); }
    // the language sticks for the whole process: a tap that opens another board keeps it
    const l = u.searchParams.get('lang') || curLang; if (l) d = d.replace(/("language":\{"editor":"enum","options":\["EN","NL","AR","Pseudo"\],"default":")[A-Za-z]+"/, `$1${l}"`);
    res.writeHead(200, { 'content-type': 'text/html' }); res.end(d);
  });
}).listen(0);

// In page: every visible element under .lm with box, text, type and whether it is content or decoration.
const measure = () => {
  const W = innerWidth, H = innerHeight; const root = document.querySelector('.lm'); if (!root) return {};
  const CONTENT = '.page,.pageink,.epage,.espread,.pdf-pg,.pdf-page,.pdf-stage,.t-read,.hand,.scrollbook,.md-col,.mdl,.tile-inner,.no-tr,[translate=no],canvas,.sl,.no-mirror,.ink-surface,.sc-page,pre,code';
  const CTRL = 'button,a,[role=tab],.chip,.tab,.seg>*,.row,.sb-row,.menu-item,.btn';
  const key = el => { const p = []; for (let e = el; e && e !== root; e = e.parentElement) { let i = 0; for (let s = e.previousElementSibling; s; s = s.previousElementSibling) i++; p.push(i); } return p.reverse().join('.'); };
  const res = {};
  for (const el of root.querySelectorAll('*')) {
    if (el.closest('svg') && el.tagName.toLowerCase() !== 'svg') continue;
    if (!el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) continue;
    const r = el.getBoundingClientRect(); if (r.width < 1 || r.height < 1 || r.bottom < 0 || r.right < 0 || r.left > W || r.top > H) continue;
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
    const cut = !!txt && ((hidden && el.scrollWidth > el.clientWidth + 1) || (cs.webkitLineClamp !== 'none' && el.scrollHeight > el.clientHeight + 1));
    const cls = typeof el.className === 'string' ? el.className : (el.className && el.className.baseVal) || '';
    const allText = el.textContent.trim();
    res[key(el)] = {
      x: +r.left.toFixed(1), y: +r.top.toFixed(1), w: +r.width.toFixed(1), h: +r.height.toFixed(1), lines, t: txt.trim().slice(0, 50),
      tr: tr && tr.map(v => +v.toFixed(1)), cut, tag: el.tagName.toLowerCase(), cls: cls.slice(0, 40),
      ctrl: el.matches(CTRL), content: !!el.closest(CONTENT), decor: !allText && !el.matches(CTRL) && !el.closest(CTRL) && el.tagName.toLowerCase() !== 'svg' && (cs.position === 'absolute' || cs.position === 'fixed') && r.width * r.height > 2500,
      ff: txt ? cs.fontFamily.slice(0, 60) : '', fw: txt ? cs.fontWeight : '', fs: txt ? parseFloat(cs.fontSize) : 0, fst: txt ? cs.fontStyle : '', ta: txt ? cs.textAlign : '',
      dir: cs.direction, tf: cs.transform !== 'none' ? cs.transform.slice(0, 60) : '',
    };
  }
  return res;
};

(async () => {
  const browser = await puppeteer.launch({ executablePath: path.join(R, 'chrome/chrome-headless-shell-linux64/chrome-headless-shell'), args: ['--no-sandbox', '--font-render-hinting=none'], env: { ...process.env, LD_LIBRARY_PATH: path.join(R, 'libs') } });
  const page = await browser.newPage(); let errs = [];
  page.on('pageerror', e => errs.push('pageerror: ' + e.message.slice(0, 160)));
  if (block) { await page.setRequestInterception(true); page.on('request', q => /fonts\.(googleapis|gstatic)\.com/.test(q.url()) ? q.abort() : q.continue()); }
  // --still: no animations or transitions, so two runs of the same source give the same boxes and pixels.
  if (still) await page.evaluateOnNewDocument(() => { const st = document.createElement('style'); st.textContent = '*,*::before,*::after{animation:none!important;transition:none!important;caret-color:transparent!important}'; document.addEventListener('DOMContentLoaded', () => document.head.appendChild(st)); });
  const cdp = fonts ? await page.target().createCDPSession() : null;
  if (cdp) { await cdp.send('DOM.enable'); await cdp.send('CSS.enable'); }
  // Like most desktop browsers, make the default face a serif, so a stack without a generic family shows up.
  if (cdp) await cdp.send('Page.setFontFamilies', { fontFamilies: { standard: 'DejaVu Serif', serif: 'DejaVu Serif', sansSerif: 'DejaVu Sans', fixed: 'DejaVu Sans Mono' } });
  const port = server.address().port;
  for (const db of boards) {
    const [dev, b] = db.split('/');
    const html = fs.readFileSync(path.join(P, dev, b + '.dc.html'), 'utf8');
    const m = /"\$preview"\s*:\s*\{\s*"width"\s*:\s*(\d+)\s*,\s*"height"\s*:\s*(\d+)/.exec(html);
    const W = m ? +m[1] : 1180, H = m ? +m[2] : 820; const ds = dev === 'system';
    await page.setViewport({ width: W, height: H, deviceScaleFactor: 1 });
    const load = async (lang) => { curLang = lang; await page.goto(`http://127.0.0.1:${port}/${dev}/${b}.dc.html?lang=${lang}`, { waitUntil: 'networkidle0', timeout: 90000 }); await page.evaluate(() => document.fonts && document.fonts.ready); await new Promise(r => setTimeout(r, ds ? 700 : 900)); };
    const center = async (k) => page.evaluate((k) => { let e = document.querySelector('.lm'); for (const i of k.split('.')) { e = e && e.children[+i]; } if (!e) return null; const r = e.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; }, k);
    // DS: switch the specimens to the iPhone size class through the board's own device pull-down.
    const dsPhone = async () => {
      const ok = await page.evaluate(() => { const b = document.querySelector('.ds-dev .seg-pull'); if (!b || !b.getClientRects().length) return false; b.click(); return true; });
      if (!ok) return false; await new Promise(r => setTimeout(r, 300));
      const hit = await page.evaluate(() => { const it = [...document.querySelectorAll('.ds-dev .menu-item')].filter(x => x.getClientRects().length); const i = it.findIndex(x => /iPhone/.test(x.textContent)); if (i < 0) return false; it[i].click(); return true; });
      await new Promise(r => setTimeout(r, 500)); return hit;
    };
    const rec = { dev, b, W, H, picks: [], frames: {}, fonts: {}, errors: [] };
    errs = [];
    // picks from the English first frame
    await load('EN'); const m0 = await page.evaluate(measure);
    if (!ds) {
      const seen = new Set();
      for (const [k, v] of Object.entries(m0)) {
        if (!v.ctrl || v.w < 6 || v.h < 6 || v.tag === 'a' && false) continue;
        const pk = Math.round((v.x + v.w / 2) / 10) + ':' + Math.round((v.y + v.h / 2) / 10); if (seen.has(pk)) continue; seen.add(pk);
        rec.picks.push({ k, t: v.t || v.cls }); if (rec.picks.length >= taps) break;
      }
    } else rec.picks.push({ k: 'ds-iphone', t: 'iPhone size class' });
    for (const lang of langs) {
      const fr = [];
      for (let i = 0; i <= rec.picks.length; i++) {
        try {
          await load(lang);
          if (i > 0) {
            const pk = rec.picks[i - 1];
            if (pk.k === 'ds-iphone') { if (!(await dsPhone())) { fr.push(null); continue; } }
            else { const c = await center(pk.k); if (!c) { fr.push(null); continue; } await page.mouse.click(c[0], c[1]); await new Promise(r => setTimeout(r, 650)); }
          }
          if (!noshots) await page.screenshot({ path: `${out}/${dev}-${b}-${lang}-t${i}.png` });
          fr.push(await page.evaluate(measure));
          if (fonts && i === 0) rec.fonts[lang] = await platformFonts();
        } catch (e) { errs.push('frame ' + i + ': ' + e.message.slice(0, 120)); fr.push(null); }
      }
      rec.frames[lang] = fr;
    }
    rec.errors = [...new Set(errs)];
    fs.writeFileSync(`${out}/${dev}-${b}.json`, JSON.stringify(rec));
    console.log(dev + '/' + b, 'picks', rec.picks.length, 'errors', rec.errors.length);
  }
  await browser.close(); server.close();

  // One sample element per (declared family, weight, style, script): the faces Chrome really drew it with.
  async function platformFonts() {
    const n = await page.evaluate(() => {
      const root = document.querySelector('.lm'); const seen = new Map(); let i = 0;
      const AR = /[؀-ۿ]/, LAT = /[A-Za-z]/;
      document.querySelectorAll('[data-pfk]').forEach(e => e.removeAttribute('data-pfk'));
      for (const el of root.querySelectorAll('*')) {
        let own = ''; for (const c of el.childNodes) if (c.nodeType === 3) own += c.nodeValue; own = own.trim(); if (!own) continue;
        if (!el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) continue;
        const cs = getComputedStyle(el); const sc = (LAT.test(own) ? 'L' : '') + (AR.test(own) ? 'A' : ''); if (!sc) continue;
        const sig = cs.fontFamily + '|' + cs.fontWeight + '|' + cs.fontStyle + '|' + sc;
        if (seen.has(sig)) continue; seen.set(sig, i); el.setAttribute('data-pfk', i + '|' + sig + '|' + own.slice(0, 30)); i++;
      }
      return i;
    });
    const doc = await cdp.send('DOM.getDocument', { depth: -1 });
    const { nodeIds } = await cdp.send('DOM.querySelectorAll', { nodeId: doc.root.nodeId, selector: '[data-pfk]' });
    const res = [];
    for (const id of nodeIds) {
      const { attributes } = await cdp.send('DOM.getAttributes', { nodeId: id });
      const v = attributes[attributes.indexOf('data-pfk') + 1];
      try { const { fonts } = await cdp.send('CSS.getPlatformFontsForNode', { nodeId: id }); res.push({ sig: v, used: fonts.map(f => f.familyName + (f.isCustomFont ? '*' : '') + ':' + f.glyphCount) }); } catch (e) { }
    }
    return res;
  }
})().catch(e => { console.error(e); process.exit(1); });
