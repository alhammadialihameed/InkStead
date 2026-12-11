// node sheet.js out.png cols width img1 img2 ... : labelled grid contact sheet (each image scaled to `width` px).
const fs = require('fs'), path = require('path');
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const puppeteer = require(R + '/node_modules/puppeteer-core');
(async () => {
  const [out, cols, w, ...imgs] = process.argv.slice(2);
  const html = `<body style="margin:0;background:#777;font:13px sans-serif;color:#fff"><div style="display:grid;grid-template-columns:repeat(${cols},${w}px);gap:8px;padding:8px">${imgs.map(f => `<figure style="margin:0"><img src="data:image/png;base64,${fs.readFileSync(f).toString('base64')}" style="width:${w}px;display:block"><figcaption>${path.basename(f, '.png')}</figcaption></figure>`).join('')}</div></body>`;
  const b = await puppeteer.launch({ executablePath: R + '/chrome/chrome-headless-shell-linux64/chrome-headless-shell', args: ['--no-sandbox'], env: { ...process.env, LD_LIBRARY_PATH: R + '/libs' } });
  const p = await b.newPage(); await p.setViewport({ width: cols * (+w + 8) + 8, height: 800 }); await p.setContent(html);
  await p.screenshot({ path: out, fullPage: true }); await b.close();
})();
