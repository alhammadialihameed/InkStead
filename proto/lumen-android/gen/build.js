// Build the Android design-system boards and canvas.json.
// node gen/build.js            builds every board with the heights in out/heights.json
// node gen/build.js --measure  builds, measures each board's content and rebuilds to fit
'use strict';
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');
const P = require('../kit/paths');
const b1 = require('./boards1');
const b2 = require('./boards2');
const b3 = require('./boards3');
const bm = require('./boards-motion');

const BOARDS = [
  ['DS-Overview.dc.html', 'Overview', b1.overview], ['DS-Colors.dc.html', 'Colors', b1.colors], ['DS-Type.dc.html', 'Type', b1.type],
  ['DS-Components.dc.html', 'Components', b2.components], ['DS-Icons.dc.html', 'Icons', b1.icons], ['DS-Ink.dc.html', 'Ink and pen tray', b2.inkTray],
  ['DS-Glow.dc.html', 'Glow', b2.glow], ['DS-Navigation.dc.html', 'Navigation by width class', b2.navigation], ['DS-Patterns.dc.html', 'Patterns', b2.patterns],
  ['DS-Motion.dc.html', 'Motion', b2.motion], ['DS-Languages.dc.html', 'Languages and RTL', b3.languages],
  // Motion moments, catalog patterns and the per-screen map (gen/boards-motion.js)
  ...bm.ALL,
];
const HFILE = path.join(P.OUT, 'heights.json');

function buildAll(heights) {
  for (const [file, , fn] of BOARDS) {
    fn();
    // Height from the measure pass: rewrite the root size and the preview size (width 1440 stays).
    if (heights[file]) {
      const f = path.join(P.PROJECT, file);
      let html = fs.readFileSync(f, 'utf8');
      html = html.replace(/(<div class="lm an"[^>]*style="width:1440px;height:)\d+px/, `$1${heights[file]}px`)
        .replace(/("\$preview":\{"width":1440,"height":)\d+/, `$1${heights[file]}`);
      fs.writeFileSync(f, html);
    }
  }
}

function canvas(heights) {
  const boards = {}; const order = BOARDS.map(([f]) => f);
  // Two columns of 1440 with 80 gaps, stacked in reading order.
  const col = [0, 0];
  BOARDS.forEach(([f, title]) => {
    const h = heights[f] || 2000; const c = col[0] <= col[1] ? 0 : 1;
    boards[f] = { h, is_interactive: true, page: 'android-system', title, w: 1440, x: c * 1520, y: col[c] };
    col[c] += h + 120;
  });
  fs.writeFileSync(path.join(P.PROJECT, 'canvas.json'), JSON.stringify({ v: 3, attachments: {}, boards, createdOnFiles: { at: new Date().toISOString().replace(/\.\d+Z$/, 'Z'), v: 1 }, designSystems: [], launch: { page: 'android-system', view: 'canvas' }, notes: {}, order, pages: [{ id: 'android-system', name: 'Android design system' }], title: 'Inkstead · Lumen on Android — design system' }, null, 2));
}

let heights = fs.existsSync(HFILE) ? JSON.parse(fs.readFileSync(HFILE, 'utf8')) : {};
buildAll(heights);
if (process.argv.includes('--measure')) {
  const files = BOARDS.map(([f]) => path.join(P.PROJECT, f));
  const out = execFileSync('node', [path.join(__dirname, 'measure.js'), ...files], { encoding: 'utf8' });
  heights = JSON.parse(out.trim().split('\n').pop());
  fs.writeFileSync(HFILE, JSON.stringify(heights, null, 2));
  buildAll(heights);
  console.log('heights', JSON.stringify(heights));
}
canvas(heights);
console.log('canvas.json written');
// Screen boards and the coverage board live on the same canvas: merge them back after the rewrite above.
require('./canvas-screens');
