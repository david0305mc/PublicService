"""2018 second session: originals, historical tax rules and accepted alternatives."""
import copy,importlib.util,json,re,unicodedata,unittest
from decimal import Decimal
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('tax2018',ROOT/'scripts/prepare-mobile-realtor-history.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2018Session2Tests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2018-stage2-session2-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']}
 def evidence_text(self,n,law,article):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e['article']==article)
  return (ROOT/e['rawFile']).with_suffix('.txt').read_text()
 def test_full_final_key_and_multi_answer_decision(self):
  m.validate(self.r,self.k)
  self.assertEqual(self.k['answers'],[1,2,4,5,3,1,3,4,2,3,5,2,3,3,4,1,2,2,4,5,1,5,4,5,1,4,4,[3,5],4,5,1,3,2,3,5,2,1,5,5,2])
  self.assertEqual(self.r['answerPage'],3);self.assertEqual(self.r['booklet'],'A');self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertTrue(self.r['fullPaperReviewed']);self.assertFalse(self.r['professionalReviewComplete']);self.assertFalse(self.r['currentLawFullyReviewed'])
  prefix,rows=m.paper_rows(self.r);self.assertEqual(prefix,'realtor-29-stage2-session2-A-');self.assertEqual(len(rows),40);self.assertEqual(rows[27]['acceptedAnswers'],[2,4]);self.assertEqual(rows[27]['answer'],2)
  for q in rows:
   self.assertEqual(q['examId'],'realtor-2018-stage2-session2-a');self.assertEqual(q['subjectId'],'realtor-disclosure-tax');self.assertEqual(q['number'],q['subjectNumber']);self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed');self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
 def test_all_forty_originals_and_two_hundred_choices_match_pdf(self):
  doc=m.fitz.open(ROOT/self.r['sourceFile']);norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—]','',unicodedata.normalize('NFKC',s))
  self.assertEqual(self.r['visuallyInspectedPages'],[1,2,3,4,5,6])
  for q in self.r['questions']:
   regs=[dict(page=q['page'],bounds=q['bounds'])]+q.get('continuationBounds',[]);text='\n'.join(doc[a['page']-1].get_text(clip=m.fitz.Rect(a['bounds']),sort=True)for a in regs);parts=re.split('[①②③④⑤]',text);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
  self.assertEqual(self.q[17]['continuationBounds'][0]['page'],3);self.assertEqual(self.q[40]['page'],6)
 def test_every_article_case_and_table_is_preserved_and_predates_exam(self):
  for q in self.r['questions']:
   self.assertTrue(q['legalEvidence']);self.assertEqual(len(q['choiceNotes']),5)
   for e in q['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],'2018-10-27');self.assertLessEqual(e['decisionDate']if e.get('sourceType')=='court-decision'else e['observedEffectiveDate'],'2018-10-27')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
    # An as-of heading alone is insufficient: dated individual articles must not contain later amendments.
    if e.get('textFile'):
     text=(ROOT/e['textFile']).read_text()
     for line in text.splitlines():
      if '개정'not in line and '신설'not in line:continue
      for y,mo,d in re.findall(r'(20\d{2})\.\s*(\d{1,2})\.\s*(\d{1,2})',line):self.assertLessEqual(f'{y}-{int(mo):02}-{int(d):02}','2018-10-27',(q['number'],e['law'],e['article']))
 def test_official_image_tables_are_linked_from_historical_statutes(self):
  for n,seq in [(1,'28067362'),(26,'22108478')]:
   e=next(e for e in self.q[n]['legalEvidence']if e.get('sourceType')=='official-statute-table-image');self.assertTrue(e['visuallyInspected']);self.assertIn('flSeq='+seq,(ROOT/e['selectionFile']).read_text());self.assertIn('flSeq='+seq,e['sourceUrl'])
  self.assertIn('목장용지는 목',self.q[1]['explanation']);self.assertIn('하천은 천',self.q[1]['explanation'])
 def test_2018_property_tax_caps_and_installments(self):
  text=self.evidence_text(26,'지방세법','122')
  for v in ['100분의 105','100분의 110','100분의 130']:self.assertIn(v,text)
  self.assertIn('6억원을 초과',text);self.assertIn('130%',self.q[26]['explanation']);self.assertIn('수탁자',self.evidence_text(26,'지방세법','107'));self.assertIn('10%',self.q[26]['choiceNotes'][1])
  text=self.evidence_text(26,'지방세법 시행령','116');self.assertIn('500만원을 초과하는 금액',text);self.assertIn('2개월',self.evidence_text(26,'지방세법','118'))
 def test_multi_answer_forest_question_does_not_drop_grandfather_condition(self):
  self.assertEqual(self.q[28]['answer'],[3,5]);text=self.evidence_text(28,'지방세법 시행령','102');self.assertIn('1989년 12월 31일 이전부터 소유',text)
  self.assertIn('③ㆍ⑤',self.q[28]['explanation']);self.assertIn('1989년 12월 31일',self.q[28]['choiceNotes'][4]);self.assertIn('모든 개발제한구역 임야가 종합합산된다는 뜻도 아니다',self.q[28]['choiceNotes'][4])
 def test_purchase_cost_and_historical_high_price_calculations(self):
  q=self.q[30];self.assertEqual(sum([500000000,10000000,1000000]),511000000);self.assertEqual(q['numericCheck']['result'],511000000);self.assertEqual(q['answer'],5);self.assertIn('중복',q['explanation'])
  text=self.evidence_text(30,'지방세법 시행령','18');self.assertIn('채무인수액',text);self.assertIn('매각차손',text)
  taxable=Decimal(400000000)*(Decimal(1200000000)-Decimal(900000000))/Decimal(1200000000);self.assertEqual(taxable,100000000);self.assertEqual(self.q[34]['numericCheck']['result'],int(taxable));self.assertIn('9억원',self.q[34]['choiceNotes'][3]);self.assertIn('9억원',self.evidence_text(34,'소득세법 시행령','156'))
 def test_historical_home_transfer_and_refund_penalty_bases(self):
  text=self.evidence_text(38,'소득세법 시행령','155');self.assertIn('60세 미만인 경우를 포함',text);self.assertIn('합친 날부터 10년 이내',text);self.assertIn('혼인한 날부터 5년 이내',text)
  text=self.evidence_text(35,'소득세법','114-2');self.assertIn('해당 건물 환산가액의 100분의 5',text);self.assertIn('산출세액의 5%',self.q[35]['choiceNotes'][2])
  self.assertIn('납세의무가 성립한 날',self.evidence_text(27,'국세기본법 시행령','12-3'))
 def test_registry_answers_have_precise_statute_and_pre_exam_case_support(self):
  self.assertIn('날인 또는 서명',self.evidence_text(14,'부동산등기규칙','57'));self.assertIn('대위하여',self.evidence_text(17,'부동산등기법','41'));self.assertIn('접수번호',self.evidence_text(17,'부동산등기법','61'));self.assertIn('주민등록번호',self.evidence_text(24,'부동산등기규칙','48'))
  for n,case,needle in [(13,'89다카12398','진정한 등기명의'),(19,'78마282','본등기금지가처분')]:
   e=next(e for e in self.q[n]['legalEvidence']if e.get('caseNumber')==case);self.assertIn(needle,(ROOT/e['rawFile']).with_suffix('.txt').read_text())
 def test_wrong_key_missing_or_future_evidence_and_overclaims_are_rejected(self):
  for change in ['key','multi-key','booklet','pending','complete','evidence','future-law','future-case']:
   r=copy.deepcopy(self.r)
   if change=='key':r['questions'][0]['answer']=2
   if change=='multi-key':r['questions'][27]['answer']=3
   if change=='booklet':r['booklet']='B'
   if change=='pending':r['pendingOriginalNumbers']=[40]
   if change=='complete':r['fullPaperReviewed']=False
   if change=='evidence':r['questions'][0]['legalEvidence']=[]
   if change=='future-law':r['questions'][0]['legalEvidence'][0]['observedEffectiveDate']='2018-10-28'
   if change=='future-case':next(e for e in r['questions'][18]['legalEvidence']if e.get('sourceType')=='court-decision')['decisionDate']='2018-10-28'
   with self.subTest(change=change),self.assertRaises(ValueError):m.validate(r,self.k)
if __name__=='__main__':unittest.main()
