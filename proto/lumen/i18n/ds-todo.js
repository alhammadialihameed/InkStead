// Candidate UI strings on the system (DS) boards that the string table does not hold yet. Writes i18n/ds-todo.tsv.
const fs=require('fs'),path=require('path');const P=path.join(__dirname,'..');const L=require(P+'/kit/i18n');
const T=L.table();const seen=new Map();
const add=(s,f)=>{s=s.replace(/\s+/g,' ').trim(); if(!s||!/\p{L}/u.test(s)||s.includes('{{'))return; const e=seen.get(s)||new Set(); e.add(f); seen.set(s,e);};
const only=process.argv[2]?process.argv[2].split(','):null;
for(const f of fs.readdirSync(P+'/project/system')){ if(!f.endsWith('.dc.html'))continue; const b=f.replace('.dc.html',''); if(only&&!only.includes(b))continue;
  const html=fs.readFileSync(P+'/project/system/'+f,'utf8'); const x=html.slice(html.indexOf('</helmet>')+9,html.indexOf('</x-dc>'));
  for(const s of L.candidates(x)) add(s,b);}
const rows=[];for(const [s,b] of seen){ if(T.has(s))continue; rows.push(s+'\t'+[...b].join(','));}
fs.writeFileSync(__dirname+'/ds-todo.tsv',rows.join('\n')); console.log('todo',rows.length,'chars',rows.reduce((t,r)=>t+r.length,0));
