// usage: node play.js <file.dc.html> <outPrefix> <w> <h> [stepsJSON]
// Serves the file's folder over http (with the DC runtime as support.js), renders it,
// runs steps and saves <outPrefix>-NN.png after the initial render and after each step.
// steps: [{"click":"css selector"} | {"text":"visible text to click"} | {"drag":[[x,y],[x,y],...]} |
//         {"type":"text"} | {"key":"Enter"} | {"wait":ms} | {"shot":true}]
const path = require('path'), fs = require('fs'), http = require('http');
const puppeteer = require(path.join(__dirname, '../../../../render') + '/node_modules/puppeteer-core');
const RT = path.join(__dirname, '../../../../render') + '/dc-runtime.js';
(async () => {
  const [file, out, w, h, stepsArg] = process.argv.slice(2);
  const dir = path.dirname(path.resolve(file));
  const server = http.createServer((req, res) => {
    let p = decodeURIComponent(req.url.split('?')[0]);
    const f = p.endsWith('/support.js') ? RT : path.join(dir, p);
    if (!f.startsWith(dir) && f !== RT) { res.writeHead(403); return res.end(); }
    fs.readFile(f, (e, d) => { if (e) { res.writeHead(404); return res.end(); }
      const ext = path.extname(f); res.writeHead(200, {'content-type': ext === '.js' ? 'text/javascript' : ext === '.css' ? 'text/css' : ext === '.json' ? 'application/json' : 'text/html'}); res.end(d); });
  }).listen(0);
  const port = server.address().port;
  const browser = await puppeteer.launch({
    executablePath: path.join(path.join(__dirname, '../../../../render') + '', 'chrome/chrome-headless-shell-linux64/chrome-headless-shell'),
    args: ['--no-sandbox', '--font-render-hinting=none'],
    env: { ...process.env, LD_LIBRARY_PATH: path.join(__dirname, '../../../../render') + '/libs' },
  });
  const page = await browser.newPage();
  const errs = [];
  page.on('pageerror', e => errs.push('pageerror: ' + e.message));
  page.on('console', m => { if (m.type() === 'error' || m.type() === 'warning') errs.push(m.type() + ': ' + m.text()); });
  await page.setViewport({ width: +w, height: +h, deviceScaleFactor: +(process.env.SCALE || 1) });
  await page.goto(`http://127.0.0.1:${port}/` + path.basename(file), { waitUntil: 'networkidle0', timeout: 60000 });
  await page.evaluate(() => document.fonts && document.fonts.ready);
  await new Promise(r => setTimeout(r, 700));
  let n = 0; const shot = async () => page.screenshot({ path: `${out}-${String(n++).padStart(2, '0')}.png` });
  await shot();
  const steps = stepsArg ? JSON.parse(fs.existsSync(stepsArg) ? fs.readFileSync(stepsArg, 'utf8') : stepsArg) : [];
  for (const s of steps) {
    try {
      if (s.click) await page.click(s.click);
      else if (s.text) {
        const ok = await page.evaluate(t => { const els = [...document.querySelectorAll('button,a,[role],input,label,summary,li,div,span')];
          const el = els.find(e => e.offsetParent !== null && (e.getAttribute('aria-label') === t || e.textContent.trim() === t)) || els.find(e => e.offsetParent !== null && e.textContent.trim().startsWith(t));
          if (!el) return false; el.scrollIntoView({block:'nearest'}); const r = el.getBoundingClientRect(); window.__pt = [r.x + r.width / 2, r.y + r.height / 2]; return true; }, s.text);
        if (!ok) { errs.push('step: text not found: ' + s.text); continue; }
        const [x, y] = await page.evaluate(() => window.__pt); await page.mouse.click(x, y);
      } else if (s.drag) { const p = s.drag; await page.mouse.move(p[0][0], p[0][1]); await page.mouse.down();
        for (const q of p.slice(1)) await page.mouse.move(q[0], q[1], { steps: 6 }); await page.mouse.up(); }
      else if (s.type) await page.keyboard.type(s.type, { delay: 20 });
      else if (s.key) await page.keyboard.press(s.key);
      else if (s.eval) console.log('EVAL', JSON.stringify(await page.evaluate(s.eval)));
      else if (s.wait) await new Promise(r => setTimeout(r, s.wait));
      if (!s.noshot) { await new Promise(r => setTimeout(r, s.settle || 450)); await shot(); }
    } catch (e) { errs.push('step error ' + JSON.stringify(s) + ': ' + e.message); }
  }
  if (errs.length) console.log(errs.join('\n')); else console.log('no console errors');
  await browser.close(); server.close();
})().catch(e => { console.error(e); process.exit(1); });
