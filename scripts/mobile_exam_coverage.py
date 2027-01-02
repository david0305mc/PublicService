"""Count app questions and guide-only items without counting shared papers twice."""
import argparse
import zipfile
from collections import defaultdict

from mobile_subject_gaps import ROOT, inventory, read, regular_coverage, verified

REPORT = ROOT / 'mobile/content/reviews/exam-coverage-2026.md'
NINE = [('national-9-2026', '국가직'), ('local-9-2026', '지방직'), ('regional9-2026', '지역인재')]
REALTOR = [('realtor-2026-stage1', '1차'), ('realtor-2026-stage2-session1', '2차 1교시'),
           ('realtor-2026-stage2-session2', '2차 2교시')]
HANN = [(77, '심화'), (77, '기본'), (78, '심화'), (79, '심화'), (79, '기본'), (80, '심화'), (81, '심화')]
POLICE = ['police2const', 'police2criminal', 'police2science']
FIRE = ['firetheory', 'firelaw', 'fireadmin', 'emergency']
DRIVING = ['drivingboth', 'drivingphotos', 'drivingscenes', 'drivingsigns']


def require(condition, description):
    if not condition:
        raise ValueError(description)


def guide(name):
    return read(f'mobile/content/guidebooks/{name}.json')


def numbered(entries, description):
    numbers = {q['number'] for q in entries}
    require(len(numbers) == len(entries), description + ' 번호 중복')
    return numbers


def partition(included, pending, expected, description):
    require(not included & pending and included | pending == expected, description + ' 누락·중복')


EXTRA = {
    '지방직 고졸 경채': ['graduate-archplan', 'graduate-archstructure', 'graduate-machines',
                    'graduate-drawing', 'graduate-physics', 'biology', 'graduate-cultivation',
                    'graduate-electricalmachines', 'graduate-electricaltheory',
                    'graduate-survey', 'graduate-civil'],
    '우정9급 계리': ['postal', 'deposit', 'insurance', 'postcomputer'],
    '기상직 전문과목': ['kma9intro', 'kma9forecast'],
}


def common_papers():
    """Identify identical official PDF files, not three additional graded papers."""
    documents = read('mobile/content/reviews/guide-kma9intro.json')['originals'][0]
    archive = documents['archive']
    catalog = read('data/exam-hashes.json')
    rows = []
    with zipfile.ZipFile(verified(archive['path'], archive['sha256'])) as z:
        for label, subject in [('국어', 'korean'), ('영어', 'english'), ('한국사', 'history')]:
            filename = f'national-2026-{subject}.pdf'
            expected = verified('public/exams/' + filename, catalog[filename])
            member, = [name for name in z.namelist() if name.endswith(f'9급_{label}_가.pdf')]
            require(z.read(member) == expected.read_bytes(), label + ' 기상직 공통 문제지 불일치')
            rows.append((label, catalog[filename]))
    return rows


def report():
    bank, _, _, _ = inventory()
    graded = [q for q in bank['questions'] if q['kind'] == 'official']
    questions = defaultdict(list)
    for q in graded:
        if q.get('year') == 2026:
            questions[q['examId']].append(q)
    curriculum = read('mobile/content/catalog.json')['curriculum']
    names = {s['id']: s['name'] for s in curriculum['subjects']}
    tracks = [t for t in curriculum['tracks'] if t.get('grade') == '9급']
    track_subjects = {s for t in tracks for s in t['subjectIds']}
    coverage = regular_coverage(bank)
    papers = {}
    for exam, _ in NINE:
        by_subject = defaultdict(list)
        for q in questions[exam]:
            by_subject[q['subjectId']].append(q)
        papers[exam] = {s: numbered(items, s) for s, items in by_subject.items()}
    localtax = read('mobile/content/reviews/localtax-2026-local-localtax.json')
    held = numbered(localtax['pending'], '지방세법 보류')
    reviewing = {q['number'] for q in questions['local-9-2026'] if q['subjectId']=='localtax' and 'pending' in q.get('statusFlags', [])}
    require(reviewing == held, '지방세법 해설 검토 번호')
    partition(papers['local-9-2026']['localtax'] - reviewing, held, set(range(1, 21)), '지방세법')
    for entry in localtax['pending']:
        require(entry['officialAnswer'] == localtax['answers'][entry['number'] - 1], '지방세법 보류 정답')
    require(set(papers['regional9-2026']) == {'korean', 'english', 'history'}, '지역인재 과목')
    for numbers in papers['regional9-2026'].values():
        require(numbers == set(range(1, 21)), '지역인재 문항 번호')

    hann = []
    hann_guides = []
    for session, level in HANN:
        basic = level == '기본'
        code = 'basic' if basic else 'advanced'
        graded_session = questions.get(f'hann-{code}-{session}', [])
        if graded_session:
            used = numbered(graded_session, '한능검')
            url = graded_session[0]['sourceUrl']
        else:
            source = read(f'mobile/content/reviews/hann-{code}-{session}-source.json')
            require(source['finalAnswerConfirmed'], f'한능검 {session}회 정답')
            book = guide(('hannbasic' if basic else 'hann') + str(session))
            used = numbered(book['items'], '한능검 해설')
            hann_guides.append(book)
            url = source['sourceUrl']
        require(used == set(range(1, 51)), f'한능검 {session}회 번호')
        hann.append((f'[{session}회 {level}]({url})', len(graded_session), 0 if graded_session else len(used)))

    realtor = []
    for exam, title in REALTOR:
        items = questions[exam]
        numbers = numbered(items, title)
        limit = 40 if title == '2차 2교시' else 80
        pending = set()
        if limit == 40:
            review = read('mobile/content/reviews/2026-stage2-session2-review.json')
            pending = numbered(review.get('pendingQuestions', []), '공인중개사 보류')
            require(sorted(pending) == review['pendingOriginalNumbers'], '공인중개사 보류 번호')
            key = read('mobile/content/reviews/2026-stage2-key.json')
            session = next(k for k in key['sessions'] if k['session'] == review['session'])
            for entry in review.get('pendingQuestions', []):
                answer = session['answers'][entry['number'] - session['firstNumber']]
                require(not entry['publishReady'] and entry['answer'] == answer, '공인중개사 보류 정답')
        partition(numbers, pending, set(range(1, limit + 1)), '공인중개사 ' + title)
        for subject in dict.fromkeys(q['subjectId'] for q in items):
            count = sum(q['subjectId'] == subject for q in items)
            realtor.append((title, names[subject], count, pending))

    police = [read(f'mobile/content/reviews/police-2026-{n}-source.json') for n in (1, 2)]
    require(not police[0]['finalAnswerConfirmed'] and police[1]['finalAnswerConfirmed'], '경찰 확정 상태 변경')
    extras = [name for group in EXTRA.values() for name in group]
    guides = {name: guide(name) for name in POLICE + FIRE + DRIVING + extras}
    for name in extras:
        require(numbered(guides[name]['items'], name) == set(range(1, 21)), name + ' 해설 누락')
    for name in POLICE + FIRE:
        data = guides[name]
        count = {'police2const': 20, 'firetheory': 25, 'fireadmin': 25}.get(name, 40)
        partition(numbered(data['items'], name), numbered(data['pending'], name),
                  set(range(1, count + 1)), name)
    sheet, = read('mobile/content/fire-sheets.json')
    fire_notes = []
    for slug in ('chemistry', 'computer'):
        book = read(f'mobile/content/paper-notes/fire-2026-{slug}.json')
        subject = book['subject']
        require(all(book[k] == sheet[k] for k in ('paperUrl', 'paperSha256', 'answerSha256')), subject)
        require(numbered(book['items'], subject) == set(range(1, 41)), subject)
        for item in book['items']:
            require(str(item['answer']) == sheet['subjects'][subject][item['number'] - 1] and
                    len(item['notes']) == 4 and item['summary'].strip(), subject)
        fire_notes.append(book)
    require({b['subject'] for b in fire_notes} == set(sheet['subjects']), '소방 해설 과목')
    public_law = guides['firelaw']['publicNumbers']
    require(len(set(public_law)) == len(public_law) == 25 and
            set(public_law) <= numbered(guides['firelaw']['items'], '소방관계법규'), '공채 법규 대응')
    driver = questions['driving-ko-20261130']
    covered = numbered(driver, '운전면허')
    for name in DRIVING:
        items = numbered(guides[name]['items'], name)
        require(not covered & items, '운전면허 중복 ' + name)
        covered.update(items)
    missing = set(range(1, 1137)) - covered
    require(len(missing) == 48 and {738, *range(966, 1001)} <= missing and len(covered) == 1088,
            '운전면허 보류 범위')

    extra = numbered(read(ROOT / 'mobile/content/driving-extra.json'), '운전면허 추가 연습')
    videos = {v['number'] for v in read(REPORT.parent / 'driving-video.json') if not v['hold']}
    reviewed = numbered(read(REPORT.parent / 'driving-key-review.json'), '운전면허 원문 대조')
    require(reviewed == missing - set(range(966, 1001)), '원문 대조 문항 범위')
    require(extra == (covered - numbered(driver, '운전면허')) | videos | reviewed, '추가 연습 대조')
    missing -= extra

    def counts(approach):
        return sum(len(guides[name]['items']) for name in approach)

    def total(prefixes):
        matching = [q for q in graded if q.get('examId', '').startswith(prefixes)]
        return len(matching), sum(q['year'] == 2026 for q in matching)

    rows = [
        ('9급', *total(('national-9-', 'local-9-', 'regional9-')), counts(extras), '지방세법 17번 해설 검토 중'),
        ('한국사능력검정시험', *total('hann-'), sum(v for _, _, v in hann), '심화 3회분·기본 2회분은 해설만'),
        ('공인중개사', *total('realtor-'), '—', '제37회 2차 2교시 24번은 반대 하급심 결정 있음'),
        ('경찰 순경 공채', 0, 0, counts(POLICE), '1차 최종정답 공고 미확인'),
        ('소방 공채·경채', 0, 0, counts(FIRE) + sum(len(b['items']) for b in fire_notes), '경채 응급처치학개론 4문항 채점 가능·해설 검토 중'),
        ('운전면허 한국어', *total('driving-'), counts(DRIVING), f'검토 의견 {len(reviewed)}개 포함, 보류 {len(missing)}개'),
    ]
    lines = [
        '# 2026년 우선 시험별 앱 수록 현황', '',
        f"앱 자료 `{bank['contentVersion']}` 기준. 예제는 제외했다. 자료실 수치는 이 표에서 다룬 회차의 "
        '자료실 문항 수다. 소방은 별도 답안지에 연결된 경채 해설도 포함한다. 운전면허 자료실은 별도 연습과 중복이다. 공식 시험지를 따로 보면서 이용하며 앱 채점 수에 더하지 않는다.', '',
        '|시험|수록 누계|2026년 수록|2026년 자료실|확인할 부분|', '|---|---:|---:|---:|---|',
    ]
    for name, all_years, year, how_many, reason in rows:
        lines.append(f'|{name}|{all_years:,}|{year:,}|{how_many}|{reason}|')
    books = [*guides.values(), *hann_guides]
    reviewed = [item for book in books for item in book['items']]
    require(all('쪽' in item['summary'].splitlines()[0] for item in reviewed), '자료실 쪽수 누락')
    lines.extend([
        '', f"자료실 {len(books)}권의 해설 {len(reviewed):,}개에는 문제지의 시작 쪽수를 표시했다. "
        f"선지별 풀이를 합하면 {sum(len(item['notes']) for item in reviewed):,}개다. "
        '한능검은 배점, 운전면허는 고를 답의 개수, 소방관계법규의 공통 문항은 공채와 경채 쪽수를 함께 표시한다.',
    ])
    available = set().union(*(set(mapping) for mapping in papers.values()))
    missing_subjects = '·'.join(sorted(names[s] for s in track_subjects - available)) or '없음'
    status = (f'세 시행처를 합쳐도 2026년 기출이 없는 과목은 {missing_subjects}이다.'
              if track_subjects - available else '세 시행처를 합치면 모든 과목에 2026년 기출이 있다.')
    lines.extend([
        '', '## 9급 국가직·지방직·지역인재', '',
        f'앱 {len(tracks)}개 과정에 연결된 과목은 중복을 빼면 {len(track_subjects)}개다. '
        f'{status} 수록 누계에는 과거 추가선발을 포함했다. 8급은 제외했다.', '',
        '|시행처|시험일|책형|과목 수|수록 / 원본|근거|', '|---|---|---|---:|---:|---|',
    ])
    for exam, title in NINE:
        ref = questions[exam][0]
        n = len(papers[exam]) if exam == 'regional9-2026' else sum(e == ref['examType'] for e, _ in coverage)
        links = f"[문제]({ref['sourceUrl']}) · [최종정답]({ref['answerSourceUrl']})"
        lines.append(f"|{title}|{ref['examDate']}|{ref['booklet']}|{n}|{len(questions[exam]):,} / {20*n:,}|{links}|")
    lines.extend([
        '', '### 과목별 채점 가능 문항', '',
        '한 과목은 20문항이다. 대시는 해당 시행처의 대조 대상에 없는 과목을 뜻한다. '
        '과정명은 앱 설정에서 해당 과목을 쓰는 곳을 나타내며 직렬별 채용 공고의 시험과목과 다를 수 있다.', '',
        '|과목|국가직|지방직|지역인재|연결 과정|', '|---|---:|---:|---:|---|',
    ])
    for subject in sorted(track_subjects | available, key=names.get):
        cells = [str(len(papers[e][subject])) if subject in papers[e] else '—' for e, _ in NINE]
        related = [t['name'] for t in tracks if subject in t['subjectIds']]
        courses = f'{len(related)}개 과정 공통' if len(related) > 6 else '·'.join(related)
        lines.append(f"|{names[subject]}|{'|'.join(cells)}|{courses}|")
    lines.extend([
        '', '지방세법 17번은 공식 키로 채점하고 해설 검토 중으로 표시한다. '
        '[회차별 대조](subject-gaps.md) · [17번 선지별 검토](localtax-2026-q17.md)',
        '', '### 9급 해설 전용 시험지', '',
        '|구분|자료실 과목|해설 수|근거|', '|---|---|---:|---|',
    ])
    for title, group in EXTRA.items():
        labels = '·'.join(guides[name]['subject'] for name in group)
        links = ' · '.join(f"[{l['label']}]({l['url']})" for l in guides[group[0]]['links'][:2])
        lines.append(f'|{title}|{labels}|{counts(group)}|{links}|')
    lines.extend([
        '', '기상직 공통 3과목은 국가직 문제지와 파일 내용이 일치한다. 국가직 60문항을 이용할 수 있어 '
        '해설 전용 문항으로 중복 집계하지 않았다. 아래는 두 출처에서 일치한 원본 PDF 해시다.', '',
        '|기상직 공통과목|국가직 가책형과 동일한 SHA-256|', '|---|---|',
        *[f'|{name}|`{sha}`|' for name, sha in common_papers()],
        '', '## 한국사능력검정시험', '',
        '|공식 문제지|채점|해설 전용|', '|---|---:|---:|',
        *[f'|{label}|{graded_count}|{only}|' for label, graded_count, only in hann],
        '', '## 공인중개사 제37회', '',
        '|구분|과목|수록 / 원본|보류 번호|', '|---|---|---:|---|',
    ])
    for title, name, count, pending in realtor:
        omitted = ', '.join(map(str, sorted(pending))) or '없음'
        lines.append(f'|{title}|{name}|{count} / 40|{omitted}|')
    lines.extend([
        '', f"[공식 최종정답]({questions[REALTOR[0][0]][0]['answerSourceUrl']}) · "
        '[24번 등기선례 대조](realtor-2026-session2-q24.md)',
        '', '## 경찰 순경 공채', '',
        f"[1차]({police[0]['paperUrl']})는 [정정 가답안]({police[0]['keyUrl']})까지만 확인했다. "
        f"[2차]({police[1]['paperUrl']})는 [최종답안]({police[1]['keyUrl']})에 따라 자료실 풀이를 제공한다.", '',
        '|과목|1차 보류|2차 해설|1차 검토 기록|', '|---|---:|---:|---|',
    ])
    for name in POLICE:
        label = guides[name]['subject']
        pending_file = f"police-2026-1-{name[len('police2'):]}-review.md"
        require(REPORT.with_name(pending_file).is_file(), '경찰 1차 검토 기록 누락')
        lines.append(f"|{label}|{len(police[0]['answers'][label])}|{len(guides[name]['items'])}|"
                     f"[쪽수·쟁점]({pending_file})|")
    lines.extend([
        '', '## 소방 공채·경채', '',
        '소방학개론과 소방관계법규는 공통 해설을 재사용한다. 공채의 소방관계법규는 '
        '[공채 번호 대응표](../guidebooks/firelaw.json)의 순서로 읽는다.', '',
        '|과목|공채 해설|경채 해설|보류 번호|', '|---|---:|---:|---|',
    ])
    for name in FIRE:
        data = guides[name]
        count = len(data['items'])
        public = {'firelaw': len(public_law), 'emergency': '—'}.get(name, count)
        special = '—' if name == 'fireadmin' else count
        pending = '·'.join(str(p['number']) for p in data['pending']) or '없음'
        lines.append(f"|{data['subject']}|{public}|{special}|{pending}|")
    for book in fire_notes:
        lines.append(f"|{book['subject']}|—|{len(book['items'])}|없음|")
    lines.extend([
        '', '[경채 답안지](../fire-sheets.json)에 연결한 두 과목의 핵심 해설 80개와 선지 풀이 320개는 자료실 33권과 별도로 관리한다. '
        '공통 문항 중복 제외 210개를 채점하며 206개에 해설이 있다.',
        '', '[응급처치학개론 보류 4문항의 문제지 쪽수와 검토 근거](fire-2026-emergency-holds.md)',
        '', '## 운전면허 한국어', '',
        f"[11월 30일 시행판]({driver[0]['sourceUrl']})의 1·2종 보통, 대형·특수 문제은행을 기준으로 한다. "
        f"문자형 단일정답 {len(driver)}개는 앱에서 채점한다. 별도 연습 {len(extra)}개는 자료실과 겹치는 400개, 영상 대체 {len(videos)}개, 원문 대조 {len(reviewed)}개다.", '',
        '|자료실 유형|문항 수|', '|---|---:|',
    ])
    for name in DRIVING:
        data = guides[name]
        lines.append(f"|{data['subject'].split(' · ')[-1]}|{len(data['items'])}|")
    lines.extend([
        '', f'전체 1,136개 중 미수록 {len(missing)}개. [문항별 대조표](driving-ko-coverage.md)',
        '', '---', '', '앱 자료 생성 후 `python scripts/mobile_exam_coverage.py --check`로 집계를 확인한다.',
    ])
    return '\n'.join(lines) + '\n'


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    result = report()
    if args.check:
        if result != REPORT.read_text(encoding='utf8'):
            raise SystemExit('시험별 수록표 갱신 필요')
    else:
        REPORT.write_text(result, encoding='utf8')
    print(REPORT.relative_to(ROOT))
