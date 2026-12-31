"""Verify and append reviewed first-stage examination papers for Flutter."""
import argparse
import io
import hashlib
import json
import re
import runpy
import struct
import zipfile
import zlib
import xml.etree.ElementTree as ET

import fitz
import olefile
from mobile_subject_gaps import ROOT, read, verified

seven = runpy.run_path(str(ROOT / 'scripts/prepare-mobile-seven.py'))
civil, NOTICE = seven['civil'], seven['NOTICE']
PAPERS = {
    'regional9': dict(name='지역인재 9급 수습직원', grade='9급', track='지역인재 수습직원',
                      date='2026-08-29', final='2026-09-06', booklet='가',
                      problem=6017, decision=6018, portal='15127682', count=20,
                      archive='c4541fa6b5059eb7d67ead49e6d8776154fa9c331f0db61f3c4bef90958b673f',
                      public='c4541fa6b5059eb7d67ead49e6d8776154fa9c331f0db61f3c4bef90958b673f',
                      key='ed0e0adbbda79bf0ddabfe603d7bd60ad517e1fbeb04519ced88e8108dd203fc',
                      subjects={'korean': '국어', 'english': '영어', 'history': '한국사'}),
    'psat5': dict(name='국가직 5급 1차', grade='국가직 5급', track='1차 PSAT·헌법',
                  date='2026-03-07', final='2026-03-16', booklet='나',
                  problem=5980, decision=5982, portal='15060909', count=40,
                  archive='d442988cfe528f2d16fb100c6b7d0d68f9fdf2d88704d5dd118c72b47cf449ea',
                  public='5e1ca892615b441abfbce15ca3dd6ffbadb7781d1750fdfa13982ed85c827d91',
                  key='d83a6c84786decb9dc1ffd7aa17e82df7e51259d4431070994dce98388921da5',
                  subjects={'constitution': '헌법', 'verbal': '언어논리',
                            'datainterpretation': '자료해석', 'judgment': '상황판단'}),
    'psat7': dict(name='국가직 7급 1차', grade='국가직 7급', track='1차 PSAT',
                  date='2026-07-18', final='2026-07-27', booklet='사',
                  problem=6015, decision=6016, portal='15060913', count=25,
                  archive='26d7e67b3d6cac4c82f7638bccbdda680646a05430a76a91b38267e1e7dce0e3',
                  public='f70cec5bcd3324cee1b0d704b577c09ad195a359afbeea3f6ee07816fb0da292',
                  key='76f4fc96dd26ca413ed2f180c0fa019ca01eb8fdb96f3d3dd3a6c723b531ba98',
                  subjects={'verbal': '언어논리', 'judgment': '상황판단', 'datainterpretation': '자료해석'}),
}


def paper_spec(exam, subject):
    spec = PAPERS[exam]
    if exam == 'regional9':
        return dict(spec, choices=4, profile='regional9-choice')
    if exam == 'psat5' and subject == 'constitution':
        return dict(spec, count=25, choices=4, profile='psat5-constitution')
    return dict(spec, choices=5, profile=exam+'-choice')


def evidence(r, part):
    return verified(r[part+'File'], r[part+'Sha256'])


def hwp_text(data):
    """Paragraph text of an unprotected HWP 5 file, without its control data."""
    out = []
    with olefile.OleFileIO(io.BytesIO(data)) as ole:
        flags = struct.unpack_from('<I', ole.openstream('FileHeader').read(), 36)[0]
        if flags & 6:
            raise ValueError('보호된 HWP 확인 필요')
        for stream in sorted(s for s in ole.listdir() if s[0] == 'BodyText'):
            raw = ole.openstream(stream).read()
            raw = zlib.decompress(raw, -15) if flags & 1 else raw
            pos = 0
            while pos < len(raw):
                head, = struct.unpack_from('<I', raw, pos)
                pos, size = pos + 4, head >> 20
                if size == 4095:
                    size, = struct.unpack_from('<I', raw, pos)
                    pos += 4
                if head & 1023 == 67:
                    units = struct.unpack(f'<{size//2}H', raw[pos:pos+size])
                    i = 0
                    while i < len(units):
                        if units[i] < 32 and units[i] not in (0, 10, 13, 24, 25, 26, 27, 28, 29, 30, 31):
                            i += 8  # inline and extended controls occupy eight units
                        else:
                            out.append(struct.pack('<H', units[i]).decode('utf-16le', 'ignore'))
                            i += 1
                pos += size
    return ''.join(out)


def verify_parallel_text(path, pdf, subject, *, suffix=None):
    # The portal supplies HWPX. Pin the official PDF separately and match each
    # page against the corresponding HWPX, ignoring layout and typeset symbols.
    with zipfile.ZipFile(path) as archive:
        def matches(item):
            name = item.encode('cp437').decode('cp949')
            return name.endswith(suffix) if suffix else name.startswith(subject)

        item, = [i for i in archive.namelist() if i.endswith(('.hwpx', '.hwp')) and matches(i)]
        if item.endswith('.hwp'):
            text = letters(hwp_text(archive.read(item)))
        else:
            with zipfile.ZipFile(io.BytesIO(archive.read(item))) as z:
                text = letters(''.join(''.join(el.itertext()) for k in z.namelist()
                                       if re.fullmatch(r'Contents/section\d+.xml', k)
                                       for el in ET.fromstring(z.read(k)).iter() if el.tag.endswith('}t')))
    same_text(text, pdf)


def letters(text):
    return re.sub('[^가-힣a-zA-Z0-9]', '', text)


def same_text(text, pdf):
    with fitz.open(pdf) as doc:
        for p in doc:
            content = letters(p.get_text())
            chunks = [content[i:i+9] for i in range(0, len(content)-8, 9)]
            if not chunks or sum(t in text for t in chunks) < len(chunks)*0.90:
                raise ValueError('공공데이터 HWPX와 PDF 본문 불일치')


def final_answers(path, spec, subject):
    if spec['problem'] == 6017:
        with fitz.open(path) as doc:
            heading = doc[0].get_text().replace('\x01', '').split('2026년도 우수인재')[0]
        cells = heading.split()
        if '지역인재 9급' not in heading or cells.count('㉮') != 3:
            raise ValueError('지역인재 정답표 책형 불일치')
        start = cells.index(spec['subjects'][subject])
        answers = list(map(int, cells[start+2:start+22]))
        if cells[start+1] != '㉮' or len(answers) != 20 or not all(1 <= v <= 4 for v in answers):
            raise ValueError('지역인재 정답표 행 불일치')
        return 1, answers
    page = list(spec['subjects']).index(subject) + 1
    with fitz.open(path) as doc:
        text = doc[page-1].get_text()
    if spec['subjects'][subject] not in text or spec['booklet']+' 책형' not in text.replace('㉯', '나'):
        raise ValueError('최종정답 과목 또는 책형 불일치')
    cells = text.split('정답\n')[-1].split()
    if len(cells) != 2 * spec["count"]:
        raise ValueError("정답표 셀 개수 불일치")
    pairs = sorted(zip(map(int, cells[::2]), map(int, cells[1::2])))
    if [n for n, _ in pairs] != list(range(1, spec['count']+1)):
        raise ValueError('최종정답 번호 불일치')
    return page, [v for _, v in pairs]


def validate_2026_sources(r):
    exam, subject = r['examType'], r['subjectId']
    spec = paper_spec(exam, subject)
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
        if part == 'archive' and exam == 'psat5':
            verify_parallel_text(evidence(r, part), evidence(r, 'source'), title)
            continue
        with zipfile.ZipFile(evidence(r, part)) as z:
            if not any(z.read(i) == raw for i in z.namelist() if i.lower().endswith('.pdf')):
                raise ValueError('공식 묶음에 없는 시험지')
    if (r['answerPage'], r['answers']) != final_answers(evidence(r, 'answer'), spec, subject):
        raise ValueError('정답표 대조 실패')


def validate_regional_sources(r, spec):
    from mobile_nine_audit import regional_rows

    year, title = r['year'], spec['subjects'][r['subjectId']]
    meta, = [m for m in read('mobile/content/reviews/regional9-2022-2025.json') if m['year'] == year]
    if meta.get('termsNote') != '이용허락범위 제한 없음':
        raise ValueError('지역인재 이용 조건 확인 필요')
    expected = dict(subjectName=title, examId=f'regional9-{year}', examDate=meta['examDate'],
                    answerPublished=meta['answerPublished'], booklet=meta['booklet'],
                    sourceUrl=NOTICE+str(meta['problemPost']), answerSourceUrl=NOTICE+str(meta['finalPost']),
                    catalogUrl=meta['catalogUrl'], termsNote=meta['termsNote'], format='pdf',
                    archiveSha256=meta['archiveSha256' if year == 2022 else 'catalogSha256'], publicSha256=meta['archiveSha256'],
                    answerSha256=meta['answerSha256'], sourceSha256=meta['papers'][title],
                    expertReviewed=False, currentStandardReviewed=False)
    for key, value in expected.items():
        if r[key] != value:
            raise ValueError('지역인재 출처 불일치 '+key)
    for part in ('public', 'answer'):
        evidence(r, part)
    if year == 2022:
        # The ministry's bundle holds the original HWP next to the noticed PDF.
        same_text(letters(hwp_text(evidence(r, 'hwp').read_bytes())), evidence(r, 'source'))
    else:
        verify_parallel_text(evidence(r, 'archive'), evidence(r, 'source'), title,
                             suffix=('-' if year == 2025 else ' ') + f"{title}-{r['booklet']}." + ('hwp' if year == 2023 else 'hwpx'))
    # Reopen the pinned notice ZIP and key, including the actual PDF heading.
    sheet, = [row for row in regional_rows(year) if row[0] == title]
    if (r['booklet'], r['answerPage'], r['answers']) != (sheet[1], sheet[2], [a for a, in sheet[3]]):
        raise ValueError('지역인재 정답표 대조 실패')


def validate(r):
    spec = paper_spec(r['examType'], r['subjectId'])
    if r['examType'] == 'regional9' and r['year'] in (2022, 2023, 2024, 2025):
        validate_regional_sources(r, spec)
    else:
        validate_2026_sources(r)
    pending = {q['number'] for q in r['pending']}
    included = [n for n in range(1, spec['count']+1) if n not in pending]
    if (len(pending)+len(included) != spec['count'] or len(pending) != len(r['pending'])
            or any(not p['reason'] or p['officialAnswer'] != r['answers'][p['number']-1] for p in r['pending'])
            or any([q['number'] for q in r[k]] != included for k in ('solutions', 'regions'))):
        raise ValueError('수록·보류 번호 불일치')
    for q in r['solutions']:
        for e in q.get('evidence', []):
            verified(e['rawFile'], e['sha256'])
            if e['asOf'] != r['examDate'] or e['date'] > r['examDate'] or not e['label'] or not e['url'].startswith('https://www.law.go.kr/'):
                raise ValueError('시험일 법령·판례 근거 불일치')
        opts, notes = q['options'], q['choiceNotes']
        if (len(opts) != spec['choices'] or len(notes) != len(opts) or len(set(notes)) != len(opts)
                or not 1 <= r['answers'][q['number']-1] <= len(opts)
                or not all(v.strip() for v in [q['unit'], q['summary'], q['prompt'], *notes, *opts])):
            raise ValueError('선지별 풀이 검토 필요')
    return pending


def build(r):
    pending = validate(r)
    images, assets = civil.render_regions(r, r['regions'], 'sourceFile', 'sourceSha256')
    spec = paper_spec(r['examType'], r['subjectId'])
    rows = []
    for s in r['solutions']:
        n = s['number']
        alt = f"{r['year']}년 {spec['name']} {r['subjectName']} {n}번 지문과 선지 원본"
        media = [dict(path=images[n], alt=alt, target='prompt', optionIndex=None, afterParagraph=0)]
        blocks = [[dict(type='image', path=images[n], alt=alt)]]
        options = s['options']
        row = civil.make_record(r, spec['name'], n, dict(s, formula=''), s['prompt'], options, blocks,
                                [[[dict(type='text', text=o)]] for o in options], media, pending)
        row.pop('solution')
        row.update(examName=spec['name'], examId=r['examId'], answerPage=r['answerPage'],
                   profileId=spec['profile'], programId='civil-service',
                   text=s['prompt']+'\n'+'\n'.join(a+b for a, b in zip('①②③④⑤', options)),
                   references=[dict(label='공공데이터포털 '+r['termsNote'], url=r['catalogUrl'])] +
                   [dict(label=e['label'], url=e['url']) for e in s.get('evidence', [])])
        row['original']['includesChoices'] = True
        row['verification'].update(sourceFormat='pdf', publishedQuestionCount=len(r['solutions']),
                                   originalQuestionCount=len(r['answers']), equations='preserved-in-original-pdf-crop',
                                   answerBasis='official-final-pdf')
        if 'answerAttachment' in r:
            row['verification']['answerAttachment'] = r['answerAttachment']
        rows.append(row)
    return rows, assets


def append(items, key, item):
    matches = [v for v in items if v[key] == item[key]]
    if not matches:
        items.append(item)
    elif matches != [item]:
        raise ValueError('기존 항목 변경 감지 '+item[key])


def main(exam, subject, check):
    spec = paper_spec(exam, subject)
    r = read(f'mobile/content/reviews/{exam}-2026-{subject}.json')
    if (exam, subject) != (r['examType'], r['subjectId']):
        raise ValueError('과목 파일 불일치')
    rows, assets = build(r)
    catalog = read('mobile/content/catalog.json')
    c = catalog['curriculum']
    profile = dict(programId='civil-service', optionCount=spec['choices'], questionsPerSubject=spec['count'],
                   subjectCounts=[len(spec['subjects'])], scoreMode='normalized', maxPoints=100)
    if catalog['examRules']['profiles'].setdefault(spec['profile'], profile) != profile:
        raise ValueError('채점 규칙 변경 감지')
    for key, label in spec['subjects'].items():
        if key == 'constitution' or exam == 'regional9':
            continue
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
