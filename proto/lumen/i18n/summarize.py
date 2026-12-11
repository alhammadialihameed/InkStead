# Groups compare.json issues into unique root causes; growth only (shrinking text is not a defect).
import json,sys,collections
tot=collections.Counter(); seen={}
for f in sys.argv[1:]:
  d=json.load(open(f))
  for board,v in d.items():
    for fr in v['frames']:
      for i in fr['issues']:
        k=i['kind']
        if k=='lines' and i.get('xx',0)<=i.get('en',0): continue
        if k=='size' and i.get('dh',0)<=0 and i.get('dw',0)<=0: continue
        key=(board,k,i.get('t','')[:50])
        if key in seen: continue
        seen[key]=(fr['tap'],i); tot[k]+=1
print(dict(tot))
for (b,k,t),(tap,i) in sorted(seen.items()):
  ex={x:i[x] for x in ('dx','dy','dw','dh','h','en','xx') if x in i}
  print(b,k,repr(t),ex,'@',tap[:30])
