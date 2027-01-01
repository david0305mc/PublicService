"""Render verified HanNeungGeom originals as offline Flutter WebP assets."""
import argparse
import hashlib
from io import BytesIO
import json
import runpy
from pathlib import Path

import fitz
from PIL import Image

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

    def save(box, image):
        name = key + '-' + '-'.join(map(str, box)) + '.webp'
        buffer = BytesIO()
        image.save(buffer, format='WEBP', quality=91, method=4)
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


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--source', type=Path, default=verify['SOURCES'] / 'exam-sheets')
    args = cli.parse_args()
    folder.mkdir(parents=True, exist_ok=True)
    ledger = {}
    for row in verify['read'](content / 'hann-papers.json'):
        verify['verify_source'](row, args.source, True)
        ledger.update(export(row, args.source))
    (content / 'hann-offline.json').write_text(json.dumps(ledger, sort_keys=True, indent=2) + '\n')
