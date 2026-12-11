// Candidate UI strings per board (after the kit's skip rules), minus content. Writes i18n/todo.tsv sorted by reach.
const fs=require('fs'),path=require('path');const P=path.join(__dirname,'..');const L=require(P+'/kit/i18n');
const T=L.table();
const files=[];for(const d of ['ipad','iphone'])for(const f of fs.readdirSync(P+'/project/'+d))if(f.endsWith('.dc.html')&&!f.startsWith('_'))files.push(d+'/'+f);
const seen=new Map();
const add=(s,f)=>{s=s.replace(/\s+/g,' ').trim(); if(!s||!/\p{L}/u.test(s)||s.includes('{{'))return; const e=seen.get(s)||new Set(); e.add(f.replace(/\.dc\.html$/,'')); seen.set(s,e);};
for(const f of files){const html=fs.readFileSync(P+'/project/'+f,'utf8');
  const x=html.slice(html.indexOf('</helmet>')+9,html.indexOf('</x-dc>'));
  for(const s of L.candidates(x)) add(s,f);
  const scr=html.slice(html.indexOf('data-dc-script'));const body=scr.slice(scr.indexOf('this._FITS'));
  const rl=/'((?:[^'\\\n]|\\.){2,160})'|"((?:[^"\\\n]|\\.){2,160})"|`([^`$\\\n]{2,160})`/g;let m;
  while((m=rl.exec(body))){const s=(m[1]||m[2]||m[3]).replace(/\\'/g,"'");
    if(/[<>{};=]|^[a-z][\w-]*$|^#[0-9a-f]{3,8}$|px|var\(|^\s|\s$|^[A-Z_]+$|^\w+\.\w+/.test(s))continue;
    if(!/^[A-Z0-9“"'(]/.test(s)||!/[a-z]/.test(s))continue; add(s,f);} }
// content filter: strings from the content sources
const src=['kit/content.js','gen/read/md-docs.js','gen/ink/nb-content.js','gen/read/study-data.js'].map(f=>fs.readFileSync(P+'/'+f,'utf8')).join('\n');
const C=require(P+'/kit/content');const contentSet=new Set();
const walkC=v=>{if(typeof v==='string')contentSet.add(v);else if(v&&typeof v==='object')for(const k in v)walkC(v[k]);};walkC(C);
const rows=[];for(const [s,fs_] of seen){ if(T.has(s))continue; const isC=contentSet.has(s); rows.push({s,n:fs_.size,f:[...fs_].join(','),c:isC});}
rows.sort((a,b)=>b.n-a.n||a.f.localeCompare(b.f));
fs.writeFileSync(__dirname+'/todo.tsv',rows.map(r=>`${r.c?'C':''}\t${r.n}\t${r.s}\t${r.f}`).join('\n'));
console.log('todo',rows.length,'content-flagged',rows.filter(r=>r.c).length,'chars',rows.reduce((t,r)=>t+r.s.length,0));
