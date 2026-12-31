"""rebuild.py I N: 9급 시험지의 I번째 조각을 원본에서 다시 만들어 저장본과 비교한다. 파일은 쓰지 않는다."""
import json
import runpy
import sys
from pathlib import Path

sys.path.insert(0, 'scripts')
part, parts = map(int, sys.argv[1:])
build = runpy.run_path('scripts/prepare-mobile-nine-history.py')['build']
stored = {a['path']: a for a in json.loads(Path('mobile/content/assets.json').read_text())['images']}
files = sorted(Path('mobile/content/reviews').glob('nine-*.json'), key=lambda f: -f.stat().st_size)[part::parts]
bad = 0
for file in files:
    try:
        rows, images = build(json.loads(file.read_text()), check=True)
        if any(stored.get(a['path']) != a for a in images):
            raise ValueError('그림 원장 불일치')
        saved = json.loads(Path('mobile/content/nine-history', file.name[5:]).read_text())['questions']
        if json.loads(json.dumps(rows)) != saved:
            raise ValueError('저장된 문항과 다름')
    except Exception as error:
        bad += 1
        print('BAD', file.name, type(error).__name__, str(error)[:300])
print('RESULT', part, '확인', len(files), '불일치', bad)
sys.exit(bool(bad) or not files)
