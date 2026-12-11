// node measure.js <file.dc.html>... : prints {file: bottom of .ds-body + 56} after render (for board heights).
const path = require('path'), fs = require('fs'), http = require('http');
const R = path.resolve(__dirname, '../../../render');
const puppeteer = require(R + '/node_modules/puppeteer-core');
(async () => {
  const files = process.argv.slice(2); const out = {};
  const browser = await puppeteer.launch({ executablePath: R + '/chrome/chrome-headless-shell-linux64/chrome-headless-shell', args: ['--no-sandbox'], env: { ...process.env, LD_LIBRARY_PATH: R + '/libs' } });
  for (const file of files) {
    const dir = path.dirname(path.resolve(file));
    const server = http.createServer((req, res) => { const u = new URL(req.url, 'http://x'); const p = decodeURIComponent(u.pathname); const f = p.endsWith('/support.js') ? R + '/dc-runtime.js' : path.join(dir, p); const lang = u.searchParams.get('lang');
      fs.readFile(f, (e, d) => { if (e) { res.writeHead(404); return res.end(); } if (lang && f.endsWith('.html')) d = String(d).replace(/("language":\{"editor":"enum","options":\["EN","NL","AR","Pseudo"\],"default":")[A-Za-z]+"/, `$1${lang}"`); res.writeHead(200, { 'content-type': f.endsWith('.js') ? 'text/javascript' : 'text/html' }); res.end(d); }); }).listen(0);
    // The tallest language sets the height (Arabic lines run taller, Dutch runs longer).
    const page = await browser.newPage(); await page.setViewport({ width: 1440, height: 1200 }); let hmax = 0;
    for (const lang of ['EN', 'NL', 'AR']) {
      await page.goto(`http://127.0.0.1:${server.address().port}/` + path.basename(file) + '?lang=' + lang, { waitUntil: 'networkidle0', timeout: 60000 });
      await page.evaluate(() => document.fonts && document.fonts.ready); await new Promise((r) => setTimeout(r, 400));
      const hh = await page.evaluate(() => { const b = document.querySelector('.ds-body'); return b ? Math.ceil(b.getBoundingClientRect().bottom + 56) : 0; }); hmax = Math.max(hmax, hh);
    }
    out[path.basename(file)] = hmax;
    await page.close(); server.close();
  }
  await browser.close(); console.log(JSON.stringify(out));
})();
