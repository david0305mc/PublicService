"""Rebuild the practice supplement from the pinned Korean PDF and reviewed scenes."""
import argparse
import json
import re

import fitz

from mobile_driving_audit import ROOT, PDF, KEY, build

CONTENT = ROOT / 'mobile/content'
SOURCE = ROOT / PDF
OUT = CONTENT / 'driving-extra.json'
REVIEWS = CONTENT / 'reviews'


def extract():
    audit = build()
    rows = []
    with fitz.open(SOURCE) as doc:
        for page, sheet in enumerate(doc, 1):
            text = sheet.get_text()
            pos = 0
            for key in KEY.finditer(text):
                n, ref, count, digits, mode = audit['rows'][len(rows)]
                body = re.split(rf'(?m)^[ \t]*{n}\.(?!\d)', text[pos:key.start()])[-1]
                pos = key.end()
                end = re.split(rf'(?m)^[ \t]*{n+1}\.(?!\d)', text[pos:])[0]
                explanation = re.sub(r'^\s*■?\s*해설\s*[：:]?', '', end)
                body = body.replace('ⓛ', '①').strip().removesuffix('■')
                if n == 1012:
                    body = body.replace('\uf000DOT YO A1 BC 2726\uf000', '“DOT YO A1 BC 2726”')
                prompt, *options = [' '.join(x.split()) for x in re.split('[①②③④⑤]', body)]
                options[-1], *context = map(str.strip, options[-1].split('■'))
                if n == 931:
                    options[-1] = options[-1].removesuffix(' A B')
                answers = list(map(int, digits))
                if (ref != page or count != len(options) or len(set(answers)) != len(answers)
                        or not all(1 <= x <= count for x in answers)):
                    raise ValueError(n)
                kind = ('사진형' if 681 <= n <= 780 else '일러스트형' if 781 <= n <= 865
                        else '안전표지형' if 866 <= n <= 965 else '동영상형' if 966 <= n <= 1000
                        else '문장형')
                rows.append(dict(number=n, page=page, kind=kind, mode=mode, points=None, context=context,
                                 prompt=prompt, options=options, answers=answers,
                                 explanation=' '.join(explanation.split())))
    return rows


def practice(rows):
    videos = json.loads((REVIEWS / 'driving-video.json').read_text())
    links = re.findall(r'\((https://www.safedriving.or.kr/subExamBoard/selectSubExamBoardMovie.do\?[^)]+)\)',
                       (REVIEWS / 'driving-ko-coverage.md').read_text())
    if (len(videos) != 35 or len(set(links)) != 35 or
            len({v['sha256'] for v in videos}) != 35 or len({v['scene'] for v in videos}) != 35):
        raise ValueError('missing or duplicated video review')
    reviews = json.loads((REVIEWS / 'driving-key-review.json').read_text())
    by_number = {r['number']: r for r in reviews}
    if len(by_number) != len(reviews):
        raise ValueError('duplicate source review')
    result = []
    seen = set()
    for q in rows:
        n = q['number']
        signature = (q['prompt'], *q['options'])
        if (not all(signature) or len(set(q['options'])) != len(q['options'])
                or (not q['explanation'] and n != 964)
                or re.search(r'[\ue000-\uf8ff\ufffd]', str(q))):
            raise ValueError(f'{n}: incomplete source')
        if n in by_number:
            review = by_number.pop(n)
            if (review['page'] != q['page'] or review['key'] != ''.join(map(str, q['answers']))
                    or not review['note'].strip() or not review['source'].startswith('https://')):
                raise ValueError(f'{n}: review differs from PDF')
            # Retain the raw audit mode. The PDF for 738 omits the choice count.
            q = dict(q, sourceNote=review['note'], reviewUrl=review['source'],
                     mode='both' if n == 738 else q['mode'])
        elif q['mode'] == 'hold' or (q['kind'] == '문장형' and q['mode'] != 'both'):
            continue
        if q['kind'] == '동영상형':
            v = videos[n - 966]
            if (v['number'] != n or v['url'] != links[n - 966]
                    or not re.fullmatch('[a-f0-9]{64}', v['sha256'])):
                raise ValueError(f'{n}: video mapping')
            if v['hold']:
                continue
            scene = v['scene']
            if (len(scene) < 45 or re.search('정답|오답|[①-⑤]|해야|위반|위험|[1-5]번', scene)
                    or any(len(option) > 12 and option in scene for option in q['options'])):
                raise ValueError(f'{n}: scene review required')
            q = dict(q, scene=scene, url=v['url'])
            if v.get('sourceNote'):
                q['sourceNote'] = v['sourceNote']
        if signature in seen:
            raise ValueError(f'{n}: duplicate question')
        seen.add(signature)
        result.append(q)
    if by_number:
        raise ValueError('unknown reviewed question number')
    return result


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--write', action='store_true')
    args = parser.parse_args()
    rows = extract()
    items = practice(rows)
    payload = json.dumps(items, ensure_ascii=False, separators=(',', ':')).replace('},{', '},\n{') + '\n'
    if args.write:
        SOURCE.with_suffix('.json').write_text(json.dumps(rows, ensure_ascii=False, indent=2))
        OUT.write_text(payload)
    elif OUT.read_text() != payload:
        raise SystemExit('Practice content differs from reviewed PDF or video text')
    print(len(rows), 'source rows', len(items), 'practice items',
          sum('scene' in q for q in items), 'scenes')
