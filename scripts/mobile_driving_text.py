"""Compare Korean text-only single-choice rows against the pinned KOROAD bank.

Review files are the authoring source. The PDF is local-only and required for
verification, never for a Flutter build from the committed records.
"""
import argparse
import json
import re
from pathlib import Path

import fitz

if __package__:
    from .mobile_driving_audit import KEY, ROOT, PDF, OUTPUT, build
else:
    from mobile_driving_audit import KEY, ROOT, PDF, OUTPUT, build

DIRECTORY = ROOT / 'mobile/content/driving'
# The photo, illustration, sign and video sections need separate media review.
MEDIA = set(range(681, 1001))


def normalize(text):
    return ' '.join(text.split())


def parse(doc, audit):
    rows = {}
    for page, sheet in enumerate(doc, 1):
        text = sheet.get_text()
        pos = 0
        for key in KEY.finditer(text):
            n = len(rows) + 1
            num, refpage, count, digits, mode = audit['rows'][n-1]
            if (n, page) != (num, refpage):
                raise ValueError(f'{n} source page changed')
            body = re.split(rf'(?m)^[ \t]*{n}\.(?!\d)', text[pos:key.start()])[-1]
            pos = key.end()
            if n in MEDIA or mode != 'one':
                rows[n] = None
                continue
            body = body.replace('ⓛ', '①').strip()
            # Page 337 renders both quotation marks with the same private code.
            if n == 1012:
                body = body.replace('\uf000DOT YO A1 BC 2726\uf000', '“DOT YO A1 BC 2726”')
            if re.search(r'[\ue000-\uf8ff\ufffd]', body):
                raise ValueError(f'{n} unresolved PDF glyph')
            if not body.endswith('■') or key[1] != digits or count != 4:
                raise ValueError(f'{n} malformed body or answer')
            prompt, *options = map(normalize, re.split('[①②③④]', body[:-1]))
            if not prompt or len(options) != 4 or not all(options):
                raise ValueError(f'{n} malformed question')
            rows[n] = dict(number=n, page=page, prompt=prompt, options=options,
                           answer=int(digits))
    return {n: q for n, q in rows.items() if q}


def verify(source, documents):
    seen = set()
    for data in documents:
        for q in data['items']:
            n = q['number']
            if n in seen or n not in source:
                raise ValueError(f'{n}: duplicate or ineligible question')
            seen.add(n)
            for k, value in source[n].items():
                actual = q[k]
                if k in ('options', 'prompt'):
                    a = [actual] if k == 'prompt' else actual
                    b = [value] if k == 'prompt' else value
                    actual = [x.replace(' ', '') for x in a]
                    value = [x.replace(' ', '') for x in b]
                if actual != value:
                    raise ValueError(f'{n}: original {k} differs')
            if len(q['explanation']) < 15 or len(set(q['choiceNotes'])) != 4 or len(q['choiceNotes']) != 4:
                raise ValueError(f'{n}: incomplete review')
    return seen


def load_source():
    audit = build()
    if audit != json.loads(OUTPUT.read_text(encoding='utf8')):
        raise ValueError('stored edition does not match source')
    with fitz.open(ROOT / PDF) as doc:
        return parse(doc, audit)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--preview', type=Path)
    args = parser.parse_args()
    source = load_source()
    if args.preview:
        with args.preview.open('x', encoding='utf8') as stream:
            json.dump(source, stream, ensure_ascii=False, indent=2)
    documents = [json.loads(p.read_text(encoding='utf8')) for p in sorted(DIRECTORY.glob('*.json'))]
    seen = verify(source, documents)
    print(f'KOROAD eligible {len(source)}, reviewed {len(seen)}')
