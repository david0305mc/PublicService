"""Rebuild app-only grade-seven readings from verified official originals."""
import argparse
from functools import lru_cache
import json

import fitz

from mobile_seven_history import ARCHIVES, SHEETS, canonical, paper_files
from seven_art import Strips
from seven_layout import ink, regions, scans
from seven_originals import digest, hwp, split
from seven_reading import convert, validate

ROOT = SHEETS.parent
OUTPUT = ROOT/'seven-reading'
ART = ROOT/'images/seven'
LEDGER = ROOT/'reviews/seven-layout'
PROOF = json.loads((ROOT/'reviews/seven-originals.json').read_text())['files']


def write(path, data):
    text = json.dumps(data, ensure_ascii=False, separators=(',', ':'))+'\n'
    if not path.exists() or path.read_text() != text:
        path.write_text(text)


def digital(doc, checksum, count, choices):
    data = (ARCHIVES/'reading'/(PROOF[checksum]['hwpSha256']+'.hwp')).read_bytes()
    if digest(data) != PROOF[checksum]['hwpSha256']:
        raise ValueError('한글 본문 해시 불일치')
    source = split(list(hwp(data)), count)
    if len(source) != count:
        raise ValueError('한글 문항 수 불일치')

    @lru_cache(maxsize=4)
    def frame(index):
        return ink(doc[index])

    areas, columns = regions(doc, count, lambda page: frame(page.number))
    art = Strips(ART, doc, checksum)
    shared = {}
    for label, boxes in areas.items():
        if isinstance(label, tuple):
            start, end = label
            assert 1 <= start < end <= count
            ids = art.add(boxes, 'passage')
            for n in range(start, end+1):
                assert n not in shared
                shared[n] = ids
    result = {}
    if 'notice' in areas:
        result['notice'] = art.add(areas['notice'], 'notice')
    items = []
    for n, text in source.items():
        item, boxes = convert(n, text, choices, areas, columns, frame)
        validate(n, item, boxes, areas, columns)
        if n in shared:
            item['shared'] = shared[n]
        if boxes:
            item['art'] = art.add(boxes, 'material' if 'options' in item else 'withChoices')
        items.append(item)
    art.flush()
    result.update(items=items, images=art.images, heights=[a['height'] for a in art.ledger])
    return result, art.ledger


def build(sheet):
    key = sheet['paperSha256']
    local = sheet['agency'] == '서울특별시'
    papers = {}
    ledger = {}
    names = {canonical(k): k for k in sheet['subjects']}
    for label, name, data in paper_files(sheet):
        if label not in names:
            continue
        sub = names[label]
        checksum = digest(data)
        with fitz.open(stream=data, filetype='pdf') as doc:
            info = dict(sha=checksum, pages=len(doc), name=name, bytes=len(data))
            if local:
                clips, notice = scans(doc, checksum)
                info.update(items=[dict(region=box, page=box[0]) for box in clips])
                if notice:
                    info['instructions'] = notice
            else:
                reading, strips = digital(doc, checksum, len(sheet['subjects'][sub]), sheet['choices'])
                info.update(reading)
                ledger[checksum] = strips
            papers[sub] = info
    assert set(papers) == set(sheet['subjects'])
    write(OUTPUT/(key[:16]+'.json'), dict(paperSha256=key, answerSha256=sheet['answerSha256'],
                                         subjects=papers))
    if not local:
        write(LEDGER/(key[:16]+'.json'), dict(paperSha256=key, renderDpi=216,
                                             format='WebP lossless', files=ledger))
    print(sheet['exam'], len(papers), sum(len(v) for v in ledger.values()), flush=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--paper-sha', help='검증된 원본 ZIP SHA-256 앞부분')
    args = parser.parse_args()
    for dest in (OUTPUT, ART, LEDGER):
        dest.mkdir(parents=True, exist_ok=True)
    selected = [s for s in json.loads(SHEETS.read_text())
                if s['paperSha256'].startswith(args.paper_sha or '')]
    if not selected:
        parser.error('해당 시험 없음')
    for sheet in selected:
        build(sheet)


if __name__ == '__main__':
    main()
