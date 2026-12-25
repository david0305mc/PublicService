"""Layout-preserving PDF adapter: text stays text, original equations/figures crop.

No OCR, equation reconstruction, or diagram generation. Reviewed boundary and
crop overrides live in the manifest. All original spans/coordinates are retained.
"""
import hashlib,io,json,re
from pathlib import Path
import fitz
from PIL import Image,ImageChops
try:from .hwpx import write_json
except ImportError:from hwpx import write_json
VERSION=2

def sha(b):return hashlib.sha256(b).hexdigest()

def merge_regions(regions,dx=2,dy=2):
    groups=[]
    for region in regions:
        box=fitz.Rect(region['bbox']);hits=[g for g in groups if (fitz.Rect(g['bbox'])+(-dx,-dy,dx,dy)).intersects(box)]
        group=dict(bbox=list(box),items=[region])
        for hit in hits:
            box|=fitz.Rect(hit['bbox']);group['items']+=hit['items'];groups.remove(hit)
        group['bbox']=list(box);groups.append(group)
    # Transitive merges can bridge two existing groups after the first pass.
    changed=True
    while changed:
        changed=False
        for i,a in enumerate(groups):
            for b in groups[i+1:]:
                if (fitz.Rect(a['bbox'])+(-dx,-dy,dx,dy)).intersects(fitz.Rect(b['bbox'])):
                    a['bbox']=list(fitz.Rect(a['bbox'])|fitz.Rect(b['bbox']));a['items']+=b['items'];groups.remove(b);changed=True;break
            if changed:break
    return groups

def extract_pdf(source,root,overrides=None):
    fingerprint=sha(source.read_bytes());dest=root/'data/staging'/fingerprint;dest.mkdir(parents=True,exist_ok=True)
    spec=overrides or {};candidates=[];questions=[];evidence=[]
    oldfile=dest/'questions.json';old=json.loads(oldfile.read_text(encoding='utf8')) if oldfile.exists() else {}
    with fitz.open(source) as pdf:
        if pdf.needs_pass:raise ValueError('Password-protected PDF is unsupported')
        for page_i,page in enumerate(pdf):
            blocks=page.get_text('dict')['blocks'];spans=[dict(s) for b in blocks if b['type']==0 for l in b['lines'] for s in l['spans'] if s['bbox'][1]>40]
            for side in range(2):
                left=0 if side==0 else page.rect.width/2;right=page.rect.width/2 if side==0 else page.rect.width
                ss=[s for s in spans if left<=s['bbox'][0]<right]
                starts=[]
                for b in blocks:
                    if b['type']!=0:continue
                    for line in b['lines']:
                        match=re.match(r'^\s*(\d{1,2})\.', ''.join(s['text'] for s in line['spans']))
                        if match and left<=line['bbox'][0]<left+36 and line['bbox'][1]>40:starts.append((line['bbox'][1],int(match[1])))
                starts.sort()
                for n,(top,number) in enumerate(starts):
                    bottom=starts[n+1][0]-1 if n+1<len(starts) else page.rect.height-25
                    selected=[s for s in ss if top-18<=s['bbox'][1]<bottom]
                    evidence.append(dict(number=number,page=page_i+1,bounds=[left,top-18,right,bottom],spans=selected))
                    custom=spec.get(str(number),{})
                    reviewed=[];covered=set()
                    for clip in custom.get('equationRegions',[]):
                        rect=fitz.Rect(clip)
                        indices=[i for i,span in enumerate(selected) if (('hwpEQ' in span['font'] or any(0xe000<=ord(c)<=0xf8ff for c in span['text'])) and rect.intersects(fitz.Rect(span['bbox']))) or rect.contains(fitz.Point((span['bbox'][0]+span['bbox'][2])/2,(span['bbox'][1]+span['bbox'][3])/2))]
                        assert not covered.intersection(indices),'overlapping reviewed math regions'
                        covered.update(indices);reviewed.append((clip,indices))
                    math=[s for i,s in enumerate(selected) if i not in covered and ('hwpEQ' in s['font'] or any(0xe000<=ord(c)<=0xf8ff for c in s['text']))]
                    ordinary=[s for i,s in enumerate(selected) if i not in covered and s not in math]
                    events=[]
                    def crop(box,kind,target='prompt',option=None,key=None):
                        box=fitz.Rect(box)&page.rect
                        pix=page.get_pixmap(matrix=fitz.Matrix(3,3),clip=box,alpha=False)
                        im=Image.frombytes('RGB',(pix.width,pix.height),pix.samples)
                        white=ImageChops.difference(im,Image.new('RGB',im.size,'white')).getbbox()
                        if white:
                            white=(max(0,white[0]-3),max(0,white[1]-3),min(im.width,white[2]+3),min(im.height,white[3]+3));im=im.crop(white)
                        cached=next((c for c in old.get('imageCandidates',[]) if c['pdfPage']==page_i+1 and c['pdfClip']==list(box) and c.get('pdfScale')==3 and (root/c['optimizedFile']).is_file()),None)
                        if cached and sha((root/cached['optimizedFile']).read_bytes())==cached['sha256']:data=(root/cached['optimizedFile']).read_bytes()
                        else:
                            out=io.BytesIO();im.save(out,format='WEBP',lossless=True,quality=100,method=6);data=out.getvalue()
                        digest=sha(data)
                        path=dest/'images/optimized'/(digest+'.webp');path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(data)
                        member=key or f'page-{page_i+1}-{number}-{kind}-{len(candidates)}'
                        candidates.append(dict(sourceMember=member,sourceMemberSha256=fingerprint,originalFile=source.relative_to(root).as_posix(),optimizedFile=path.relative_to(root).as_posix(),sha256=digest,bytes=len(data),width=im.width,height=im.height,cropPixels=list(white) if white else None,pdfClip=list(box),pdfPage=page_i+1,pdfScale=3,kind=kind,rasterized=True,renderDpi=216,lossless=True,resized=False,placements=[]))
                        return dict(type='image',sourceMember=member,imageId=member,inline=kind=='equation',displayHeight=(box.height/11 if kind=='equation' else None),sourceText=''.join(s.get('text','') for s in selected if fitz.Rect(s['bbox']).intersects(box)) if kind=='equation' else '')
                    for clip,indices in reviewed:
                        token=crop(clip,'equation');token['reviewedPdfClip']=True
                        candidates[-1]['coveredSourceSpans']=indices
                        events.append(dict(bbox=clip,token=token))
                    for group in merge_regions(math,2,3):
                        box=fitz.Rect(group['bbox'])+(-.6,-.6,.6,.6)
                        events.append(dict(bbox=list(box),token=crop(box,'equation')))
                    for s in ordinary:
                        events.append(dict(bbox=s['bbox'],token=dict(type='text',text=s['text'],charStyle='0',sup=bool(s['flags']&1))))
                    figs=[dict(bbox=b['bbox']) for b in blocks if b['type']==1 and left<=b['bbox'][0]<right and b['bbox'][1]>=top-18 and b['bbox'][3]<=bottom]
                    for group in merge_regions(figs,1,1):
                        box=fitz.Rect(group['bbox']);events.append(dict(bbox=list(box),token=crop(box,'diagram')))
                    if custom.get('choiceRegions'):
                        # Replace the original composite image only, preserving
                        # source labels in the exact source choice crops.
                        events=[e for e in events if e['token'].get('type')!='image' or next(c['kind'] for c in candidates if c['sourceMember']==e['token']['sourceMember'])!='diagram']
                    # Source geometry determines reading order. Lines merge by
                    # baseline overlap; math fractions remain one source crop.
                    events.sort(key=lambda e:((e['bbox'][1]+e['bbox'][3])/2,e['bbox'][0]))
                    lines=[]
                    for event in events:
                        box=event['bbox'];cy=(box[1]+box[3])/2
                        line=next((l for l in lines if abs(l['cy']-cy)<7 and not (event['token'].get('type')=='image' and not event['token'].get('inline')) and not l['figure']),None)
                        if line:line['events'].append(event)
                        else:lines.append(dict(cy=cy,events=[event],figure=event['token'].get('type')=='image' and not event['token'].get('inline')))
                    prompt=[];options=[];current=prompt
                    for line in sorted(lines,key=lambda l:l['cy']):
                        tokens=[e['token'] for e in sorted(line['events'],key=lambda e:e['bbox'][0])]
                        # A marker can share a span with text; preserve suffix.
                        text=''.join(t.get('text','') for t in tokens).strip()
                        marker=re.match(r'^([①②③④])',text)
                        if marker:
                            options.append(dict(number='①②③④'.index(marker[1])+1,blocks=[]));current=options[-1]['blocks']
                        current.append(tokens)
                    if custom.get('choiceRegions'):
                        options=[]
                        for i,box in enumerate(custom['choiceRegions']):
                            options.append(dict(number=i+1,blocks=[[dict(type='text',text='①②③④'[i],charStyle='0'),crop(box,'diagram',option=i,key=f'page-{page_i+1}-{number}-choice-{i+1}')]]))
                    assert [o['number'] for o in options]==[1,2,3,4],(number,[o['number'] for o in options])
                    questions.append(dict(number=number,promptBlocks=prompt,options=options,status='unreviewed',pdfPage=page_i+1))
    questions.sort(key=lambda q:q['number']);assert [q['number'] for q in questions]==list(range(1,21))
    # Drop candidates superseded by reviewed composite-choice regions.
    used={t['sourceMember'] for q in questions for group in [q['promptBlocks']]+[o['blocks'] for o in q['options']] for block in group for t in block if t['type']=='image'}
    candidates=[c for c in candidates if c['sourceMember'] in used]
    for c in candidates:
        for q in questions:
            for target,opt,group in [('prompt',None,q['promptBlocks'])]+[('option',o['number']-1,o['blocks']) for o in q['options']]:
                for pi,block in enumerate(group):
                    for ti,t in enumerate(block):
                        if t.get('sourceMember')==c['sourceMember']:c['placements'].append(dict(number=q['number'],target=target,optionIndex=opt,paragraphIndex=pi,tokenIndex=ti))
    result=dict(extractorVersion=VERSION,sourceFormat='pdf',sourceFile=source.relative_to(root).as_posix(),sourceSha256=fingerprint,questions=questions,questionCount=20,issues=[],nativeObjects=[],charStylesXml=['<charPr id="0"/>'],imageCandidates=candidates,equationCount=sum(c['kind']=='equation' for c in candidates),sourceEvidence=evidence,officialAnswerStatus='not-verified')
    write_json(dest/'questions.json',result);print(source.name,'20 questions',len(candidates),'source crops');return result
