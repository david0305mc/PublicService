"""2021 broker originals, final alternatives and exam-date primary evidence."""
import copy,importlib.util,json,re,unittest,unicodedata
from datetime import date
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('realtor2021broker',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2021BrokerTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2021-stage2-session1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']if q['number']<=40}
 def text(self,n,law,article):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e.get('article')==article);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def case(self,n,number):
  e=next(e for e in self.q[n]['legalEvidence']if e.get('caseNumber')==number);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_eighty_official_keys_and_forty_reviewed_broker_rows(self):
  m.validate(self.r,self.k);self.assertEqual(self.k['answers'][:40],[4,1,3,5,1,4,4,3,2,3,3,4,2,5,2,3,5,4,2,2,1,1,5,2,5,4,3,5,5,4,1,1,5,[1,4],3,2,3,1,5,[1,2,3,4,5]]);self.assertEqual(self.r['examDate'],'2021-10-30');self.assertEqual(self.r['answerPublished'],'2022-02-03');self.assertTrue(self.r['fullPaperReviewed']);self.assertEqual(self.r['pendingOriginalNumbers'],[])
  prefix,rows=m.paper_rows(self.r);self.assertEqual(prefix,'realtor-32-stage2-session1-A-');self.assertEqual(len(rows),80);self.assertEqual(rows[33]['acceptedAnswers'],[0,3]);self.assertEqual(rows[39]['acceptedAnswers'],list(range(5)))
  for q in rows:self.assertEqual(q['subjectId'],'realtor-broker'if q['number']<=40 else'realtor-public-law');self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed');self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
 def test_all_source_prompts_two_hundred_choices_and_continuations(self):
  norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—「」]','',unicodedata.normalize('NFKC',s));doc=m.fitz.open(ROOT/self.r['sourceFile']);self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,13)));self.assertEqual([q['number']for q in self.q.values()if q.get('continuationBounds')],[4,10,17])
  for q in self.q.values():
   regions=[{'page':q['page'],'bounds':q['bounds']},*q.get('continuationBounds',[])];t='\n'.join(doc[r['page']-1].get_text(clip=m.fitz.Rect(r['bounds']),sort=True)for r in regions);parts=re.split('[①②③④⑤]',t);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
 def test_preserved_primary_receipts_and_dates(self):
  for q in self.q.values():
   self.assertEqual(len(q['choiceNotes']),5)
   for e in q['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],'2021-10-30');self.assertLessEqual(e['decisionDate']if e.get('sourceType')=='court-decision'else e['observedEffectiveDate'],'2021-10-30')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
    if e.get('sourceType')in ['official-form','official-annex']:
     self.assertEqual(e['visuallyInspectedPages'],list(range(1,e['pages']+1)));self.assertEqual(len(m.fitz.open(ROOT/e['rawFile'])),e['pages'])
 def test_transfer_type_grave_right_uses_september_2021_case(self):
  n='2017다271834,271841';t=self.case(4,n);self.assertIn('성립한때부터',t);e=next(e for e in self.q[4]['legalEvidence']if e.get('caseNumber')==n);self.assertEqual(e['decisionDate'],'2021-09-16');self.assertIn('시효취득형',self.q[4]['explanation']);self.assertIn('2021-09-16',self.q[4]['explanation']);self.assertIn('일시적인멸실',self.case(4,'2016다231358'))
 def test_title_trust_and_brokerage_after_contract(self):
  self.assertIn('대위하여',self.case(3,'2001다61654'));self.assertIn('부당이득반환',self.case(3,'2008다55290,55306'));self.assertIn('이주자택지',self.case(1,'2011다23682'));self.assertIn('계약상의무의실현',self.case(19,'2012다102940'));self.assertIn('유사한명칭',self.case(8,'2006도9334'))
 def test_policy_committee_and_advertising_education_order(self):
  self.assertIn('7명이상11명',self.text(2,'공인중개사법 시행령','1-2'));self.assertIn('제1차관',self.text(2,'공인중개사법 시행령','1-2'));self.assertIn('미리지명',self.text(2,'공인중개사법 시행령','1-4'));self.assertIn('중개보조원에관한사항은명시해서는아니',self.text(5,'공인중개사법','18-2'));self.assertIn('교육을받도록한후',self.text(7,'공인중개사법 시행규칙','8'));self.assertIn('1년이하',self.text(8,'공인중개사법','49'))
 def test_historical_guarantee_amounts_and_real_form_fields(self):
  t=self.text(15,'공인중개사법 시행령','24');self.assertIn('법인인개업공인중개사:2억원이상',t);self.assertIn('법인이아닌개업공인중개사:1억원이상',t);self.assertIn('보장금액1천만원',t);f=self.text(14,'공인중개사법 시행규칙','별지 제18호서식');self.assertIn('거래정보사업자지정대장',f);self.assertIn('전문자격자',f);self.assertNotIn('부가통신',f);f=self.text(26,'공인중개사법 시행규칙','별지 제25호서식');self.assertIn('변경후보증내용',f);self.assertIn('변경전보증내용',f)
 def test_sanction_succession_uses_different_statutory_periods(self):
  c=self.q[21]['periodCheck'];d=lambda key:date.fromisoformat(c[key]);self.assertLess(d('effectReregistrationDate'),d('effectDispositionDate').replace(year=2021));self.assertGreater(d('suspensionReregistrationDate'),d('suspensionClosureDate').replace(year=2021));self.assertGreater(d('revocationReregistrationDate'),d('revocationClosureDate').replace(year=2021));t=self.text(21,'공인중개사법','40');self.assertIn('그처분일부터1년간',t);self.assertIn('폐업기간이1년을초과',t);self.assertIn('이3년을초과한경우',t);self.assertIn('최근1년',self.text(24,'공인중개사법','38'));self.assertIn('2회이상',self.text(24,'공인중개사법','38'))
 def test_june_2021_rental_reporting_thresholds_are_strict_and_alternative(self):
  self.assertIn('체결일부터30일이내',self.text(35,'부동산 거래신고 등에 관한 법률','6-2'));t=self.text(35,'부동산 거래신고 등에 관한 법률 시행령','4-3');self.assertIn('6천만원을초과하거나월차임이30만원을초과',t);self.assertIn('보증금및차임의증감없이',t);self.assertIn('주택임대차계약신고서',self.text(35,'부동산 거래신고 등에 관한 법률 시행규칙','별지 제5호의2서식'));c=self.q[35]['numericCheck'];self.assertEqual([c['depositThresholdWon'],c['monthlyRentThresholdWon'],c['days']],[60000000,300000,30]);self.assertEqual(c['combination'],'or');self.assertEqual(c['thresholdComparison'],'strictly-greater')
 def test_both_final_key_exceptions_preserve_official_decision_without_inventing_reason(self):
  for n,expected in [(34,[1,4]),(40,list(range(1,6)))]:
   q=self.q[n];self.assertEqual(q['answer'],expected);self.assertIn('추정하지',q['explanation']);self.assertTrue(all('공식'in q['choiceNotes'][i-1]for i in expected))
  t=self.text(34,'부동산 거래신고 등에 관한 법률 시행령','별표1');self.assertIn('거래당사자중국가등이포함되어있는경우는제외',t);self.assertIn('6억원이상',t);self.assertIn('지방공단',self.text(34,'부동산 거래신고 등에 관한 법률 시행령','3'))
 def test_historical_land_area_notice_and_enforcement_limits(self):
  self.assertIn('녹지지역:100제곱미터',self.text(39,'부동산 거래신고 등에 관한 법률 시행령','9'));self.assertIn('5일후',self.text(39,'부동산 거래신고 등에 관한 법률','10'));t=self.text(38,'부동산 거래신고 등에 관한 법률 시행령','16');self.assertIn('3개월이내',t);self.assertIn('100분의7',t);self.assertIn('30일이내',t);self.assertIn('1개월이내',self.text(39,'부동산 거래신고 등에 관한 법률','16'));self.assertIn('5만분의1또는2만5천분의1',self.text(40,'부동산 거래신고 등에 관한 법률 시행령','7'))
 def test_wrong_key_future_evidence_and_false_completion_are_rejected(self):
  for change in ['key34','key40','futurelaw','futurecase','complete','transcription']:
   r=copy.deepcopy(self.r)
   if change=='key34':r['questions'][33]['answer']=1
   if change=='key40':r['questions'][39]['answer']=3
   if change=='futurelaw':r['questions'][0]['legalEvidence'][0]['observedEffectiveDate']='2021-10-31'
   if change=='futurecase':next(e for e in r['questions'][3]['legalEvidence']if e.get('sourceType')=='court-decision')['decisionDate']='2021-10-31'
   if change=='complete':r['fullPaperReviewed']=False
   if change=='transcription':r['questions'][0]['transcriptionSelfChecked']=False
   with self.subTest(change=change),self.assertRaises(ValueError):m.validate(r,self.k)
if __name__=='__main__':unittest.main()
