"""Verify 2026 regular police answer tables using public HWP preview text only."""
import argparse
import hashlib
import json
import re
from pathlib import Path

import olefile

ROOT = Path(__file__).resolve().parents[1]
SUBJECTS = ('헌법', '형사법', '경찰학')
NOTICE = 'https://public.jinhakapply.com/PoliceV2/Notice/View.aspx?CurrentPage=1&QANdx={}&CategoryID=9'


def read_keys(text, session):
    lines = [line for line in text.splitlines() if line.strip()]
    if len(lines) != 42 or f'{session}차' not in lines[0] or '공채' not in lines[0]:
        raise ValueError('wrong answer table')
    titles = re.findall(r'<([^<>]+)>', lines[1])
    subjects = list(SUBJECTS) + (['범죄학'] if session == 2 else [])
    if titles[-len(subjects):] != subjects:
        raise ValueError('column order')
    result = dict.fromkeys(SUBJECTS, '')
    for n, line in enumerate(lines[2:], 1):
        cells = re.findall(r'<([^<>]*)>', line)
        if cells[0] != str(n):
            raise ValueError('row number')
        values = [x for x in cells[1:] if x]
        # The first row below the 20-question columns includes blank cells.
        columns = subjects if n <= 20 else subjects[1:3]
        if len(values) != len(columns):
            raise ValueError(f'column count at {n}')
        for subject, choice in zip(columns, values):
            if subject in result:
                result[subject] += str(list('①②③④').index(choice) + 1)
    return result


def build(session):
    first, second = (140915, 140917) if session == 1 else (141039, 141042)
    label = 'corrected' if session == 1 else 'final'
    files, previews = {}, {}
    for name in ['questions', 'preliminary', label]:
        path = Path('data/originals/police') / str(session) / f'{name}.hwp'
        raw = (ROOT / path).read_bytes()
        files[name] = dict(path=path.as_posix(), sha256=hashlib.sha256(raw).hexdigest())
        with olefile.OleFileIO(ROOT / path) as ole:
            previews[name] = ole.openstream('PrvText').read().decode('utf-16le').strip()
    if f'제{session}차 경찰공무원(순경)' not in previews['questions']:
        raise ValueError('wrong paper')
    if '가답안' not in previews['preliminary'] or ('가답안' in previews[label]) != (session == 1):
        raise ValueError('unexpected publication status')
    initial = read_keys(previews['preliminary'], session)
    keys = read_keys(previews[label], session)
    changes = [[subject, n, int(a), int(b)] for subject in SUBJECTS
               for n, (a, b) in enumerate(zip(initial[subject], keys[subject]), 1) if a != b]
    return dict(agency='경찰청', exam='순경 일반공채(101경비단 포함)', session=session,
                examDate='2026-03-14' if session == 1 else '2026-08-22',
                answerPublished=None if session == 1 else '2026-08-24',
                booklet=None, paperUrl=NOTICE.format(first), keyUrl=NOTICE.format(second),
                originals=files, finalAnswerConfirmed=session == 2, redistributionConfirmed=False,
                status='정정 가답안 · 최종 공고 확인 전 사용 보류' if session == 1 else '최종 답안',
                method='공식 HWP 공개 미리보기(PrvText)의 40개 행에서 공채 세 과목만 대조했다. 문제 본문은 포함하지 않는다.',
                changesFromPreliminary=changes, answers=keys)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('session', type=int, choices=[1, 2])
    parser.add_argument('--write', action='store_true')
    args = parser.parse_args()
    audit = build(args.session)
    path = ROOT / f'mobile/content/reviews/police-2026-{args.session}-source.json'
    if args.write:
        path.write_text(json.dumps(audit, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    elif json.loads(path.read_text(encoding='utf-8')) != audit:
        raise SystemExit('police audit mismatch')
    print(audit['status'], audit['changesFromPreliminary'], audit['answers'])


if __name__ == '__main__':
    main()
