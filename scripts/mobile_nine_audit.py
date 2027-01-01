"""Compare 2020–26 grade-nine papers with the Flutter index, in two reports."""
import argparse
import hashlib
import re
import zipfile
from collections import defaultdict

import fitz

from mobile_subject_gaps import ROOT, candidate_keys, normalize, original, read, verified

REPORT = ROOT / 'mobile/content/reviews/nine-2022-2026.md'
EARLIER = ROOT / 'mobile/content/reviews/nine-2020-2021.md'
YEARS = range(2026, 2021, -1)
EARLIER_YEARS = range(2021, 2019, -1)
BOOKS = {'national': '가나가나가나가', 'local': 'DBCBAAB'}
LABELS = {'national': '국가직', 'local': '지방직', 'regional9': '지역인재'}
COMMON = {'국어': 'korean', '영어': 'english', '한국사': 'history'}
# Checked against the printed cells. Empty tuple denotes no valid choice.
SPECIAL = {
    ('national', 2023, '기계설계'): (9, (3, 4)),
    ('national', 2023, '컴퓨터일반'): (17, (1, 2)),
    ('national', 2023, '한국사'): (8, (1, 2)),
    ('national', 2022, '전기이론'): (8, ()),
    ('local', 2022, '정보보호론'): (19, (1, 2)),
    ('national', 2021, '건축구조'): (20, (1, 4)),
    ('local', 2021, '국어'): (3, ()),
}
# Optional high-school subjects of these years are not subjects of the app.
SCHOOL = ('과학', '사회', '수학')


def canonical(name):
    if name.startswith('회계학('):
        return '회계학'
    return {'행정학개론(지방행정포함)': '행정학개론', '지역사회간호학': '지역사회간호'}.get(name, name)


def key_rows(exam, year, education=False):
    book = BOOKS[exam][2026-year]
    filename = f'{exam}-{year}-answers.pdf'
    if education:
        filename = f'local-{year}-education-answers.pdf'
    digest = read('data/exam-hashes.json')[filename]
    file = verified('public/exams/'+filename, digest)
    first_accounting = None
    for label, page, digits in candidate_keys(file, book):
        special = SPECIAL.get((exam, year, label))
        if digits and not special:
            answers = [(int(v),) for v in digits]
        elif not digits and special:
            with fitz.open(file) as doc:
                words = doc[page-1].get_text('words')
            title, = [w for w in words if normalize(w[4]) == label]
            row = [w for w in words if abs(w[1]-title[1]) < 8 and w[0] > 210]
            x0, x1 = min(w[0] for w in row), max(w[0] for w in row)
            cells = [[] for _ in range(20)]
            for word in row:
                cells[round((word[0]-x0)*19/(x1-x0))].append(word[4])
            answers = []
            for cell in cells:
                value = ''.join(cell)
                if value != '정답없음' and not re.fullmatch('[1-4](,[1-4])?', value):
                    raise ValueError((label, cell))
                answers.append(tuple(map(int, re.findall('[1-4]', value))))
            if [(i, a) for i, a in enumerate(answers, 1) if len(a) != 1] != [special]:
                raise ValueError((label, answers))
        else:
            raise ValueError((exam, year, label, '정답 특이 행 확인 필요'))
        if (exam, year) == ('local', 2023) and canonical(label) == '회계학':
            if first_accounting is not None:
                if answers != first_accounting:
                    raise ValueError('2023 지방 회계학 두 표제의 정답 차이')
                continue
            first_accounting = answers
        yield canonical(label), book, page, answers


def regional_round(year):
    meta, = [r for name in ('2022-2025', '2020-2021')
             for r in read(f'mobile/content/reviews/regional9-{name}.json') if r['year'] == year]
    return meta


def regional_rows(year):
    if year == 2026:
        rows = [read(f'mobile/content/reviews/regional9-2026-{s}.json') for s in COMMON.values()]
        meta = rows[0]
        papers = {r['subjectName']: r['sourceSha256'] for r in rows}
        source = verified(meta['archiveFile'], meta['archiveSha256'])
        final = verified(meta['answerFile'], meta['answerSha256'])
    else:
        meta = regional_round(year)
        papers = meta['papers']
        source, final = [verified(f'data/originals/notices/{h}.{ext}', h)
                         for h, ext in [(meta['archiveSha256'], 'zip'), (meta['answerSha256'], 'pdf')]]
        if 'catalogSha256' in meta:
            verified(f'data/originals/downloads/regional9-{year}-data-portal.zip', meta['catalogSha256'])
    with fitz.open(final) as doc:
        section = doc[0].get_text().replace('\x01', '').split(f'{year}년도 우수인재')[0]
    book = meta['booklet']
    mark = {'가': '㉮', '나': '㉯'}[book]
    if not re.search(f'{year}년도 ?(?:국가직 ?)?지역인재 ?9급', section) or section.split().count(mark) != 3:
        raise ValueError((year, '지역인재 정답표 표제·책형'))
    with zipfile.ZipFile(source) as archive:
        members = {hashlib.sha256(archive.read(m)).hexdigest(): m for m in archive.namelist()
                   if m.lower().endswith('.pdf')}
        for name in COMMON:
            data = archive.read(members[papers[name]])
            with fitz.open(stream=data, filetype='pdf') as pdf:
                header = normalize(pdf[0].get_text()[:95])
            if str(year)+'년도지역인재9급' not in header or name not in header:
                raise ValueError((year, name, header))
            cells = section.split()
            i = cells.index(name)
            values = cells[i+2:i+22]
            if cells[i+1] != mark or len(values) != 20 or not all(v in ('1','2','3','4') for v in values):
                raise ValueError((year, name, values))
            yield name, book, 1, [(int(v),) for v in values]


def compare(paper, book, answers):
    if not paper:
        return set()
    if paper['booklet'] != book or len(answers) != 20:
        raise ValueError((paper['examId'], book))
    seen = set()
    for q in paper['questions']:
        n = q['number']
        if n in seen or not 1 <= n <= 20:
            raise ValueError(('원본 번호', q['id']))
        seen.add(n)
        given = () if q.get('voided') else tuple(sorted(i+1 for i in q.get('acceptedAnswers', [q['answer']])))
        if given != answers[n-1] or (given and q['answer']+1 not in given):
            raise ValueError(('정답', q['id'], given, answers[n-1]))
    return seen


def inventory(years=YEARS):
    catalog = read('mobile/content/catalog.json')['curriculum']
    ids = {normalize(s['name']): s['id'] for s in catalog['subjects']}
    sources = defaultdict(list)
    for row in read('data/expansion/sources.json')['entries']:
        if row['year'] in years and row['examType'] in BOOKS:
            verified(row['path'], row['sha256'])
            pair = original(row)
            # The 2020 local bundle also holds booklet D of the same papers.
            if pair and canonical(pair[0]) not in SCHOOL and (row['examType'], row['year'], pair[1]) != ('local', 2020, 'D'):
                sources[row['examType'], row['year'], canonical(pair[0]), pair[1]].append(row)
    for year in years:
        if year <= 2022:
            extra = f'local-{year}-education.pdf'
            verified('public/exams/'+extra, read('data/exam-hashes.json')[extra])
            sources['local', year, '교육학개론', BOOKS['local'][2026-year]].append({'path': 'public/exams/'+extra})
    index = read('mobile/assets/bank/index.json')
    bank = {}
    for p in index['papers']:
        if p.get('kind') != 'official' or p.get('year') not in years:
            continue
        if not re.fullmatch(r'(?:national-9|local-9|regional9)-\d{4}', p.get('examId', '')):
            continue
        k = (p['examType'], p['year'], p['subjectId'])
        if k in bank:
            raise ValueError(('중복', k))
        bank[k] = p
    result = {}
    for year in years:
        for exam in LABELS:
            rows = regional_rows(year) if exam == 'regional9' else key_rows(exam, year)
            if exam == 'local' and year <= 2022:
                rows = list(rows)
                regular = {name: key for name, _, _, key in rows}
                for item in key_rows(exam, year, education=True):
                    if item[0] == '교육학개론':
                        rows.append(item)
                    elif regular[item[0]] != item[3]:
                        raise ValueError(('교육청 병행 시험 정답 불일치', item[0]))
            for name, book, page, answers in rows:
                if name in SCHOOL:
                    continue
                subject = ids[name]
                if exam in BOOKS:
                    matched = sources.pop((exam, year, name, book))
                    if (exam, year, name) == ('local', 2023, '회계학'):
                        texts = []
                        for row in matched:
                            if row['path'].endswith('.pdf'):
                                with fitz.open(ROOT / row['path']) as doc:
                                    texts.append([normalize(p.get_text()).replace(
                                        '(회계원리,원가회계및정부회계포함)', '') for p in doc])
                        if len(texts) != 2 or texts[0] != texts[1]:
                            raise ValueError('지방직 회계학 표제 외 차이')
                    if subject in ('nursing', 'communitynursing'):
                        continue
                k = (exam, year, subject)
                if k in result:
                    raise ValueError(('정답표 중복', k))
                present = compare(bank.pop(k, None), book, answers)
                result[k] = (name, book, page, answers, present)
    if sources or bank:
        raise ValueError(('미대응', list(sources), list(bank)))
    return result, catalog['tracks']


def intro(years):
    if years == YEARS:
        return ['# 9급 5개년 문제지·최종정답 대조', '',
             '국가직·지방직 정기시험과 지역인재 9급을 대상으로 한다. 동일 시험의 여러 직렬에서 쓰는 공통과목은 한 번만 센다. '
             '과목별로 문제지 원본 해시와 책형을 확인하고 최종정답표를 앱 번호·허용 정답 집합과 대조했다. '
                '표의 누락은 검토 대상이며 재이용 허가나 전사 검토를 뜻하지 않는다.', '']
    return ['# 9급 2021·2020년 문제지·최종정답 대조', '',
            '국가직·지방직 정기시험과 지역인재 9급을 대상으로 한다. 동일 시험의 여러 직렬에서 쓰는 공통과목은 한 번만 센다. '
            '과목별로 문제지 원본 해시와 책형을 확인하고 최종정답표를 앱 번호·허용 정답 집합과 대조했다.', '']


def notes(years):
    if years == YEARS:
        return NOTES
    return ['- 고교 과목인 사회·과학·수학은 앱 과목이 아니어서 제외했다. 지방직 8급 간호관리·지역사회간호도 제외했다. '
            '지방직 교육학개론은 교육청 별도 정답표를 사용했고, 그 표의 나머지 과목은 지방직 표와 정답이 일치한다.',
            '- 2021년 국가직 건축구조 20번은 ①·④다. 지방직 국어 3번은 정답 없음으로 수록하되 채점하지 않는다.',
            '- [지역인재 원본 원장](regional9-2020-2021.json)은 시행일과 공고 번호를 보존한다. '
            '공고 첨부 파일이 인사혁신처 공개 원본 묶음의 HWP·PDF·정답표와 같은 파일인지 확인했다.',
            '- 정답표의 쪽수는 PDF 기준이다. 직렬은 앱 과정의 과목 연결을 보여 준다.']


NOTES = [
    '- 지방직 8급 간호관리·지역사회간호는 제외했다. 2022년 지방직 교육학개론은 교육청 별도 정답표를 사용했다. '
    '교육청 표의 나머지 18개 과목은 지방직 표와 정답이 일치한다.',
    '- 2023년 지방직 회계학 두 표제는 범위 문구를 제외한 4쪽의 정규화한 본문과 20개 정답이 같아 한 번만 셌다.',
    '- 2023년 국가직 기계설계 9번은 ③·④, 컴퓨터일반 17번과 한국사 8번은 ①·②다. '
    '2022년 지방직 정보보호론 19번은 ①·②다. 국가직 전기이론 8번은 정답 없음으로 수록하되 채점하지 않는다.',
    '- [지방세법 17번](localtax-2026-q17.md)은 공식 답과 해설 보류를 구별한다. '
    '[지역인재 원본 원장](regional9-2022-2025.json)은 시행일과 공고 번호를 보존한다. '
    '2024년 자료명 날짜와 시행일이 달라 정답표의 8월 31일을 적용했다. '
    '2022년 지역인재는 인사혁신처 공개 원본 묶음의 HWP·PDF·정답표와 대조했다.',
    '- 직렬은 앱 과정의 과목 연결을 보여 준다. 연도별 선발 공고와 구별한다. '
    '한국사는 과거 시험지 기준으로 별도 표시한다. 정답표의 쪽수는 PDF 기준이다.',
]


def report(years=YEARS):
    records, tracks = inventory(years)
    lines = [*intro(years),
             '|연도|시행처|책형|과목|전체 번호|앱 수록|미수록|', '|---|---|---|---:|---:|---:|---:|']
    total = sum(len(row[-1]) for row in records.values())
    for year in years:
        for exam, label in LABELS.items():
            group = [v for k, v in records.items() if k[:2] == (exam, year)]
            if not group:
                continue
            book, = {v[1] for v in group}
            have = sum(len(row[-1]) for row in group)
            lines.append(f'|{year}|{label}|{book}|{len(group)}|{20*len(group)}|{have}|{20*len(group)-have}|')
    lines.extend([f'|합계| | |{len(records)}|{20*len(records):,}|{total:,}|{20*len(records)-total:,}|', '',
                  '## 집계 기준과 예외', '',
                  *notes(years), '',
                  '## 과목별 수록 현황', '',
                  '|연도|시행처|앱 직렬|과목|정답표 쪽|수록|미수록 번호|',
                  '|---|---|---|---|---:|---:|---|'])
    for (exam, year, subject), (name, _, page, _, seen) in records.items():
        if exam == 'regional9':
            track = '지역인재 수습직원'
        elif (exam, year, name) == ('local', 2022, '조경학'):
            track = '조경(앱은 국가직만 연결)'
        elif name in COMMON:
            track = '공통'
        else:
            track = '·'.join(t['name'] for t in tracks if t['grade'] == '9급'
                             and subject in t['subjectIds'] and t.get('source', exam) == exam)
            if not track:
                raise ValueError((exam, year, name))
        numbers = sorted(set(range(1, 21)) - seen)
        gap = '1~20' if not seen else ', '.join(map(str, numbers)) or '—'
        lines.append(f'|{year}|{LABELS[exam]}|{track}|{name}|{page}|{len(seen)}|{gap}|')
    return '\n'.join(lines)+'\n'


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    for file, years in ((REPORT, YEARS), (EARLIER, EARLIER_YEARS)):
        output = report(years)
        if not args.check:
            file.write_text(output, encoding='utf8')
        elif file.read_text(encoding='utf8') != output:
            raise SystemExit(f'9급 대조표 갱신 필요: {file.name}')
        print(next(line for line in output.splitlines() if line.startswith('|합계|')))
