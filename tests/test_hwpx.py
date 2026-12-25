import io
import json
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile
from PIL import Image
from scripts.hwpx import extract_hwpx, xml
from scripts import official

NS = 'http://www.hancom.co.kr/hwpml/2011/paragraph'


class HWPXTest(unittest.TestCase):
    def test_question_boundaries_tail_text_images_and_formula_survive(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            source = root / 'fixture.hwpx'
            image = io.BytesIO()
            Image.new('RGB', (100, 60), '#888').save(image, format='PNG')
            blocks = ['<hp:p><hp:run><hp:t>fixture header</hp:t><hp:pic><hp:img binaryItemIDRef="logo"/></hp:pic></hp:run></hp:p>']
            for number in range(1, 21):
                extra = '<hp:equation><hp:script>x _{1}</hp:script></hp:equation><hp:pic><hp:img binaryItemIDRef="image1"/></hp:pic>' if number == 1 else ''
                blocks.append(f'<hp:p><hp:run><hp:t><hp:tab/>{number}.<hp:tab/>question {number}</hp:t>{extra}</hp:run></hp:p>')
                for label in '①②③④':
                    blocks.append(f'<hp:p><hp:run><hp:t><hp:tab/>{label}<hp:tab/>option tail text</hp:t></hp:run></hp:p>')
            with ZipFile(source, 'w') as archive:
                archive.writestr('mimetype', 'application/hwp+zip')
                archive.writestr('Contents/section0.xml', f'<hp:sec xmlns:hp="{NS}">' + ''.join(blocks) + '</hp:sec>')
                archive.writestr('Contents/content.hpf', '<package><item id="image1" href="BinData/image1.png"/><item id="logo" href="BinData/logo.png"/></package>')
                archive.writestr('Contents/header.xml', '<header/>')
                archive.writestr('BinData/image1.png', image.getvalue())
                archive.writestr('BinData/logo.png', image.getvalue())
            before = source.read_bytes()
            result = extract_hwpx(source, root)
            self.assertEqual(result['questionCount'], 20)
            self.assertEqual(result['issues'], [])
            self.assertEqual(result['equationCount'], 1)
            self.assertEqual(len(result['imageCandidates']), 1)  # Header logo excluded.
            self.assertEqual(result['imageCandidates'][0]['placements'][0]['number'], 1)
            self.assertIn('option tail text', ''.join(t.get('text','') for t in result['questions'][0]['options'][0]['blocks'][0]))
            self.assertIsNone(result['questions'][0]['officialAnswer'])
            self.assertEqual(source.read_bytes(), before)
            self.assertEqual(extract_hwpx(source, root)['sourceSha256'], result['sourceSha256'])

    def test_dtd_is_rejected_in_utf8_and_utf16(self):
        payload = '<!DOCTYPE x [<!ENTITY x "unsafe">]><x>&x;</x>'
        for encoding in ('utf-8', 'utf-16'):
            with self.assertRaises(ValueError):
                xml(payload.encode(encoding))

    def test_official_catalog_uses_public_rows_without_inventing_answers(self):
        with tempfile.TemporaryDirectory() as temp:
            previous = official.ROOT
            official.ROOT = Path(temp).resolve()
            try:
                def fetch(endpoint, fields):
                    self.assertEqual(fields['testCd'], '08')
                    return {'list': [{'enfcYr': '2026', 'sbjctNm': 'fixture', 'bktpNm': '가', 'planCd': '08068', 'testCd': '08', 'pransRlsPstId': '5986', 'cfmtnAnswRlsPstId': '5993'}], 'pageNavi': {'totalPageCount': 1}}
                result = official.discover('national', 2013, 2026, ['civil-mechanics'], 'catalog.json', fetch)
                self.assertEqual(len(result['entries']), 1)
                self.assertFalse(result['entries'][0]['finalAnswersVerified'])
                self.assertIsNone(result['entries'][0]['questionCount'])
                self.assertEqual(result['entries'][0]['status'], 'catalog-only')
            finally:
                official.ROOT = previous


if __name__ == '__main__':
    unittest.main()
