import copy, importlib.util, json, unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('stage2', ROOT/'scripts/prepare-mobile-realtor-stage2.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Stage2ReviewTests(unittest.TestCase):
 def setUp(self):
  self.review=json.loads((ROOT/'mobile/content/reviews/2026-stage2-session1-review.json').read_text())
  self.key=json.loads((ROOT/'mobile/content/reviews/2026-stage2-key.json').read_text())
 def test_official_key_and_pending_numbers(self):
  keys=m.validate(self.review,self.key)
  self.assertEqual([keys[1]['answers'][i-1] for i in [1,3,4,5,6]],[3,5,3,4,5])
  self.assertEqual(len(self.review['pendingOriginalNumbers']),40)
  self.assertEqual(len(keys[2]['answers']),40)
  self.assertEqual([q['number'] for q in self.review['questions']],list(range(1,41)))
 def test_publication_rejects_wrong_key_duplicate_and_pending(self):
  for kind in ['answer','duplicate','pending','notes','missing','session']:
   r=copy.deepcopy(self.review)
   if kind=='answer':r['questions'][0]['answer']=2
   elif kind=='duplicate':r['questions'].append(copy.deepcopy(r['questions'][0]))
   elif kind=='pending':r['questions'][0]['publishReady']=False
   elif kind=='notes':r['questions'][0]['choiceNotes']=[]
   elif kind=='missing':r['pendingOriginalNumbers'].pop()
   elif kind=='session':r['session']=2
   with self.subTest(kind=kind),self.assertRaises(ValueError):m.validate(r,self.key)
 def test_both_full_keys_required(self):
  for key in [dict(self.key,sessions=self.key['sessions'][:1]),dict(self.key,reviewStatus='ocr-only')]:
   with self.assertRaises(ValueError):m.validate(self.review,key)
 def test_evidence_date_rejects_future_and_missing_judgment_dates(self):
  examples=[dict(asOf='2026-10-31',sourceType='court-decision',decisionDate='2027-01-01'),dict(asOf='2026-10-31',sourceType='court-decision',observedEffectiveDate='2020-01-01'),dict(asOf='2026-10-31',observedEffectiveDate='2026-11-01'),dict(asOf='2025-01-01',observedEffectiveDate='2020-01-01')]
  for e in examples:
   with self.subTest(e=e),self.assertRaises(ValueError):m.evidence_date(e)
  m.evidence_date(dict(asOf='2026-10-31',sourceType='court-decision',decisionDate='2021-04-29'))
 def test_continuation_regions_and_original_underline(self):
  doc=m.fitz.open();doc.new_page(width=729,height=1032)
  row=dict(page=1,bounds=[18,838,356,970],continuationBounds=[dict(page=1,bounds=[375,25,714,146])])
  self.assertEqual(len(m.source_regions(doc,row)),2)
  row['continuationBounds'][0]['page']=2
  with self.assertRaises(ValueError):m.source_regions(doc,row)
  q=next(q for q in self.review['questions'] if q['number']==2);content=m.text_content(q)
  self.assertEqual(''.join(t['text'] for p in content['prompt'] for t in p),q['prompt'].replace('\n\n',''))
  self.assertTrue(any(t.get('underline') for p in content['prompt'] for t in p))
  q['underlines']=['not in original']
  with self.assertRaises(ValueError):m.text_content(q)
 def test_checked_export_revalidates_original_and_legal_evidence_hashes(self):m.build(check=True)
if __name__=='__main__':unittest.main()
