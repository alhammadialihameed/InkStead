// Vendored copy of the Apple Lumen kit (isolated from concurrent Apple edits). Read only: this kit requires its platform-neutral modules
// (tokens, ink, tiles, brand, content, i18n) and never writes there.
'use strict';
const path = require('path');
const ROOT = path.resolve(__dirname, '..');
module.exports = {
  ROOT,
  LUMEN_KIT: path.join(ROOT, 'vendor/lumen-kit'),
  OUT: path.join(ROOT, 'out'),
  PROJECT: path.join(ROOT, 'out/project'),
  PLAY: path.resolve(ROOT, '../../render/play.js'),
};
