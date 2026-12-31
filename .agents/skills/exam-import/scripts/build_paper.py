"""새 9급 시험지만 원본에서 만들고 앱 자료를 갱신한 뒤 기존 문항이 그대로인지 확인한다.

사용: .venv/bin/python build_paper.py regional9-2021-history [...]
이름은 mobile/content/reviews/nine-<이름>.json 검토 원장과 같다.
"""
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(subprocess.check_output(['git', 'rev-parse', '--show-toplevel'], text=True).strip())
slugs = sys.argv[1:]
if not slugs:
    sys.exit(__doc__)
reviews = {s: json.loads((ROOT/f'mobile/content/reviews/nine-{s}.json').read_text()) for s in slugs}

sys.path.insert(0, str(ROOT/'scripts'))
path = ROOT/'scripts/prepare-mobile-nine-history.py'
source = path.read_text().split("if __name__ == '__main__':")[0]
loop = "    for review in sorted((ROOT/'mobile/content/reviews').glob('nine-*.json')):"
if source.count(loop) != 1:
    sys.exit('생성 스크립트의 구조가 바뀌었다. scripts/prepare-mobile-nine-history.py를 직접 실행한다.')
source = source.replace(loop, loop + f"""
        if review.stem[5:] not in {slugs!r}:
            files.add(DEST/review.name[5:])
            continue""")
space = {'__name__': 'exam_import', '__file__': str(path)}
exec(compile(source, str(path), 'exec'), space)
space['main'](False)
for command in ('mobile:images', 'mobile:content'):
    subprocess.run(['npm', 'run', '-s', command], cwd=ROOT, check=True)
for name in ('mobile_nine_audit', 'mobile_subject_gaps', 'mobile_exam_coverage'):
    subprocess.run([sys.executable, f'scripts/{name}.py'], cwd=ROOT, check=True, stdout=subprocess.DEVNULL)

ledger = 'mobile/content/ledger.json'
old = json.loads(subprocess.check_output(['git', 'show', 'HEAD:'+ledger], cwd=ROOT))['questions']
new = json.loads((ROOT/ledger).read_text())['questions']
ids = {f"official-{r['year']}-{r['examType']}-{r['subjectId']}-" for r in reviews.values()}
mine = lambda i: any(i.startswith(p) and i[len(p):].isdigit() for p in ids)
changed = [i for i in old if not mine(i) and new.get(i) != old[i]]
stray = [i for i in new if i not in old and not mine(i)]
if changed or stray:
    sys.exit(f'다른 문항이 바뀌었다: {(changed + stray)[:10]}')
for slug, r in reviews.items():
    p = f"official-{r['year']}-{r['examType']}-{r['subjectId']}-"
    held = {v['number'] for v in r.get('pending', [])}
    want = {f'{p}{n:02}' for n in range(1, len(r['answers'])+1) if n not in held}
    got = {i for i in new if i.startswith(p) and i[len(p):].isdigit()}
    if want != got:
        sys.exit(f'{slug} 수록 번호가 다르다: {sorted(want ^ got)}')
    print(slug, len(got), '수록', len(held), '보류')
print('기존', len(old), '문항 확인, 총', len(new), '문항')
