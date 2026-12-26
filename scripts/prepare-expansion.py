"""Publish only explicitly registered, reviewed expansion papers; no discovery here."""
import copy,hashlib,json,re,unicodedata
from pathlib import Path
from xml.etree import ElementTree as ET
import fitz
from hwpx import extract_hwpx,tag,tokens
from hwp_math import convert,plain
from expansion_source import hwp_text,pdf_text,publication_numbers,reviewed_tables
ROOT=Path(__file__).resolve().parent.parent
read=lambda p:json.loads((ROOT/p).read_text(encoding='utf8'))
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
norm=lambda s:re.sub(r'\s','',unicodedata.normalize('NFKC',s))

def build():
 records=[]
 for meta in read('data/expansion/papers.json')['papers']:
  assert sha(ROOT/meta['sourceFile'])==meta['sourceSha256'] and sha(ROOT/meta['answerFile'])==meta['answerSha256']
  review=read(meta['reviewFile'])
  selected=publication_numbers(meta,review)
  fmt=Path(meta['sourceFile']).suffix.lower()
  if fmt=='.hwpx':raw=extract_hwpx(ROOT/meta['sourceFile'],ROOT)
  elif fmt=='.hwp':raw=hwp_text(ROOT/meta['sourceFile'],ROOT,review)
  elif fmt=='.pdf':raw=dict(issues=[],imageCandidates=0,charStylesXml=[],questions=pdf_text(ROOT/meta['sourceFile'],review))
  else:raise ValueError('Unsupported reviewed source format')
  assert not raw['issues'] and not raw['imageCandidates'] and len(raw['questions'])==len(review['questions'])==20
  doc=fitz.open(ROOT/meta['answerFile']);answertext=unicodedata.normalize('NFKC',doc[meta['answerPage']-1].get_text(sort=True))
  line,=[line for line in answertext.splitlines()if re.search(re.escape(meta['subjectName'])+r'\s+'+re.escape(meta['booklet'])+r'\s+',line)]
  keys=list(map(int,re.findall(r'\b[1-4]\b',re.split(r'\s+'+re.escape(meta['booklet'])+r'\s+',line)[1])));assert keys==meta['answers'] and len(keys)==20
  styles={}
  for xml in raw['charStylesXml']:
   node=ET.fromstring(xml);under=next((c for c in node if tag(c)=='underline'),None)
   styles[node.get('id')]={k:True for k,v in [('bold',any(tag(c)=='bold'for c in node)),('underline',under is not None and under.get('type')!='NONE')]if v}
  boxes=0;eqs=0
  def blocks(groups,marker):
   nonlocal boxes,eqs
   result=[]
   for group in groups:
    out=[]
    for token in group:
     if token['type']=='text':out.append(dict(type='text',text=token['text'],**styles.get(token.get('charStyle'),{})))
     elif token['type']=='equation':
      assert token['sourceScript'].strip()=='alpha';eqs+=1;tree=convert(token['sourceScript']);out.append(dict(type='equation',sourceScript=token['sourceScript'],math=tree,label=plain(tree)))
     elif token['type']=='sourceObject':
      node=ET.fromstring(token['sourceXml']);assert token['objectType']=='tbl' and len([e for e in node.iter()if tag(e)=='tc'])==1
      assert not any(tag(e)in ['pic','equation','tbl']for e in list(node.iter())[1:]);boxes+=1
      paragraphs=[tokens(p,{})for p in node.iter()if tag(p)=='p']
      for i,paragraph in enumerate(paragraphs):
       if i:out.append(dict(type='text',text='\n'))
       for t in paragraph:
        assert t['type']=='text'
        out.append(dict(type='text',text=t['text'],**styles.get(t.get('charStyle'),{})))
     else:raise ValueError('검토되지 않은 원본 객체')
    if out:result.append(out)
   prefix=[]
   for t in result[0]:
    if t['type']!='text':break
    prefix.append(t)
   text=''.join(t['text']for t in prefix);m=re.match(r'^\s*'+marker+r'\s*',text);assert m
   remaining=m.end()
   for t in prefix:
    n=min(remaining,len(t['text']));t['text']=t['text'][n:];remaining-=n
   return result
  text=lambda groups:'\n\n'.join(''.join(t['text']if t['type']=='text'else t['label']for t in g).strip()for g in groups).strip()
  for src,own in zip(raw['questions'],review['questions']):
   n=src['number'];assert n==own['number'] and own['answer']==keys[n-1] and len(own['choiceNotes'])==4 and (fmt=='.pdf' or [o['number']for o in src['options']]==[1,2,3,4])
   if fmt=='.pdf':prompt=src['content']['prompt'];options=src['content']['options']
   else:prompt=blocks(src['promptBlocks'],r'(?:문\s*)?'+str(n)+r'\.');options=[blocks(o['blocks'],'①②③④'[i])for i,o in enumerate(src['options'])]
   assert norm(text(prompt))==norm(own['prompt']),('prompt',n,text(prompt),own['prompt'])
   assert [norm(text(o))for o in options]==[norm(o)for o in own['options']],('options',n)
   q=dict(id=f'official-{meta["year"]}-{meta["examType"]}-{meta["subjectId"]}-{n:02}',subjectId=meta['subjectId'],unit=own['unit'],kind='official',year=meta['year'],number=n,examType=meta['examType'],examId=f'{meta["examType"]}-9-{meta["year"]}',examName='국가직 9급'if meta['examType']=='national'else'지방직 9급',examDate=meta['examDate'],booklet=meta['booklet'],prompt=text(prompt),options=[text(o)for o in options],content=dict(prompt=prompt,options=options),media=[],answer=keys[n-1]-1,explanation=own['explanation'],choiceNotes=own['choiceNotes'],explanationSource='공:부 자체 해설 초안 · 출제 당시 기준 · 전문 감수 전',source='인사혁신처',sourceUrl=meta['sourceUrl'],answerSourceUrl=meta['answerSourceUrl'],questionPdf=meta['sourceUrl'],answerPdf=meta['answerSourceUrl'],answerPublished=meta['answerPublished'],references=own.get('references',[]),verification=dict(officialAnswersVerified=True,transcriptionSelfChecked=True,transcriptionReviewScope='HWPX XML and independently reviewed text; full-page visual review pending',expertReviewed=False,currentStandardReviewed=False,explanationStatus='self-authored-draft',checkedAt=review['checkedAt']))
   if fmt!='.hwpx':q['verification']['transcriptionReviewScope']='PDF question rectangles and full-page visual review'if fmt=='.pdf'else'HWP XML and independently reviewed text; full-page visual review pending'
   if (review.get('fullPageVisualSelfChecked')is True or review.get('sourceObjectReview',{}).get('companionPdfFullPageVisualCompared')is True or review.get('visualReview',{}).get('companionPdfFullPageVisualCompared')is True)and meta.get('companionPdfFile'):
    assert sha(ROOT/meta['companionPdfFile'])==meta['companionPdfSha256']
    q['verification'].update(companionPdfVisualSelfChecked=True,transcriptionReviewScope='HWP literal text and official companion PDF full-page self-review; native HWP print rendering pending')
   q['text']=q['prompt']+'\n'+'\n'.join('①②③④'[i]+' '+o for i,o in enumerate(q['options']))
   reviewed_tables(q['content'],own.get('tables',[]))
   current=own.get('currentReview',{})
   if current.get('status')=='statutory-name-changed-review-required':
    q['review']=dict(answer=None,basis=(current['reason']+' '+current.get('transitionNote','')).strip(),url=own['references'][2]['url'],checked=review['checkedAt'],status='current-answer-undetermined')
   if n in selected:
    if len(selected)<20:q['verification'].update(paperReviewStatus='partial-review-pending',publishedOriginalNumbers=sorted(selected))
    records.append(q)
  assert (boxes==review['textBoxesResolved']if fmt=='.hwpx'else boxes==0) and eqs==(review.get('unicodeEquationConversions') or 0)
 (ROOT/'src/expansion-bank.js').write_text('// Generated by npm run prepare:expansion; explicit reviewed papers only.\nexport const expansionBank='+json.dumps(records,ensure_ascii=False,separators=(',',':'))+';\n',encoding='utf8')
 print('추가 검증:',len(records),'문항 / 공식 키·독립 전사·단일셀·지원 수식 일치 / 전문 감수 전')
if __name__=='__main__':build()
