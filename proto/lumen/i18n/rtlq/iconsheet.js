const K = require('../../kit/icons.js'); const fs = require('fs');
const src = fs.readFileSync(__dirname + '/../../kit/icons.js', 'utf8');
const names = [...src.matchAll(/^\s{2}(\w+):/gm)].map(x => x[1]);
const cells = names.map(n => { let s; try { s = K.icon(n, 28); } catch (e) { return ''; } return `<div style="width:92px;text-align:center;font:10px sans-serif;margin:4px">${s}<br>${n}${s.includes('ic-dir') ? ' ⇆' : ''}</div>`; }).join('');
fs.writeFileSync(__dirname + '/icons.html', `<body style="margin:8px;display:flex;flex-wrap:wrap;background:#fff">${cells}</body>`);
