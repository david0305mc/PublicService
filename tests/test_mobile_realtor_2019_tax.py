"""2019 second-session originals, dated rules, all-answer grading and arithmetic."""
import copy,importlib.util,json,re,unicodedata,unittest
from decimal import Decimal,ROUND_HALF_EVEN
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('tax2019',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2019TaxTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2019-stage2-session2-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']}
 def text(self,n,law,article):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e['article']==article);return re.sub(r'\s','',(ROOT/e['rawFile']).with_suffix('.txt').read_text())
 def test_forty_final_keys_and_all_answer_decision_keep_session_identity(self):
  m.validate(self.r,self.k);self.assertEqual(self.k['answers'],[1,2,4,4,3,1,3,3,2,5,4,5,5,5,3,2,4,3,2,1,1,4,3,5,5,3,2,5,1,5,3,5,4,2,[1,2,3,4,5],4,5,4,4,1]);self.assertEqual(self.r['answerPage'],3);self.assertEqual(self.r['examDate'],'2019-10-26');self.assertEqual(self.r['answerPublished'],'2020-01-06');self.assertEqual(self.r['booklet'],'A');self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertTrue(self.r['fullPaperReviewed']);self.assertFalse(self.r['professionalReviewComplete']);self.assertFalse(self.r['currentLawFullyReviewed'])
  prefix,rows=m.paper_rows(self.r);self.assertEqual(prefix,'realtor-30-stage2-session2-A-');self.assertEqual(len(rows),40);self.assertEqual(rows[34]['acceptedAnswers'],[0,1,2,3,4])
  for q in rows:self.assertEqual(q['subjectId'],'realtor-disclosure-tax');self.assertEqual(q['number'],q['subjectNumber']);self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
  self.assertIn('추정',self.q[35]['explanation']);self.assertIn('공식',self.q[35]['explanation']);self.assertIn('보유기간',self.q[35]['choiceNotes'][2])
 def test_all_prompts_and_two_hundred_choices_match_original_pdf(self):
  norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—]','',unicodedata.normalize('NFKC',s));doc=m.fitz.open(ROOT/self.r['sourceFile']);self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,7)))
  for q in self.r['questions']:
   regs=[dict(page=q['page'],bounds=q['bounds'])]+q.get('continuationBounds',[]);text='\n'.join(doc[a['page']-1].get_text(clip=m.fitz.Rect(a['bounds']),sort=True)for a in regs);parts=re.split('[①②③④⑤]',text);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
  self.assertEqual([q['number']for q in self.r['questions']if q.get('continuationBounds')],[38]);self.assertEqual(self.q[38]['continuationBounds'][0]['page'],6);self.assertIn('30킬로미터',self.q[38]['options'][2]);self.assertIn('측량 준비 파일',self.q[7]['prompt'])
 def test_every_primary_receipt_is_preserved_and_available_by_exam_date(self):
  for q in self.r['questions']:
   self.assertEqual(len(q['choiceNotes']),5);self.assertTrue(q['references']);self.assertTrue(q['legalEvidence'])
   for e in q['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],'2019-10-26');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2019-10-26')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
    if e.get('textFile')and not e.get('sourceType'):
     for line in (ROOT/e['textFile']).read_text().splitlines():
      if '개정'not in line and'신설'not in line:continue
      for y,mo,d in re.findall(r'(20\d{2})\.\s*(\d{1,2})\.\s*(\d{1,2})',line):self.assertLessEqual(f'{y}-{int(mo):02}-{int(d):02}','2019-10-26')
 def test_minimum_parcel_overrides_ties_to_even_rounding(self):
  c=self.q[8]['numericCheck'];area=Decimal(c['calculatedAreaSquareMetres']);unit=Decimal(c['roundingUnitSquareMetres']);rounded=area.quantize(unit,rounding=ROUND_HALF_EVEN);self.assertEqual(rounded,0);registered=max(rounded,Decimal(c['minimumParcelSquareMetres']));self.assertEqual(registered,Decimal('0.1'));self.assertEqual(registered,Decimal(c['registeredAreaSquareMetres']));self.assertEqual(self.q[8]['answer'],3);self.assertIn('0.1제곱미터미만일때에는0.1제곱미터',self.text(8,'공간정보의 구축 및 관리 등에 관한 법률 시행령','60'))
 def test_cadastral_deadlines_symbols_and_preparation_file_are_distinct(self):
  self.assertIn('90일',self.text(4,'공간정보의 구축 및 관리 등에 관한 법률','82'));self.assertIn('60일',self.text(12,'공간정보의 구축 및 관리 등에 관한 법률','80'));self.assertIn('60일',self.q[12]['explanation']);self.assertIn('지적측량성과와다르게',self.text(7,'공간정보의 구축 및 관리 등에 관한 법률 시행령','82'));self.assertNotIn('측량준비파일',self.text(7,'공간정보의 구축 및 관리 등에 관한 법률 시행령','82'));self.assertEqual(self.q[7]['answer'],3);self.assertEqual(self.q[11]['options'][3],'제방 - 제')
 def test_historical_rules_keep_partial_provisional_and_joint_ownership_limits(self):
  e=next(e for e in self.q[17]['legalEvidence']if e.get('sourceType')=='official-registration-rule');self.assertEqual(e['observedEffectiveDate'],'2018-03-07');s=re.sub(r'\s','',(ROOT/e['textFile']).read_text());self.assertIn('제1632호',s);self.assertIn('가등기전부에관한본등기를신청할수는없다',s);self.assertIn('2018.3.7.',re.sub(r'\s','',(ROOT/e['selectionFile']).read_text()));self.assertEqual(self.q[17]['answer'],4)
  e=next(e for e in self.q[19]['legalEvidence']if e.get('sourceType')=='official-registration-rule');s=re.sub(r'\s','',(ROOT/e['textFile']).read_text());self.assertIn('제911호',s);self.assertIn('각합유자의지분을표시하지아니한다',s);self.assertIn('단독소유',s);self.assertEqual(self.q[19]['answer'],2)
  for n,k in [(17,'2004다59546'),(19,'96다23238'),(24,'2011다42430')]:self.assertTrue(any(e.get('caseNumber')==k for e in self.q[n]['legalEvidence']))
 def test_registration_reasons_and_five_property_collateral_threshold(self):
  self.assertIn('5개이상',self.text(23,'부동산등기법','78'));self.assertIn('양도액또는변제액',self.text(23,'부동산등기법','79'));self.assertEqual(self.q[23]['answer'],3);self.assertIn('등기원인과그연월일은신청정보의내용으로등기소에제공할필요가없다',self.text(21,'부동산등기규칙','121'));self.assertEqual(self.q[21]['answer'],1);self.assertEqual(self.q[20]['answer'],1);self.assertIn('제3자명의로권리이전등기',self.text(20,'부동산등기규칙','161'))
 def test_2019_local_tax_rates_remedies_and_report_before_registration(self):
  c=self.q[30]['numericCheck'];rates=list(map(Decimal,c['standardAcquisitionRatesPercent']));self.assertEqual(rates,list(map(Decimal,['2.8','2.8','2.8','2','3'])));self.assertEqual(rates.index(max(rates))+1,self.q[30]['answer']);self.assertIn('9억원이하',self.text(30,'지방세법','11'));self.assertEqual(self.q[26]['answer'],3);self.assertIn('2019년',self.q[26]['explanation']);self.assertIn('신고의무를다하지아니한경우에도',self.text(34,'지방세법','30'));self.assertEqual(self.q[34]['answer'],2)
 def test_burdened_gift_allocates_debt_and_recomputes_both_considerations(self):
  c=self.q[37]['numericCheck'];debt=Decimal(c['assumedDebtWon']);gift=Decimal(c['giftValueWon']);basis=Decimal(c['originalAcquisitionWon']);self.assertEqual(basis*debt/gift,c['transferredAcquisitionWon']);self.assertEqual(gift*debt/gift,c['transferredConsiderationWon']);mixed=debt*gift/(gift+c['otherNonTaxableGiftWon']);self.assertEqual(mixed,25000000);self.assertEqual(mixed,c['mixedGiftTaxableDebtWon']);self.assertNotEqual(mixed,debt);self.assertEqual(self.q[37]['answer'],5)
  images=[e for e in self.q[37]['legalEvidence']if e.get('sourceType')=='official-article-image'];self.assertEqual(len(images),3)
  for e in images:self.assertTrue(e['visuallyInspected']);self.assertIn('flSeq='+e['article'],(ROOT/e['selectionFile']).read_text())
 def test_foreign_gain_and_2019_holding_tax_instalments(self):
  self.assertIn('환차익을양도소득의범위에서제외',self.text(39,'소득세법','118-2'));self.assertEqual(self.q[39]['answer'],4);self.assertIn('장기보유특별공제',self.q[39]['choiceNotes'][3]);self.assertIn('공원자연환경지구',self.text(40,'지방세법 시행령','102'));self.assertEqual(self.q[40]['answer'],1);c=self.q[40]['numericCheck'];self.assertEqual(c['taxWon']-c['immediatePaymentFloorWon'],c['maximumInstalmentWon']);self.assertEqual(c['maximumInstalmentWon'],1500000);self.assertEqual(c['maximumInstalmentMonths'],6);self.assertIn('6개월',self.text(40,'종합부동산세법','20'));self.assertIn('100분의70',self.text(40,'종합부동산세법','9'))
 def test_wrong_key_future_rule_and_overclaimed_review_are_rejected(self):
  for change in ['key','booklet','pending','complete','future-rule','evidence','transcription']:
   r=copy.deepcopy(self.r)
   if change=='key':r['questions'][0]['answer']=2
   if change=='booklet':r['booklet']='B'
   if change=='pending':r['pendingOriginalNumbers']=[35]
   if change=='complete':r['fullPaperReviewed']=False
   if change=='future-rule':next(e for e in r['questions'][16]['legalEvidence']if e.get('sourceType')=='official-registration-rule')['observedEffectiveDate']='2019-10-27'
   if change=='evidence':r['questions'][0]['legalEvidence']=[]
   if change=='transcription':r['questions'][0]['transcriptionSelfChecked']=False
   with self.subTest(change=change),self.assertRaises(ValueError):m.validate(r,self.k)
if __name__=='__main__':unittest.main()
