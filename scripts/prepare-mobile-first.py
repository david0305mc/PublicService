"""Verify and append reviewed 2026 first-stage examination papers for Flutter."""
import argparse
import hashlib
import json
import re
import runpy
import zipfile

import fitz
from mobile_subject_gaps import ROOT, read, verified

seven = runpy.run_path(str(ROOT / 'scripts/prepare-mobile-seven.py'))
civil, NOTICE = seven['civil'], seven['NOTICE']
PAPERS = {
    'psat7': dict(name='국가직 7급 1차', grade='국가직 7급', track='1차 PSAT',
                  date='2026-07-18', final='2026-07-27', booklet='사',
                  problem=6015, decision=6016, portal='15060913', count=25,
                  archive='26d7e67b3d6cac4c82f7638bccbdda680646a05430a76a91b38267e1e7dce0e3',
                  public='f70cec5bcd3324cee1b0d704b577c09ad195a359afbeea3f6ee07816fb0da292',
                  key='76f4fc96dd26ca413ed2f180c0fa019ca01eb8fdb96f3d3dd3a6c723b531ba98',
                  subjects={'verbal': '언어논리', 'judgment': '상황판단', 'datainterpretation': '자료해석'}),
}


def evidence(r, part):
    return verified(r[part+'File'], r[part+'Sha256'])


def final_answers(path, spec, subject):
    page = list(spec['subjects']).index(subject) + 1
    with fitz.open(path) as doc:
        text = doc[page-1].get_text()
    if spec['subjects'][subject] not in text or spec['booklet']+' 책형' not in text:
        raise ValueError('최종정답 과목 또는 책형 불일치')
    cells = text.split('정답\n')[-1].split()
    if len(cells) != 2 * spec["count"]:
        raise ValueError("정답표 셀 개수 불일치")
    pairs = sorted(zip(map(int, cells[::2]), map(int, cells[1::2])))
    if [n for n, _ in pairs] != list(range(1, spec['count']+1)):
        raise ValueError('최종정답 번호 불일치')
    return page, [v for _, v in pairs]


def validate(r):
    exam, subject = r['examType'], r['subjectId']
    spec = PAPERS[exam]
    title = spec['subjects'][subject]
    for key, val in dict(year=2026, examDate=spec['date'], subjectName=title,
                         examId=exam+'-2026', booklet=spec['booklet'], answerPublished=spec['final'],
                         sourceUrl=NOTICE+str(spec['problem']), answerSourceUrl=NOTICE+str(spec['decision']),
                         catalogUrl='https://www.data.go.kr/data/'+spec['portal']+'/fileData.do',
                         termsNote='이용허락범위 제한 없음', archiveSha256=spec['archive'],
                         publicSha256=spec['public'], answerSha256=spec['key'], format='pdf',
                         expertReviewed=False, currentStandardReviewed=False).items():
        if r[key] != val:
            raise ValueError('시험 출처 불일치 '+key)
    for notice, files, part, date, ext in [('problem', 'papers', 'public', spec['date'], 'zip'),
                                            ('decision', 'attachments', 'answer', spec['final'], 'pdf')]:
        html = evidence(r, notice).read_text()
        file, = [v for v in json.loads(evidence(r, files).read_text()) if v['atchFileSz'] == evidence(r, part).stat().st_size and v['strgFileNm'].lower().endswith('.'+ext)]
        if (date not in html or file['atchFileId'] not in html or file['regYmd'] != date.replace('-', '')
                or file['atchFileSz'] != evidence(r, part).stat().st_size
                or (part == 'answer' and ('최종정답' not in file['strgFileNm']
                                           or file['atchFileSn'] != r['answerAttachment']))):
            raise ValueError('공식 공고와 첨부 불일치')
    raw = evidence(r, 'source').read_bytes()
    for part in ['archive', 'public']:
        with zipfile.ZipFile(evidence(r, part)) as z:
            if not any(z.read(i) == raw for i in z.namelist() if i.lower().endswith('.pdf')):
                raise ValueError('공식 묶음에 없는 시험지')
    if (r['answerPage'], r['answers']) != final_answers(evidence(r, 'answer'), spec, subject):
        raise ValueError('정답표 대조 실패')
    pending = {q['number'] for q in r['pending']}
    included = [n for n in range(1, spec['count']+1) if n not in pending]
    if (len(pending)+len(included) != spec['count'] or len(pending) != len(r['pending'])
            or any(not p['reason'] or p['officialAnswer'] != r['answers'][p['number']-1] for p in r['pending'])
            or any([q['number'] for q in r[k]] != included for k in ('solutions', 'regions'))):
        raise ValueError('수록·보류 번호 불일치')
    for q in r['solutions']:
        opts, notes = q['options'], q['choiceNotes']
        if (len(opts) != 5 or len(notes) != 5 or len(set(notes)) != 5 or not 1 <= r['answers'][q['number']-1] <= 5
                or not all(v.strip() for v in [q['unit'], q['summary'], q['prompt'], *notes, *opts])):
            raise ValueError('선지별 풀이 검토 필요')
    return pending


def build(r):
    pending = validate(r)
    images, assets = civil.render_regions(r, r['regions'], 'sourceFile', 'sourceSha256')
    spec = PAPERS[r['examType']]
    rows = []
    for s in r['solutions']:
        n = s['number']
        alt = f"2026년 {spec['name']} {r['subjectName']} {n}번 지문과 선지 원본"
        media = [dict(path=images[n], alt=alt, target='prompt', optionIndex=None, afterParagraph=0)]
        blocks = [[dict(type='image', path=images[n], alt=alt)]]
        options = s['options']
        row = civil.make_record(r, spec['name'], n, dict(s, formula=''), s['prompt'], options, blocks,
                                [[[dict(type='text', text=o)]] for o in options], media, pending)
        row.pop('solution')
        row.update(examName=spec['name'], examId=r['examId'], answerPage=r['answerPage'],
                   profileId=r['examType']+'-choice', programId='civil-service',
                   text=s['prompt']+'\n'+'\n'.join(a+b for a, b in zip('①②③④⑤', options)),
                   references=[dict(label='공공데이터포털 '+r['termsNote'], url=r['catalogUrl'])])
        row['original']['includesChoices'] = True
        row['verification'].update(sourceFormat='pdf', publishedQuestionCount=len(r['solutions']),
                                   originalQuestionCount=len(r['answers']), equations='preserved-in-original-pdf-crop',
                                   answerBasis='official-final-pdf', answerAttachment=r['answerAttachment'])
        rows.append(row)
    return rows, assets


def append(items, key, item):
    matches = [v for v in items if v[key] == item[key]]
    if not matches:
        items.append(item)
    elif matches != [item]:
        raise ValueError('기존 항목 변경 감지 '+item[key])


def main(exam, subject, check):
    spec = PAPERS[exam]
    r = read(f'mobile/content/reviews/{exam}-2026-{subject}.json')
    if (exam, subject) != (r['examType'], r['subjectId']):
        raise ValueError('과목 파일 불일치')
    rows, assets = build(r)
    catalog = read('mobile/content/catalog.json')
    c = catalog['curriculum']
    profile = dict(programId='civil-service', optionCount=5, questionsPerSubject=spec['count'],
                   subjectCounts=[len(spec['subjects'])], scoreMode='normalized', maxPoints=100)
    if catalog['examRules']['profiles'].setdefault(exam+'-choice', profile) != profile:
        raise ValueError('채점 규칙 변경 감지')
    for key, label in spec['subjects'].items():
        append(c['subjects'], 'id', dict(id=key, name=label, short=label[:2], icon='book',
                                        description='공직적격성평가', tint='#eaf5ef', color='#187767'))
    append(c['tracks'], 'id', dict(id=exam, grade=spec['grade'], name=spec['track'],
                                   source=exam, subjectIds=list(spec['subjects'])))
    for q in rows:
        if not any(u['subjectId'] == subject and u['label'] == q['unit'] for u in c['units']):
            digest = hashlib.sha256((subject+'-'+q['unit']).encode()).hexdigest()[:12]
            c['units'].append(dict(id='unit-'+digest, subjectId=subject, label=q['unit'], sourceLabels=[q['unit']]))
    outputs = {'catalog': catalog}
    for name, field, key, additions in [('questions', 'questions', 'id', rows), ('assets', 'images', 'path', assets)]:
        doc = read('mobile/content/'+name+'.json')
        for item in additions:
            append(doc[field], key, item)
        outputs[name] = doc
    for name, doc in outputs.items():
        path = ROOT/f'mobile/content/{name}.json'
        if doc != read(path):
            if check:
                raise ValueError('재생성 필요 '+name)
            path.write_text(json.dumps(doc, ensure_ascii=False, indent=2)+'\n')
    print(exam, subject, len(rows), '문항', len(assets), '이미지 대조 완료')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('exam', choices=PAPERS)
    parser.add_argument('subject')
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    main(args.exam, args.subject, args.check)
