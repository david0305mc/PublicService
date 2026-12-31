# coding: utf-8
"""2022 civil originals, officially accepted alternatives and dated lease exceptions."""
import copy,importlib.util,re,unicodedata,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('civil2022',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2022CivilTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2022-stage1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']if q['number']>40}
 def text(self,n,law,a):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e.get('article')==a);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def case(self,n,number):return next(e for e in self.q[n]['legalEvidence']if e.get('caseNumber')==number)
 def test_full_paper_and_exact_civil_keys_preserve_both_exceptions(self):
  m.validate(self.r,self.k);self.assertEqual(self.k['answers'][40:],[4,5,4,3,1,2,1,5,5,1,2,5,2,1,2,[3,5],4,1,1,3,2,2,5,3,3,2,4,4,3,3,5,5,1,3,3,4,4,4,5,2]);self.assertTrue(self.r['fullPaperReviewed']);self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertFalse(self.r['professionalReviewComplete']);self.assertFalse(self.r['currentLawFullyReviewed']);prefix,rows=m.paper_rows(self.r);self.assertEqual(len(rows),80);self.assertEqual(rows[9]['acceptedAnswers'],list(range(5)));self.assertEqual(rows[55]['acceptedAnswers'],[2,4])
  for q in rows[40:]:self.assertEqual(q['subjectId'],'realtor-civil');self.assertEqual(q['subjectNumber'],q['number']-40);self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
 def test_forty_prompts_and_two_hundred_options_match_all_original_regions(self):
  norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—「」]','',unicodedata.normalize('NFKC',s));doc=m.fitz.open(ROOT/self.r['sourceFile']);self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,13)));self.assertEqual([q['number']for q in self.q.values()if q.get('continuationBounds')],[50,57,64,71,78])
  for q in self.q.values():
   regions=[dict(page=q['page'],bounds=q['bounds']),*q.get('continuationBounds',[])];t='\n'.join(doc[a['page']-1].get_text(clip=m.fitz.Rect(a['bounds']),sort=True)for a in regions);parts=re.split('[①②③④⑤]',t);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
 def test_primary_receipts_and_no_post_exam_cases(self):
  for q in self.q.values():
   self.assertEqual(len(q['choiceNotes']),5);self.assertTrue(q['references']);self.assertTrue(q['legalEvidence'])
   for e in q['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],'2022-10-29');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2022-10-29')
    if e.get('sourceType')=='court-decision':continue
    for line in (ROOT/e['textFile']).read_text().splitlines():
     if '개정'not in line and'신설'not in line:continue
     for y,mo,d in re.findall(r'(20\d{2})\.\s*(\d{1,2})\.\s*(\d{1,2})',line):self.assertLessEqual(f'{y}-{int(mo):02}-{int(d):02}','2022-10-29')
 def test_original_multiple_answer_decision_is_not_given_a_fabricated_reason(self):
  c=self.q[56]['officialDecisionCheck'];self.assertEqual(c['acceptedChoices'],[3,5]);self.assertFalse(c['officialReasonProvided']);self.assertFalse(c['inferDecisionReason']);self.assertIn('추정하지',self.q[56]['explanation']);self.assertIn('소급',self.q[56]['choiceNotes'][2]);self.assertIn('등기함으로써',self.text(56,'민법','245'));self.assertIn('점유를개시한때에소급',self.text(56,'민법','247'))
 def test_lawful_direct_trade_and_one_off_brokerage_differ_from_insurance_fraud(self):
  for number in ['2016다259677','2010다86525','99다49064']:self.assertLessEqual(self.case(42,number)['decisionDate'],'2022-10-29')
  e=self.case(42,'99다49064');self.assertIn('보험사고를가장',re.sub(r'\s','',(ROOT/e['textFile']).read_text()));self.assertIn('단속규정',self.q[42]['choiceNotes'][0]);self.assertIn('1회',self.q[42]['choiceNotes'][1])
 def test_conditions_agency_and_silent_ratification_are_not_reversed(self):
  self.assertIn('법률행위는무효',self.text(46,'민법','151'));self.assertIn('98다42356',self.case(46,'98다42356')['caseNumber']);self.assertIn('거절한것으로본다',self.text(50,'민법','131'));self.assertIn('대리인의사망',self.text(47,'민법','127'));self.assertIn('각자가',self.text(48,'민법','119'));self.assertIn('기준',self.q[49]['explanation'])
 def test_mortgage_cap_and_claims_after_junior_foreclosure(self):
  self.assertEqual(self.q[59]['answer'],1);self.assertIn('확정되지는않는다',re.sub(r'\s','',self.q[59]['explanation']));self.assertIn('2억 5천만원',self.q[59]['choiceNotes'][2]);e=self.case(59,'99다26085');self.assertIn('경락대금을완납한때',re.sub(r'\s','',(ROOT/e['textFile']).read_text()));self.assertIn('다른채권보다먼저',self.text(61,'민법','323'));self.assertIn('경매',self.text(61,'민법','322'))
 def test_simultaneous_performance_and_reservation_periods_remain_separate(self):
  self.assertEqual({e.get('caseNumber')for e in self.q[66]['legalEvidence']if e.get('sourceType')=='court-decision'},{'2018다242727','2005다4529','2004다32992'});self.assertIn('먼저',self.q[66]['choiceNotes'][2]);self.assertIn('20년',self.q[70]['choiceNotes'][1]);self.assertIn('제척기간',self.q[70]['choiceNotes'][3]);self.assertIn('일반 채권',self.q[72]['explanation']);self.assertIn('특별법',self.case(72,'90다13420')['reviewScope'])
 def test_sejong_over_limit_lease_retains_opposability_and_closure_termination(self):
  c=self.q[76]['numericCheck'];converted=c['depositWon']+c['monthlyRentWon']*c['rentMultiplier'];self.assertEqual(converted,c['convertedDepositWon']);self.assertGreater(converted,c['sejongLimitWon']);self.assertTrue(c['beyondLimit']);self.assertTrue(c['opposabilityApplies']);self.assertFalse(c['fixedDatePriorityApplies']);self.assertTrue(c['pandemicClosureTerminationApplies']);self.assertIn('5억4천만원',self.text(76,'상가건물 임대차보호법 시행령','2'));self.assertIn('제11조의2',self.text(76,'상가건물 임대차보호법','2'));self.assertIn('총3개월이상',self.text(76,'상가건물 임대차보호법','11-2'));self.assertIn('2022.1.4',self.text(76,'상가건물 임대차보호법','11-2'))
 def test_common_area_cases_and_managers_use_pre_exam_rules(self):
  self.assertEqual(self.case(77,'2019다245822')['decisionDate'],'2020-10-15');self.assertEqual(self.case(77,'2017다220744')['decisionDate'],'2020-05-21');self.assertIn('인도',self.q[77]['choiceNotes'][0]);self.assertIn('10인이상',self.text(80,'집합건물의 소유 및 관리에 관한 법률','24'));self.assertIn('규약으로달리정한',self.text(80,'집합건물의 소유 및 관리에 관한 법률','26-3'));self.assertIn('부득이한사유',self.text(80,'집합건물의 소유 및 관리에 관한 법률 시행령','10'))
 def test_wrong_keys_future_receipts_and_false_completeness_are_rejected(self):
  for change in ['key','future','complete','hash']:
   r=copy.deepcopy(self.r)
   if change=='key':r['questions'][55]['answer']=5
   if change=='future':r['questions'][76]['legalEvidence'][-1]['decisionDate']='2022-10-30'
   if change=='complete':r['fullPaperReviewed']=False
   if change=='hash':r['questions'][75]['legalEvidence'][0]['sha256']='0'*64
   with self.subTest(change=change),self.assertRaises(ValueError):m.paper_rows(r)if change=='hash'else m.validate(r,self.k)
if __name__=='__main__':unittest.main()
