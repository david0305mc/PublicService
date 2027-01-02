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
import runpy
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
HANN = 'hann-pdf'
POLICY = json.loads((ROOT/'scripts/hann-image-policy.json').read_text())
LEVELS = [round(round(value / 17) * 17) for value in range(256)]


def sha(data):
    return hashlib.sha256(data).hexdigest()


def sources():
    """Same precedence as mobile-content-source.mjs: frozen web images first."""
    found = {}
    for ledger, base in [('data/assets.json', 'public'), ('mobile/content/realtor-assets.json', 'mobile/content'),
                         ('mobile/content/assets.json', 'mobile/content')]:
        for entry in json.loads((ROOT / ledger).read_text())['images']:
            found.setdefault(entry['path'], (ROOT / base / entry['path'], entry['sha256'], entry['sourceFile']))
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


def metadata(image, copy, method):
    quality = {GRAY: 100, PHOTO: 85, LARGE: 80, HANN: POLICY['quality']}[method]
    return dict(sourceWidth=image.width, sourceHeight=image.height,
                width=copy.width, height=copy.height,
                scale=round(copy.width/image.width, 8), format='webp', quality=quality)


def refresh_hann(recorded):
    # Rounds 80 and 81 share the frozen web paths. Render their registered
    # PDF clips directly; the web WebP only identifies which asset to replace.
    import fitz
    encode_hann = runpy.run_path(str(ROOT/'scripts/embed-mobile-hann.py'))['encode']
    sources = json.loads((ROOT/'data/assets.json').read_text())['images']
    prior = {e['path']: e for e in recorded}
    papers = {}
    for a in sources:
        path = a['path']
        if not path.startswith('images/hann/'):
            continue
        source = ROOT / a['sourceFile']
        if source not in papers:
            papers[source] = (fitz.open(source), sha(source.read_bytes()))
        doc, digest = papers[source]
        old = prior.get(path, {})
        if digest != a['sourceSha256'] or old.get('pdfSha256', digest) != digest:
            raise ValueError('Hann source changed: ' + path)
        scale = a['pdfScale']
        pix = doc[a['pdfPage']-1].get_pixmap(matrix=fitz.Matrix(scale, scale), clip=a['pdfClip'])
        image = Image.frombytes('RGB', (pix.width, pix.height), pix.samples)
        small, entry = encode_hann(image, old.get('category', 'text'))
        if image.size != (a['width'], a['height']) or len(small) >= a['bytes']:
            raise ValueError('Review Hann crop: ' + path)
        target = COPIES / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(small)
        prior[path] = dict(entry, path=path, method=HANN, sourceSha256=a['sha256'], pdfSha256=digest)
    return list(prior.values())


# Work from the registered source crop, never from an earlier app copy.
EXAMS = json.loads((ROOT/'scripts/exam-image-policy.json').read_text())
EXAM_METHODS = {'exam-gray', 'exam-color', 'exam-photo'}
# Keep the white/black thresholds of the previous 16-level palette so that
# fine edges, faint rules and small punctuation are not turned into paper.
PALETTE = (0, 17, 61, 105, 150, 194, 238, 255)
TONES = [min(PALETTE, key=lambda level: abs(level-i)) for i in range(256)]


def exam_path(path):
    return not path.startswith(('images/psat5/', 'images/hann/'))


def category_for(path, digest, source):
    if not exam_path(path):
        raise ValueError('Excluded image: ' + path)
    if digest in EXAMS['overrides']:
        return EXAMS['overrides'][digest]
    if source.endswith('.pdf') or '/library' in path:
        return 'text'
    return 'diagram' if path.split('/')[3] in EXAMS['diagramSubjects'] else 'technical'


def exam_pixels(image, category):
    limit = EXAMS['maxWidth'][category]
    if limit and image.width > limit:
        size = (limit, round(image.height * limit / image.width))
        image = image.resize(size, Image.Resampling.LANCZOS)
    if category in EXAMS['quality']:
        return image, 'exam-photo'
    if is_gray(image):
        return image.point(TONES * 3), 'exam-gray'
    return image, 'exam-color'


def convert_exam(item):
    path, file, digest, source, previous_size = item
    data = file.read_bytes()
    if sha(data) != digest:
        raise ValueError('Original image changed: ' + path)
    image = Image.open(io.BytesIO(data)).convert('RGB')
    category = category_for(path, digest, source)
    pixels, method = exam_pixels(image, category)
    quality = EXAMS['quality'].get(category, 100)
    buf = io.BytesIO()
    pixels.save(buf, 'WEBP', lossless=method != 'exam-photo', quality=quality, method=4)
    small = buf.getvalue()
    if len(small) >= min(previous_size, len(data)):
        return None
    entry = dict(path=path, sourceSha256=digest, sha256=sha(small), bytes=len(small),
                 category=category, method=method, pack='exam-' + digest[:1] + '.webp-pack',
                 sourceWidth=image.width, sourceHeight=image.height, width=pixels.width,
                 height=pixels.height, scale=round(pixels.width/image.width, 8),
                 format='webp', quality=quality)
    return entry, small


def optimize(item):
    path, (file, digest, _) = item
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


def read_packs(entries):
    """Read frames in path order; the pack never goes into the APK."""
    frames = {}
    grouped = {}
    for entry in entries:
        if 'pack' not in entry:
            continue
        expected = 'exam-' + entry['sourceSha256'][0] + '.webp-pack'
        if entry['pack'] != expected or not exam_path(entry['path']) or entry['method'] not in EXAM_METHODS:
            raise ValueError('Invalid exam pack: ' + entry['path'])
        grouped.setdefault(expected, []).append(entry)
    for name, group in grouped.items():
        with (COPIES/name).open('rb') as pack:
            for entry in sorted(group, key=lambda e: e['path']):
                data = pack.read(entry['bytes'])
                if sha(data) != entry['sha256']:
                    raise ValueError('Pack hash mismatch: ' + entry['path'])
                frames[entry['path']] = data
            if pack.read(1):
                raise ValueError('Extra data: ' + name)
    return frames


def write_packs(entries, frames):
    grouped = {}
    for entry in sorted(entries, key=lambda e: e['path']):
        if 'pack' in entry:
            grouped.setdefault(entry['pack'], []).append(frames[entry['path']])
    for name, parts in grouped.items():
        (COPIES/name).write_bytes(b''.join(parts))


def refresh_exams(pool, images, recorded, frames):
    prior = {e['path']: e for e in recorded}
    jobs = []
    for path, (file, digest, source) in sorted(images.items()):
        if not exam_path(path):
            continue
        old = prior.get(path)
        if old and old['sourceSha256'] != digest:
            raise ValueError('Review changed source: ' + path)
        jobs.append((path, file, digest, source, old['bytes'] if old else file.stat().st_size))
    replaced = []
    for result in pool.map(convert_exam, jobs, chunksize=8):
        if result:
            entry, small = result
            path = entry['path']
            old = prior.get(path)
            if old and 'pack' not in old:
                file = COPIES/path
                if sha(file.read_bytes()) != old['sha256']:
                    raise ValueError('Changed copy: ' + path)
                replaced.append(file)
            prior[path] = entry
            frames[path] = small
    entries = list(prior.values())
    write_packs(entries, frames)
    read_packs(entries)
    return entries, replaced


def verify(item):
    entry, file, digest, source, frame = item
    path, target = entry['path'], COPIES / entry['path']
    original = file.read_bytes()
    copy = frame if frame is not None else target.read_bytes()
    if entry['sourceSha256'] != digest or sha(original) != digest:
        return 'original changed: ' + path
    if sha(copy) != entry['sha256'] or len(copy) != entry['bytes'] or len(copy) >= len(original):
        return 'copy changed: ' + path
    image = Image.open(io.BytesIO(original)).convert('RGB')
    decoded = Image.open(io.BytesIO(copy)).convert('RGB')
    if entry['method'] in EXAM_METHODS:
        category = category_for(path, digest, source)
        pixels, method = exam_pixels(image, category)
        expected = dict(category=category, method=method, sourceWidth=image.width,
                        sourceHeight=image.height, width=pixels.width, height=pixels.height,
                        scale=round(pixels.width/image.width, 8), format='webp',
                        quality=EXAMS['quality'].get(category, 100))
        if frame is None or any(entry.get(k) != v for k, v in expected.items()) or decoded.size != pixels.size:
            return 'exam metadata differs: ' + path
        if method != 'exam-photo' and decoded.tobytes() != pixels.tobytes():
            return 'exam pixels differ: ' + path
        return None
    if any(entry.get(k) != v for k, v in metadata(image, decoded, entry['method']).items()):
        return 'metadata differs: ' + path
    if entry['method'] == HANN:
        if not path.startswith('images/hann/') or len(entry['pdfSha256']) != 64:
            return 'invalid Hann source: ' + path
        limit = POLICY['maxWidth'][entry['category']] or image.width
        w = min(image.width, limit)
        if decoded.size != (w, round(image.height*w/image.width)):
            return 'Hann dimensions differ: ' + path
        return None
    if method_for(path, digest, original, image) != entry['method']:
        return 'method differs: ' + path
    issue = problem(image, decoded, entry['method'])
    return issue and f'{issue}: {path}'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--check', action='store_true')
    mode.add_argument('--refresh-hann', action='store_true', help='Recreate 80/81 from verified PDFs')
    mode.add_argument('--refresh-exams', action='store_true', help='Optimize non-Hann, non-grade-five crops')
    args = parser.parse_args()
    images = sources()
    recorded = json.loads(LEDGER.read_text())['images'] if LEDGER.exists() else []
    if args.refresh_hann:
        recorded = refresh_hann(recorded)
    originals = json.loads((ROOT/'data/assets.json').read_text())['images']
    pdfs = {a['path']: a['sourceSha256'] for a in originals if a['path'].startswith('images/hann/')}
    if {e['path']: e['pdfSha256'] for e in recorded if e['method'] == HANN} != pdfs:
        raise SystemExit('Hann PDF sources changed. Review categories and use --refresh-hann.')
    frames = read_packs(recorded)
    replaced = []
    with ProcessPoolExecutor(min(6, max(1, (os.cpu_count() or 2) - 2))) as pool:
        if args.refresh_exams:
            recorded, replaced = refresh_exams(pool, images, recorded, frames)
        if args.check:
            missing = [e['path'] for e in recorded if e['path'] not in images]
            stored = {p.relative_to(COPIES).as_posix() for p in COPIES.rglob('*.webp')}
            packs = {p.name for p in COPIES.glob('*.webp-pack')}
            if (missing or stored != {e['path'] for e in recorded if 'pack' not in e}
                    or packs != {e['pack'] for e in recorded if 'pack' in e}):
                raise SystemExit('App image ledger does not match the stored copies.')
            issues = [i for i in pool.map(verify, [(e, *images[e['path']], frames.get(e['path'])) for e in recorded], chunksize=16) if i]
            if issues:
                raise SystemExit('\n'.join(issues))
            entries = recorded
        else:
            # Finished copies stay as they are, even with another encoder version.
            done = {e['path']: e for e in recorded if e['path'] in images and e['sourceSha256'] == images[e['path']][1]
                    and (e['path'] in frames or ((COPIES / e['path']).exists()
                         and sha((COPIES / e['path']).read_bytes()) == e['sha256']))}
            todo = [item for item in sorted(images.items()) if item[0] not in done]
            if frames.keys() - done.keys():
                raise SystemExit('Packed source changed; review its registered crop.')
            if args.refresh_exams:
                # This pass has already compared all eligible originals.
                todo = []
            if any(path in pdfs for path, _ in todo):
                raise SystemExit('Rebuild Hann copies from PDFs with --refresh-hann.')
            for result in pool.map(optimize, todo, chunksize=16):
                if result:
                    entry, small = result
                    target = COPIES / entry['path']
                    target.parent.mkdir(parents=True, exist_ok=True)
                    target.write_bytes(small)
                    done[entry['path']] = entry
            entries = [done[path] for path in sorted(done)]
            for entry in entries:
                if 'sourceWidth' not in entry:
                    path = entry['path']
                    with Image.open(images[path][0]) as src, Image.open(COPIES/path) as dst:
                        entry.update(metadata(src, dst, entry['method']))
            LEDGER.write_text(json.dumps(dict(version=1, images=entries), indent=1) + '\n')
            # Remove only the verified, superseded build copies after the
            # replacement packs and their ledger are in place.
            for file in replaced:
                file.unlink()
    before = sum(images[e['path']][0].stat().st_size for e in entries)
    print(f'App images: {len(entries)} copies, {before} -> {sum(e["bytes"] for e in entries)} bytes')


if __name__ == '__main__':
    main()
