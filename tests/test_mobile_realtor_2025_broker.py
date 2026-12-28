# coding: utf-8
import importlib.util,re,json,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
sp=importlib.util.spec_from_file_location('history',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(sp);sp.loader.exec_module(m)
class Realtor2025BrokerTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2025-stage2-session1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']if q['number']<=40}
 def text(self,n,law,art):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e['article']==art);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_all_forty_original_keys_scanned_regions_and_review_flags(self):
  m.validate(self.r,self.k);_,rows=m.paper_rows(self.r);rows=[q for q in rows if q['number']<=40];self.assertEqual(len(rows),40);self.assertEqual(self.k['answers'][:40],[5,2,1,1,4,3,5,5,1,4,3,3,3,4,5,4,5,2,5,4,2,3,5,1,3,1,4,2,4,3,2,1,3,2,3,1,2,4,2,2]);doc=m.fitz.open(ROOT/self.r['sourceFile'])
  for q in rows:
   self.assertEqual(q['subjectId'],'realtor-broker');self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed']);self.assertEqual(len(q['choiceNotes']),5);m.common.source_regions(doc,self.q[q['number']]);self.assertEqual(self.q[q['number']]['transcriptionMethod'],'local-ocr-with-complete-visual-correction')
  self.assertEqual(self.q[33]['options'][2],'ㄱ, ㄴ, ㄹ');self.assertIn('제공해서는 아니된다',self.q[10]['options'][2]);self.assertNotIn('관련되는 규정',self.q[40]['options'][4]);self.assertIn('甲과 임차인 乙',self.q[30]['prompt'])
 def test_all_primary_evidence_hashes_and_selection_hashes(self):
  for q in self.q.values():
   for e in q['legalEvidence']:
    self.assertEqual(e['asOf'],'2025-10-25');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2025-10-25');m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
 def test_monitoring_deadlines_and_reward_include_suspended_indictment(self):
  s=self.text(5,'공인중개사법 시행규칙','10-3');self.assertIn('기본모니터링업무:매분기의마지막날부터30일이내',s);self.assertIn('완료한날부터15일이내',s);self.assertIn('공소제기또는기소유예',self.text(21,'공인중개사법 시행령','36-2'));self.assertIn('50만원',self.text(21,'공인중개사법 시행령','36-2'));self.assertIn('100분의10이상',self.text(19,'공인중개사법 시행령','34'))
 def test_residential_form_separates_lease_checks_and_site_guide_identity(self):
  s=self.text(33,'공인중개사법 시행규칙','별지 제20호서식');lease=s[s.index('④'):s.index('⑤')];self.assertIn('국세및지방세체납정보',lease);self.assertIn('계약갱신요구권',lease);self.assertIn('민간임대등록여부',lease);self.assertNotIn('중개보조원',lease);self.assertIn('⑭현장안내',s);self.assertIn('신분고지여부',s);self.assertEqual(self.q[33]['answer'],3)
 def test_supply_contract_exception_and_instigation_fine(self):
  s=self.text(25,'부동산 거래신고 등에 관한 법률 시행령','별표 1');self.assertIn('법인의등기현황',s);self.assertIn('거래계약이법제3조제1항제2호',s);self.assertIn('경우는제외한다',s);self.assertIn('조장하거나방조한자',self.text(26,'부동산 거래신고 등에 관한 법률','28'));self.assertIn('제26조',self.text(26,'부동산 거래신고 등에 관한 법률','26'));self.assertEqual(self.q[26]['answer'],1)
 def test_officetel_rates_bidding_record_retention_and_commercial_closure(self):
  s=self.text(34,'공인중개사법 시행규칙','별표 2');self.assertIn('1천분의5',s);self.assertIn('1천분의4',s);self.assertIn('5년간보존',self.text(35,'공인중개사의 매수신청대리인 등록 등에 관한 규칙','16'));self.assertIn('3개월이지나면',self.text(38,'상가건물 임대차보호법','11-2'));self.assertIn('30일이내',self.text(37,'부동산 실권리자명의 등기에 관한 법률','5-2'))
