"""Preserve public Q-Net realtor originals. Intake only, never publish questions.

Uses the board links and ordinary attachment URLs exposed in public HTML.
Stops on changed pages, non-KOGL1 notices, protected files or access checks.
"""
import argparse
import hashlib
import html
import io
import json
import re
import urllib.parse
import urllib.request
import zipfile
from datetime import date
from pathlib import Path

ROOT=Path(__file__).resolve().parent.parent
HOST='https://www.q-net.or.kr'
MAX_BYTES=150*1024*1024
MANIFEST='data/imports/realtor-qnet.json'

def official(url):
    p=urllib.parse.urlsplit(url)
    if p.scheme!='https' or p.netloc!='www.q-net.or.kr' or p.path!='/cst003.do':
        raise ValueError('Only the reviewed public Q-Net board endpoint is allowed')
    return url

class Redirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,request,response,code,message,headers,newurl):
        official(newurl)
        return super().redirect_request(request,response,code,message,headers,newurl)

def fetch(url,limit=MAX_BYTES):
    official(url)
    req=urllib.request.Request(url,headers={'User-Agent':'PublicService-Local-Official-Intake/1.0'})
    with urllib.request.build_opener(Redirect()).open(req,timeout=45)as response:
        value=response.read(limit+1)
    if len(value)>limit:raise ValueError('Official response exceeds the local intake limit')
    return value

def url(**params):return HOST+'/cst003.do?'+urllib.parse.urlencode(params)
def detail(article,role):return url(artlSeq=article,boardId='Q004',gId='08',gSite='L',id='cst00302',menuType='cst00309'if role=='question'else'cst00310')
def plain(value):return html.unescape(re.sub('<[^>]*>',' ',value)).strip()
def write(path,value):
    path.parent.mkdir(parents=True,exist_ok=True)
    temp=path.with_suffix(path.suffix+'.part');temp.write_text(json.dumps(value,ensure_ascii=False,indent=2)+'\n',encoding='utf8');temp.replace(path)

def listing(page,role,min_year,max_year):
    rows=[]
    for tr in re.findall(r'<tr\b[^>]*>(.*?)</tr>',page,re.S):
        link=re.search(r"goNext\('([0-9]+)'[^>]*>(.*?)</a>",tr,re.S)
        if not link:continue
        title=plain(link[2]);match=re.search(r'(20\d{2})년\s*제\s*(\d+)회',title)
        if not match or '공인중개사'not in title:continue
        year,session=map(int,match.groups())
        if not min_year<=year<=max_year:continue
        if role=='question'and not re.search('문제',title):continue
        if role=='final-answer'and not re.search('최종정답',title):continue
        posted=re.search(r'class="date">(\d{4}\.\d{2}\.\d{2})',tr)
        rows.append(dict(programId='realtor',year=year,session=session,role=role,title=title,
                         articleId=link[1],sourceUrl=detail(link[1],role),published=posted[1].replace('.','-')if posted else None))
    return rows

def attachments(page,row):
    # A notice-level explicit Type 1 mark is required. A list entry or the
    # general policy notice alone never grants permission to an attachment.
    if not re.search(r'공공누리\s*1유형',page)or'출처표시'not in page:
        raise ValueError('Notice-level KOGL Type 1 confirmation is missing')
    results=[]
    for path,name,seq in re.findall(r"fileDown\('([^']*)',\s*'([^']*)',\s*'([0-9]+)'\)",page):
        path,name=html.unescape(path),html.unescape(name)
        if not re.fullmatch(r'bbs/Q004/Q004_[0-9]+',path):raise ValueError('Attachment path changed')
        if Path(name).name!=name or Path(name).suffix.lower()not in('.zip','.pdf','.hwp','.hwpx','.xlsx','.xls'):
            raise ValueError('Unexpected original attachment type/name')
        results.append(dict(filename=name,fileSeq=seq,downloadUrl=url(id='cst00302s01',gSite='L',gId='08',fileCode='R001',filePath=path,fileName=name,fileSeq=seq,artlSeq=row['articleId'],href='0')))
    if not results:raise ValueError('No ordinary attachment link found; manual inspection needed')
    return results

def validate(data,suffix):
    if not data or len(data)>MAX_BYTES:raise ValueError('Original size is invalid')
    if suffix=='.zip':
        if not data.startswith(b'PK\x03\x04'):raise ValueError('Not an original ZIP; possible access/error page')
        with zipfile.ZipFile(io.BytesIO(data))as archive:
            members=archive.infolist()
            if len(members)>1000 or sum(m.file_size for m in members)>MAX_BYTES*5:raise ValueError('Archive expansion limit')
            for member in members:
                path=Path(member.filename.replace('\\','/'))
                if path.is_absolute()or'..'in path.parts or member.flag_bits&1:raise ValueError('Unsafe or protected archive member')
            if archive.testzip()is not None:raise ValueError('Archive CRC mismatch')
    elif suffix=='.pdf':
        if not data.startswith(b'%PDF-'):raise ValueError('Not an original PDF')
        import fitz
        with fitz.open(stream=data,filetype='pdf')as doc:
            if doc.needs_pass:raise ValueError('Protected PDF is unsupported')
    elif suffix in('.xlsx','.hwpx'):
        if not data.startswith(b'PK\x03\x04'):raise ValueError('Not an expected original container')
    elif not data.startswith(bytes.fromhex('d0cf11e0a1b11ae1')):raise ValueError('Not an expected original OLE file')

def preserve(data,suffix,root):
    digest=hashlib.sha256(data).hexdigest();path=root/'data/originals/qnet'/digest[:2]/(digest+suffix)
    if path.exists():
        if path.read_bytes()!=data:raise ValueError('Existing original hash mismatch; not overwritten')
    else:
        path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(data)
    return dict(path=path.relative_to(root).as_posix(),sha256=digest,bytes=len(data))

def unpack(data,root):
    rows=[]
    with zipfile.ZipFile(io.BytesIO(data))as archive:
        for member in archive.infolist():
            if member.is_dir():continue
            name=member.filename
            if not member.flag_bits&0x800:
                try:name=name.encode('cp437').decode('cp949')
                except(UnicodeError,LookupError):pass
            suffix=Path(name).suffix.lower()
            if suffix not in('.pdf','.hwp','.hwpx','.xlsx','.xls'):continue
            content=archive.read(member);validate(content,suffix)
            rows.append(dict(archiveMember=member.filename,displayName=name,**preserve(content,suffix,root)))
    if not rows:raise ValueError('No supported original documents in ZIP')
    return rows

def collect(row,attachment,previous=None,root=ROOT,request=fetch):
    previous=previous or {}
    if previous.get('downloadUrl')==attachment['downloadUrl']and previous.get('path'):
        path=(root/previous['path']).resolve();path.relative_to((root/'data/originals/qnet').resolve())
        data=path.read_bytes()
        if hashlib.sha256(data).hexdigest()!=previous.get('sha256')or len(data)!=previous.get('bytes'):
            raise ValueError('Retained original changed; never redownload over it')
    else:data=request(attachment['downloadUrl'])
    suffix=Path(attachment['filename']).suffix.lower();validate(data,suffix)
    record=dict(row,**attachment,**preserve(data,suffix,root),checkedAt=date.today().isoformat(),
                collectionMethod='official-public-attachment',termsNote='공공누리 제1유형: 출처표시',termsUrl=row['sourceUrl'],
                reusePermissionConfirmed=True,status='original-preserved-not-published')
    record['documents']=unpack(data,root)if suffix=='.zip'else[dict(displayName=attachment['filename'],**preserve(data,suffix,root))]
    return record

def published_rows(root):
    """Read only the generated public catalog; intake never approves publication."""
    path=root/'src/content-index.js'
    if not path.exists():return []
    prefix='export const contentManifest='
    raw=path.read_text(encoding='utf8')
    if prefix not in raw:raise ValueError('Invalid generated public catalog')
    manifest=json.loads(raw.split(prefix,1)[1].strip().removesuffix(';'))
    return [q for q in manifest['questions']if q.get('programId')=='realtor'and q.get('kind')=='official']

def analyze(state,root=ROOT):
    """Offline PDF inventory. Text candidates are never treated as questions/keys."""
    import fitz
    records=[]
    for row in state['entries']:
        if not row.get('path'):continue
        archive=(root/row['path']).resolve();archive.relative_to((root/'data/originals/qnet').resolve())
        source=archive.read_bytes()
        if hashlib.sha256(source).hexdigest()!=row['sha256']or len(source)!=row['bytes']:raise ValueError('Retained attachment hash/size mismatch')
        validate(source,archive.suffix)
        for original in row.get('documents',[]):
            path=(root/original['path']).resolve();path.relative_to((root/'data/originals/qnet').resolve())
            if hashlib.sha256(path.read_bytes()).hexdigest()!=original['sha256']:raise ValueError('Original hash mismatch during analysis')
            if archive.suffix=='.zip':
                with zipfile.ZipFile(io.BytesIO(source))as z:
                    if hashlib.sha256(z.read(original['archiveMember'])).hexdigest()!=original['sha256']:raise ValueError('Document differs from its original ZIP member')
            if path.suffix!='.pdf':continue
            pages=[]
            with fitz.open(path)as doc:
                if doc.needs_pass:raise ValueError('Protected PDF is unsupported')
                for i,page in enumerate(doc):
                    pages.append(dict(page=i+1,width=page.rect.width,height=page.rect.height,text=page.get_text(sort=True),
                                      words=page.get_text('words'),imageCount=len(page.get_images()),
                                      questionAnchors=[dict(number=int(line.strip().split('.')[0]),text=line.strip())for line in page.get_text(sort=True).splitlines()if re.match(r'^\s*\d{1,2}\.\s+\S',line)]))
            cache=root/'data/staging/realtor'/original['sha256']/'pdf-text.json'
            write(cache,dict(sourceSha256=original['sha256'],status='raw-extraction-unreviewed',pages=pages))
            sparse=[p['page']for p in pages if len(re.sub(r'\s','',p['text']))<100]
            records.append(dict(programId='realtor',year=row['year'],session=row['session'],role=row['role'],sourceUrl=row['sourceUrl'],
                                **original,pageCount=len(pages),textCharacters=sum(len(p['text'])for p in pages),
                                sparseTextPages=sparse,questionAnchorCandidates=sum(len(p['questionAnchors'])for p in pages),
                                status='image-pages-need-visual-transcription'if sparse else'text-extracted-needs-independent-review',
                                finalKeysVerified=False,explanationReviewed=False,publishedQuestions=0))
    published=published_rows(root)
    summary=dict(schemaVersion=1,programId='realtor',checkedAt=date.today().isoformat(),attachments=len(state['entries']),
                 documents=len(records),originalAttachmentBytes=sum(r.get('bytes',0)for r in state['entries']),
                 originalDocumentBytes=sum(r['bytes']for r in records),publishedQuestions=len(published),intakeAnalysisOnly=True,
                 years=[dict(year=y,questionDocuments=sum(r['role']=='question'for r in records if r['year']==y),
                             finalAnswerDocuments=sum(r['role']=='final-answer'for r in records if r['year']==y),
                             status='partially-published-review-required'if any(q['year']==y for q in published)else'originals-preserved-review-required',publishedQuestions=sum(q['year']==y for q in published))for y in sorted({r['year']for r in records})],
                 entries=records,notes=['Aggregate publication counts come from the generated public catalog; per-document raw extraction flags do not represent manual review approvals.','Raw PDF text/coordinates are only staging candidates. Sparse/scanned pages require visual transcription; no invented text or automatic answer/explanation approval.','2017-2021 include both A/B booklets; do not count booklet variants as distinct unique questions.','Final-answer PDF images require independent table transcription, including multiple accepted answers, before publication.'])
    write(root/'data/expansion/realtor-intake.json',summary)
    print('공인중개사 PDF',len(records),'원문 추출/분석 완료; 학습 등록',len(published))
    return summary

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--from-year',type=int,default=2017);parser.add_argument('--to-year',type=int,default=date.today().year)
    parser.add_argument('--download',action='store_true');parser.add_argument('--analyze',action='store_true',help='Offline analysis of retained originals only');args=parser.parse_args()
    if not 2013<=args.from_year<=args.to_year<=2100:parser.error('Public reuse/year range requires review')
    manifest=ROOT/MANIFEST;state=json.loads(manifest.read_text(encoding='utf8'))if manifest.exists()else dict(schemaVersion=1,programId='realtor',entries=[],blocked=[])
    if args.analyze:analyze(state);return
    old={r['downloadUrl']:r for r in state['entries']if r.get('downloadUrl')};rows={};blocked=[]
    for role,code in [('question','1008'),('final-answer','1206')]:
        for page in(1,2):
            source=url(boardId='Q004',code=code,gId='08',gSite='L',id='cst00301s01',page=page)
            try:
                text=fetch(source,4*1024*1024).decode('utf8')
                for row in listing(text,role,args.from_year,args.to_year):rows[(row['year'],role)]=row
            except Exception as e:blocked.append(dict(sourceUrl=source,error=type(e).__name__,reason=str(e)))
    for _,row in sorted(rows.items(),reverse=True):
        try:
            pagebytes=fetch(row['sourceUrl'],4*1024*1024);page=pagebytes.decode('utf8')
            links=attachments(page,row)
            notice=preserve(pagebytes,'.html',ROOT)
            row.update(noticeFile=notice['path'],noticeSha256=notice['sha256'],noticeBytes=notice['bytes'])
            for attachment in links:
                key=attachment['downloadUrl']
                if args.download:old[key]=collect(row,attachment,old.get(key))
                elif key not in old:old[key]=dict(row,**attachment,status='official-link-only-not-published')
                # Each attachment is a resumable checkpoint; originals never enter runtime.
                state.update(entries=list(old.values()),blocked=blocked,checkedAt=date.today().isoformat());write(manifest,state)
                print(row['year'],row['role'],attachment['filename'],old[key]['status'],flush=True)
        except Exception as e:
            blocked.append(dict(row,error=type(e).__name__,reason=str(e)));print('보류:',row['year'],row['role'],str(e),flush=True)
    state.update(entries=list(old.values()),blocked=blocked,checkedAt=date.today().isoformat(),notes=['Official attachment collection only; no transcription, final-key matching, explanations or historical/current law review completed.','No service publication. Login/CAPTCHA/protected files are not bypassed. Existing originals are hash-checked and reused.'])
    write(manifest,state)
    print('공식 링크',len(rows),'수집 항목',len(old),'보류',len(blocked),'서비스 등록 0')

if __name__=='__main__':main()
