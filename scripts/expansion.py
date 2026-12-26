"""Resumable source intake for 2017+ exam expansion; never auto-publish drafts.

Official catalog metadata, downloaded originals, extraction candidates and actual
published questions are separate states. Source discovery is not exam coverage.
"""
import argparse, hashlib, json, re
from pathlib import Path
from datetime import date
import portal
from hwpx import extract_hwpx, write_json
from hwp import extract_hwp
import pipeline
import browser_sources

ROOT=Path(__file__).resolve().parent.parent
read=lambda p:json.loads(p.read_text(encoding='utf8'))
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()

def safe_source(root,relative):
    source=(root/relative).resolve()
    try:source.relative_to(root.resolve())
    except ValueError:raise ValueError('프로젝트 외부 원본 경로 금지')
    return source

def registered_original(row,root=ROOT):
    if row['examType']not in portal.CATALOGS or not isinstance(row['year'],int)or not 2017<=row['year']<=2100:raise ValueError('시험·연도 범위 오류')
    target=root/f'data/originals/downloads/{row["examType"]}-{row["year"]}-data-portal.zip'
    receipt=target.with_suffix('.receipt.json')
    if not target.exists() or receipt.exists():return
    # Only restore provenance for an explicitly registered, hash-identical file.
    sources=read(root/'data/imports/civil-archives.json')['archives']
    special=read(root/'data/imports/national-2026.json')
    sources.append(dict(special['archive'],examType='national',year=2026,sourceUrl=special['sourceUrl'],termsNote=special['license']))
    matching=[s for s in sources if s.get('examType')==row['examType']and s.get('year')==row['year']and s.get('path')==target.relative_to(root).as_posix()]
    if len(matching)!=1 or matching[0]['sha256']!=sha(target):raise ValueError('기존 원본 출처·해시 재검토 필요. 덮어쓰지 않음.')
    saved=dict(row,path=target.relative_to(root).as_posix(),sha256=matching[0]['sha256'],bytes=target.stat().st_size,status='original-reused',provenance='existing-registered-hash-verified')
    write_json(receipt,saved)

def collect(rows,root=ROOT,downloader=portal.download):
    results=[]
    for row in rows:
        try:
            registered_original(row,root)
            r=downloader(row,root=root);results.append(r)
        except Exception as e:
            results.append(dict(row,status='collection-blocked',errorType=type(e).__name__,error=str(e)[:300]))
        write_json(root/'data/expansion/collection.json',dict(schemaVersion=1,entries=results))
    return results

def inventory(rows,root=ROOT):
    catalog=read(root/'data/curriculum.json');names={s['name']:s['id']for s in catalog['subjects']}
    old_file=root/'data/expansion/sources.json'
    previous={r['path']:r for r in read(old_file)['entries']}if old_file.exists()else{}
    entries=[]
    for row in rows:
        archive=root/f'data/originals/downloads/{row["examType"]}-{row["year"]}-data-portal.zip'
        if not archive.is_file():continue
        # A source is trusted only if its receipt verifies the bytes.
        receipt=archive.with_suffix('.receipt.json')
        if not receipt.is_file():continue
        reg=read(receipt);fingerprint=sha(archive)
        if reg.get('sha256')!=fingerprint or reg.get('detailId')!=row['detailId']:raise ValueError('보관 ZIP 해시·출처 불일치')
        index=root/'data/originals/archives'/fingerprint/'index.json'
        if not index.exists():
            if root!=ROOT:continue
            pipeline.unzip(archive.relative_to(root).as_posix(),include_hwpx=True)
        for member in read(index):
            name=Path(member['displayName']).name
            # Match the longest official subject name; no inferred alias merging.
            candidates=[(label,sid)for label,sid in names.items()if re.search(r'(?<![가-힣])'+re.escape(label)+r'(?=[ _.-]|$)',name)]
            label,sid=max(candidates,key=lambda v:len(v[0]))if candidates else (None,None)
            old=previous.get(member['path'],{})
            state={k:old[k]for k in ['status','candidateFile','candidateQuestions','issues','images','nativeObjects','errorType','error']if k in old and old.get('sha256')==member['sha256']}
            entries.append(dict(examType=row['examType'],year=row['year'],sourceUrl=row['sourceUrl'],termsNote=row['termsNote'],archiveSha256=fingerprint,**member,subjectId=sid,subjectName=label,**dict({'status':'original-preserved'},**state)))
    # Normal browser downloads are retained when portal inventory is refreshed.
    merged={r['path']:r for r in entries}
    manifests={'data/imports/browser-archives.json'}|{r['browserManifest']for r in previous.values()if r.get('collectionMethod')=='official-browser'and r.get('browserManifest')}
    for manifest in sorted(manifests):
        if manifest!='data/imports/browser-archives.json'and not(root/manifest).exists():raise ValueError('등록된 브라우저 원본 목록 누락: '+manifest)
        for row in browser_sources.inventory(root,previous,manifest):
            if row['path'] in merged and merged[row['path']]['sha256']!=row['sha256']:raise ValueError('공식 원본 출처 충돌')
            merged.setdefault(row['path'],row)
    return list(merged.values())

def extract(entries,limit=None,root=ROOT,subjects=None,years=None):
    # A checkpoint always retains unprocessed rows. An interrupted parser must
    # not truncate the source inventory to the prefix already visited.
    results=[dict(row)for row in entries];done=0
    checkpoint=lambda:write_json(root/'data/expansion/sources.json',dict(schemaVersion=1,entries=results))
    checkpoint()
    for index,row in enumerate(entries):
        if subjects and row.get('subjectId')not in subjects or years and not years[0]<=row.get('year',0)<=years[1]:continue
        r=dict(row)
        try:
            p=safe_source(root,row['path'])
            if sha(p)!=row['sha256']:raise ValueError('원본 해시 불일치')
            if row.get('sourceRole')=='original-pdf-companion':
                r.update(status='companion-original-preserved')
                results[index]=r;checkpoint()
                continue
            suffix=p.suffix.lower();cache=root/'data/staging'/row['sha256']/('pages.json'if suffix=='.pdf'else'questions.json')
            had_cache=cache.exists()
            if limit is not None and done>=limit and not had_cache:r['status']='extraction-queued';results[index]=r;continue
            if suffix=='.hwpx':draft=extract_hwpx(p,root)
            elif suffix=='.hwp':draft=extract_hwp(p,root)
            elif suffix=='.pdf':
                if root!=ROOT:raise ValueError('PDF root mismatch')
                pipeline.extract(row['path']);draft=read(cache)
            else:raise ValueError('지원하지 않는 원본 형식')
            done+=int(not had_cache);r.update(status='extracted-review-required',candidateFile=cache.relative_to(root).as_posix(),candidateQuestions=len(draft.get('questions',[])),issues=draft.get('issues',[]),images=len(draft.get('imageCandidates',[])),nativeObjects=len(draft.get('nativeObjects',[])))
        except Exception as e:r.update(status='extraction-blocked',errorType=type(e).__name__,error=str(e)[:300])
        results[index]=r;checkpoint()
    checkpoint()
    return results

def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('action',choices=['inventory','download','extract']);parser.add_argument('--from-year',type=int,default=2017);parser.add_argument('--to-year',type=int,default=date.today().year);parser.add_argument('--limit',type=int);parser.add_argument('--subjects',help='Comma-separated subject IDs for extraction only');args=parser.parse_args()
    if not 2017<=args.from_year<=args.to_year<=2100 or args.limit is not None and args.limit<1:parser.error('연도/처리 수 확인 필요')
    rows=read(ROOT/'data/pipeline/civil-portal-all.json')['entries']
    if args.action=='download':collect([r for r in rows if args.from_year<=r['year']<=args.to_year])
    for row in rows:
        try:registered_original(row)
        except Exception:pass # Inventory excludes unverified files, never overwrites.
    entries=inventory(rows)
    if args.action=='extract':entries=extract(entries,args.limit,subjects=set(args.subjects.split(','))if args.subjects else None,years=(args.from_year,args.to_year))
    write_json(ROOT/'data/expansion/sources.json',dict(schemaVersion=1,fromYear=2017,toYear=max(date.today().year,max((r.get('year',2017)for r in entries),default=2017)),entries=entries,note='원본/후보 수는 학습 수록 수가 아님. 전사·최종정답·시각 자료·해설 검토 후 별도 발행.'))
    print('공식 원본 문서',len(entries),'개; 학습 자동 발행 없음')

if __name__=='__main__':main()
