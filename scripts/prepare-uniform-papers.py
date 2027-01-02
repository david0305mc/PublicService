"""Verify the police/fire practice index against local sources. Never copy PDFs."""
import argparse
from hashlib import sha256
import json
from pathlib import Path
import re

import fitz

root = Path(__file__).resolve().parents[1]
content = root / 'mobile/content'
cli = argparse.ArgumentParser(description=__doc__)
cli.add_argument('--originals', type=Path, default=root / 'data/originals/exam-sheets')
cli.add_argument('--copies', type=Path, required=True)
cli.add_argument('--check', action='store_true')
args = cli.parse_args()
documents = {}
dates = {}


def read(path):
    return json.loads((content / path).read_text())


def verify(path, digest):
    if sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError(path)


def register(path, digest, url, label, date, subject, offset, rows, public=False):
    verify(path, digest)
    with fitz.open(path) as pdf:
        doc = documents.setdefault(digest, dict(name=label, date=date, sha=digest,
            bytes=path.stat().st_size, url=url, pages=len(pdf), sections=[]))
        headers = {p.number+1:p.get_text().strip()[:30] for p in pdf}
        pages = {}
        for number, printed in rows:
            page = printed + offset
            if not 1 <= page <= len(pdf):
                raise ValueError((path, page))
            header = headers[page]
            match = re.search(r'\d+', header)
            if not match or int(match[0]) != printed:
                raise ValueError((path, page, header, printed))
            pages[str(number)] = page
        doc['sections'].append(dict(subject=subject, public=public, pages=pages))


def final_answers(page, subject):
    text = page.get_text()
    if f'과목\n{subject}\n구분\n경력채용' not in text:
        raise ValueError(subject)
    pairs = re.findall(r'^(\d+)\n([1-4])$', text, re.M)
    answers = {int(n): choice for n, choice in pairs}
    if len(pairs) != 40 or set(answers) != set(range(1, 41)):
        raise ValueError((subject, pairs))
    return ''.join(answers[n] for n in range(1, 41))


def fire_special():
    # These sections share the original recruitment PDF with emergency care.
    guide = read('guidebooks/emergency.json')
    source, = read('reviews/guide-emergency.json')['originals']
    paper = source['paper']
    final = source['final']
    verify(root / paper['path'], paper['sha256'])
    verify(root / final['path'], final['sha256'])
    sheet = {k: guide[k] for k in ('exam', 'agency', 'examDate', 'answerPublished', 'booklet')}
    url = guide['links'][0]['url']
    sheet.update(paperUrl=url, keyUrl=url, paperSha256=paper['sha256'],
                 answerSha256=final['sha256'], choices=4, subjects={}, locations={})
    with fitz.open(root / paper['path']) as pdf, fitz.open(root / final['path']) as key:
        for subject, start, end, answer_page in [('화학개론', 29, 36, 4), ('컴퓨터일반', 37, 42, 5)]:
            if subject not in pdf[start+3].get_text():
                raise ValueError(subject)
            rows = []
            for printed in range(start, end+1):
                text = pdf[printed+3].get_text()
                for n in re.findall(r'^\s*(\d+)\.\s', text, re.M):
                    rows.append((int(n), printed))
            if [n for n, _ in rows] != list(range(1, 41)):
                raise ValueError((subject, rows))
            register(root / paper['path'], paper['sha256'], url, guide['exam'],
                     guide['examDate'], subject, 4, rows)
            sheet['subjects'][subject] = final_answers(key[answer_page-1], subject)
            slug = {'화학개론': 'chemistry', '컴퓨터일반': 'computer'}[subject]
            notes = read(f'paper-notes/fire-2026-{slug}.json')
            if (notes['subject'] != subject or notes['paperUrl'] != url or
                    notes['paperSha256'] != paper['sha256'] or notes['answerSha256'] != final['sha256'] or
                    [(q['number'], q['page']) for q in notes['items']] != rows or
                    ''.join(str(q['answer']) for q in notes['items']) != sheet['subjects'][subject]):
                raise ValueError(f'{subject} 해설과 공식 문제지·확정 답안 불일치')
            sheet['locations'][subject] = f'경채 문제지 {start}~{end}쪽 · 확정 답안 {answer_page}쪽'
    return sheet


for sheet in read('past-sheets.json'):
    if sheet['agency'] != '경찰청':
        continue
    if sheet['examDate'] < '2022':
        for link, digest in [('paperUrl','paperSha256'),('keyUrl','answerSha256')]:
            code = sheet[link].split('pstId=')[-1]
            verify(args.originals / ('ps5-' + code), sheet[digest])
        code = sheet['paperUrl'].split('pstId=')[-1]
        dates[code] = sheet['examDate']
        documents[code] = dict(name=sheet['exam'], date=sheet['examDate'], format='hwp',
            sections=[dict(subject=subject, count=len(key)) for subject,key in sheet['subjects'].items()])
        continue
    for link, digest in [('paperUrl','paperSha256'),('keyUrl','answerSha256')]:
        code = re.search(r'QANdx=(\d+)',sheet[link])[1]
        verify(args.originals / ('ps5-' + code), sheet[digest])
    code = re.search(r'QANdx=(\d+)', sheet['paperUrl'])[1]
    dates[code] = sheet['examDate']
    for kind, subject in [('constitution','헌법'),('criminal','형사법'),('science','경찰학')]:
        notes = read(f'paper-notes/police-{code}-{kind}.json')
        if notes['paperUrl'] != sheet['paperUrl'] or notes['subject'] != subject:
            raise ValueError(code)
        suffix, offset = '', 1
        name = sheet['exam']
        if code == '139902':
            suffix, offset = {'헌법':('',0),'형사법':('-cr',-4),'경찰학':('-s',-11)}[subject]
            name += ' ' + subject
        rows = [(q['number'],q['page']) for q in notes['items']]
        if [n for n,_ in rows] != [n for n,v in enumerate(sheet['subjects'][subject],1) if v!='-']:
            raise ValueError((code, subject))
        register(args.copies / f'ps5-read-{code}{suffix}.pdf', notes['readingCopySha256'],
                 notes['readingCopyUrl'], name, sheet['examDate'], subject, offset, rows)

for key in ['police2const','police2criminal','police2science','firetheory','firelaw','fireadmin','emergency']:
    guide = read(f'guidebooks/{key}.json')
    review = read(f'reviews/guide-{key}.json')
    for index, original in enumerate(review['originals']):
        for field in ('paper','final'):
            file = original[field]
            verify(root / file['path'], file['sha256'])
        public = key == 'firelaw' and index == 1
        if key.startswith('police'):
            file = review['readingCopy']
            url, name, offset = file['url'], guide['exam'], 1
        else:
            file = original['paper']
            url = guide['links'][0]['url']
            special = (key in ('firelaw','emergency') and not public) or (key == 'firetheory' and index == 1)
            name, offset = ('2026 소방 경채',4) if special else ('2026 소방 공채',2)
        rows = []
        for q in guide['items']:
            if public and q['number'] not in guide['publicNumbers']:
                continue
            pattern = r'공채 (\d+)쪽' if public else r'(\d+)쪽'
            rows.append((q['number'], int(re.search(pattern, q['summary'])[1])))
        if key == 'emergency':
            # Already graded on the answer sheet. Include the four missing PDF
            # locations without adding an explanation or changing the answer.
            pages = {5: 20, 16: 23, 20: 24, 30: 26}
            with fitz.open(root / original['final']['path']) as final:
                answers = final_answers(final[2], guide['subject'])
            for held in guide['pending']:
                n = held['number']
                if held['officialAnswer'] != int(answers[n-1]):
                    raise ValueError(held)
                rows.append((n, pages[n]))
            rows.sort()
        register(root / file['path'], file['sha256'], url, name, guide['examDate'],
                 guide['subject'], offset, rows, public)

fire_sheet = fire_special()

# Keep exam-date answers intact. Surface existing editorial cautions at review.
for line in [line for name in ('police-choice-notes','police-nine-notes')
             for line in (content / f'reviews/{name}.md').read_text().splitlines()]:
    if line.startswith('## '):
        code = re.search(r'게시물 (\d+)', line)[1]
    elif line.startswith('### ') and ' — ' in line:
        subject = line.split()[1]
        section = next(s for doc in documents.values() for s in doc['sections']
                       if s['subject']==subject and doc['date'] == dates[code])
    elif line.startswith('- '):
        category = line[2:]
    elif line.startswith('  - ') and category in ('시험 뒤 변경','검토 대기'):
        number, text = line[4:].split('번: ', 1)
        if not (number in section.get('pages', {}) or 1 <= int(number) <= section.get('count', 0)):
            raise ValueError(line)
        section.setdefault('alerts', {}).setdefault(number, []).append(category + ' · ' + text)

for filename, payload in [
    ('uniform-papers.json', sorted(documents.values(), key=lambda d: d['date'], reverse=True)),
    ('fire-sheets.json', [fire_sheet]),
]:
    output = content / filename
    data = json.dumps(payload, ensure_ascii=False, indent=2) + '\n'
    if args.check:
        if output.read_text() != data:
            raise ValueError(f'stale index: {filename}')
    else:
        output.write_text(data)
print(len(documents), 'verified documents')
