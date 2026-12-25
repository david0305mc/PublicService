"""Compare published Hann records to preserved official PDF keys and source crops."""
import hashlib,json,re,math,io
from pathlib import Path
import fitz
from PIL import Image,ImageChops,ImageStat
ROOT=Path(__file__).resolve().parent.parent
read=lambda name:json.loads((ROOT/name).read_text(encoding='utf8'))
sha=lambda b:hashlib.sha256(b).hexdigest()
source=(ROOT/'src/hann-bank.js').read_text(encoding='utf8');allrows=json.loads(source.split('export const hannBank=',1)[1].rstrip().removesuffix(';'))
assert len({q['id']for q in allrows})==len(allrows)
assert len(allrows)==50*len(read('data/hann-papers.json')['papers'])
for m in read('data/hann-papers.json')['papers']:
 for kind in ['question','answer']:assert sha((ROOT/m[kind+'File']).read_bytes())==m[kind+'Sha256']
 doc=fitz.open(ROOT/m['questionFile']);key=fitz.open(ROOT/m['answerFile']);text='\n'.join(p.get_text()for p in key)
 answers={int(n):('①②③④⑤'.index(a),int(b))for n,a,b in re.findall(r'(?m)^(\d{1,2})\n([①②③④⑤])\n([123])$',text)}
 rows=[q for q in allrows if q['examId']==m['id']]
 assert len(rows)==50 and [q['number']for q in rows]==list(range(1,51))
 assert sum(q['points']for q in rows)==100
 norm=lambda s:re.sub(r'\s|[\x00-\x1f\u200c\ufeff]','',s)
 for q in rows:
  assert (q['answer'],q['points'])==answers[q['number']],q['id']
  assert len(q['options'])==5 and len(q['choiceNotes'])==5
  page=doc[q['page']-1];original=norm(page.get_text())
  assert norm(q['prompt'].split('\n\n')[0])in original,('stem',q['id'])
  for option in q['options']:
   if not option.startswith('[원본 보기'):assert norm(option)in original,('option',q['id'],option)
  assert q['programId']=='hann' and q['profileId']=='hann-advanced'
  assert q['verification']['expertReviewed']is False
 assets=[a for a in read('data/assets.json')['images']if a['sourceFile']==m['questionFile']]
 for a in assets:
  b=(ROOT/'public'/a['path']).read_bytes();assert sha(b)==a['sha256']and len(b)==a['bytes']
  img=Image.open(io.BytesIO(b)).convert('RGB');p=doc[a['pdfPage']-1].get_pixmap(matrix=fitz.Matrix(3,3),clip=fitz.Rect(a['pdfClip']),alpha=False);orig=Image.frombytes('RGB',[p.width,p.height],p.samples)
  assert img.size==orig.size
  diff=ImageChops.difference(img,orig)
  if a['encoding']=='lossless':assert diff.getbbox()is None
  else:
   mse=sum(ImageStat.Stat(diff).rms[i]**2 for i in range(3))/3
   psnr=99 if mse==0 else 10*math.log10(255**2/mse)
   assert psnr>=28,(a['path'],psnr)
 print(f"한능검 {m['round']}회: 50개 정답·배점 PDF 일치 / 100점 / 본문·5개 보기 / 원본 크롭 {len(assets)}개 / {sum(a['bytes']for a in assets)} B / 자체 해설·5개 선지 50개, 전문 감수 전")
