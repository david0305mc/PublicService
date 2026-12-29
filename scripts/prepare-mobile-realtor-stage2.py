"""Export reviewed second-stage additions without changing frozen web sources."""
import argparse, hashlib, json
from pathlib import Path
import fitz
ROOT = Path(__file__).resolve().parent.parent

def read(path):
    return json.loads((ROOT / path).read_text(encoding='utf8'))

def preserved(path, expected, prefix):
    p = Path(path)
    if p.is_absolute() or '..' in p.parts or not path.startswith(prefix):
        raise ValueError('Invalid preserved evidence path')
    data = (ROOT / p).read_bytes()
    if hashlib.sha256(data).hexdigest() != expected:
        raise ValueError('Evidence SHA-256 mismatch: ' + path)
    return ROOT / p

def evidence_date(evidence, exam_date='2026-10-31'):
    """A judgment date and a statute effective date are distinct evidence."""
    from datetime import date
    if evidence.get('asOf') != exam_date:
        raise ValueError('Evidence must identify the original exam date')
    field = 'decisionDate' if evidence.get('sourceType') == 'court-decision' else 'observedEffectiveDate'
    try:
        observed = date.fromisoformat(evidence[field])
    except (KeyError, TypeError, ValueError) as error:
        raise ValueError('Invalid legal evidence date') from error
    if observed > date.fromisoformat(exam_date):
        raise ValueError('Post-exam evidence cannot approve original explanation')

def validate_pending(review, answers, exam_date):
    pending = review['pendingOriginalNumbers']
    if len(set(pending)) != len(pending):
        raise ValueError('Duplicate pending original')
    seen = set()
    for draft in review.get('pendingQuestions', []):
        n = draft['number']
        if (type(n) is not int or n not in pending or n in seen or
                type(draft['answer']) is not type(answers[n-1]) or draft['answer'] != answers[n-1]):
            raise ValueError('Pending draft must retain a unique original and official key')
        seen.add(n)
        if (draft.get('publishReady') is not False or not draft.get('pendingReason', '').strip() or
                draft.get('legalBasisSelfChecked') is not False or
                draft.get('choiceAnalysisSelfChecked') is not False or draft.get('explanationSelfChecked')):
            raise ValueError('Pending legal review cannot be marked complete')
        for evidence in draft['legalEvidence']:
            evidence_date(evidence, exam_date)

def verify_pending_sources(doc, review):
    for draft in review.get('pendingQuestions', []):
        for region in source_regions(doc, draft):
            if region['page'] not in review['visuallyInspectedPages']:
                raise ValueError('Uninspected pending original page')
        for evidence in draft['legalEvidence']:
            preserved(evidence['rawFile'], evidence['sha256'], 'data/staging/law-review/')

def source_regions(doc, row):
    regions = [dict(page=row['page'], bounds=row['bounds']), *row.get('continuationBounds', [])]
    for item in regions:
        page = item['page']
        bounds = item['bounds']
        if type(page) is not int or not 1 <= page <= len(doc) or len(bounds) != 4:
            raise ValueError('Invalid original page or region')
        rect = fitz.Rect(bounds)
        if rect.is_empty or rect.is_infinite or not rect in doc[page-1].rect:
            raise ValueError('Original region outside source page')
    return regions

def text_content(row):
    """Preserve original underlining in newly reviewed questions only."""
    if row.get('content') is not None:
        return row['content']
    spans = row.get('underlines', [])
    if not spans:
        return None
    if any(not isinstance(s, str) or not s or s not in row['prompt'] for s in spans):
        raise ValueError('Original underline is absent from prompt')
    import re
    pattern = re.compile('|'.join(re.escape(s) for s in spans))
    paragraphs = []
    for paragraph in row['prompt'].split('\n\n'):
        tokens = []
        cursor = 0
        for match in pattern.finditer(paragraph):
            if match.start() > cursor:
                tokens.append(dict(type='text', text=paragraph[cursor:match.start()]))
            tokens.append(dict(type='text', text=match.group(), underline=True))
            cursor = match.end()
        if cursor < len(paragraph):
            tokens.append(dict(type='text', text=paragraph[cursor:]))
        paragraphs.append(tokens)
    return dict(prompt=paragraphs, options=[[[dict(type='text', text=o)]] for o in row['options']])

def validate(review, key):
    if review['examId'] != key['examId'] or review['session'] not in (1, 2):
        raise ValueError('Exam/session mismatch')
    keys = {s['session']: s for s in key['sessions']}
    if set(keys) != {1, 2} or len(key['sessions']) != 2:
        raise ValueError('Both official key sessions required')
    for session, expected in [(1, 80), (2, 40)]:
        answers = keys[session]['answers']
        if len(answers) != expected or any(type(a) is not int or not 1 <= a <= 5 for a in answers):
            raise ValueError('Incomplete official key')
    if key['reviewStatus'] != 'visual-transcription-self-checked':
        raise ValueError('Visual official key review required')
    seen = set()
    answers = keys[review['session']]['answers']
    for row in review['questions']:
        n = row['number']
        if type(n) is not int or not 1 <= n <= len(answers) or n in seen:
            raise ValueError('Duplicate or invalid original number')
        seen.add(n)
        if row['answer'] != answers[n - 1] or type(row['answer']) is not int:
            raise ValueError('Official answer mismatch')
        if row['publishReady'] is not True or not all(row.get(k) is True for k in ['transcriptionSelfChecked', 'legalBasisSelfChecked', 'choiceAnalysisSelfChecked']):
            raise ValueError('Unreviewed question cannot be published')
        if any(len(row[k]) != 5 or not all(isinstance(v,str) and v.strip() for v in row[k]) for k in ['options','choiceNotes']):
            raise ValueError('Five complete options and explanations required')
        if not row.get('prompt') or not row.get('explanation') or not row.get('legalEvidence') or not row.get('references'):
            raise ValueError('Incomplete text or legal review')
        if row.get('pendingReason') or row['page'] not in review['visuallyInspectedPages']:
            raise ValueError('Pending or uninspected question')
    if set(review['pendingOriginalNumbers']) != set(range(1,len(answers)+1)) - seen:
        raise ValueError('Pending coverage must preserve every remaining original')
    validate_pending(review, answers, '2026-10-31')
    if review.get('fullPaperReviewed') is not (len(seen) == len(answers)):
        raise ValueError('Full-paper review must match complete original coverage')
    return keys

def build(check=False):
    key = read('mobile/content/reviews/2026-stage2-key.json')
    additions = []
    for session in (1, 2):
        review = read(f'mobile/content/reviews/2026-stage2-session{session}-review.json')
        keys = validate(review,key)
        question_file = preserved(review['sourceFile'],review['sourceSha256'],'data/originals/qnet/')
        preserved(key['sourceFile'],key['sourceSha256'],'data/originals/qnet/')
        if review['officialAnswerSha256'] != key['sourceSha256'] or review['officialAnswerFile'] != key['sourceFile']:
            raise ValueError('Final answer provenance mismatch')
        doc = fitz.open(question_file)
        complete_subjects = {start for start in ((1, 41) if session == 1 else (1,)) if
            set(range(start, start+40)) <= {r['number'] for r in review['questions']}}
        for row in review['questions']:
            n=row['number'];page=row['page']
            regions = source_regions(doc, row)
            if any(region['page'] not in review['visuallyInspectedPages'] for region in regions):
                raise ValueError('Continuation page must be visually inspected')
            for evidence in row['legalEvidence']:
                preserved(evidence['rawFile'],evidence['sha256'],'data/staging/law-review/')
                evidence_date(evidence)
                if evidence.get('selectionFile'):
                    preserved(evidence['selectionFile'], evidence['selectionSha256'], 'data/staging/law-review/')
            q=dict(id=f'realtor-37-stage2-session{session}-{n:02}',programId='realtor',profileId='realtor-stage2',subjectId=('realtor-disclosure-tax' if session == 2 else 'realtor-broker' if n<=40 else 'realtor-public-law'),unit=row['unit'],kind='official',publishReady=True,year=2026,round=37,number=n,subjectNumber=n if session == 2 or n<=40 else n-40,examType='realtor-stage2',examName=f'제37회 공인중개사 2차 {session}교시',examId=f'realtor-2026-stage2-session{session}',examDate='2026-10-31',prompt=row['prompt'],options=row['options'],answer=row['answer']-1,explanation=row['explanation'],choiceNotes=row['choiceNotes'],references=row['references'],source='한국산업인력공단 Q-Net',sourceUrl=read('mobile/content/reviews/2026-stage2-intake.json')['sources'][session-1]['sourceUrl'],answerSourceUrl=key['sourceUrl'],answerPublished='2026-12-02',sourceSha256=review['sourceSha256'],answerSha256=key['sourceSha256'],answerPage=keys[session]['answerPage'],page=page,sourceRegions=[dict(page=page,bounds=row['bounds'])],license='공공누리 제1유형 · 한국산업인력공단 출처표시',media=[],verification=dict(officialAnswersVerified=True,transcriptionSelfChecked=True,legalBasisSelfChecked=True,choiceAnalysisSelfChecked=True,expertReviewed=False,currentStandardReviewed=False,explanationStatus='self-authored-draft',paperReviewStatus='partial-review-pending',checkedAt=review['checkedAt']))
            q['sourceRegions'] = regions
            q['verification']['paperReviewStatus'] = ('complete-self-reviewed' if review['fullPaperReviewed'] else 'partial-review-pending')
            q['verification']['subjectReviewStatus'] = ('complete-self-reviewed' if (1 if n <= 40 else 41) in complete_subjects else 'partial-review-pending')
            content = text_content(row)
            if content is not None:
                q['content'] = content
            additions.append(q)
        verify_pending_sources(doc, review)
    target=ROOT/'mobile/content/questions.json';old=read('mobile/content/questions.json')
    # Retain unrelated additions, and never silently delete an existing stage2 ID.
    prefix='realtor-37-stage2-'
    if {q['id'] for q in old['questions'] if q['id'].startswith(prefix)} - {q['id'] for q in additions}:
        raise ValueError('Existing app question removal prohibited')
    replacements = {q['id']: q for q in additions}
    old['questions'] = [replacements.pop(q['id'], q) for q in old['questions']]
    old['questions'].extend(replacements.values())
    text=json.dumps(old,ensure_ascii=False,indent=2)+'\n'
    if check:
        if target.read_text(encoding='utf8') != text:raise ValueError('Stage2 additions need regeneration')
    else:target.write_text(text,encoding='utf8')
    print(f'Stage2: official keys 120; published {len(additions)}; remaining {120-len(additions)}; no web writes')

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--check',action='store_true');args=parser.parse_args();build(args.check)
