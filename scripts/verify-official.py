"""Optional content audit: pip install pymupdf; python scripts/verify-official.py.

Compare question and option text against the bundled official PDFs, ignoring
only whitespace (web line reflow), and compare all answers with the final PDF.
No network access or source modifications are performed.
"""
import json
import re
from pathlib import Path
import fitz

ROOT = Path(__file__).resolve().parent.parent
source = (ROOT / 'src/official-questions.js').read_text()
rows = json.loads(source.split('export const OFFICIAL_QUESTIONS = ', 1)[1].rstrip().removesuffix(';'))
normalize = lambda value: re.sub(r'\s+', '', value)
answer_doc = fitz.open(ROOT / 'public/exams/national-2025-answers.pdf')
answer_text = '\n'.join(page.get_text(sort=True) for page in answer_doc)

key = json.loads((ROOT / 'data/official-answer-keys.json').read_text())
subjects = {'law': '행정법총론', 'admin': '행정학개론', 'korean': '국어', 'english': '영어'}
for subject_id, name in subjects.items():
    matches = [line.split()[3:] for line in answer_text.splitlines()
               if line.split()[1:3] == [name, key['booklet']]]
    # Reject ambiguous rows and unusual answers for manual review.
    assert len(matches) == 1 and len(matches[0]) == 20, name
    assert all(n in ('1', '2', '3', '4') for n in matches[0]), name
    answers = list(map(int, matches[0]))
    assert answers == key['answers'][subject_id], name
    if subject_id in ('korean', 'english'):
        print(f'{name}: 최종정답 20개 일치')
        continue
    doc = fitz.open(ROOT / f'public/exams/national-2025-{subject_id}.pdf')
    columns = []
    for page in doc:
        for box in [(0, 45, page.rect.width / 2, page.rect.height),
                    (page.rect.width / 2, 45, page.rect.width, page.rect.height)]:
            columns.append(page.get_text(clip=fitz.Rect(*box), sort=True))
    parts = re.split(r'(?m)^\s*(\d{1,2})\.\s+', '\n'.join(columns))
    assert len(parts) == 41
    paper = [q for q in rows if q['subjectId'] == subject_id]
    assert len(paper) == 20
    for i, q in enumerate(paper):
        assert q['number'] == i + 1
        text = parts[2 * i + 2]
        segments = re.split('[①②③④]', text)
        assert len(segments) == 5
        assert normalize(q['prompt']) == normalize(segments[0]), q['id']
        for actual, expected in zip(q['options'], segments[1:]):
            assert normalize(actual) == normalize(expected), q['id']
        assert q['answer'] + 1 == answers[i], q['id']
    print(f'{name}: 20문항 원문·보기·최종정답 일치')
print('텍스트 원문 대조 완료: 40문항')

# Independently locate the subject row in each final key, including the
# split heading for local public administration (지방행정 포함).
import subprocess

paper_keys = json.loads((ROOT / 'data/paper-keys.json').read_text())
subjects.update(history='한국사',education='교육학개론',publiclaw='행정법',publicadmin='행정학')
for exam, table in paper_keys.items():
    pdf = ROOT / f'public/exams/{exam}-answers.pdf'
    pages = subprocess.check_output(['pdftotext', '-layout', str(pdf), '-']).decode().split('\f')
    count = 25 if exam.startswith('national7') else 20
    for subject_id, row in table.items():
        name = subjects[subject_id]
        page = pages[row['page'] - 1]
        pattern = rf'\s{name}\s+(?:(?:33|35)\s+)?([가나ⒶⒷⒹABCD])((?:\s+(?:[1-4]|없음)){{{count}}}) *$'
        matches = re.findall(pattern, page, re.MULTILINE)
        assert len(matches) == 1, (exam, name)
        booklet, values = matches[0]
        assert booklet.replace('Ⓐ', 'A').replace('Ⓑ', 'B').replace('Ⓓ', 'D') == row['booklet']
        assert [None if v=='없음' else int(v) for v in values.split()] == row['answers'], (exam, name)
    print(f'{exam}: {len(table)}과목 최종정답 {count*len(table)}개 일치')
