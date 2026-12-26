#!/usr/bin/env python3
"""Verify the actual offline bank/images inside a built APK; never uploads it."""
import argparse
import hashlib
import json
from pathlib import Path
import zipfile

ROOT = Path(__file__).resolve().parent.parent


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('apk', nargs='?', default='mobile/build/app/outputs/flutter-apk/app-release.apk')
    args = parser.parse_args()
    apk = ROOT / args.apk
    local = ROOT / 'mobile/assets/bank'
    prefix = 'assets/flutter_assets/assets/bank/'
    expected = json.loads((local / 'manifest.json').read_text())
    with zipfile.ZipFile(apk) as archive:
        names = archive.namelist()
        if len(names) != len(set(names)) or archive.testzip():
            raise ValueError('APK ZIP integrity failure')
        raw = archive.read(prefix + 'questions.json')
        if archive.read(prefix + 'manifest.json') != (local / 'manifest.json').read_bytes():
            raise ValueError('APK content manifest mismatch')
        if hashlib.sha256(raw).hexdigest() != expected['sha256']:
            raise ValueError('APK question bank SHA-256 mismatch')
        bank = json.loads(raw)
        questions = bank['questions']
        if len(questions) != expected['questions'] or bank['contentVersion'] != expected['contentVersion']:
            raise ValueError('APK question count/version mismatch')
        images = {m['path'] for q in questions for m in q.get('media', [])}
        bundled = {n[len(prefix):] for n in names if n.startswith(prefix + 'images/') and not n.endswith('/')}
        if images != bundled or len(images) != expected['images']:
            raise ValueError('Missing or unexpected APK image')
        image_bytes = 0
        for image in images:
            raw = archive.read(prefix + image)
            if raw != (local / image).read_bytes():
                raise ValueError('APK image mismatch: ' + image)
            image_bytes += len(raw)
        for name in names:
            if any(p in name for p in ['/originals/', '/staging/', '/backups/']) or name.endswith(('.p12', '.jks', '.sqlite', '.db', '/.env')):
                raise ValueError('Private/source file in APK: ' + name)
    print(json.dumps(dict(apk=str(apk.relative_to(ROOT)), bytes=apk.stat().st_size,
        sha256=hashlib.sha256(apk.read_bytes()).hexdigest(), contentVersion=bank['contentVersion'],
        questions=len(questions), official=sum(q['kind']=='official' for q in questions),
        realtor=sum(q.get('programId')=='realtor' for q in questions), images=len(images), imageBytes=image_bytes), indent=2))


if __name__ == '__main__':
    main()
