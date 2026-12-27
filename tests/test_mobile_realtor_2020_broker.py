"""2020 stage2 first session originals and dated statutory/form controls."""
import copy,importlib.util,re,unicodedata,unittest
from datetime import date
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('broker2020',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Broker2020Tests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2020-stage2-session1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']}
 def evidence(self,n,law,article):return next(e for e in self.q[n]['legalEvidence']if e['law']==law and e.get('article')==article)
 def text(self,e):return (ROOT/e.get('textFile',str(Path(e['rawFile']).with_suffix('.txt')))).read_text()
 def test_final_keys_multiple_answer_and_complete_coverage(self):
  m.validate(self.r,self.k);self.assertEqual(self.k['answers'][:40],[4,1,2,3,4,2,3,[3,4],5,1,2,5,5,1,5,5,4,3,2,4,4,2,4,5,4,2,1,3,4,1,2,2,5,3,1,1,5,3,2,3]);self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertTrue(self.r['fullPaperReviewed']);self.assertFalse(self.r['professionalReviewComplete']);self.assertFalse(self.r['currentLawFullyReviewed'])
  prefix,rows=m.paper_rows(self.r);self.assertEqual(prefix,'realtor-31-stage2-session1-A-');self.assertEqual(len(rows),80);self.assertEqual(rows[7]['acceptedAnswers'],[2,3])
  for q in rows:
   self.assertEqual(q['examDate'],'2020-10-31');self.assertEqual(q['answerPage'],2);self.assertEqual(q['subjectId'],'realtor-broker'if q['number']<=40 else'realtor-public-law');self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed'])
 def test_eighty_prompts_and_four_hundred_choices_match_original_including_continuations(self):
  doc=m.fitz.open(ROOT/self.r['sourceFile']);norm=lambda s:re.sub(r'[\s,./\-–—「」]','',unicodedata.normalize('NFKC',re.sub('[ㆍ·․]','',s)));self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,13)))
  for q in self.r['questions']:
   regs=[dict(page=q['page'],bounds=q['bounds'])]+q.get('continuationBounds',[]);text='\n'.join(doc[a['page']-1].get_text(clip=m.fitz.Rect(a['bounds']),sort=True)for a in regs);parts=[text.rsplit('①',1)[0],*re.split('[②③④⑤]',text.rsplit('①',1)[1])]if q['number']==52 else re.split('[①②③④⑤]',text);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i))
  self.assertEqual(self.q[37]['continuationBounds'][0]['page'],6)
 def test_all_receipts_preserved_and_available_before_exam(self):
  for q in self.q.values():
   self.assertTrue(q['legalEvidence']);self.assertTrue(q['references'])
   for e in q['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],'2020-10-31');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2020-10-31')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
 def test_august_amendment_overrides_stale_june_article_selection(self):
  e=self.evidence(11,'공인중개사법','18-2');self.assertEqual(e['sourceType'],'historical-amendment');self.assertEqual(e['observedEffectiveDate'],'2020-08-21');self.assertTrue(e['versionSelectionVerified']);self.assertIn('중개보조원에 관한 사항은 명시해서는 아니 된다',self.text(e));self.assertIn('제18조의3(인터넷',self.text(self.evidence(11,'공인중개사법','18-3')))
  e=self.evidence(25,'공인중개사법','51');text=self.text(e);section=text[text.index('제51조(과태료)'):];self.assertIn('제18조의2제4항 각 호를 위반하여 부당한 표시',section);self.assertIn('500만원',section);self.assertIn('분기별',self.text(self.evidence(11,'공인중개사법 시행규칙','10-3')))
 def test_late_october_annex_prevails_over_stale_instruction_on_unchanged_trade_form(self):
  e=self.evidence(35,'부동산 거래신고 등에 관한 법률 시행령','별표1');self.assertEqual(e['observedEffectiveDate'],'2020-10-27');text=re.sub(r'\s','',self.text(e));self.assertIn('6억원이상',text);self.assertIn('투기과열지구또는조정대상지역',text)
  form=self.evidence(35,'부동산 거래신고 등에 관한 법률 시행규칙','별지 제1호서식');self.assertIn('3억원',re.sub(r'\s','',self.text(form)));self.assertIn('종전 3억원',self.q[35]['choiceNotes'][1]);self.assertIn('매수인이',self.q[35]['choiceNotes'][1]);self.assertIn('선택비용',self.text(form));self.assertIn('전용면적',self.text(form))
 def test_original_contract_and_four_disclosure_forms_support_shared_fields(self):
  for form in ['별지 제14호서식','별지 제15호서식']:
   e=self.evidence(34,'공인중개사법 시행규칙',form);text=re.sub(r'\s','',self.text(e));self.assertIn('중개보수요율표',text);self.assertIn('유효기간',text);self.assertIn('차액환급',text)
  for form in ['별지 제20호서식','별지 제20호의2서식','별지 제20호의3서식','별지 제20호의4서식']:
   e=self.evidence(38,'공인중개사법 시행규칙',form);text=re.sub(r'\s','',self.text(e));self.assertIn('권리관계',text);self.assertIn('거래예정금액',text);self.assertIn('공시되지않은물건의권리',text);self.assertTrue(e['visuallyInspectedPages'])
 def test_historical_days_scope_and_lease_thresholds(self):
  self.assertIn('15일',self.text(self.evidence(16,'공인중개사법 시행령','26')));self.assertIn('30일',self.text(self.evidence(40,'부동산 거래신고 등에 관한 법률','3')));self.assertIn('180',self.text(self.evidence(28,'부동산 거래신고 등에 관한 법률 시행령','9')));self.assertIn('9억원',self.text(self.evidence(32,'상가건물 임대차보호법 시행령','2')));self.assertIn('1월 이상 2년 이하',self.text(self.evidence(37,'공인중개사의 매수신청대리인 등록 등에 관한 규칙','22')))
  self.assertLess((date(2019,12,5)-date(2019,3,5)).days,365);self.assertLess((date(2020,10,16)-date(2018,3,6)).days,3*365);self.assertIn('제40조',self.q[14]['explanation'])
 def test_cases_are_primary_and_match_actual_case_numbers(self):
  for n,case in [(4,'2013도3246'),(15,'63아62'),(18,'2004도62'),(18,'2005다32159'),(31,'2017다257715'),(36,'2005다22688')]:
   e=next(e for e in self.q[n]['legalEvidence']if e.get('caseNumber')==case);self.assertIn(case,re.sub(r'\s','',self.text(e)));self.assertLessEqual(e['decisionDate'],'2020-10-31')
  self.assertIn('계약 체결 당시',self.q[31]['explanation']);self.assertIn('매각대금 지급기한일',self.q[37]['choiceNotes'][2])
 def test_wrong_multiple_answer_false_complete_and_future_evidence_are_rejected(self):
  for change in ['key','complete','future','missing']:
   r=copy.deepcopy(self.r)
   if change=='key':r['questions'][7]['answer']=3
   if change=='complete':r['questions'].pop()
   if change=='future':r['questions'][10]['legalEvidence'][0]['observedEffectiveDate']='2020-11-01'
   if change=='missing':r['questions'][10]['legalEvidence']=[]
   with self.subTest(change=change),self.assertRaises(ValueError):m.validate(r,self.k)
 def test_public_august_farm_amendment_and_transition(self):
  e=self.evidence(80,'농지법','24-2');self.assertEqual(e['sourceType'],'historical-amendment');self.assertEqual(e['observedEffectiveDate'],'2020-08-12');t=self.text(e);self.assertIn('5년 이상',t);self.assertIn('이 법 시행 이후 체결되는 임대차계약',t);self.assertIn('비닐하우스',self.text(self.evidence(80,'농지법 시행령','24-2')));self.assertIn('5년',self.q[80]['explanation'])
 def test_public_annexes_costs_and_supervision_limits(self):
  for n,law,a,term in [(43,'국토의 계획 및 이용에 관한 법률 시행령','별표1','농수산물집하장'),(46,'국토의 계획 및 이용에 관한 법률 시행령','별표23','동물 및 식물'),(46,'건축법 시행령','별표1','동물 전용의 장례식장'),(50,'국토의 계획 및 이용에 관한 법률 시행령','별표1의2','입목의 벌채'),(66,'주택법 시행령','별표4','소유자 전원')]:
   e=self.evidence(n,law,a);self.assertEqual(e['sourceType'],'official-annex');self.assertTrue(e['visuallyInspectedPages']);self.assertIn(re.sub(r'\s','',term),re.sub(r'\s','',self.text(e)))
  self.assertIn('1년의 범위',self.text(self.evidence(70,'주택법','43')));self.assertIn('일부를',self.text(self.evidence(58,'도시개발법','56')));self.assertIn('3분의 2',self.text(self.evidence(58,'도시개발법','55')));self.assertEqual(self.q[65]['continuationBounds'][0]['page'],10)
if __name__=='__main__':unittest.main()
