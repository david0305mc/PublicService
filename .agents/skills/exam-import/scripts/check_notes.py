"""검토 원장의 해설을 살핀다. 형식만 보며 내용이 맞는지는 판단하지 못한다.

사용: .venv/bin/python check_notes.py mobile/content/reviews/nine-....json [...]
"""
import collections
import json
import re
import sys

flat = lambda s: re.sub(r'[\s.,·‘’“”]', '', s)
bad = 0
seen = collections.defaultdict(list)


def report(where, why, text=''):
    global bad
    bad += 1
    print(where, why, text[:100])


if len(sys.argv) < 2:
    sys.exit(__doc__)
for file in sys.argv[1:]:
    r = json.load(open(file, encoding='utf8'))
    held = {v['number'] for v in r.get('pending', [])}
    numbers = [q['number'] for q in r['solutions']]
    for n in range(1, len(r['answers'])+1):
        if n not in held and numbers.count(n) != 1:
            report(f'{file} {n}번', '해설이 없거나 겹친다')
    for k in ('expertReviewed', 'currentStandardReviewed'):
        if r.get(k) is not False:
            report(file, k, '실제로 검토하지 않았으면 false여야 한다')
    for q in r['solutions']:
        where = f"{file.split('/')[-1]} {q['number']}번"
        notes = q.get('choiceNotes') or []
        count = len(q.get('options') or []) or 4
        if len(notes) != count:
            report(where, f'선지 {count}개, 해설 {len(notes)}개')
        if len((q.get('summary') or '').strip()) < 15:
            report(where, '핵심 해설이 없거나 짧다')
        choices = [flat(o) for o in q.get('options') or [] if isinstance(o, str)]
        for i, note in enumerate(notes, 1):
            seen[note.strip()].append(f'{where} {i}')
            if len(note.strip()) < 8:
                report(where, f'{i}번 해설이 짧다', note)
            if len(note) > 150:
                report(where, f'{i}번 해설이 길다({len(note)}자)')
            if len(flat(note)) > 9 and flat(note) in choices:
                report(where, f'{i}번 해설이 선지를 되풀이한다', note)
same = {n: p for n, p in seen.items() if len(p) > 1}
for note, places in same.items():
    print('참고 같은 해설', ', '.join(places), note[:100])
print('고칠 항목', bad, '· 다시 읽어 볼 같은 해설', len(same))
sys.exit(bool(bad))
