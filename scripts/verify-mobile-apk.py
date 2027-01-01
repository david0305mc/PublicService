#!/usr/bin/env python3
"""Verify the actual offline bank/images inside a built APK; never uploads it."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import zipfile

ROOT = Path(__file__).resolve().parent.parent
PREFIX = 'assets/flutter_assets/assets/bank/'
ABIS = {'arm64-v8a', 'armeabi-v7a'}
IMAGE = re.compile(r'images/[a-z0-9_/-]+\.webp')


HANN_PAPERS = 'assets/flutter_assets/content/hann-papers.json'


def hann_references(papers):
    # Match HannPaper.assetPath, including shared passages and image-only rounds.
    paths = set()
    for paper in papers:
        level = {'기본': 'basic', '심화': 'advanced'}[paper['level']]
        stem = f"images/hann-offline/hann-{level}-{paper['round']}-"
        if 'images' in paper:
            regions = ([i, 0, 0, w, h] for i, (_, _, w, h) in enumerate(paper['images'], 1))
        else:
            regions = [*paper['boxes'], *paper['shared'].values()]
        for region in regions:
            paths.add(stem + '-'.join(map(str, region)) + '.webp')
    return paths


def verify(apk, local):
    """Compare the bank bundled in `apk` with the generated files in `local`."""
    manifest_bytes = (local / 'manifest.json').read_bytes()
    expected = json.loads(manifest_bytes)
    version = expected['contentVersion']
    with zipfile.ZipFile(apk) as archive:
        names = archive.namelist()
        if len(names) != len(set(names)) or archive.testzip():
            raise ValueError('APK ZIP integrity failure')
        for name in names:
            if any(p in name for p in ['/originals/', '/staging/', '/backups/', '/.generated/']) or name.endswith(('.p12', '.jks', '.sqlite', '.db', '/.env')):
                raise ValueError('Private/source file in APK: ' + name)

        libraries = {n for n in names if n.startswith('lib/')}
        if {n.split('/')[1] for n in libraries} != ABIS or not {
                f'lib/{abi}/{name}' for abi in ABIS for name in ('libapp.so', 'libflutter.so')} <= libraries:
            raise ValueError('Unexpected APK native libraries')

        def bundled(path):
            try:
                return archive.read(PREFIX + path)
            except KeyError:
                raise ValueError('Missing APK content: ' + path) from None

        if bundled('manifest.json') != manifest_bytes:
            raise ValueError('APK content manifest mismatch')
        if HANN_PAPERS not in names:
            raise ValueError('Missing APK HanNeungGeom paper metadata')
        papers = archive.read(HANN_PAPERS)
        if papers != (ROOT / 'mobile/content/hann-papers.json').read_bytes():
            raise ValueError('APK HanNeungGeom paper metadata mismatch')
        referenced = hann_references(json.loads(papers))
        entries = expected['files'] + expected['imageFiles']
        contents = {}
        for entry in entries:
            raw = bundled(entry['path'])
            if len(raw) != entry['bytes'] or hashlib.sha256(raw).hexdigest() != entry['sha256']:
                raise ValueError('APK content SHA-256 mismatch: ' + entry['path'])
            if entry['path'].endswith('.json'):
                contents[entry['path']] = raw.decode()
        present = {n[len(PREFIX):] for n in names if n.startswith(PREFIX) and not n.endswith('/')}
        if present != {'manifest.json', *(e['path'] for e in entries)}:
            raise ValueError('Unexpected APK content file')

    index = json.loads(contents.pop('index.json'))
    questions = [{**{k: v for k, v in paper.items() if k != 'questions'}, **q}
                 for paper in index['papers'] for q in paper['questions']]
    ids = [q['id'] for q in questions]
    if index['contentVersion'] != version or len(ids) != expected['questions'] or len(set(ids)) != len(ids):
        raise ValueError('APK question count/version mismatch')
    wanted = {}
    for q in questions:
        path = f"packs/{q.get('examType', 'sample')}/{q['subjectId']}.json"
        wanted.setdefault(path, set()).add(q['id'])
    if wanted.keys() != contents.keys():
        raise ValueError('APK question packs do not match the index')
    for path, text in contents.items():
        pack = json.loads(text)
        if pack['contentVersion'] != version or pack['schemaVersion'] != index['schemaVersion'] or pack['questions'].keys() != wanted[path]:
            raise ValueError('APK question pack mismatch: ' + path)
        referenced.update(IMAGE.findall(text))
    images = {e['path'] for e in expected['imageFiles']}
    if referenced != images or len(images) != expected['images']:
        raise ValueError(f'Missing or unreferenced APK image: missing={sorted(referenced - images)[:3]}, '
                         f'unreferenced={sorted(images - referenced)[:3]}, '
                         f'expected={expected["images"]}, actual={len(images)}')
    return dict(bytes=apk.stat().st_size, sha256=hashlib.sha256(apk.read_bytes()).hexdigest(),
                contentVersion=version, questions=len(questions),
                official=sum(q['kind'] == 'official' for q in questions),
                realtor=sum(q.get('programId') == 'realtor' for q in questions),
                packs=len(contents), images=len(images),
                imageBytes=sum(e['bytes'] for e in expected['imageFiles']))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('apk', nargs='?', default='mobile/build/app/outputs/flutter-apk/app-release.apk')
    args = parser.parse_args()
    apk = ROOT / args.apk
    report = verify(apk, ROOT / 'mobile/assets/bank')
    print(json.dumps(dict(apk=str(apk.relative_to(ROOT)), **report), indent=2))


if __name__ == '__main__':
    main()
