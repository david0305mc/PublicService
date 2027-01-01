"""Rebuild historical answer sheets from the locally archived official records."""
import argparse
import hashlib
import json
import re
import zipfile
from pathlib import Path

import fitz
import olefile

ROOT = Path(__file__).resolve().parents[1]
TARGET = ROOT / 'mobile/content/past-sheets.json'
DIGITS = str.maketrans('①②③④⑤', '12345')
POLICE = {
    2025: [(140811, 140815), (140531, 140603)],
    2024: [(140237, 140265), (140028, 140030)],
    2023: [(139902, 139904), (139716, 139783)],
    2022: [(134406, 135359), (131517, 131527)],
}
# Papers of the nine-subject exam, from the board that took over in gongmuwon.gosi.kr:
# year, session, exam day, paper post, final key post, day the final key was posted.
POLICE_NINE = [
    (2021, 2, '2021-08-21', 5506, 5507, '2021-08-23'),
    (2021, 1, '2021-03-06', 5460, 5454, '2021-03-08'),
    (2020, 2, '2020-09-19', 5433, 5434, '2020-09-21'),
    (2020, 1, '2020-05-30', 5410, 5415, '2020-06-01'),
]
NINE_BOARD = 'https://gongmuwon.gosi.kr/spcsv/EvmArPrblmCransGdDtl.do?bbsId=SPC1_PRBLM_CRANS&pstId='
NINE_SUBJECTS = {'한국사': '한국사', '영어': '영어', '형법': '형법', '형소법': '형사소송법',
                 '경찰학': '경찰학개론', '국어': '국어', '수학': '수학', '사회': '사회', '과학': '과학'}
HOST = 'https://www.historyexam.go.kr'


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def preview(path):
    with olefile.OleFileIO(str(path)) as doc:
        return doc.openstream('PrvText').read().decode('utf-16le').translate(DIGITS)


def police(source, year, session, paper, final):
    links = []
    days = []
    for post in (paper, final):
        for page in sorted(source.glob('ps5-pol*.html')):
            text = page.read_text(encoding='cp949', errors='replace')
            match = re.search(r"href='(/PoliceV2/Notice/View.aspx\?CurrentPage=\d+&QANdx="
                              + str(post) + r"&CategoryID=9)'[^>]*>([^<]+).*?class=\"date\">([0-9.]+)", text, re.S)
            if match:
                break
        if not match or str(year) not in match[2] or f'{session}차' not in match[2]:
            raise ValueError(post)
        links.append('https://public.jinhakapply.com' + match[1])
        days.append(match[3].replace('.', '-'))
    question = source / f'ps5-{paper}'
    key = source / f'ps5-{final}'
    if f'{session}차' not in preview(question)[:80]:
        raise ValueError(paper)
    if final == 140815:
        with fitz.open(key) as pdf:
            lines = pdf[0].get_text().translate(DIGITS).splitlines()
        if lines[3:7] != ['헌법', '형사법', '경찰학', '범죄학']:
            raise ValueError(lines[:7])
        cells = iter(lines[7:])
        rows = [[next(cells) for _ in range(5 if i <= 20 else 3)] for i in range(1, 41)]
        if list(cells):
            raise ValueError(final)
    else:
        lines = [line for line in preview(key).splitlines() if line.strip()]
        if '정답' not in lines[0] or not re.search('헌법.*형사법.*경찰학', lines[1]):
            raise ValueError(final)
        rows = [[x for x in re.findall('<([^<>]+)>', line)] for line in lines[2:]]
    # The 2023 first-session public preview ends halfway through row 24.
    if len(rows) != (24 if final == 139783 else 40):
        raise ValueError(final)
    answers = ['', '', '']
    for number, row in enumerate(rows, 1):
        if row[0] != str(number):
            raise ValueError(row)
        if final == 139783 and number > 20:
            continue
        values = row[1:4] if number <= 20 else row[1:]
        if len(values) != (3 if number <= 20 else 2):
            raise ValueError(row)
        for j, value in enumerate(values, int(number > 20)):
            if (final, number, j, value) == (135359, 31, 2, '정답 없음'):
                value = '-'
            elif not re.fullmatch('[1-4]', value):
                raise ValueError(row)
            answers[j] += value
    if final == 139783:
        # Rows 21–40 transcribed from the public PNG preview, cross-checked
        # against the digit shapes from rows 1–20 in each subject column.
        with olefile.OleFileIO(str(key)) as doc:
            image = doc.openstream('PrvImage').read()
        if hashlib.sha256(image).hexdigest() != 'fd7d2826be9dff8d86add1da7537704f3657b79ff9c457b7cef3cbb8ea09ad72':
            raise ValueError('2023 preview changed')
        tails = ['42133422344311113124', '43212334112312112324']
        for offset, row in enumerate(rows[20:]):
            if row[1:] != [tail[offset] for tail in tails[:len(row)-1]]:
                raise ValueError(row)
        answers[1] += tails[0]
        answers[2] += tails[1]
    if list(map(len, answers)) != [20, 40, 40]:
        raise ValueError(final)
    return dict(exam=f'{year}년 제{session}차 순경 공채', agency='경찰청', examDate=days[0],
                answerPublished=days[1], booklet=None, paperUrl=links[0], keyUrl=links[1],
                paperSha256=digest(question), answerSha256=digest(key),
                subjects=dict(zip(['헌법', '형사법', '경찰학'], answers)), choices=4)


def police_nine(source, year, session, day, paper, final, published):
    """Nine subjects of 20 questions. '+' marks a question with several accepted answers."""
    question, key = source / f'ps5-{paper}', source / f'ps5-{final}'
    label = f'’{year % 100}년 제{session}차'
    if not preview(question).strip().startswith(label + ' 경찰공무원(순경) 채용'):
        raise ValueError(paper)
    title, head, *lines = [line for line in preview(key).splitlines() if line.strip()]
    # The provisional key is a separate file whose title says 가답안.
    if not title.startswith('<' + label) or not title.endswith('필기시험 정답>'):
        raise ValueError(final)
    # Columns after the ninth belong to the career track of police administration graduates.
    names = [re.sub(r'\s', '', x) for x in re.findall('<([^<>]+)>', head)][1:]
    if names[:9] != list(NINE_SUBJECTS) or set(names[9:]) - {'수사', '행정법'} or len(lines) != 20:
        raise ValueError((final, names))
    answers = dict.fromkeys(NINE_SUBJECTS.values(), '')
    multiple = {}
    for number, line in enumerate(lines, 1):
        row = re.findall('<([^<>]+)>', line)
        if row[0] != str(number) or len(row) != len(names) + 1:
            raise ValueError(row)
        for subject, cell in zip(NINE_SUBJECTS.values(), row[1:]):
            if not re.fullmatch('[1-4](,?[1-4])*', cell):
                raise ValueError(row)
            accepted = [int(x) for x in cell.replace(',', '')]
            if len(accepted) > 1:
                multiple.setdefault(subject, {})[str(number)] = accepted
            answers[subject] += cell if len(accepted) == 1 else '+'
    return dict(exam=f'{year}년 제{session}차 순경 공채', agency='경찰청', examDate=day,
                answerPublished=published, booklet=None, paperUrl=f'{NINE_BOARD}{paper}',
                keyUrl=f'{NINE_BOARD}{final}', paperSha256=digest(question), answerSha256=digest(key),
                subjects=answers, **({'multiple': multiple} if multiple else {}), choices=4)


def history(source, file):
    data = json.loads(file.read_text())
    post = data['pstUnqNo']
    round_no = int(re.search(r'제(\d+)회', data['title'])[1])
    level = '심화' if '심화' in data['title'] else '기본'
    code = 1 if level == '심화' else 3
    paper, key = [source / f'ps5-{post}-{i}.pdf' for i in range(2)]
    for path, meta in zip((paper, key), data['files']):
        if path.stat().st_size != meta['fileSize']:
            raise ValueError(path)
    with fitz.open(key) as pdf:
        text = pdf[0].get_text().translate(DIGITS)
    cells = ['1'] + text.split('배점\n1\n', 1)[1].splitlines()
    rows = sorted((int(cells[i]), cells[i+1], cells[i+2]) for i in range(0, 150, 3))
    lookup = source / f'ps5-a{round_no}-{code}'
    official = json.loads(lookup.read_text())
    if (official['odrNo'], official['examKndNm'], len(official['items'])) != (str(round_no), level, 50):
        raise ValueError(post)
    answers = points = ''
    for i, ((num, answer, score), item) in enumerate(zip(rows, official['items']), 1):
        if num != i or item['qitemNo'] != i or item['score'] != score or score not in ('1', '2', '3'):
            raise ValueError((post, i, item))
        if (round_no, code, i, answer) == (63, 1, 42, '없음'):
            notice = json.loads((source / 'ps5-n4716').read_text())
            if '전원정답처리' not in re.sub(r'<[^>]+>|\s', '', notice['contentHtml']):
                raise ValueError(4716)
            answer = '*'
        elif item['answer'] != answer or answer not in list('12345' if code == 1 else '1234'):
            raise ValueError((post, i, answer, item))
        answers += answer
        points += score
    if sum(map(int, points)) != 100:
        raise ValueError(post)
    extra = {}
    for path in sorted(source.glob('ps5-n4???')):
        notice = json.loads(path.read_text())
        if notice['title'].startswith(f'제{round_no}회 '):
            extra.update(answerPublished=notice['writtenDate'],
                         reviewUrl=f"{HOST}/web/notice/list/{notice['pstUnqNo']}")
    return dict(exam=f'{data["writtenDate"][:4]}년 제{round_no}회 한국사능력검정시험',
                agency='국사편찬위원회',
                # The corrected advanced paper was posted ten days after the exam.
                examDate='2023-02-11' if round_no == 63 else data['writtenDate'], booklet=None,
                paperUrl=f'{HOST}/web/qbank/res/{post}', keyUrl=f'{HOST}/web/qbank/answer',
                paperSha256=digest(paper), answerSha256=digest(key),
                lookupUrl=f'{HOST}/api/site/exam/answers?odrId={round_no}&examKndCd={code}',
                subjects={level: answers}, points=points, choices=5 if code == 1 else 4, **extra)


def practice(source, round_no, code):
    """A round whose paper is only served question by question on the official practice pages."""
    folder = source / f'ps5-q{round_no}-{code}'
    lookup = source / f'ps5-a{round_no}-{code}'
    exam = json.loads((folder / 'qitems.json').read_text())
    listed = json.loads((folder / 'exams.json').read_text())
    entry, = [t for level in listed['levels'] if level['levelCode'] == str(code)
              for t in level['times'] if t['time'] == round_no]
    official = json.loads(lookup.read_text())
    level = exam['levelName']
    if (exam['time'], exam['levelCode'], official['odrNo'], official['examKndNm']) != (
            round_no, str(code), str(round_no), level) or level != {1: '심화', 3: '기본'}[code]:
        raise ValueError(round_no)
    answers = points = ''
    if not len(exam['qitems']) == len(official['items']) == 50:
        raise ValueError(round_no)
    for i, (item, key) in enumerate(zip(exam['qitems'], official['items']), 1):
        if (item['qitemNo'], item['answer'], str(item['points'])) != (key['qitemNo'], key['answer'], key['score']) \
                or key['qitemNo'] != i or key['answer'] not in list('12345' if code == 1 else '1234'):
            raise ValueError((round_no, i))
        answers += key['answer']
        points += key['score']
    if sum(map(int, points)) != 100:
        raise ValueError(round_no)
    # One digest for the paper: the SHA-256 of the 50 image digests in question order.
    images = ''.join(digest(folder / f'{i:02}.jpg') + '\n' for i in range(1, 51))
    return dict(exam=f'{entry["examDate"][:4]}년 제{round_no}회 한국사능력검정시험',
                agency='국사편찬위원회', examDate=entry['examDate'], booklet=None,
                paperUrl=f'{HOST}/practice/exams/{"advanced" if code == 1 else "basic"}/{round_no}',
                keyUrl=f'{HOST}/web/qbank/answer',
                paperSha256=hashlib.sha256(images.encode()).hexdigest(), answerSha256=digest(lookup),
                lookupUrl=f'{HOST}/api/site/exam/answers?odrId={round_no}&examKndCd={code}',
                subjects={level: answers}, points=points, choices=5 if code == 1 else 4)


def seoul():
    """Grade-seven papers set by Seoul itself; the final notice confirmed every provisional key."""
    review = json.loads((ROOT/'mobile/content/reviews/guide-localfinance.json').read_text())
    guide = json.loads((ROOT/'mobile/content/guidebooks/localfinance.json').read_text())
    files = {}
    for name in ('archive', 'final', 'notice'):
        source = review['originals'][0][name]
        files[name] = ROOT/source['path']
        if digest(files[name]) != source['sha256']:
            raise ValueError(name)
    notice = re.sub(r'<[^>]+>|\s', '', files['notice'].read_text())
    if '78개과목,1,560개문항' not in notice or '정답가안을최종정답으로확정' not in notice:
        raise ValueError('final notice')
    keys = {}
    with fitz.open(files['final']) as pdf:
        for page in pdf:
            for table in page.find_tables().tables:
                for row in table.extract():
                    cells = [re.sub(r'\s', '', c or '') for c in row]
                    if len(cells) >= 22 and cells[1] == 'A':
                        keys[cells[0]] = ''.join(cells[2:22])
    if len(keys) != 78 or any(not re.fullmatch('[1-4]{20}', v) for v in keys.values()):
        raise ValueError('Seoul keys')
    subjects = {}
    with zipfile.ZipFile(files['archive']) as archive:
        for member in archive.infolist():
            name = member.filename if member.flag_bits & 0x800 else member.filename.encode('cp437').decode('cp949')
            name = re.sub(r'\s', '', name.removesuffix('.pdf'))
            if '7급' not in name:
                continue
            # The papers are scans. Title, booklet A, question 20 and four choices were read on the page.
            title = name.split('(')[0]
            subjects[title] = keys[name]
    if len(subjects) != 47:
        raise ValueError('Seoul papers')
    # This one already has a guidebook with its own answer sheet.
    if subjects.pop('지방재정론') != review['answers']:
        raise ValueError('지방재정론')
    return dict(exam='2026년 제2회 서울시 7급 A책형', agency='서울특별시', examDate='2026-10-31',
                answerPublished='2026-11-13', booklet='A', paperUrl=guide['links'][0]['url'],
                keyUrl=guide['links'][1]['url'], paperSha256=digest(files['archive']),
                answerSha256=digest(files['final']), subjects=dict(sorted(subjects.items())), choices=4)


def build(source):
    sheets = []
    for year, pairs in POLICE.items():
        for i, pair in enumerate(pairs):
            sheets.append(police(source, year, 2-i, *pair))
        for file in sorted(source.glob('ps5-d52??'), reverse=True):
            if json.loads(file.read_text())['writtenDate'].startswith(str(year)):
                sheets.append(history(source, file))
    if len(sheets) != 40:
        raise ValueError('missing papers')
    # Only the basic paper of round 55 is still offered for 2020 and 2021.
    nine = [police_nine(source, *row) for row in POLICE_NINE]
    return [seoul(), *sheets, *nine, practice(source, 55, 3)]


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, default=ROOT/'data/originals/exam-sheets')
    parser.add_argument('--write', action='store_true')
    args = parser.parse_args()
    result = json.dumps(build(args.source), ensure_ascii=False, indent=2) + '\n'
    if args.write:
        TARGET.write_text(result)
    elif TARGET.read_text() != result:
        raise SystemExit('answer sheet mismatch')
    print(f'{len(json.loads(result))} official papers verified')
