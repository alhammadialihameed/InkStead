// Review helper (not an artboard): node contact.js out.png scale a.png b.png ... -> one row contact sheet.
const path = require('path');
const R = path.join(__dirname, '../../../../render') + '/';
const puppeteer = require(R + 'node_modules/puppeteer-core');
const fs = require('fs');
(async () => {
  const [out, scale, ...files] = process.argv.slice(2);
  const imgs = files.map((f) => 'data:image/png;base64,' + fs.readFileSync(f).toString('base64'));
  const html = `<body style="margin:0;background:#888;display:flex;gap:8px;align-items:flex-start">${imgs.map((s) => `<img src="${s}" style="zoom:${scale}">`).join('')}</body>`;
  const browser = await puppeteer.launch({ executablePath: R + 'chrome/chrome-headless-shell-linux64/chrome-headless-shell', args: ['--no-sandbox'], env: { ...process.env, LD_LIBRARY_PATH: R + 'libs' } });
  const page = await browser.newPage(); await page.setViewport({ width: 4000, height: 2000 });
  await page.setContent(html); await new Promise((r) => setTimeout(r, 300));
  const box = await page.evaluate(() => { const r = Math.max(...[...document.images].map((i) => i.getBoundingClientRect().right)), h = Math.max(...[...document.images].map((i) => i.getBoundingClientRect().height)); return [r, h]; });
  await page.screenshot({ path: out, clip: { x: 0, y: 0, width: Math.min(box[0], 4000), height: Math.ceil(box[1]) } });
  await browser.close();
})();
