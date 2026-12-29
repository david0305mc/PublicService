"""Read the Flutter bank and the preserved regular grade-9 source inventory."""
import argparse
import hashlib
import json
import re
import unicodedata
import zipfile
from collections import defaultdict
from pathlib import Path

import fitz

ROOT = Path(__file__).resolve().parents[1]
REPORT = ROOT / 'mobile/content/reviews/subject-gaps.md'
YEARS = range(2020, 2027)
EXAMS = {'national': '국가', 'local': '지방'}
# Paired tracks first, then subjects complementing papers already in the app.
FIRST = ['computer', 'security', 'construction', 'structure', 'electrical',
         'machines', 'machine', 'design', 'food', 'management', 'libraryreference']


# Read visually from the six exceptional rows. These are review notes only.
SPECIAL = {
    ('national', 2018, '공직선거법'): ('가', 12, '②·④'),
    ('national', 2021, '건축구조'): ('나', 20, '①·④'),
    ('national', 2022, '전기이론'): ('가', 8, '정답 없음'),
    ('national', 2023, '기계설계'): ('나', 9, '③·④'),
    ('national', 2023, '컴퓨터일반'): ('나', 17, '①·②'),
    ('local', 2022, '정보보호론'): ('A', 19, '①·②'),
}


def read(path):
    return json.loads((ROOT / path).read_text(encoding='utf8'))


def verified(path, digest):
    file = ROOT / path
    if hashlib.sha256(file.read_bytes()).hexdigest() != digest:
        raise ValueError(f'원본 해시 불일치 {path}')
    return file


def normalize(text):
    return re.sub(r'[\s·ᆞ]', '', unicodedata.normalize('NFKC', text))


def original(row):
    if row.get('sourceExamVariant') not in (None, 'regular', 'regional'):
        return None
    stem = Path(row['displayName']).stem.strip().split('급 ')[-1]
    match = re.fullmatch(r'(.+?)(?:\(9\))?[-_]([가나다라마A-D])', stem)
    if not match:
        return None
    name, book = match.groups()
    if row.get('sourceBooklet', book) != book:
        raise ValueError(row['displayName'])
    if name == '건죽구조' and (row['examType'], row['year']) == ('national', 2026):
        with zipfile.ZipFile(ROOT / row['path']) as archive:
            xml = archive.read('Contents/section0.xml').decode()
        if '건축구조책형' not in normalize(re.sub('<[^>]+>', '', xml))[:150]:
            raise ValueError('건축구조 표제 불일치')
        name = '건축구조'
    return normalize(name), book


def key_rows(file, book):
    """Locate the subject and 20 answer positions, without importing any answer."""
    with fitz.open(file) as doc:
        for page in doc:
            words = page.get_text('words')
            for b in words:
                if not (150 < b[0] < 210 and normalize(b[4]) == book):
                    continue
                labels = [w for w in words if 54 < w[0] < b[0]-5 and
                          abs(w[1]-b[1]) < 14 and w[4] != '과목명']
                labels.sort(key=lambda w: (round(w[1]/5), w[0]))
                name = normalize(''.join(w[4] for w in labels))
                if name.startswith('회계학('):
                    name = '회계학(범위표기)'
                answers = [w for w in words if w[0] > b[0]+12 and abs(w[1]-b[1]) < 5]
                simple = len(answers) == 20 and all(re.fullmatch('[1-4]', w[4]) for w in answers)
                yield name, page.number+1, simple


def inventory():
    bank = read('mobile/assets/bank/questions.json')
    ledger = read('mobile/content/ledger.json')
    if bank['contentVersion'] != ledger['version'] or {q['id'] for q in bank['questions']} != set(ledger['questions']):
        raise ValueError('앱 자료 재생성 필요')
    have = {q['subjectId'] for q in bank['questions'] if q['kind'] == 'official'}
    catalog = read('mobile/content/catalog.json')['curriculum']['subjects']
    missing = {s['id']: s['name'] for s in catalog if s['id'] not in have}
    names = {normalize(s['name']): s['id'] for s in catalog
             if s['id'] in missing or s['id'] in FIRST[:2]}
    sources = read('data/expansion/sources.json')['entries']
    files = defaultdict(list)
    for row in sources:
        if row["year"] not in YEARS:
            continue
        verified(row['path'], row['sha256'])
        pair = original(row)
        if pair:
            name, book = pair
            if name.startswith('회계학('):
                name = '회계학(범위표기)'
            files[row['examType'], row['year'], name, book].append(row)
    hashes = read('data/exam-hashes.json')
    matches = defaultdict(dict)
    issues = []
    for exam in EXAMS:
        for year in YEARS:
            reference = next(q for q in bank['questions'] if q['id'] == f'official-{year}-{exam}-mechanics-01')
            book = reference['booklet']
            filename = f'{exam}-{year}-answers.pdf'
            file = verified('public/exams/'+filename, hashes[filename])
            for label, page, simple in key_rows(file, book):
                name = {'지역사회간호학': '지역사회간호', '회계학(범위표기)': '회계학'}.get(label, label)
                if name not in names:
                    continue
                subject = names[name]
                rows = files[exam, year, label, book]
                if label == '회계학(범위표기)' and not rows and year != 2023:
                    rows = files[exam, year, name, book]
                if not rows:
                    issues.append((exam,year,label,'원본 대응 확인'))
                    continue
                if not simple:
                    issues.append((exam,year,label,'정답 특이 행'))
                if name != label:
                    issues.append((exam,year,label,'명칭 확인'))
                matches[subject].setdefault((exam,year),[]).append((page, rows))
    return bank, missing, matches, issues


def first_batch(row, name):
    """Check structural completeness only. No automatic grading or publication."""
    if row['path'].endswith('.hwpx'):
        draft = read(row['candidateFile'])
        if draft['sourceSha256'] != row['sha256'] or draft['issues'] or any(
                len(q['options']) != 4 for q in draft['questions']):
            raise ValueError(row['displayName'])
        numbers = [q['number'] for q in draft['questions']]
        with zipfile.ZipFile(ROOT / row['path']) as archive:
            title = re.sub('<[^>]+>', '', archive.read('Contents/section0.xml').decode())
    else:
        with fitz.open(ROOT / row['path']) as doc:
            title = doc[0].get_text()
            numbers = [int(w[4][:-1]) for page in doc for w in page.get_text('words')
                       if re.fullmatch(r'\d+\.', w[4])]
    if name+'책형' not in normalize(title)[:150] or numbers != list(range(1, 21)):
        raise ValueError(row['displayName'])


def years(cases, exam):
    values = [y for y in reversed(YEARS) if (exam, y) in cases]
    if not values:
        return '—'
    if len(values) > 1 and values[0]-values[-1]+1 == len(values):
        return f'{values[-1]}~{values[0]}'
    return ', '.join(map(str, values))


def report():
    bank, missing, matches, issues = inventory()
    old = {s['subjectId'] for s in read('data/expansion/coverage.json')['subjects'] if not s['official']}
    comparison = '기존 목록과 일치한다' if old == set(missing) else f'기존 {len(old)}과목에서 갱신한 결과다'
    completed = {q['id'] for q in bank['questions'] if q['kind'] == 'official'}
    next_year = next((year for year in reversed(YEARS)
                      if not all(f'official-{year}-{e}-{s}-{n:02}' in completed
                                 for e in EXAMS for s in FIRST[:2] for n in range(1,21))), None)
    next_task = f'다음은 {next_year}년 전산개발이다.' if next_year else '전산개발 7개년 수록 완료.'
    dev_done = all(f'official-2026-{e}-{s}-{n:02}' in completed
                   for e in EXAMS for s in FIRST[:2] for n in range(1, 21))
    hashes = read('data/exam-hashes.json')
    file = 'national7-2025-answers.pdf'
    with fitz.open(verified('public/exams/'+file, hashes[file])) as doc:
        seven = {w[4] for page in doc for w in page.get_text('words') if w[0] < 145}
    only_key = [n for i, n in missing.items() if i not in matches and n in seven]
    other = [n for i, n in missing.items() if i not in matches and n not in seven]
    order = sorted(missing.keys() & matches.keys(), key=lambda k: (
        FIRST.index(k) if k in FIRST else len(FIRST), -len(matches[k]), missing[k]))
    total = sum(len(matches[i]) for i in order)
    lines = [
        '# 공무원 미수록 과목 대조표',
        '',
        '신규 과목 작업 대상은 2020~2026년 시행 시험에 한정한다. 기존 수록 자료는 보존한다.',
        '',
        f"앱 `{bank['contentVersion']}` 기준. 공식 문항이 없는 {len(missing)}과목은 {comparison}. "
        f"이 중 {len(order)}과목은 국가직·지방직 9급 정기시험 문제지와 정답표가 대응한다. "
        f"나머지 {len(only_key)}과목은 2025 국가직 7급 2차 정답표에서 과목명을 확인했고 {len(other)}과목은 별도 조사 대상이다.",
        '',
        '## 2026년 전산개발 80문항 '+('수록 완료' if dev_done else '착수 자료'),
        '',
        '두 전문과목 모두 7개년 양 시행처에 자료가 있고, 최신 회차에 한글 파일과 PDF가 있어 두 형식을 함께 검증할 수 있다. '
        '수록을 시작한 과목은 전체 미수록 목록에서 제외한다. 원본 해시로 `data/expansion/sources.json`에서 파일을 찾는다.',
        '',
        '|시행처|과목|책형|원본|최종정답 쪽|문제지 SHA-256|',
        '|---|---|---|---|---|---|',
    ]
    for exam, label in EXAMS.items():
        ref = next(q for q in bank['questions'] if q['id'] == f'official-2026-{exam}-mechanics-01')
        for subject in FIRST[:2]:
            (page, rows), = matches[subject][exam, 2026]
            row, = rows
            first_batch(row, row['subjectName'])
            lines.append(f"|{label}직|{row['subjectName']}|{ref['booklet']}|[{row['displayName']}]({row['sourceUrl']})|"
                         f"[{page}쪽]({ref['answerSourceUrl']})|`{row['sha256']}`|")
    lines += [
        '',
        '국가직 HWPX는 표제와 추출본의 1~20번 및 각 4개 선지, 지방직 PDF는 표제와 1~20번을 확인했다. '
        '정답표 4개 행을 눈으로 대조했다. '+('2026년 네 시험지 모두 자체 해설과 공식 채점을 반영했다. '+next_task
                            if dev_done else '개별 문항과 해설 검토를 계속한다.'),
        '',
        '## 9급 미수록 과목 착수 순서',
        '',
        '전산개발 → 건축 → 전기 → 일반기계 순으로 전문과목을 묶고, 농업·산림자원·사서는 기존 수록 과목의 짝을 먼저 채운다. '
        '이후에는 자료가 많은 과목부터 동률이면 가나다순으로 진행한다. 각 묶음은 2026년부터 2020년까지만 역순으로, 같은 해는 국가직부터 진행한다.',
        '',
        f'아래 {total}건은 과목·시행처·연도 조합 수다. 같은 회차의 파일 형식과 책형은 중복 집계하지 않았다. '
        '추가선발·교육청 시험은 제외했다. —는 이번 범위에서 대응 자료를 찾지 못했다는 뜻이다.',
        '',
        '|순서|과목|앱 ID|국가직|지방직|조합 수|',
        '|---:|---|---|---|---|---:|',
    ]
    for rank, subject in enumerate(order, 1):
        cases = matches[subject]
        lines.append(f"|{rank}|{missing[subject]}|`{subject}`|{years(cases,'national')}|{years(cases,'local')}|{len(cases)}|")
    lines += [
        '',
        '## 수록 전 확인 사항',
        '',
        '단일 번호 20개로 읽히지 않은 정답표 행을 확대해 확인했다. 아래 번호는 해당 책형에만 적용한다.',
        '',
        '|연도|시행처|과목|책형|번호|최종정답|',
        '|---|---|---|---|---:|---|',
        *[f'|{year}|{EXAMS[exam]}직|{name}|{book}|{number}|{answer}|'
          for exam, year, name, kind in issues if kind == '정답 특이 행'
          for book, number, answer in [SPECIAL[exam, year, name]]],
        '',
        '- 2026 국가직 파일명 건죽구조는 HWPX 본문 표제에서 건축구조를 확인했다. 직업상담·심리학개론의 가운뎃점 표기만 검색에만 정규화했다.',
        '- 지방직 회계학은 출제 범위 표기를 재검토한다. 2023년 B책형은 범위 표기가 다른 두 문제지와 정답 행을 따로 보존하고 한 조합으로 셌다.',
        '- 일반·개론·총론 과목은 구분한다. 본문 검토 전에는 동일 과목 확정이나 앱 수록, 채점 승인을 하지 않는다.',
        '',
        '## 추가 원본 조사',
        '',
        f'**2025년 국가직 7급 2차 정답표 일치 {len(only_key)}과목** — '+', '.join(only_key)+'.',
        '',
        '보관한 `public/exams/national7-2025-answers.pdf`에서 이름만 확인했다. 해당 등급의 문제지를 확보해 책형과 25문항을 대조한다.',
        '',
        f'**별도 조사 {len(other)}과목** — '+', '.join(other)+'.',
        '',
        '7급·경찰·소방·계리 등 해당 시험별 공개 범위와 원본을 조사한다. 생물학개론을 생물로 대체하지 않는다.',
        '',
        '## 재현 방법',
        '',
        '앱 자료 생성 후 `.venv/bin/python scripts/mobile_subject_gaps.py --check`로 이 목록을 대조한다. '
        '2020~2026년 원본 목록의 각 파일과 정답 PDF를 SHA-256으로 확인한다. 9급은 같은 연도·시행처의 앱 응용역학 책형을 기준으로 파일명과 정답 행을 연결한다. '
        '원본 목록에 이용허락 확인이 남은 파일은 수록 전 별도 확인한다.',
    ]
    if any(kind == '원본 대응 확인' for *_, kind in issues):
        raise ValueError('대응되지 않은 정답 행을 확인하세요.')
    return '\n'.join(lines)+'\n'


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    content = report()
    if args.check:
        if REPORT.read_text(encoding='utf8') != content:
            raise SystemExit('미수록 과목 대조표 불일치')
    else:
        REPORT.write_text(content, encoding='utf8')
    print(next(line for line in content.splitlines() if line.startswith('앱 ')))
