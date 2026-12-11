// SPDX-License-Identifier: GPL-3.0-or-later
// Inkstead brand: the Lumen Arch mark and the five app icons (iOS alternate icons). One place for every board.
// Sources are the owner-approved SVGs in kit/brand/ (copied from logo-concepts/svg).
'use strict';
const fs = require('fs');
const path = require('path');
const read = f => fs.readFileSync(path.join(__dirname, 'brand', f + '.svg'), 'utf8').trim();

// id, name, file. The first is the default icon.
const ICONS = [
  ['arch', 'Lumen Arch', 'lumen-arch-icon'],
  ['paper', 'Paper Arch', 'paper-arch-icon'],
  ['lighton', 'Light On', 'light-on-icon'],
  ['nib', 'Nib Arch', 'nib-arch-icon'],
  ['stroke', 'One Stroke', 'one-stroke-icon'],
];

let N = 0;
// Gradient and filter ids must be unique per copy on one board.
function uniq(svg) {
  const s = 'b' + (N++).toString(36);
  return svg.replace(/\bid="([\w-]+)"/g, `id="$1${s}"`).replace(/url\(#([\w-]+)\)/g, `url(#$1${s})`);
}
function sized(svg, w, h) {
  return svg.replace(/<svg([^>]*?)\swidth="[^"]*"\s+height="[^"]*"/, `<svg$1 width="${w}" height="${h}"`).replace('<svg ', '<svg aria-hidden="true" focusable="false" ');
}

// Full app icon art (square; the container rounds it). size: px or '100%'.
function iconArt(id = 'arch', size = '100%') {
  const row = ICONS.find(r => r[0] === id) || ICONS[0];
  return uniq(sized(read(row[2]), size, size));
}
// A rounded app icon tile (iOS corner ratio about 22.5%).
function appIcon(id = 'arch', size = 60, o = {}) {
  return `<span class="app-icon${o.cls ? ' ' + o.cls : ''}" style="width:${size}px;height:${size}px;border-radius:${(size * 0.225).toFixed(1)}px${o.style ? ';' + o.style : ''}">${iconArt(id)}</span>`;
}
// The icon the person picked (Settings > Appearance > App Icon). Shows one of five by the root's data-appicon.
function currentIcon() {
  return `<span class="app-icon-set">${ICONS.map(([id]) => `<i class="ai-${id}">${iconArt(id)}</i>`).join('')}</span>`;
}
// The bare mark (no tile): blue arch with a door of light. Dark theme uses the lighter set.
function mark(h = 24) {
  const w = (h * 56 / 67).toFixed(1);
  return `<span class="brand-mark" style="width:${w}px;height:${h}px">${sized(read('lumen-arch-mark'), '100%', '100%').replace('<svg ', '<svg class="bm-l" ')}${sized(read('lumen-arch-mark-dark'), '100%', '100%').replace('<svg ', '<svg class="bm-d" ')}</span>`;
}

const CSS = `
.app-icon{display:inline-block;flex:none;overflow:hidden;box-shadow:0 0 0 .5px rgba(0,0,0,.12),0 3px 8px -4px rgba(0,0,0,.3)}
.app-icon>svg,.app-icon-set svg{display:block;width:100%;height:100%}
.app-icon-set{display:block;width:100%;height:100%}
.app-icon-set>i{display:none;width:100%;height:100%}
.lm:not([data-appicon]) .app-icon-set>.ai-arch,.lm[data-appicon=""] .app-icon-set>.ai-arch,${ICONS.map(([id]) => `.lm[data-appicon=${id}] .app-icon-set>.ai-${id}`).join(',')}{display:block}
.brand-mark{display:inline-block;flex:none}.brand-mark>svg{display:block;width:100%;height:100%}
.brand-mark .bm-d,[data-theme=dark] .brand-mark .bm-l{display:none}[data-theme=dark] .brand-mark .bm-d{display:block}
`;

module.exports = { ICONS, iconArt, appIcon, currentIcon, mark, CSS };
