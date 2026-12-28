# coding: utf-8
import importlib.util,re,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
sp=importlib.util.spec_from_file_location('history',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(sp);sp.loader.exec_module(m)
class Realtor2025PublicTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2025-stage2-session1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']if q['number']>40}
 def text(self,n,law,art):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e['article']==art);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_complete_eighty_and_all_forty_scanned_public_keys(self):
  m.validate(self.r,self.k);_,rows=m.paper_rows(self.r);self.assertEqual(len(rows),80);self.assertTrue(self.r['fullPaperReviewed']);self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertEqual(self.k['answers'][40:],[3,4,2,5,2,3,5,5,4,4,1,2,5,5,2,4,3,5,1,4,2,3,4,5,4,3,2,2,5,1,1,2,1,4,4,2,1,3,3,1]);doc=m.fitz.open(ROOT/self.r['sourceFile'])
  for q in rows[40:]:
   self.assertEqual(q['subjectId'],'realtor-public-law');self.assertEqual(q['subjectNumber'],q['number']-40);self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed']);m.common.source_regions(doc,self.q[q['number']]);self.assertEqual(len(q['choiceNotes']),5)
 def test_all_evidence_and_selected_annex_hashes(self):
  for q in self.q.values():
   for e in q['legalEvidence']:
    self.assertEqual(e['asOf'],'2025-10-25');self.assertLessEqual(e['observedEffectiveDate'],'2025-10-25');m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
 def test_joint_committee_exception_and_consent_ratios(self):
  s=self.text(47,'국토의 계획 및 이용에 관한 법률 시행령','25');self.assertIn('제14호에해당하는경우에는공동위원회의심의를거쳐야한다',s);self.assertEqual(self.q[47]['answer'],5);self.assertIn('배치',self.q[47]['options'][2]);s=self.text(42,'국토의 계획 및 이용에 관한 법률 시행령','19-2');self.assertIn('5분의4이상',s);self.assertIn('3분의2이상',s);self.assertIn('甲',self.q[42]['prompt'])
 def test_urban_control_annex_keeps_limits_and_vet_conversion(self):
  s=self.text(49,'국토의 계획 및 이용에 관한 법률 시행령','별표 24');self.assertIn('33제곱미터이하',s);self.assertIn('100제곱미터이하',s);self.assertIn('동물병원',s);self.assertIn('새로운대지조성은허용되지아니',s);self.assertEqual(self.q[49]['answer'],4)
 def test_remodeling_and_quality_inspection_periods(self):
  s=self.text(65,'주택법 시행령','별표 4');self.assertIn('각75퍼센트',s);self.assertIn('각50퍼센트',s);self.assertEqual(self.q[65]['options'][3],'ㄱ:75, ㄴ:50, ㄷ:75');self.assertIn('종료일부터5일이내',self.text(67,'주택법 시행규칙','20-4'));self.assertIn('2년이상보관',self.text(67,'주택법','48-3'));self.assertEqual(self.q[67]['answer'],2)
 def test_new_farmland_thresholds_and_continued_options(self):
  s=self.text(80,'농지법 시행령','59-2');self.assertIn('1천제곱미터이하',s);self.assertIn('50센티미터이내',s);self.assertIn('최근1년간',s);self.assertEqual(self.q[80]['options'][0],'ㄱ:1, ㄴ:50');self.assertIn('사용검사를 받아야 한다',self.q[70]['options'][0]);self.assertIn('총사업비',self.text(57,'도시개발법 시행규칙','26 평균부담률 산식'));self.assertEqual(self.q[51]['continuationBounds'][0]['page'],8)
