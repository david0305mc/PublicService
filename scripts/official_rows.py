"""Read printed answer rows, including the older two-booklet tables."""
import re
import subprocess
import os
from functools import lru_cache
from unicodedata import normalize

NAMES = dict(korean='국어',english='영어',history='한국사',education='교육학개론',
             law='행정법총론',admin='행정학개론',publiclaw='행정법',publicadmin='행정학')

@lru_cache(None)
def tables(path):
    raw = subprocess.check_output([os.environ.get('PDFTOTEXT','pdftotext'),'-layout',str(path),'-']).decode()
    return [normalize('NFKC',p).splitlines() for p in raw.split('\f')]

def choices(line, book, count):
    m = re.search(r'(?:^|\s)'+re.escape(book)+r'\s+(.+)$',line)
    if not m:
        return
    text = re.sub(r'정답\s*없음','없음',m[1])
    text = re.sub(r'\s*[,·]\s*',',',text)
    if not re.fullmatch(r'(?:없음|[1-4](?:,[1-4])*)(?:\s+(?:없음|[1-4](?:,[1-4])*))*\s*',text):
        return
    values = text.split()
    if len(values) != count:
        return
    return [None if a=='없음' else list(map(int,a.split(','))) if ',' in a else int(a) for a in values]

def read_row(path, subject, booklet):
    name = NAMES[subject]
    count = 25 if subject.startswith('public') else 20
    # The 2014 national PDF flattens S and T into a single line in
    # pdftotext. Match both the subject cell and the S baseline geometrically.
    if path.name == 'national-2014-answers.pdf':
        import fitz
        with fitz.open(path) as pdf:
            target={'law':'행정법','admin':'행정학'}.get(subject,name)
            for p in pdf:
                words=p.get_text('words')
                labels=[y for x,y,_,_,t,*_ in words if t==target and 90<x<140]
                if not labels:continue
                y,=labels
                baseline,=[v for x,v,_,_,t,*_ in words if 148<x<166 and t==booklet and abs(v-y)<12]
                values=[t for x,v,_,_,t,*_ in sorted(words) if x>173 and abs(v-baseline)<4]
                assert len(values)==count and all(re.fullmatch(r'[1-4](?:,[1-4])*',t) for t in values),values
                return {'page':p.number+1,'booklet':booklet,'answers':[list(map(int,t.split(','))) if ',' in t else int(t) for t in values]}
        raise AssertionError((path,subject))
    hits=[]
    for page,lines in enumerate(tables(path),1):
        for i,line in enumerate(lines):
            # Only an exact subject heading may start a match. Header and
            # booklet often occupy different printed baselines in old keys.
            if '7급' in line:
                continue
            line = re.sub(r'^\s*\d+\s+9급\s*','',line)
            heading = re.sub(r'^[0-9]*','',re.sub(r'\s','',line))
            if not heading.startswith(name):
                continue
            if subject in ('publiclaw','publicadmin') and heading.startswith(name+('총론' if subject=='publiclaw' else '개론')):
                continue
            if re.search(r'\([A-Z]/[A-Z]책형\)',heading) and booklet not in heading:
                continue
            # A 25-answer row can wrap after the official "no key" note.
            own=choices(line,booklet,count)
            if not own and count==25 and i+1<len(lines):
                own=choices(line+' '+lines[i+1],booklet,count)
            if own:
                hits.append((page,own))
                continue
            if re.search(r'\s[가-힣A-Z]\s+[1-4]\s+[1-4]',line):
                if i+1<len(lines):
                    line2=choices(lines[i+1],booklet,count)
                    if line2:hits.append((page,line2))
                continue
            for j in (i-1,i+1):
                if 0<=j<len(lines):
                    row=choices(lines[j],booklet,count)
                    if row:hits.append((page,row))
    assert hits and all(row==hits[0][1] for _,row in hits), (path.name,subject,booklet,hits)
    return {'page':hits[-1][0], 'booklet':booklet,'answers':hits[-1][1]}
