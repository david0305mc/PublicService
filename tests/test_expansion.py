import importlib.util,json,tempfile,unittest,sys,hashlib
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent.parent/'scripts'))
import expansion
from unittest.mock import patch

class ExpansionTest(unittest.TestCase):
 def setUp(self):
  self.tmp=tempfile.TemporaryDirectory();self.root=Path(self.tmp.name)
 def tearDown(self):self.tmp.cleanup()
 def test_collection_continues_after_block_and_persists_each_result(self):
  rows=[{'examType':'local','year':2020},{'examType':'local','year':2021}]
  def get(row,root):
   if row['year']==2020:raise ValueError('manual official source required')
   return dict(row,status='original-downloaded')
  result=expansion.collect(rows,self.root,get)
  self.assertEqual([r['status']for r in result],['collection-blocked','original-downloaded'])
  self.assertEqual(json.loads((self.root/'data/expansion/collection.json').read_text())['entries'],result)
 def test_unknown_existing_zip_is_not_overwritten_or_trusted(self):
  p=self.root/'data/originals/downloads/local-2025-data-portal.zip';p.parent.mkdir(parents=True);p.write_bytes(b'keep original')
  q=self.root/'data/imports';q.mkdir();(q/'civil-archives.json').write_text('{"archives":[]}');(q/'national-2026.json').write_text('{"archive":{},"sourceUrl":"official","license":"test"}')
  with self.assertRaises(ValueError):expansion.registered_original({'examType':'local','year':2025},self.root)
  self.assertEqual(p.read_bytes(),b'keep original');self.assertFalse(p.with_suffix('.receipt.json').exists())
 def test_changed_source_hash_blocks_extraction_without_calling_parser(self):
  p=self.root/'source.hwpx';p.write_bytes(b'changed')
  with patch.object(expansion,'extract_hwpx')as parser:
   r=expansion.extract([{'path':'source.hwpx','sha256':'0'*64}],root=self.root)
   parser.assert_not_called();self.assertEqual(r[0]['status'],'extraction-blocked')
 def test_limit_queues_unprocessed_source_without_marking_reviewed(self):
  p=self.root/'source.hwpx';p.write_bytes(b'new')
  with patch.object(expansion,'extract_hwpx')as parser:
   r=expansion.extract([{'path':'source.hwpx','sha256':hashlib.sha256(b'new').hexdigest()}],limit=0,root=self.root)
   parser.assert_not_called();self.assertEqual(r[0]['status'],'extraction-queued');self.assertNotIn('expertReviewed',r[0])
 def test_cached_source_does_not_consume_resume_limit(self):
  a=self.root/'a.hwpx';b=self.root/'b.hwpx';a.write_bytes(b'old');b.write_bytes(b'new')
  ha=hashlib.sha256(b'old').hexdigest();hb=hashlib.sha256(b'new').hexdigest();cache=self.root/'data/staging'/ha/'questions.json';cache.parent.mkdir(parents=True);cache.write_text('{}')
  with patch.object(expansion,'extract_hwpx',return_value={'questions':[],'issues':[]})as parser:
   r=expansion.extract([{'path':'a.hwpx','sha256':ha},{'path':'b.hwpx','sha256':hb}],limit=1,root=self.root)
   self.assertEqual(parser.call_count,2);self.assertTrue(all(e['status']=='extracted-review-required'for e in r))
 def test_external_portal_catalog_is_reported_without_trying_an_unverified_file(self):
  import portal
  calls=[]
  def fetch(endpoint,fields=None,limit=None):
   calls.append(endpoint)
   return json.dumps({'status':True,'atchFileId':None,'fileDetailSn':None,'dataSetFileDetailInfo':{'dataUrl':'https://www.gosi.kr/official-list'}}).encode()
  with self.assertRaisesRegex(ValueError,'외부 자료실'):
   portal.download({'examType':'national','year':2020,'catalogId':'15060915','detailId':'official-test'},fetch,self.root)
  self.assertEqual(len(calls),1);self.assertFalse(list(self.root.rglob('*.zip')))
 def test_source_path_cannot_leave_project(self):
  with patch.object(expansion,'extract_hwp')as parser:
   result=expansion.extract([{'path':'../outside.hwp','sha256':'0'*64}],root=self.root)
   parser.assert_not_called();self.assertEqual(result[0]['status'],'extraction-blocked');self.assertIn('외부',result[0]['error'])
 def test_interruption_keeps_unprocessed_sources_in_checkpoint(self):
  rows=[]
  for n in ['a','b','c']:
   p=self.root/(n+'.hwpx');p.write_bytes(n.encode());rows.append(dict(path=p.name,sha256=hashlib.sha256(n.encode()).hexdigest()))
  with patch.object(expansion,'extract_hwpx',side_effect=[dict(questions=[],issues=[]),KeyboardInterrupt()]):
   with self.assertRaises(KeyboardInterrupt):expansion.extract(rows,root=self.root)
  kept=json.loads((self.root/'data/expansion/sources.json').read_text())['entries']
  self.assertEqual(len(kept),3);self.assertEqual(kept[0]['status'],'extracted-review-required');self.assertEqual(kept[1:],rows[1:])
 def test_subject_and_year_filter_preserves_other_source_states(self):
  rows=[dict(path='missing.hwpx',sha256='a'*64,subjectId='crop',year=2024,status='keep')]
  with patch.object(expansion,'extract_hwpx')as parser:
   self.assertEqual(expansion.extract(rows,root=self.root,subjects={'civil'},years=(2017,2021)),rows);parser.assert_not_called()
