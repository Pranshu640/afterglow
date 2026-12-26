# Turns a folder of AMLL .ttml files into the JSON that timing.sh reads.
# Usage: python3 Tests/reference.py folder songs.json
import sys,re,glob,json,os
import xml.etree.ElementTree as ET
def sec(s):
    p=[float(x) for x in s.split(':')];t=0
    for x in p:t=t*60+x
    return t
N='{http://www.w3.org/ns/ttml}';R='{http://www.w3.org/ns/ttml#metadata}role'
songs=[]
for f in sorted(glob.glob(sys.argv[1]+'/*.ttml')):
    raw=open(f,encoding='utf8',errors='ignore').read()
    if '<!ENTITY' in raw or '<!DOCTYPE' in raw: continue
    try:root=ET.fromstring(raw)
    except Exception:continue
    lines=[]
    for p in [x for x in root.iter() if x.tag.split('}')[-1]=='p']:
        syl=[]
        glue=False
        for s in p:
            if s.tag.split('}')[-1]!='span' or s.get(R):
                continue
            t=s.text or ''
            if s.get('begin') and t.strip():
                b,e=sec(s.get('begin')),sec(s.get('end'))
                if glue and syl and not t.startswith(' '): syl[-1][0]+=t.strip();syl[-1][2]=e
                else: syl.append([t.strip(),b,e])
                glue=not ((s.tail or '').startswith((' ','\n')) or t.endswith(' '))
        if syl: lines.append(syl)
    lines.sort(key=lambda l:l[0][1])
    w=[x for l in lines for x in l]
    if len(w)<80: continue
    asc=sum(1 for x in w if re.search('[A-Za-z]',x[0]) and x[0].isascii() or '’' in x[0])/len(w)
    if asc<0.93: continue
    songs.append({'file':os.path.basename(f),'lines':lines})
json.dump(songs,open(sys.argv[2],'w'));print(len(songs),'songs',sum(len(l) for s in songs for l in s['lines']),'words')
