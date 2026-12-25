"""Reproduce the reviewed Hann advanced 81 text and source-only WebP crops.

Original PDFs must be copied/downloaded from the official attachments recorded in
hann-papers.json. No network requests or publication occur in this command.
"""
import hashlib,io,json,re,math
from pathlib import Path
import fitz
from PIL import Image,ImageChops,ImageStat
ROOT=Path(__file__).resolve().parent.parent
read=lambda p:json.loads((ROOT/p).read_text(encoding='utf8'))
sha=lambda b:hashlib.sha256(b).hexdigest()
meta=read('data/hann-papers.json')['papers'][0]
for field in ['question','answer']:
 p=ROOT/meta[field+'File']
 if not p.is_file() or sha(p.read_bytes())!=meta[field+'Sha256']:raise ValueError('공식 원본 파일·해시 불일치: '+str(p))
D=fitz.open(ROOT/meta['questionFile']);key=fitz.open(ROOT/meta['answerFile']);keytext='\n'.join(p.get_text()for p in key)
keys={int(n):( '①②③④⑤'.index(a),int(points))for n,a,points in re.findall(r'(?m)^(\d{1,2})\n([①②③④⑤])\n([123])$',keytext)}
assert sorted(keys)==list(range(1,51));assert sum(p for a,p in keys.values())==100
transcription=read('data/hann-81-transcription.json')['questions'];notes=read('data/hann-81-explanations.json')['questions']
asset=read('data/assets.json');asset['images']=[a for a in asset['images']if not a['path'].startswith('images/hann/')]
records=[];evidence=[]
def underline(text,words):
 result=[];cursor=0
 for m in re.finditer('|'.join(re.escape(w)for w in words),text) if words else []:
  if m.start()>cursor:result.append({'type':'text','text':text[cursor:m.start()]})
  result.append({'type':'text','text':m[0],'underline':True});cursor=m.end()
 if cursor<len(text):result.append({'type':'text','text':text[cursor:]})
 return result
headers={}
for i,page in enumerate(D):
 for b in page.get_text('dict',flags=fitz.TEXTFLAGS_DICT & ~fitz.TEXT_PRESERVE_IMAGES)['blocks']:
  for l in b.get('lines',[]):
   match=re.match(r'^(\d{1,2})\. ',''.join(s['text']for s in l['spans']))
   if match and any(abs(l['bbox'][0]-x)<1 for x in [42.5,374.2]):headers[int(match[1])]=(i,l)
assert sorted(headers)==list(range(1,51))
for n in range(1,51):
 t=transcription[str(n)];own=notes[str(n)]
 pindex,heading=headers[n];page=D[pindex]
 qid='hann-81-advanced-'+str(n);media=[]
 def crop(rect,target,index=None):
  pix=page.get_pixmap(matrix=fitz.Matrix(3,3),clip=fitz.Rect(rect),alpha=False);im=Image.frombytes('RGB',[pix.width,pix.height],pix.samples)
  # Photographs use quality 82; maps, text and the painting answer options keep
  # lossless pixels. Coordinates are explicitly reviewed against the source.
  lossless=n in [6,17,18,25,36,38,40,50] or target=='option'
  bio=io.BytesIO();im.save(bio,format='WEBP',lossless=lossless,quality=100 if lossless else 82,method=4)
  encoding='lossless'if lossless else 'quality-82'
  if len(bio.getvalue())>102400 and n not in [36,40]:
   lossless=False;bio=io.BytesIO();im.save(bio,format='WEBP',quality=80,method=4);encoding='quality-80'
   if len(bio.getvalue())>102400:bio=io.BytesIO();im.save(bio,format='WEBP',quality=75,method=4);encoding='quality-75'
  data=bio.getvalue();h=sha(data);path='images/hann/2026/advanced-81/'+h+'.webp';dest=ROOT/'public'/path;dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(data)
  alt='제81회 심화 '+str(n)+'번 '+('보기 '+str(index+1)+' 원본 자료'if target=='option' else '원본 시각 자료')
  m={'path':path,'alt':alt,'target':target,'afterParagraph':0}
  if index is not None:m['optionIndex']=index
  media.append(m)
  entry={'path':path,'sha256':h,'bytes':len(data),'width':im.width,'height':im.height,'sourceFile':meta['questionFile'],'sourceSha256':meta['questionSha256'],'sourceType':'pdf-source-crop','pdfPage':pindex+1,'pdfScale':3,'pdfClip':rect,'crop':[0,0,im.width,im.height],'placements':[{'questionId':qid,'target':target,'optionIndex':index}],'reviewedBy':'공:부 원본 좌표·시각 대조','reviewedAt':'2026-12-25','encoding':encoding,'reviewStatus':'source-crop-self-checked'}
  if not any(a['path']==path for a in asset['images']):asset['images'].append(entry)
  evidence.append(entry);return {'type':'image',**m}
 body=t['body'];prompt=t['prompt']+'\n\n'+body
 content={'prompt':[[{'type':'text','text':t['prompt'],'bold':True}],underline(body,t['underlines'])], 'options':[[[{'type':'text','text':o}]]for o in t['options']]}
 content['options']=[[[{'type':'text','text':o}]]for o in t['options']]
 for rect in t['images']:content['prompt'].append([crop(rect,'prompt')])
 for k,rect in enumerate(t['optionImages']):content['options'][k]=[[crop(rect,'option',k)]]
 unit='선사·고대'if n<=10 else '고려'if n<=18 else '조선'if n<=27 else '근대'if n<=34 else '일제 강점기'if n<=43 else '현대'
 records.append({'id':qid,'programId':'hann','profileId':'hann-advanced','subjectId':'hann-history','unit':unit,'kind':'official','year':2026,'round':81,'level':'심화','number':n,'examType':'hann','examName':'제81회 한국사능력검정시험 심화','examId':meta['id'],'examDate':meta['examDate'],'booklet':'심화','answer':keys[n][0],'points':keys[n][1],'prompt':prompt,'text':prompt+'\n'+'\n'.join('①②③④⑤'[i]+' '+o for i,o in enumerate(t['options'])),'options':t['options'],'content':content,'media':media,'explanation':own['explanation'],'choiceNotes':own['choiceNotes'],'source':'국사편찬위원회','sourceUrl':meta['sourceUrl'],'answerSourceUrl':meta['finalAnswerNotice'],'questionPdf':meta['sourceUrl'],'answerPdf':meta['finalAnswerNotice'],'answerPublished':meta['answerPublished'],'page':pindex+1,'license':'공식 출처 표시 · 무료 학습 목적 · 상업 이용 권한 미확인. data/hann-papers.json 이용 조건 참조','verification':{'officialAnswersVerified':True,'transcriptionSelfChecked':True,'expertReviewed':False,'explanationStatus':'self-authored-draft','choiceAnalysisPending':not bool(own['choiceNotes'])}})
assert len(records)==50 and sum(q['points']for q in records)==100
(ROOT/'src/hann-bank.js').write_text('// Generated by npm run prepare:hann from official PDFs and reviewed transcription.\nexport const hannBank='+json.dumps(records,ensure_ascii=False,separators=(',',':'))+';\n',encoding='utf8')
(ROOT/'data/assets.json').write_text(json.dumps(asset,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
(ROOT/'data/hann-81-key.json').write_text(json.dumps({'paperId':meta['id'],'sourceSha256':meta['answerSha256'],'finalAnswerNotice':meta['finalAnswerNotice'],'answers':[keys[n][0]+1 for n in range(1,51)],'points':[keys[n][1]for n in range(1,51)]},ensure_ascii=False,indent=2)+'\n',encoding='utf8')
stage=ROOT/'data/staging/hann';stage.mkdir(parents=True,exist_ok=True);(stage/'crops.json').write_text(json.dumps(evidence,ensure_ascii=False,indent=2),encoding='utf8')
print('한능검 심화 81회:',len(records),'문항, 100점, 원본 크롭',len(evidence),'개,',sum(e['bytes']for e in evidence),'B, 전체 문항 이미지 없음')
