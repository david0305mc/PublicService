"""Render verified HanNeungGeom originals as offline Flutter WebP assets."""
import argparse
from concurrent.futures import ProcessPoolExecutor
import hashlib
from io import BytesIO
import json
import runpy
from pathlib import Path

import fitz
from PIL import Image, ImageChops

verify = runpy.run_path(str(Path(__file__).with_name('verify-mobile-hann.py')))
content = verify['CONTENT']
folder = content / 'images/hann-offline'
width, height = verify['SCALE']


def export(row, source):
    number = row['round']
    basic = row['level'] == '기본'
    key = f"hann-{'basic' if basic else 'advanced'}-{number}"
    entries = {}
    frames = {}
    layouts = verify['read'](content / row['reading'])
    regions = row.get('boxes') or [[i, 0, 0, w, h] for i, (_, _, w, h) in enumerate(row['images'], 1)]
    windows = {}
    if not len(regions) == len(layouts) == len(row["transcript"]) == 50:
        raise ValueError(key)
    for box, layout, words in zip(regions, layouts, row['transcript']):
        start, end = layout[:2]
        # Shared passages have separate assets. Keep their short companion
        # questions intact for offline inspection. Tile captions stay with art.
        if end - start > 24:
            windows[tuple(box)] = (start, end if len(words) > 1 else box[4] - box[2])

    def save(box, image):
        name = key + '-' + '-'.join(map(str, box)) + '.webp'
        buffer = BytesIO()
        # The key identifies the source region. Match HannLayout in Flutter.
        if tuple(box) in windows:
            top, bottom = windows[tuple(box)]
            image = image.crop((0, top, image.width, bottom))
        # Only quantize strictly monochrome clips. Preserve even subtle map colors.
        r, g, b = image.split()
        if not ImageChops.difference(r, g).getbbox() and not ImageChops.difference(g, b).getbbox():
            gray = image.point([round(v / 17) * 17 for v in range(256)] * 3)
            gray.save(buffer, format='WEBP', lossless=True, method=6)
        else:
            image.save(buffer, format='WEBP', quality=75, method=6)
        data = buffer.getvalue()
        frames[name] = data
        entries[name] = [len(data), hashlib.sha256(data).hexdigest()]

    if 'images' in row:
        for n, (_, _, w, h) in enumerate(row['images'], 1):
            with Image.open(source / 'ps5-q55-3' / f'{n:02}.jpg') as image:
                save([n, 0, 0, w, h], image.convert('RGB'))
    else:
        if number >= 77:
            name = ('basic-' if basic else '') + str(number)
            path = verify['SOURCES'] / 'hann' / name / 'questions.pdf'
        else:
            post = row['paperUrl'].split('/')[-1]
            path = source / f'ps5-{post}-0.pdf'
        boxes = row['boxes'] + list(row['shared'].values())
        with fitz.open(path) as doc:
            for page in doc:
                matrix = fitz.Matrix(width / page.rect.width, height / page.rect.height)
                pix = page.get_pixmap(matrix=matrix)
                image = Image.frombytes('RGB', (pix.width, pix.height), pix.samples).resize((width, height))
                for box in boxes:
                    if box[0] == page.number + 1:
                        save(box, image.crop(box[1:]))
    # Store the individual WebP files in deterministic filename order.
    (folder / f'{key}.webp-pack').write_bytes(b''.join(frames[n] for n in sorted(frames)))
    print(key, len(entries), flush=True)
    return entries


def verified_export(row, source):
    verify['verify_source'](row, source, True)
    return export(row, source)


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--source', type=Path, default=verify['SOURCES'] / 'exam-sheets')
    args = cli.parse_args()
    folder.mkdir(parents=True, exist_ok=True)
    ledger = {}
    rows = verify['read'](content / 'hann-papers.json')
    with ProcessPoolExecutor(max_workers=4) as pool:
        for entries in pool.map(verified_export, rows, [args.source] * len(rows)):
            ledger.update(entries)
    (content / 'hann-offline.json').write_text(json.dumps(ledger, sort_keys=True, indent=2) + '\n')
