"""Export individually reviewed historical originals to the app only."""
import argparse, importlib.util, json
from datetime import date
from pathlib import Path
import fitz

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location('app_stage2', ROOT/'scripts/prepare-mobile-realtor-stage2.py')
common = importlib.util.module_from_spec(spec)
spec.loader.exec_module(common)

REVIEW_FILES = [
    'mobile/content/reviews/2017-stage1-a-review.json',
    'mobile/content/reviews/2017-stage2-session1-a-review.json',
    'mobile/content/reviews/2017-stage2-session2-a-review.json',
    'mobile/content/reviews/2018-stage1-a-review.json',
    'mobile/content/reviews/2018-stage2-session1-a-review.json',
    'mobile/content/reviews/2018-stage2-session2-a-review.json',
    'mobile/content/reviews/2019-stage1-a-review.json',
    'mobile/content/reviews/2019-stage2-session1-a-review.json',
    'mobile/content/reviews/2019-stage2-session2-a-review.json',
    'mobile/content/reviews/2020-stage1-a-review.json',
    'mobile/content/reviews/2020-stage2-session1-a-review.json',
    'mobile/content/reviews/2020-stage2-session2-a-review.json',
    'mobile/content/reviews/2021-stage1-a-review.json',
    'mobile/content/reviews/2021-stage2-session1-a-review.json',
    'mobile/content/reviews/2021-stage2-session2-a-review.json',
    'mobile/content/reviews/2022-stage1-a-review.json',
    'mobile/content/reviews/2022-stage2-session1-a-review.json',
    'mobile/content/reviews/2022-stage2-session2-a-review.json',
    'mobile/content/reviews/2023-stage1-a-review.json',
    'mobile/content/reviews/2023-stage2-session1-a-review.json',
    'mobile/content/reviews/2023-stage2-session2-a-review.json',
    'mobile/content/reviews/2024-stage1-a-review.json',
    'mobile/content/reviews/2024-stage2-session1-a-review.json',
    'mobile/content/reviews/2024-stage2-session2-a-review.json',
    'mobile/content/reviews/2025-stage1-a-review.json',
    'mobile/content/reviews/2025-stage2-session1-a-review.json',
    'mobile/content/reviews/2025-stage2-session2-a-review.json',
]

def paper_size(review):
    if review['stage'] == 1:
        return 80
    if review['stage'] == 2 and review.get('session') in (1, 2):
        return 80 if review['session'] == 1 else 40
    raise ValueError('Unsupported historical stage/session')

def answer_choices(value):
    """Keep officially accepted alternatives, including all-answer decisions."""
    choices = [value] if type(value) is int else value
    if (not isinstance(choices, list) or not choices or
        any(type(a) is not int or not 1 <= a <= 5 for a in choices) or
        choices != sorted(set(choices))):
        raise ValueError('Invalid historical official answer alternatives')
    return choices

def validate(review, key):
    size = paper_size(review)
    if (review['examId'] != key['examId'] or review['booklet'] != key['booklet'] or
        not review['booklet'] or key.get('visualSelfChecked') is not True or
        review['officialAnswerSha256'] != key['sourceSha256'] or
        review['officialAnswerFile'] != key['sourceFile'] or len(key['answers']) != size or
        review['answerPage'] != key['answerPage']):
        raise ValueError('Historical exam/booklet/final key mismatch')
    for answer in key['answers']:
        answer_choices(answer)
    seen = set()
    for row in review['questions']:
        n = row['number']
        if (type(n) is not int or not 1 <= n <= size or n in seen or
            answer_choices(row['answer']) != answer_choices(key['answers'][n-1])):
            raise ValueError('Historical original number or final answer mismatch')
        seen.add(n)
        if not all(row.get(k) is True for k in ['publishReady','transcriptionSelfChecked','choiceAnalysisSelfChecked','explanationSelfChecked']):
            raise ValueError('Historical review incomplete')
        if (any(len(row[k]) != 5 or not all(isinstance(v,str) and v.strip() for v in row[k]) for k in ['options','choiceNotes']) or
            not row['prompt'].strip() or not row['explanation'].strip() or row.get('pendingReason')):
            raise ValueError('Incomplete historical original or explanation')
        if (review['stage'] == 2 or n > 40) and (not row.get('legalEvidence') or not row.get('references')):
            raise ValueError('Historical civil explanation needs preserved legal evidence')
        for evidence in row['legalEvidence']:
            field = 'decisionDate' if evidence.get('sourceType') == 'court-decision' else 'observedEffectiveDate'
            try:
                observed = date.fromisoformat(evidence[field])
                exam_date = date.fromisoformat(review['examDate'])
            except (KeyError, TypeError, ValueError) as error:
                raise ValueError('Invalid historical legal evidence date') from error
            if evidence.get('asOf') != review['examDate'] or observed > exam_date:
                raise ValueError('Historical explanation needs evidence available by the exam date')
    if set(review['pendingOriginalNumbers']) != set(range(1,size+1)) - seen:
        raise ValueError('Historical pending coverage mismatch')
    if review['fullPaperReviewed'] is not (len(seen) == size):
        raise ValueError('Historical full-paper claim mismatch')

def paper_rows(review):
    key = common.read(review['keyFile'])
    validate(review, key)
    source = common.preserved(review['sourceFile'],review['sourceSha256'],'data/originals/qnet/')
    common.preserved(key['sourceFile'],key['sourceSha256'],'data/originals/qnet/')
    doc = fitz.open(source)
    rows = []
    numbers = {r['number'] for r in review['questions']}
    stage = review['stage']
    session = review.get('session', 1)
    suffix = '' if stage == 1 else f'-session{session}'
    prefix = f'realtor-{review["round"]}-stage{stage}{suffix}-{review["booklet"]}-'
    for row in review['questions']:
        n = row['number']
        regions = common.source_regions(doc,row)
        if any(r['page'] not in review['visuallyInspectedPages'] for r in regions):
            raise ValueError('Uninspected historical original page')
        for evidence in row['legalEvidence']:
            common.preserved(evidence['rawFile'],evidence['sha256'],'data/staging/law-review/')
            if evidence.get('selectionFile'):
                common.preserved(evidence['selectionFile'],evidence['selectionSha256'],'data/staging/law-review/')
        start = 1 if n <= 40 else 41
        subject = ('realtor-realty' if n <= 40 else 'realtor-civil') if stage == 1 else ('realtor-disclosure-tax' if session == 2 else 'realtor-broker' if n <= 40 else 'realtor-public-law')
        choices = answer_choices(row['answer'])
        q = dict(id=prefix+f'{n:02}',programId='realtor',profileId=f'realtor-stage{stage}',
            subjectId=subject,unit=row['unit'],
            kind='official',publishReady=True,year=review['year'],round=review['round'],
            number=n,subjectNumber=n if n<=40 else n-40,booklet=review['booklet'],
            examType=f'realtor-stage{stage}',examName=f'제{review["round"]}회 공인중개사 {stage}차'+('' if stage == 1 else f' {session}교시'),
            examId=review['examId'],examDate=review['examDate'],prompt=row['prompt'],
            options=row['options'],answer=choices[0]-1,explanation=row['explanation'],
            choiceNotes=row['choiceNotes'],references=row['references'],
            source='한국산업인력공단 Q-Net',sourceUrl=review['sourceUrl'],
            answerSourceUrl=review['answerSourceUrl'],answerPublished=review['answerPublished'],
            sourceSha256=review['sourceSha256'],answerSha256=review['officialAnswerSha256'],
            answerPage=review['answerPage'],page=row['page'],sourceRegions=regions,
            license='공공누리 제1유형 · 한국산업인력공단 출처표시',media=[],
            verification=dict(officialAnswersVerified=True,transcriptionSelfChecked=True,
                choiceAnalysisSelfChecked=True,expertReviewed=False,currentStandardReviewed=False,
                explanationStatus='self-authored-draft',checkedAt=row.get('checkedAt',review['checkedAt']),
                paperReviewStatus='complete-self-reviewed' if review['fullPaperReviewed'] else 'partial-review-pending',
                subjectReviewStatus='complete-self-reviewed' if set(range(start,start+40))<=numbers else 'partial-review-pending'))
        if len(choices) > 1:
            q['acceptedAnswers'] = [a-1 for a in choices]
        content = common.text_content(row)
        if content is not None:
            q['content'] = content
        rows.append(q)
    print(f'Historical app: {review["examId"]}; {len(rows)}/{paper_size(review)} published; original/key/evidence SHA checked; no web writes')
    return prefix, rows

def build(check=False):
    papers = [paper_rows(common.read(path)) for path in REVIEW_FILES]
    rows = [q for _, questions in papers for q in questions]
    target = ROOT/'mobile/content/questions.json'
    old = common.read('mobile/content/questions.json')
    prefixes = tuple(prefix for prefix, _ in papers)
    if {q['id'] for q in old['questions'] if q['id'].startswith(prefixes)} - {q['id'] for q in rows}:
        raise ValueError('Historical app question removal prohibited')
    replacements = {q['id']: q for q in rows}
    old['questions'] = [replacements.pop(q['id'], q) for q in old['questions']]
    old['questions'].extend(replacements.values())
    value = json.dumps(old,ensure_ascii=False,indent=2)+'\n'
    if check:
        if target.read_text(encoding='utf8') != value:
            raise ValueError('Historical app originals need regeneration')
    else:
        target.write_text(value,encoding='utf8')

if __name__ == '__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check',action='store_true')
    build(parser.parse_args().check)
