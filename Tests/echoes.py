# Like reference.py, but keeps songs with backing vocals and marks those words.
# Usage: python3 Tests/echoes.py folder songs.json
import sys,re,glob,json,os
import xml.etree.ElementTree as ET
def sec(s):
    t=0
    for x in s.split(':'):t=t*60+float(x)
    return t
R='{http://www.w3.org/ns/ttml#metadata}role'
def read(parent,skip):
    out=[];glue=False
    for s in parent:
        if s.tag.split('}')[-1]!='span' or (skip and s.get(R)):continue
        t=s.text or ''
        if s.get('begin') and t.strip():
            b=sec(s.get('begin'));e=sec(s.get('end'))
            if glue and out and not t.startswith(' '):out[-1][0]+=t.strip();out[-1][2]=e
            else:out.append([t.strip(),b,e])
            glue=not ((s.tail or '').startswith((' ','\n')) or t.endswith(' '))
    return out
songs=[]
for f in sorted(glob.glob(sys.argv[1]+'/*.ttml')):
    raw=open(f,encoding='utf8',errors='ignore').read()
    if 'x-bg' not in raw or '<!ENTITY' in raw or '<!DOCTYPE' in raw:continue
    try:root=ET.fromstring(raw)
    except Exception:continue
    lines=[];extra=0
    for p in [x for x in root.iter() if x.tag.split('}')[-1]=='p']:
        lead=[w+[0] for w in read(p,True)]
        back=[w+[1] for s in p if s.get(R)=='x-bg' for w in read(s,False)]
        if lead:lines.append(lead+back);extra+=len(back)
    lines.sort(key=lambda l:l[0][1])
    words=[w for l in lines for w in l]
    if len(words)<80 or extra<12:continue
    if sum(w[0].isascii() for w in words)/len(words)<0.93 or len(words)<len(lines)*3:continue
    songs.append({'file':os.path.basename(f),'lines':lines})
json.dump(songs,open(sys.argv[2],'w'));print(len(songs),'songs',sum(len(l) for s in songs for l in s['lines']),'words',sum(w[3] for s in songs for l in s['lines'] for w in l),'backing')
