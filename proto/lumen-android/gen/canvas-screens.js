// SPDX-License-Identifier: GPL-3.0-or-later
// Merge the screen boards into out/project/canvas.json without touching the design-system page:
// pages "Android phone" and "Android tablet" get the Places boards (this role) and the Ink and Read boards
// from out/canvas-read.json; DS-Coverage joins the design-system page. Rerun after gen/build.js, which
// rewrites canvas.json with the design-system page only.
'use strict';
const fs = require('fs');
const path = require('path');
const P = require('../kit/paths');

const AREAS = ['Today', 'Library', 'Search', 'FirstRun', 'Settings', 'Sync', 'Share', 'Import', 'Tasks', 'AI', 'Extras'];
const TITLES = { FirstRun: 'First run', AI: 'AI', Extras: 'Trash, tags, lock and more' };
const f = path.join(P.PROJECT, 'canvas.json');
const c = JSON.parse(fs.readFileSync(f, 'utf8'));
for (const k of Object.keys(c.boards)) if (c.boards[k].page !== 'android-system') delete c.boards[k];
c.order = c.order.filter((k) => c.boards[k]);
const add = (file, b) => { if (!fs.existsSync(path.join(P.PROJECT, file))) return; c.boards[file] = Object.assign({ is_interactive: true }, b); if (!c.order.includes(file)) c.order.push(file); };

// Ink and Read take the first rows (y 0 and 920 on the tablet page); Places go below them.
const read = path.join(P.OUT, 'canvas-read.json');
let readNote = 'canvas-read.json missing';
let phoneY = 0, tabY = 0;
if (fs.existsSync(read)) {
  const r = JSON.parse(fs.readFileSync(read, 'utf8'));
  for (const [file, b] of Object.entries(r.boards || {})) {
    add(file, b);
    if (b.page === 'android-phone') phoneY = Math.max(phoneY, b.y + b.h);
    if (b.page === 'android-tablet') tabY = Math.max(tabY, b.y + b.h);
  }
  readNote = Object.keys(r.boards || {}).length + ' Ink and Read boards';
}
phoneY = phoneY ? phoneY + 160 : 0; tabY = tabY ? tabY + 160 : 0;
let px = 0, tx = 0, tpx = 0; let anyPortrait = false;
for (const a of AREAS) {
  const t = TITLES[a] || a;
  add(`Phone-${a}.dc.html`, { page: 'android-phone', title: t, w: 412, h: 915, x: px, y: phoneY }); px += 492;
  add(`Tablet-${a}.dc.html`, { page: 'android-tablet', title: t, w: 1280, h: 800, x: tx, y: tabY }); tx += 1360;
}
for (const a of AREAS) {
  const file = `Tablet-${a}-Portrait.dc.html`;
  if (!fs.existsSync(path.join(P.PROJECT, file))) continue;
  anyPortrait = true;
  add(file, { page: 'android-tablet', title: `${TITLES[a] || a} · portrait`, w: 800, h: 1280, x: tpx, y: tabY + 920 }); tpx += 880;
}
// Coverage sits to the right of the design-system boards.
const ds = Object.values(c.boards).filter((b) => b.page === 'android-system');
const cov = path.join(P.PROJECT, 'DS-Coverage.dc.html');
if (fs.existsSync(cov)) {
  const h = +(/"\$preview":\{"width":1440,"height":(\d+)/.exec(fs.readFileSync(cov, 'utf8')) || [])[1] || 6000;
  add('DS-Coverage.dc.html', { page: 'android-system', title: 'Coverage', w: 1440, h, x: Math.max(...ds.map((b) => b.x + b.w)) + 80, y: 0 });
}
c.pages = [{ id: 'android-system', name: 'Android design system' }, { id: 'android-phone', name: 'Android phone' }, { id: 'android-tablet', name: 'Android tablet' }];
c.title = 'Inkstead · Lumen on Android';
fs.writeFileSync(f, JSON.stringify(c, null, 2));
console.log('canvas.json:', Object.keys(c.boards).length, 'boards;', readNote, anyPortrait ? '; portrait row' : '');
