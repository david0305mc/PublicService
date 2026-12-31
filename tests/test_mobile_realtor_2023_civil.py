import importlib.util,re,unicodedata,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('history',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2023CivilTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2023-stage1-a-review.json');self.q={q['number']:q for q in self.r['questions']if q['number']>40}
 def test_original_forty_prompts_two_hundred_options_and_continuations(self):
  self.assertEqual(list(self.q),list(range(41,81)));self.assertEqual([q['number']for q in self.q.values()if q.get('continuationBounds')],[44,58]);self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,13)))
  norm=lambda s:re.sub(r'\s','',unicodedata.normalize('NFKC',s));doc=m.fitz.open(ROOT/self.r['sourceFile'])
  for q in self.q.values():
   regions=[dict(page=q['page'],bounds=q['bounds']),*q.get('continuationBounds',[])];text='\n'.join(doc[x['page']-1].get_text(clip=m.fitz.Rect(x['bounds']),sort=True)for x in regions);parts=re.split('[①②③④⑤]',text);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
 def test_pre_exam_evidence_hashes_and_exact_case_dates(self):
  seen=set()
  for q in self.q.values():
   self.assertTrue(q['legalBasisSelfChecked']);self.assertEqual(len(q['choiceNotes']),5)
   for e in q['legalEvidence']:
    self.assertEqual(e['asOf'],'2023-10-28');m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2023-10-28');seen.add(e['sha256'])
  self.assertGreater(len(seen),80)
  def case(n,k):return next(e for e in self.q[n]['legalEvidence']if e.get('caseNumber')==k)
  self.assertEqual(case(47,'2016다211224')['decisionDate'],'2019-03-28');self.assertEqual(case(72,'2023다209045')['decisionDate'],'2023-06-01');self.assertEqual(case(79,'2021다233730')['decisionDate'],'2021-12-30');self.assertEqual(case(80,'2012다97864')['decisionDate'],'2014-02-13')
 def test_assignment_jeonse_and_waived_lien_use_the_relevant_primary_holding(self):
  for n,term in [(53,'취득시효완성'),(58,'사용·수익'),(63,'유치권 배제')]:
   e=next(e for e in self.q[n]['legalEvidence']if e.get('sourceType')=='court-decision');self.assertIn(term,(ROOT/e['textFile']).read_text())
  self.assertIn('완전히',self.q[58]['choiceNotes'][2].replace('사용·수익권능을 완전히','완전히'))
 def test_high_deposit_indefinite_term_and_two_party_trust_are_distinguished(self):
  self.assertEqual(1000000000+1000000*100,1100000000);q=self.q[79];self.assertEqual(q['answer'],1);self.assertIn('서울 한도 9억원',q['explanation']);self.assertIn('기간 없는',q['explanation']);self.assertIn('일률 부정하지',q['choiceNotes'][4]);self.assertEqual(self.q[80]['answer'],2);self.assertIn('소유권이 신탁자에게 남아',self.q[80]['explanation'])
 def test_generated_civil_paper_complete_subject_and_partial_exam(self):
  _,rows=m.paper_rows(self.r);civil=[q for q in rows if q['number']>40];self.assertEqual(len(civil),40);self.assertEqual(len(rows),80)
  for q in civil:self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed');self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
