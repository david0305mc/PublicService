"""Optional content audit: pip install pymupdf; python scripts/verify-official.py.

Compare question and option text against the bundled official PDFs, ignoring
only whitespace (web line reflow), and compare all answers with the final PDF.
No network access or source modifications are performed.
"""
import json
import re
from pathlib import Path
import fitz
from official_rows import read_row

ROOT = Path(__file__).resolve().parent.parent
source = (ROOT / 'src/official-questions.js').read_text(encoding='utf-8')
rows = json.loads(source.split('export const OFFICIAL_QUESTIONS = ', 1)[1].rstrip().removesuffix(';'))
normalize = lambda value: re.sub(r'\s+', '', value)
answer_doc = fitz.open(ROOT / 'public/exams/national-2025-answers.pdf')
answer_text = '\n'.join(page.get_text(sort=True) for page in answer_doc)

key = json.loads((ROOT / 'data/official-answer-keys.json').read_text(encoding='utf-8'))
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

paper_keys = json.loads((ROOT / 'data/paper-keys.json').read_text(encoding='utf-8'))
total = 0
for exam, table in paper_keys.items():
    for subject_id, row in table.items():
        office = subject_id == 'education' and exam in {f'local-{year}' for year in range(2019, 2023)}
        filename = exam + ('-education' if office else '') + '-answers.pdf'
        pdf = ROOT / 'public/exams' / filename
        assert read_row(pdf, subject_id, row['booklet']) == row, (exam, subject_id)
        total += len(row['answers'])
    print(f'{exam}: {len(table)}과목 책형·쪽수·최종정답 일치')
print(f'전체 {total}문항 최종정답 일치')
