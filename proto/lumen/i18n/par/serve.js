// node serve.js <port> : the Lumen boards for a normal browser. /ipad/FirstRun.dc.html?lang=AR opens one board in a
// language; /pair?b=ipad/FirstRun shows EN and AR side by side at real size (two frames, web fonts load as usual).
'use strict';
const http = require('http'), fs = require('fs'), path = require('path');
const R = '/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/render';
const P = path.resolve(__dirname, '..', '..', 'project');
http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x'); const p = decodeURIComponent(u.pathname);
  if (p.endsWith('/support.js')) return fs.readFile(path.join(R, 'dc-runtime.js'), (e, d) => { res.writeHead(200, { 'content-type': 'text/javascript' }); res.end(d); });
  if (p === '/pair') {
    const b = u.searchParams.get('b'); const html = fs.readFileSync(path.join(P, b + '.dc.html'), 'utf8');
    const m = /"\$preview"\s*:\s*\{\s*"width"\s*:\s*(\d+)\s*,\s*"height"\s*:\s*(\d+)/.exec(html); const w = m ? m[1] : 1180, h = m ? m[2] : 820;
    const ls = (u.searchParams.get('l') || 'EN,AR').split(','); const z = +(u.searchParams.get('z') || 1);
    res.writeHead(200, { 'content-type': 'text/html' });
    return res.end(`<!doctype html><meta charset=utf-8><title>${b}</title><body style="margin:0;background:#8e8e96;font:13px system-ui"><div style="display:flex;gap:16px;padding:12px;width:max-content;zoom:${z}">${ls.map(l => `<div><div style="color:#fff;padding:0 0 6px">${b} ${l}</div><iframe src="/${b}.dc.html?lang=${l}" style="width:${w}px;height:${h}px;border:0;background:#fff;display:block"></iframe></div>`).join('')}</div>`);
  }
  fs.readFile(path.join(P, p), 'utf8', (e, d) => {
    if (e) { res.writeHead(404); return res.end(); }
    const l = u.searchParams.get('lang'); if (l) d = d.replace(/("language":\{"editor":"enum","options":\["EN","NL","AR","Pseudo"\],"default":")[A-Za-z]+"/, `$1${l}"`);
    res.writeHead(200, { 'content-type': 'text/html' }); res.end(d);
  });
}).listen(+process.argv[2], '127.0.0.1');
