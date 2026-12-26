"""Reproduce explicitly reviewed Q-Net text and original figure crops only.

No network/OCR publication, original repair, protected-file access or invented
answers. Review drafts and published question numbers remain separate.
"""
import hashlib,io,json,re
from pathlib import Path
import fitz
from PIL import Image,ImageChops

ROOT=Path(__file__).resolve().parent.parent
sha=lambda value:hashlib.sha256(value).hexdigest()

def read(root,path,prefix='data/realtor/'):
    p=Path(path)
    if p.is_absolute()or'..'in p.parts or not str(path).startswith(prefix):raise ValueError('Project-relative reviewed source path required')
    target=(root/p).resolve();target.relative_to(root.resolve())
    return json.loads(target.read_text(encoding='utf8'))

def original(root,path,digest):
    p=Path(path)
    if p.is_absolute()or'..'in p.parts or not str(path).startswith('data/originals/qnet/'):raise ValueError('Preserved Q-Net original required')
    file=(root/p).resolve();file.relative_to(root.resolve())
    if sha(file.read_bytes())!=digest:raise ValueError('Official original SHA-256 mismatch')
    return file

def region(doc,page,bounds):
    if type(page)is not int or not 1<=page<=len(doc):raise ValueError('Original page is invalid')
    if not isinstance(bounds,list)or len(bounds)!=4 or any(type(v)not in(int,float)for v in bounds):raise ValueError('Explicit original bounds required')
    rect=fitz.Rect(bounds)
    if rect.is_empty or rect.is_infinite or not rect in doc[page-1].rect:raise ValueError('Original bounds leave the page')
    return rect

def marks(text,spans):
    for value in spans:
        if not isinstance(value,str)or not value or value not in text:raise ValueError('Reviewed emphasis is missing from the original text')
    result=[];cursor=0
    for match in re.finditer('|'.join(re.escape(s)for s in spans),text)if spans else []:
        if match.start()>cursor:result.append(dict(type='text',text=text[cursor:match.start()]))
        result.append(dict(type='text',text=match[0],underline=True));cursor=match.end()
    if cursor<len(text):result.append(dict(type='text',text=text[cursor:]))
    return result

def plain(value):
    if isinstance(value,list):return '\n'.join(plain(v)for v in value)
    if isinstance(value,dict):return '; '.join(str(k)+': '+plain(v)for k,v in value.items())
    return str(value or '')

def solution(own):
    value=own.get('solution')
    if not value:return None
    steps=[plain(s)for s in value.get('steps',[])]
    for key in ['calculation','result']:
        text=plain(value.get(key))
        if text and text not in steps:steps.append(text)
    return dict(formula=plain(value.get('formula')),meaning=plain(value.get('meaning')),symbols=plain(value.get('symbols')),steps=steps,
                memory=plain(own.get('memoryPoint')),mistake=plain(value.get('commonMistakes')or own.get('trap')),
                fast=plain(value.get('shortcut')),references=own.get('references',[]),
                reviewStatus='self-checked'if own.get('calculationSelfChecked')is True else'self-authored-draft')

def review_rows(root,meta,mobile=False):
    rows={}
    for file in meta['reviewFiles']:
        review=read(root,file,'mobile/content/reviews/'if mobile and file.startswith('mobile/content/reviews/')else'data/realtor/')
        if review.get('sourceSha256')!=meta['sourceSha256']or review.get('fullPageVisualSelfChecked')is not True:
            raise ValueError('Source-bound full-page visual review is required')
        pending={r['number']if isinstance(r,dict)else r for r in review.get('pendingQuestions',[])}
        for own in review['questions']:
            n=own['number']
            if type(n)is not int or not 1<=n<=80 or n in rows:raise ValueError('Duplicate/invalid original question number')
            if n in pending and own.get('publishReady')is True:raise ValueError('Pending question cannot be published')
            rows[n]=dict(own,reviewFile=file,checkedAt=review['checkedAt'])
    if sorted(rows)!=list(range(1,81)):raise ValueError('All 80 original transcriptions/keys are needed before selecting a subset')
    return rows

def figure(root,doc,meta,own,spec,check=False,mobile=False):
    page=spec.get('page',own['page']);rect=region(doc,page,spec['bounds'])
    target=spec['target'];option=spec.get('optionIndex')
    if target not in('prompt','option')or(target=='option'and(type(option)is not int or not 0<=option<5)):raise ValueError('Reviewed figure insertion position required')
    pix=doc[page-1].get_pixmap(matrix=fitz.Matrix(3,3),clip=rect,alpha=False)
    image=Image.frombytes('RGB',[pix.width,pix.height],pix.samples)
    output=io.BytesIO();image.save(output,format='WEBP',lossless=True,quality=100,method=4);data=output.getvalue();digest=sha(data)
    path=f'images/realtor/{meta["year"]}/stage1/{digest}.webp';file=root/('mobile/content'if mobile else'public')/path
    baseline=root/'public'/path
    if mobile and baseline.exists():
        if baseline.read_bytes()!=data:raise ValueError('Frozen baseline image mismatch')
        file=baseline
    if check:
        if not file.exists()or file.read_bytes()!=data:raise ValueError('Reviewed lossless crop bytes changed')
    elif not(mobile and file==baseline):file.parent.mkdir(parents=True,exist_ok=True);file.write_bytes(data)
    decoded=Image.open(io.BytesIO(data)).convert('RGB')
    if decoded.size!=image.size or ImageChops.difference(decoded,image).getbbox()is not None:raise ValueError('Original figure pixels changed')
    alt=spec.get('alt')or f'제{meta["round"]}회 공인중개사 {own["number"]}번 원본 수식·도형'
    token=dict(type='image',path=path,alt=alt)
    if spec.get('caption'):token['caption']=spec['caption']
    media=dict(path=path,alt=alt,target=target,afterParagraph=spec.get('afterParagraph',0))
    if target=='option':media['optionIndex']=option
    entry=dict(path=path,sha256=digest,bytes=len(data),width=image.width,height=image.height,sourceFile=meta['sourceFile'],sourceSha256=meta['sourceSha256'],sourceType='pdf-source-crop',pdfPage=page,pdfScale=3,pdfClip=list(rect),crop=[0,0,image.width,image.height],placements=[dict(questionId=own['id'],target=target,optionIndex=option)],reviewedBy='공:부 공식 원본 영역·수치 자체 대조',reviewedAt=own['checkedAt'],encoding='lossless',reviewStatus='source-crop-self-checked',generator='prepare-realtor')
    return token,media,entry

def build(root=ROOT,check=False,mobile=False):
    registry=read(root,'mobile/content/realtor-papers.json','mobile/content/')if mobile else read(root,'data/realtor/papers.json')
    assets_path=root/('mobile/content/realtor-assets.json'if mobile else'data/assets.json')
    assets=json.loads(assets_path.read_text(encoding='utf8'))if assets_path.exists()else dict(version=1,images=[])
    records=[];images={};full=0;pending=[]
    for meta in registry['papers']:
        doc=fitz.open(original(root,meta['sourceFile'],meta['sourceSha256']));answer=fitz.open(original(root,meta['answerFile'],meta['answerSha256']))
        if doc.needs_pass or answer.needs_pass:raise ValueError('Protected documents are unsupported')
        key=read(root,meta['keyFile'])
        if key.get('sourceSha256')!=meta['answerSha256']or key.get('visualSelfChecked')is not True or key['answers']!=meta['answers']or len(key['answers'])!=80 or any(type(n)is not int or not 1<=n<=5 for n in key['answers']):raise ValueError('Official final key review is incomplete')
        ownrows=review_rows(root,meta,mobile);selected=meta['publishedOriginalNumbers']
        if len(set(selected))!=len(selected)or any(type(n)is not int or n not in ownrows or ownrows[n].get('publishReady')is not True for n in selected):raise ValueError('Explicit reviewed publication list required')
        for n,own in sorted(ownrows.items()):
            full+=1
            if type(own['answer'])is not int or own['answer']!=key['answers'][n-1]:raise ValueError('Official final answer mismatch: '+str(n))
            if len(own['options'])!=5 or len(own['choiceNotes'])!=5 or not all(isinstance(s,str)and s.strip()for s in [own['prompt'],own['explanation'],*own['options'],*own['choiceNotes']]):raise ValueError('Incomplete original text or five-choice analysis')
            regions=[dict(page=own['page'],bounds=list(region(doc,own['page'],own['bounds'])))]
            for item in own.get('continuationBounds',[]):regions.append(dict(page=item['page'],bounds=list(region(doc,item['page'],item['bounds']))))
            if n not in selected:pending.append(dict(paperId=meta['id'],number=n));continue
            sid='realtor-realty'if n<=40 else'realtor-civil';qid=f'realtor-{meta["round"]}-stage1-{n:02}';own=dict(own,id=qid)
            prompts=own['prompt'].strip().split('\n\n')
            emphasis=[]
            for span in own.get('underlines',[]):
                if isinstance(span,str):value=span
                elif isinstance(span,dict)and span.get('target')=='prompt'and span.get('occurrence',0)==0:value=span['text']
                else:raise ValueError('Unsupported reviewed emphasis position')
                if not isinstance(value,str)or not value or value not in own['prompt']:raise ValueError('Emphasis absent from source text')
                emphasis.append(value)
            content=dict(prompt=[marks(p,[s for s in emphasis if isinstance(s,str)and s in p])for p in prompts],options=[[[dict(type='text',text=o)]]for o in own['options']])
            # Table replacements include exact literal source cells and are
            # independently reviewed. Never infer values from the answer.
            if own.get('tables'):
                from expansion_source import reviewed_tables
                reviewed_tables(content,own['tables'])
            media=[]
            for spec in own.get('figs',[]):
                token,m,entry=figure(root,doc,meta,own,spec,check,mobile);media.append(m)
                blocks=content['prompt']if m['target']=='prompt'else content['options'][m['optionIndex']]
                if spec.get('replaceOptionText'):
                    if m['target']!='option'or spec.get('wholeOptionVisualSelfChecked')is not True or len(blocks)!=1:raise ValueError('Whole original option visual review required')
                    blocks[0]=[]
                at=m['afterParagraph']
                if type(at)is not int or not 0<=at<len(blocks):raise ValueError('Figure paragraph position is invalid')
                blocks.insert(at+1,[token])
                if entry['path']in images:images[entry['path']]['placements'].extend(entry['placements'])
                else:images[entry['path']]=entry
            q=dict(id=qid,programId='realtor',profileId='realtor-stage1',subjectId=sid,unit=own['unit'],kind='official',year=meta['year'],round=meta['round'],number=n,subjectNumber=n if n<=40 else n-40,examType='realtor-stage1',examName=f'제{meta["round"]}회 공인중개사 1차',examId=meta['id'],examDate=meta['examDate'],prompt=own['prompt'].strip(),options=own['options'],answer=own['answer']-1,content=content,media=media,explanation=own['explanation'],choiceNotes=own['choiceNotes'],studyNotes={k:own[k]for k in ['keyConcept','memoryPoint','trap']if own.get(k)},references=own.get('references',[]),source='한국산업인력공단 Q-Net',sourceUrl=meta['sourceUrl'],answerSourceUrl=meta['answerSourceUrl'],questionPdf=meta['sourceUrl'],answerPdf=meta['answerSourceUrl'],answerPublished=meta['answerPublished'],license='공공누리 제1유형 · 한국산업인력공단 출처표시',sourceRegions=regions,sourceSha256=meta['sourceSha256'],answerSha256=meta['answerSha256'],answerPage=meta['answerPage'],page=own['page'],verification=dict(officialAnswersVerified=True,transcriptionSelfChecked=True,transcriptionReviewScope='Scanned official PDF pages visually transcribed and self-reviewed; OCR candidates are not publication evidence',expertReviewed=False,currentStandardReviewed=False,explanationStatus='self-authored-draft',checkedAt=own['checkedAt']))
            if len(selected)<80:q['verification']['paperReviewStatus']='partial-review-pending'
            if mobile and own.get('legalBasisSelfChecked')is True:
                q['verification'].update(legalBasisSelfChecked=True,choiceAnalysisSelfChecked=own.get('choiceAnalysisSelfChecked')is True,legalReviewScope='출제 당시 해당 선지 근거 자체 검토; 전문감수·현행 전체 검토 아님')
            if own.get('pendingReason'):raise ValueError('Pending reason cannot accompany publication')
            s=solution(own)
            if s:q['solution']=s
            q['text']=q['prompt']+'\n'+'\n'.join('①②③④⑤'[i]+' '+o for i,o in enumerate(q['options']));records.append(q)
        doc.close();answer.close()
    data='// Generated by npm run prepare:realtor from reviewed original PDFs and final keys.\nexport const realtorBank='+json.dumps(records,ensure_ascii=False,separators=(',',':'))+';\n'
    if mobile:data=json.dumps(records,ensure_ascii=False,separators=(',',':'))+'\n'
    target=root/('mobile/content/realtor-bank.json'if mobile else'src/realtor-bank.js')
    if check:
        if target.read_text(encoding='utf8')!=data:raise ValueError('Realtor bank needs regeneration')
    else:target.write_text(data,encoding='utf8')
    retained=[a for a in assets['images']if a.get('generator')!='prepare-realtor']
    merged=retained+list(images.values())
    if check:
        if assets['images']!=merged:raise ValueError('Realtor asset registry needs regeneration')
    else:assets['images']=merged;assets_path.write_text(json.dumps(assets,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
    print(f'Realtor: {full} original/final-key rows checked; {len(records)} published; {len(pending)} pending; {len(images)} source-only lossless crops')
    return dict(originalQuestions=full,publishedQuestions=len(records),pending=pending,images=len(images),imageBytes=sum(a['bytes']for a in images.values()))
