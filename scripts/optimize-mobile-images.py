#!/usr/bin/env python3
"""Create smaller copies of the reviewed images for the app bundle.

Originals and their names never change, because image paths are part of the
grading hash. The copies and their ledger are committed so that every build
bundles the same bytes. Run again after adding images; --check verifies the
stored copies against the originals without encoding anything.
"""
import argparse
from concurrent.futures import ProcessPoolExecutor
import hashlib
import io
import json
import os
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
LEDGER = ROOT / 'mobile/content/app-images.json'
COPIES = ROOT / 'mobile/content/app-images'
GRAY, PHOTO, LARGE = 'gray-16-lossless', 'photo-q85', 'photo-1600-q80'
# Photographs reviewed side by side. Lossless WebP suits them badly.
LARGE_PHOTOS = {
    # 2024 local grade nine, construction 7 (exposed rafters).
    'b5dd0e2d23177ede858ca3533a276f2f658bbc3afae275fdce99f1af8cbd892e',
    'ca56fdb65efdb0156793bc2090a9d7f1789b85e157cb43e252ead7b364edc3bb',
}
LEVELS = [round(round(value / 17) * 17) for value in range(256)]


def sha(data):
    return hashlib.sha256(data).hexdigest()


def sources():
    """Same precedence as mobile-content-source.mjs: frozen web images first."""
    found = {}
    for ledger, base in [('data/assets.json', 'public'), ('mobile/content/realtor-assets.json', 'mobile/content'),
                         ('mobile/content/assets.json', 'mobile/content')]:
        for entry in json.loads((ROOT / ledger).read_text())['images']:
            found.setdefault(entry['path'], (ROOT / base / entry['path'], entry['sha256']))
    return found


def is_lossless(data):
    return b'VP8L' in (data[12:16], data[30:34])


def is_gray(image):
    red, green, blue = image.split()
    return red.tobytes() == green.tobytes() == blue.tobytes()


def is_photo(image):
    """Colour covers at least a tenth of the picture."""
    colours = image.getcolors(1 << 24)
    plain = sum(n for n, colour in colours if max(colour) - min(colour) <= 16)
    return plain < .9 * image.width * image.height


def method_for(path, digest, data, image):
    if digest in LARGE_PHOTOS:
        return LARGE
    if not is_lossless(data):
        return None
    if is_gray(image):
        return GRAY
    # Other colour images keep their pixels: fewer levels leave colour fringes.
    return PHOTO if path.startswith('images/hann/') and is_photo(image) else None


def encode(image, method):
    output = io.BytesIO()
    if method == GRAY:
        image.point(LEVELS * 3).save(output, 'WEBP', lossless=True, quality=100, method=4)
    elif method == PHOTO:
        image.save(output, 'WEBP', quality=85, method=6)
    else:
        size = (1600, round(image.height * 1600 / image.width))
        image.resize(size, Image.Resampling.LANCZOS).save(output, 'WEBP', quality=80, method=6)
    return output.getvalue()


def problem(original, copy, method):
    """Why `copy` is not a faithful smaller version of `original`, or None."""
    if method == GRAY:
        same = copy.size == original.size and copy.tobytes() == original.point(LEVELS * 3).tobytes()
        return None if same else 'gray levels differ'
    width = 1600 if method == LARGE else original.width
    return None if copy.size == (width, round(original.height * width / original.width)) else 'size differs'


def optimize(item):
    path, (file, digest) = item
    data = file.read_bytes()
    if sha(data) != digest:
        raise ValueError('Original image changed: ' + path)
    image = Image.open(io.BytesIO(data)).convert('RGB')
    method = method_for(path, digest, data, image)
    if not method:
        return None
    small = encode(image, method)
    if len(small) >= len(data):
        return None
    issue = problem(image, Image.open(io.BytesIO(small)).convert('RGB'), method)
    if issue:
        raise ValueError(f'{issue}: {path}')
    return dict(path=path, sourceSha256=digest, sha256=sha(small), bytes=len(small), method=method), small


def verify(item):
    entry, file, digest = item
    path, target = entry['path'], COPIES / entry['path']
    original, copy = file.read_bytes(), target.read_bytes()
    if entry['sourceSha256'] != digest or sha(original) != digest:
        return 'original changed: ' + path
    if sha(copy) != entry['sha256'] or len(copy) != entry['bytes'] or len(copy) >= len(original):
        return 'copy changed: ' + path
    image = Image.open(io.BytesIO(original)).convert('RGB')
    if method_for(path, digest, original, image) != entry['method']:
        return 'method differs: ' + path
    issue = problem(image, Image.open(io.BytesIO(copy)).convert('RGB'), entry['method'])
    return issue and f'{issue}: {path}'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    images = sources()
    recorded = json.loads(LEDGER.read_text())['images'] if LEDGER.exists() else []
    with ProcessPoolExecutor(max(1, (os.cpu_count() or 2) - 2)) as pool:
        if args.check:
            missing = [e['path'] for e in recorded if e['path'] not in images]
            stored = {p.relative_to(COPIES).as_posix() for p in COPIES.rglob('*.webp')}
            if missing or stored != {e['path'] for e in recorded}:
                raise SystemExit('App image ledger does not match the stored copies.')
            issues = [i for i in pool.map(verify, [(e, *images[e['path']]) for e in recorded], chunksize=16) if i]
            if issues:
                raise SystemExit('\n'.join(issues))
            entries = recorded
        else:
            # Finished copies stay as they are, even with another encoder version.
            done = {e['path']: e for e in recorded if e['path'] in images and e['sourceSha256'] == images[e['path']][1]
                    and (COPIES / e['path']).exists() and sha((COPIES / e['path']).read_bytes()) == e['sha256']}
            todo = [item for item in sorted(images.items()) if item[0] not in done]
            for result in pool.map(optimize, todo, chunksize=16):
                if result:
                    entry, small = result
                    target = COPIES / entry['path']
                    target.parent.mkdir(parents=True, exist_ok=True)
                    target.write_bytes(small)
                    done[entry['path']] = entry
            entries = [done[path] for path in sorted(done)]
            LEDGER.write_text(json.dumps(dict(version=1, images=entries), indent=1) + '\n')
    before = sum(images[e['path']][0].stat().st_size for e in entries)
    print(f'App images: {len(entries)} copies, {before} -> {sum(e["bytes"] for e in entries)} bytes')


if __name__ == '__main__':
    main()
