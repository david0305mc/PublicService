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
YEARS = (2026,)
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


def candidate_keys(file, book):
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
                yield name, page.number+1, ''.join(w[4] for w in sorted(answers)) if simple else None


def key_rows(file, book):
    for name, page, key in candidate_keys(file, book):
        yield name, page, key is not None


def inventory():
    index = read('mobile/assets/bank/index.json')
    # The index stores details shared by one paper once.
    bank = {'contentVersion': index['contentVersion'], 'questions': [
        {**{k: v for k, v in paper.items() if k != 'questions'}, **q}
        for paper in index['papers'] for q in paper['questions']]}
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


def rule_mentions(row):
    """Find explicit rule names for manual review. No inference about the applicable edition."""
    if row['path'].endswith('.hwpx'):
        draft = read(row['candidateFile'])
        prompts = {q['number']: ''.join(t.get('text', '') for line in q['promptBlocks'] for t in line)
                   for q in draft['questions']}
    else:
        with fitz.open(ROOT / row['path']) as doc:
            text = '\n'.join(page.get_text() for page in doc)
        pieces = re.split(r'(?m)^\s*([1-9]|1[0-9]|20)\.\s+', text)
        if len(pieces) != 41:
            raise ValueError('법령 검토용 문항 번호 중복 또는 누락 '+row['displayName'])
        prompts = {int(n): body.split('①')[0] for n, body in zip(pieces[1::2], pieces[2::2])}
    if sorted(prompts) != list(range(1, 21)):
        raise ValueError('법령 검토용 문항 경계 확인 필요 '+row['displayName'])
    mentions = defaultdict(list)
    for n, body in prompts.items():
        text = re.sub(r'^\d+\.\s*', '', ' '.join(body.split()))
        titles = re.findall(r'[｢「]([^｣」]{2,100})[｣」]', text)
        match = re.match(r'^([가-힣ㆍ· ]{2,65}?(?:법령|법률|법|시행령|시행규칙|운영 ?요령|안전성능기준))상(?:\s|$)', text)
        if match:
            titles.append(match[1])
        for title in dict.fromkeys(titles):
            if re.search(r'(?:법|법률|법령|시행령|규칙|요령|기준|규정|조례|지침)$', title):
                mentions[title].append(n)
    return mentions


def review_queue(bank, missing, matches, order):
    # Keep extracted keys separate from the independently transcribed review files.
    lines = ['', '## 시험지별 검토 대기 목록', '',
             '문제지 표제·번호와 최종정답 20칸을 기계 대조했다. 정답 후보는 지면 대조용이며 앱 채점에는 사용하지 않는다. '
             '문제지 해시로 원본 목록을 검색한다.', '',
             '|과목|시행처·책형|정답표|1~20번 대조 후보|문제지 SHA-256|',
             '|---|---|---|---|---|']
    rules = []
    refs = {}
    for exam in EXAMS:
        ref = next(q for q in bank['questions'] if q['id'] == f'official-2026-{exam}-mechanics-01')
        file = verified(f'public/exams/{exam}-2026-answers.pdf', read('data/exam-hashes.json')[f'{exam}-2026-answers.pdf'])
        refs[exam] = ref, list(candidate_keys(file, ref['booklet']))
    for subject in order:
        name = normalize(missing[subject])
        for exam, year in sorted(matches[subject], key=lambda item: list(EXAMS).index(item[0])):
            (page, rows), = matches[subject][exam, year]
            row, = rows
            first_batch(row, name)
            ref, keys = refs[exam]
            for title, numbers in rule_mentions(row).items():
                location = ', '.join(map(str, numbers))
                rules.append(f"|{missing[subject]}|{EXAMS[exam]}직 {ref['examDate']}|{location}|{title}|")
            key, = [value for label, number, value in keys if number == page and
                    (label == name or (label == '회계학(범위표기)' and subject == 'accounting'))]
            lines.append(f"|{missing[subject]}|{EXAMS[exam]}직 {ref['booklet']}|[{page}쪽]({ref['answerSourceUrl']})|"
                         f"`{key or '특이 정답 확인'}`|`{row['sha256']}`|")
    if rules:
        lines.extend(['', '## 문항별 법령·기준 검토 후보', '',
                      '발문에 표시된 명칭을 기준으로 묶었다. 선지·그림 안의 인용이나 생략된 명칭은 따로 확인한다. '
                      '시험일 시행본과 부칙을 대조한 뒤에만 해설을 확정한다.', '',
                      '|과목|시행처·시험일|문항|원문 표기|', '|---|---|---|---|', *rules])
    return lines


def regular_coverage(bank):
    """Compare this year's regular grade 9 papers, even for previously covered subjects."""
    aliases = {'건축구조': 'structure', '행정학개론(지방행정포함)': 'admin'}
    sources = read('data/expansion/sources.json')['entries']
    hashes = read('data/exam-hashes.json')
    indexed = defaultdict(dict)
    for q in bank['questions']:
        if q['kind'] != 'official' or q.get('examId') not in ('local-9-2026', 'national-9-2026'):
            continue
        group = indexed[q['examType'], q['subjectId']]
        if q['number'] in group:
            raise ValueError('9급 원본 번호 중복 ' + q['id'])
        group[q['number']] = q

    coverage = {}
    for exam, book in [('national', '가'), ('local', 'D')]:
        filename = f'{exam}-2026-answers.pdf'
        pdf = verified('public/exams/'+filename, hashes[filename])
        answers = {}
        for label, _, key in candidate_keys(pdf, book):
            if label in answers or key is None:
                raise ValueError(f'{exam} {label} 최종정답 별도 확인 필요')
            answers[label] = key
        for row in sources:
            if row['year'] != 2026 or row['examType'] != exam:
                continue
            match = original(row)
            if not match or match[1] != book:
                continue
            label = match[0]
            if label == '회계학' and label not in answers:
                label = '회계학(범위표기)'
            if label not in answers:
                raise ValueError(f'{exam} {label} 최종정답 누락 또는 원본 중복')
            key = answers.pop(label)
            subject = row.get('subjectId') or aliases.get(label)
            if subject in ('nursing', 'communitynursing'):
                continue  # 지방직 8급
            if not subject or (exam, subject) in coverage:
                raise ValueError(f'{exam} {label} 과목 대응 확인 필요')
            published = indexed.pop((exam, subject), {})
            for n, q in published.items():
                if (not 1 <= n <= 20 or q['booklet'] != book or q['answer'] + 1 != int(key[n-1])
                        or ('sourceSha256' in q and q['sourceSha256'] != row['sha256'])
                        or ('answerSha256' in q and q['answerSha256'] != hashes[filename])):
                    raise ValueError('9급 책형·정답·원본 불일치 ' + q['id'])
            coverage[exam, subject] = (label, sorted(set(range(1, 21)) - published.keys()))
        if answers:
            raise ValueError(f'{exam} 문제지 미대응 {sorted(answers)}')
    if indexed:
        raise ValueError(f'9급 수록 과목 원본 미대응 {sorted(indexed)}')
    return coverage


def regular_report(bank):
    coverage = regular_coverage(bank)
    lines = ['## 2026년 9급 정기시험 회차별 대조', '',
             '과거 수록 여부와 관계없이 원본 과목·시행처·책형별로 20개 최종정답과 앱의 문항 번호를 대조한다. '
             '지방직 8급과 지역인재는 이 표에서 제외한다.', '',
             '|시행처|원본 과목 수|수록 문항 / 전체|미수록 번호|', '|---|---:|---:|---|']
    for exam, title in EXAMS.items():
        rows = [v for (e, _), v in coverage.items() if e == exam]
        total = len(rows) * 20
        missing = sum(len(numbers) for _, numbers in rows)
        pending = [f"{name} " + ('전체' if len(numbers) == 20 else ', '.join(map(str, numbers)) + '번')
                   for name, numbers in rows if numbers]
        lines.append(f"|{title}직|{len(rows)}|{total - missing:,} / {total:,}|{', '.join(pending) or '없음'}|")
    return lines


def report():
    bank, missing, matches, issues = inventory()
    old = {s['subjectId'] for s in read('data/expansion/coverage.json')['subjects'] if not s['official']}
    comparison = '기존 목록과 일치한다' if old == set(missing) else f'기존 {len(old)}과목에서 갱신한 결과다'
    completed = {q['id'] for q in bank['questions'] if q['kind'] == 'official'}
    dev_done = all(f'official-2026-{e}-{s}-{n:02}' in completed
                   for e in EXAMS for s in FIRST[:2] for n in range(1, 21))
    other = [n for i, n in missing.items() if i not in matches]
    order = sorted(missing.keys() & matches.keys(), key=lambda k: (
        FIRST.index(k) if k in FIRST else len(FIRST), -len(matches[k]), missing[k]))
    total = sum(len(matches[i]) for i in order)
    lines = [
        '# 공무원 미수록 과목 대조표',
        '',
        '이 표는 2026년 시행 시험을 다룬다. 9급 국가직·지방직·지역인재는 [5개년 대조표](nine-2022-2026.md)에서 과목별 누락을 확인한다.',
        '',
        f"앱 `{bank['contentVersion']}` 기준. 공식 문항이 없는 {len(missing)}과목은 {comparison}. "
        f"이 중 {len(order)}과목은 국가직·지방직 9급 정기시험 문제지와 정답표가 대응한다. "
        f"나머지 {len(other)}과목은 2026년 자료를 별도로 확인해야 한다.",
        '',
        *regular_report(bank),
        '',
        '## 2026년 전산개발 80문항 '+('수록 완료' if dev_done else '착수 자료'),
        '',
        '두 전문과목 모두 2026년 국가직과 지방직 자료가 있다. '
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
        '정답표 4개 행을 눈으로 대조했다. '+('2026년 네 시험지 모두 자체 해설과 공식 채점을 반영했다.'
                            if dev_done else '개별 문항과 해설 검토를 계속한다.'),
        '',
        '## 9급 미수록 과목 착수 순서',
        '',
        '전산개발 → 건축 → 전기 → 일반기계 순으로 전문과목을 묶고, 농업·산림자원·사서는 기존 수록 과목의 짝을 먼저 채운다. '
        '이후에는 자료가 많은 과목부터 동률이면 가나다순으로 진행한다. 각 묶음은 2026년 국가직부터 진행한다.',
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
    lines += review_queue(bank, missing, matches, order)
    lines += [
        '',
        '## 수록 전 확인 사항',
        '',
        *[f'- {year}년 {EXAMS[exam]}직 {name} {book}책형 {number}번 최종정답 {answer}'
          for exam, year, name, kind in issues if kind == '정답 특이 행'
          for book, number, answer in [SPECIAL[exam, year, name]]],
        '- 2026 국가직 파일명 건죽구조는 HWPX 본문 표제에서 건축구조를 확인했다. 직업상담·심리학개론의 가운뎃점 표기를 검색에만 정규화했다.',
        '- 2026년 지방직 회계학은 문제지와 정답표에서 회계원리, 원가회계 및 정부회계 포함 표기를 대조했다.',
        '- 일반·개론·총론 과목은 구분한다. 본문 검토 전에는 동일 과목 확정이나 앱 수록, 채점 승인을 하지 않는다.',
        '',
        '## 추가 원본 조사',
        '',
        f'**별도 조사 {len(other)}과목** — '+', '.join(other)+'.',
        '',
        '회계학(감사)은 독립 시험지가 없다. 감사·재경·세무는 국가직 7급 회계학 나책형을 `accounting`으로 공유한다. '
        '기존 `audit` ID는 보존하고 중복 문항을 만들지 않는다. 재경 7급 필수과목은 재정학 대신 회계학이다.',
        '',
        '7급·경찰·소방·계리 등 해당 시험별 공개 범위와 원본을 조사한다. 생물학개론을 생물로 대체하지 않는다.',
        '',
        '## 자료실 기출 해설집',
        '',
        '공식 문제지와 함께 보는 자체 풀이로, 원문·이미지를 싣지 않는다. 채점 문항과 미수록 과목 집계는 그대로 유지한다.',
        '',
        *[f"- {g['exam']} {g['subject']} 해설 {len(g['items'])}개, 보류 {len(g['pending'])}개"
          for path in sorted((ROOT / 'mobile/content/guidebooks').glob('*.json'))
          for g in [json.loads(path.read_text())]],
        '',
        '## 재현 방법',
        '',
        '앱 자료 생성 후 `.venv/bin/python scripts/mobile_subject_gaps.py --check`로 이 목록을 대조한다. '
        '2026년 원본 목록의 각 파일과 정답 PDF를 SHA-256으로 확인한다. 9급은 같은 연도·시행처의 앱 응용역학 책형을 기준으로 파일명과 정답 행을 연결한다. '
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
