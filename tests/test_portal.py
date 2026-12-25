import io
import json
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile
from scripts import portal
from scripts.hwpx import split_questions, plain


class PortalTests(unittest.TestCase):
    def row(self):
        return dict(examType='local',year=2025,catalogId='15060917',detailId='uddi:fixture',sourceUrl='https://www.data.go.kr/data/15060917/fileData.do')

    def test_history_uses_public_catalog_names_without_claiming_learning_coverage(self):
        schema={'@type':'Dataset','alternateName':'기출문제_20260620','license':{'name':'이용허락범위 제한 없음'}}
        page='<input id="publicDataDetailPk" value="uddi:current"><script type="application/ld+json">'+json.dumps(schema)+'</script>'
        history='<a data-public-pk="uddi:older" data-public-detail-sn="1">기출문제_20250621</a>'
        def fetch(endpoint,fields=None):
            return (page if fields is None else history).encode()
        rows=portal.discover('local',fetch)
        self.assertEqual([r['year'] for r in rows],[2026,2025])
        self.assertTrue(all(r['status']=='catalog-only' for r in rows))
        self.assertEqual(rows[1]['detailId'],'uddi:older')

    def test_download_receipt_skips_completed_file_and_never_overwrites_mismatch(self):
        encoded=io.BytesIO()
        with ZipFile(encoded,'w') as archive:
            archive.writestr('source.hwpx','original fixture')
        def fetch(endpoint,fields=None,limit=None):
            if 'selectFileDataDownload' in endpoint:
                return json.dumps(dict(status=True,atchFileId='FILE_123',fileDetailSn='1',fileDataRegistVO=dict(orginlFileNm='fixture.zip'))).encode()
            if 'check-limit' in endpoint:
                return b'{"needCaptcha":false}'
            self.assertEqual(endpoint,'/cmm/cmm/fileDownload.do?atchFileId=FILE_123&fileDetailSn=1')
            return encoded.getvalue()
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            result=portal.download(self.row(),fetch,root)
            def never(*args,**kwargs):
                self.fail('completed file downloaded again')
            self.assertEqual(portal.download(self.row(),never,root),result)
            target=root/result['path'];target.write_bytes(b'local original changed')
            with self.assertRaises(ValueError):
                portal.download(self.row(),never,root)
            self.assertEqual(target.read_bytes(),b'local original changed')

    def test_captcha_stops_before_file_fetch(self):
        calls=[]
        def fetch(endpoint,fields=None,limit=None):
            calls.append(endpoint)
            if 'selectFileDataDownload' in endpoint:
                return b'{"status":true,"atchFileId":"FILE_123","fileDetailSn":"1"}'
            return b'{"needCaptcha":true}'
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaisesRegex(ValueError,'CAPTCHA'):
                portal.download(self.row(),fetch,Path(tmp))
        self.assertFalse(any('fileDownload.do' in call for call in calls))

    def test_same_line_choices_preserve_all_text_and_image_order(self):
        def text(value):return dict(type='text',text=value,charStyle='1')
        blocks=[[text('1. question')],[text('\t①\tA\t②\t'),dict(type='image',imageId='b',sourceMember='b.tif')],[text('③ C\t④ D')]]
        _, questions,_=split_questions(blocks)
        self.assertEqual([o['number'] for o in questions[0]['options']],[1,2,3,4])
        self.assertEqual(questions[0]['options'][1]['blocks'][0][-1]['sourceMember'],'b.tif')
        before=''.join(plain(b) for b in blocks)
        after=''.join(plain(b) for group in [questions[0]['promptBlocks']]+[o['blocks'] for o in questions[0]['options']] for b in group)
        self.assertEqual(before,after)
