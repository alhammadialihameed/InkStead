// node montage.js out.png scale img1 img2 ... : side-by-side contact sheet (for reviewing renders).
const path = require('path'), fs = require('fs');
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const puppeteer = require(R + '/node_modules/puppeteer-core');
(async () => {
  const [out, scale, ...imgs] = process.argv.slice(2);
  const html = `<body style="margin:0;background:#888;display:flex;gap:6px;align-items:flex-start">${imgs.map((f) => `<img src="data:image/png;base64,${fs.readFileSync(f).toString('base64')}" style="zoom:${scale}">`).join('')}</body>`;
  const b = await puppeteer.launch({ executablePath: R + '/chrome/chrome-headless-shell-linux64/chrome-headless-shell', args: ['--no-sandbox'], env: { ...process.env, LD_LIBRARY_PATH: R + '/libs' } });
  const p = await b.newPage(); await p.setViewport({ width: 2400, height: 1200 }); await p.setContent(html);
  const dim = await p.evaluate(() => { const r = document.body.scrollWidth; const h = Math.max(...[...document.images].map((i) => i.getBoundingClientRect().height)); return [r, h]; });
  await p.setViewport({ width: Math.ceil(dim[0]), height: Math.ceil(dim[1]) }); await p.screenshot({ path: out }); await b.close();
})();
