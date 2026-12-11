const fs=require('fs'),path=require('path');const P=path.join(__dirname,'..');
const files=[];for(const d of ['ipad','iphone'])for(const f of fs.readdirSync(P+'/project/'+d))if(f.endsWith('.dc.html')&&!f.startsWith('_'))files.push(d+'/'+f);
const byDepth={};const strDepth=new Map();
for(const f of files){let x=fs.readFileSync(P+'/project/'+f,'utf8');x=x.slice(x.indexOf('</helmet>'),x.indexOf('</x-dc>')).replace(/<svg[\s\S]*?<\/svg>/g,'<svg/>');
 const re=/<(\/?)(sc-if|sc-for)\b[^>]*>|>([^<]+)</g;let m,d=0;
 // tokenise in order
 const tok=/<(\/?)sc-if\b[^>]*>|>([^<]+)(?=<)/g;
 while((m=tok.exec(x))){ if(m[2]===undefined){ if(m[1])d--;else d++; continue;} const s=m[2].replace(/&amp;/g,'&').replace(/\s+/g,' ').trim(); if(!s||!/\p{L}/u.test(s)||s.includes('{{'))continue; const cur=strDepth.get(s); if(cur===undefined||d<cur)strDepth.set(s,d);}
}
const c={};let ch={};for(const [s,d] of strDepth){c[d]=(c[d]||0)+1;ch[d]=(ch[d]||0)+s.length}console.log(c,ch);
fs.writeFileSync(__dirname+'/depth.json',JSON.stringify([...strDepth]));
