import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
import zipfile
from unittest.mock import patch

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location('verify_apk', ROOT / 'scripts/verify-mobile-apk.py')
apk = importlib.util.module_from_spec(spec)
spec.loader.exec_module(apk)

IMAGE = 'images/national/2026/korean/one.webp'
PACK = 'packs/national/korean.json'
LIBRARIES = [f'lib/{abi}/{name}' for abi in ('arm64-v8a', 'armeabi-v7a') for name in ('libapp.so', 'libflutter.so')]


def fixture():
    head = {'schemaVersion': 2, 'contentVersion': 'mobile-test'}
    return {
        'index.json': {**head, 'papers': [
            {'subjectId': 'korean', 'examType': 'national', 'kind': 'official', 'questions': [{'id': 'a'}]},
            {'subjectId': 'korean', 'kind': 'sample', 'questions': [{'id': 's'}]}]},
        PACK: {**head, 'questions': {'a': {'bodyHtml': f'<img src="{IMAGE}">'}}},
        'packs/sample/korean.json': {**head, 'questions': {'s': {'bodyHtml': 'x'}}},
        IMAGE: b'RIFF-test',
    }


def encode(files):
    return {p: v if isinstance(v, bytes) else json.dumps(v).encode() for p, v in files.items()}


def manifest(files):
    rows = [{'path': p, 'bytes': len(v), 'sha256': hashlib.sha256(v).hexdigest()} for p, v in files.items()]
    return json.dumps({'contentVersion': 'mobile-test', 'questions': 2, 'images': sum(p.endswith('.webp') for p in files),
                       'files': [r for r in rows if r['path'].endswith('.json')],
                       'imageFiles': [r for r in rows if r['path'].endswith('.webp')]}).encode()


class VerifyMobileApkTests(unittest.TestCase):
    def check(self, files, bundled=None, extra=None, libraries=LIBRARIES, papers=(), metadata=None):
        """`files` are generated locally; `bundled` overrides what the APK holds."""
        local = encode(files)
        archive = {**local, 'manifest.json': manifest(local), **(bundled or {})}
        with tempfile.TemporaryDirectory() as folder:
            (Path(folder) / 'manifest.json').write_bytes(manifest(local))
            content = Path(folder) / 'mobile/content'
            content.mkdir(parents=True)
            raw = json.dumps(papers).encode()
            (content / 'hann-papers.json').write_bytes(raw)
            target = Path(folder) / 'app.apk'
            with zipfile.ZipFile(target, 'w') as z:
                if metadata != b'':
                    z.writestr(apk.HANN_PAPERS, raw if metadata is None else metadata)
                for path, value in archive.items():
                    if value is not None:
                        z.writestr(apk.PREFIX + path, value)
                for path in libraries:
                    z.writestr(path, b'so')
                for path, value in (extra or {}).items():
                    z.writestr(path, value)
            with patch.object(apk, 'ROOT', Path(folder)):
                return apk.verify(target, Path(folder))

    def test_hann_dynamic_paths_and_exact_image_set(self):
        papers = [
            {'level': '심화', 'round': 77, 'boxes': [[1, 2, 3, 4, 5]],
             'shared': {'1': [1, 6, 7, 8, 9], '2': [1, 6, 7, 8, 9]}},
            {'level': '기본', 'round': 55, 'images': [['a', 'b', 300, 400]]},
        ]
        files = fixture()
        for suffix in ['advanced-77-1-2-3-4-5', 'advanced-77-1-6-7-8-9', 'basic-55-1-0-0-300-400']:
            files[f'images/hann-offline/hann-{suffix}.webp'] = b'RIFF-test'
        self.assertEqual(self.check(files, papers=papers)['images'], 4)
        for metadata in (b'', b'[]'):
            with self.assertRaisesRegex(ValueError, 'metadata'):
                self.check(files, papers=papers, metadata=metadata)
        with self.assertRaisesRegex(ValueError, 'unreferenced'):
            self.check(files, papers=papers[:1])
        files.pop('images/hann-offline/hann-advanced-77-1-6-7-8-9.webp')
        with self.assertRaisesRegex(ValueError, 'missing=.+advanced-77'):
            self.check(files, papers=papers)

    def test_complete_bank_is_reported(self):
        report = self.check(fixture())
        self.assertEqual((report['questions'], report['official'], report['packs'], report['images'], report['imageBytes']),
                         (2, 1, 2, 1, 9))

    def test_files_missing_changed_or_added_in_the_apk_are_rejected(self):
        for name in ['index.json', PACK, IMAGE, 'manifest.json']:
            with self.subTest(missing=name), self.assertRaisesRegex(ValueError, 'Missing APK content'):
                self.check(fixture(), {name: None})
            with self.subTest(changed=name), self.assertRaisesRegex(ValueError, 'mismatch'):
                self.check(fixture(), {name: b'{}'})
        for name in ['questions.json', 'packs/national/old.json', 'images/old.webp']:
            with self.subTest(added=name), self.assertRaisesRegex(ValueError, 'Unexpected'):
                self.check(fixture(), {name: b'{}'})

    def test_private_files_are_rejected(self):
        for name in ['assets/upload.p12', 'assets/flutter_assets/.generated/questions.json', 'assets/originals/a.pdf']:
            with self.subTest(name), self.assertRaisesRegex(ValueError, 'Private/source'):
                self.check(fixture(), extra={name: b'x'})

    def test_only_complete_arm_libraries_are_accepted(self):
        for libraries in [LIBRARIES[1:], LIBRARIES[:2], LIBRARIES + ['lib/x86_64/libdartjni.so']]:
            with self.subTest(libraries), self.assertRaisesRegex(ValueError, 'native libraries'):
                self.check(fixture(), libraries=libraries)

    def test_generated_files_must_agree_with_each_other(self):
        def damaged(change):
            files = fixture()
            change(files)
            return files
        cases = {
            'count/version': [lambda f: f['index.json'].update(contentVersion='old'),
                              lambda f: f['index.json']['papers'].pop(),
                              lambda f: f['index.json']['papers'][1]['questions'][0].update(id='a')],
            'pack mismatch': [lambda f: f[PACK].update(contentVersion='old'),
                              lambda f: f[PACK]['questions'].update(b={})],
            'match the index': [lambda f: f['index.json']['papers'][1].update(subjectId='other')],
            'image': [lambda f: f[PACK]['questions'].update(a={'bodyHtml': 'no image'})],
        }
        for message, changes in cases.items():
            for change in changes:
                with self.subTest(message), self.assertRaisesRegex(ValueError, message):
                    self.check(damaged(change))


if __name__ == '__main__':
    unittest.main()
