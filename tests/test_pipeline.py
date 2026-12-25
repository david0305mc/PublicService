import hashlib
import importlib.util
import json
import tempfile
import unittest
from pathlib import Path
import fitz
from PIL import Image

spec = importlib.util.spec_from_file_location('pipeline', Path(__file__).resolve().parent.parent / 'scripts/pipeline.py')
pipeline = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pipeline)


class PipelineTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.original_root = pipeline.ROOT
        pipeline.ROOT = Path(self.temp.name).resolve()
        pipeline.write_json(pipeline.ROOT / 'data/assets.json', {'version': 1, 'images': []})
        self.source = pipeline.ROOT / 'data/inbox/source.pdf'
        self.source.parent.mkdir(parents=True)
        with fitz.open() as doc:
            page = doc.new_page(width=300, height=300)
            page.insert_text((50, 100), 'Fixture: 10 kN')
            page.draw_line((50, 120), (180, 120))
            doc.save(self.source)

    def tearDown(self):
        pipeline.ROOT = self.original_root
        self.temp.cleanup()

    def test_intake_extract_and_lossless_crop_are_repeatable(self):
        original = self.source.read_bytes()
        pipeline.ingest('data/inbox')
        pipeline.ingest('data/inbox')
        self.assertEqual(len(list((pipeline.ROOT / 'data/originals/imported').glob('*.pdf'))), 1)
        pipeline.extract('data/inbox/source.pdf')
        pipeline.extract('data/inbox/source.pdf')
        item = {'sourceFile': 'data/inbox/source.pdf', 'sourceSha256': hashlib.sha256(original).hexdigest(), 'page': 1,
                'crop': [40, 70, 200, 140], 'group': 'national/2025/civil-mechanics', 'kind': 'diagram', 'questionId': 'test-only',
                'target': 'prompt', 'afterParagraph': 0, 'alt': 'Fixture diagram', 'reviewedBy': 'unit-test', 'reviewedAt': '2026-12-25'}
        pipeline.write_json(pipeline.ROOT / 'crop.json', {'images': [item, item]})
        pipeline.crop('crop.json')
        registry = pipeline.read_json(pipeline.ROOT / 'data/assets.json')
        self.assertEqual(len(registry['images']), 1)
        path = pipeline.ROOT / 'public' / registry['images'][0]['path']
        with Image.open(path) as image:
            self.assertEqual(image.format, 'WEBP')
            self.assertGreater(image.width, 100)
        self.assertEqual(self.source.read_bytes(), original)

    def test_official_urls_and_paths_reject_unsafe_inputs(self):
        for value in ['https://example.com/a.pdf', 'http://www.gosi.kr/a.pdf', 'https://www.gosi.kr.evil.test/a.pdf', 'https://user:pass@www.gosi.kr/a.pdf']:
            with self.assertRaises(ValueError):
                pipeline.official_url(value)
        for value in ['../private', str(pipeline.ROOT / 'absolute')]:
            with self.assertRaises(ValueError):
                pipeline.local(value)


if __name__ == '__main__':
    unittest.main()
