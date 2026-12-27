"""Independent 2019 stage1 originals, dated evidence, table structure and arithmetic."""
import copy,importlib.util,json,re,unicodedata,unittest
from decimal import Decimal as D
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('realty2019',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2019Tests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2019-stage1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']}
 def evidence_text(self,n,law,article):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e['article']==article);return (ROOT/e['rawFile']).with_suffix('.txt').read_text()
 def test_final_key_complete_coverage_and_all_answer_decision(self):
  m.validate(self.r,self.k);self.assertEqual(self.k['answers'][:40],[2,3,4,5,1,1,5,5,2,5,1,3,5,5,1,3,4,2,2,4,3,1,4,4,3,3,1,1,5,2,2,2,3,4,5,4,3,3,5,2]);self.assertEqual(len(self.k['answers']),80);self.assertEqual(self.k['answers'][79],[1,2,3,4,5]);self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertTrue(self.r['fullPaperReviewed']);self.assertFalse(self.r['professionalReviewComplete']);self.assertFalse(self.r['currentLawFullyReviewed'])
  prefix,rows=m.paper_rows(self.r);self.assertEqual(prefix,'realtor-30-stage1-A-');self.assertEqual(len(rows),80)
  for q in rows:
   self.assertEqual(q['year'],2019);self.assertEqual(q['examDate'],'2019-10-26');self.assertEqual(q['booklet'],'A');self.assertEqual(q['answerPage'],1);self.assertEqual(q['subjectId'],'realtor-realty'if q['number']<=40 else'realtor-civil');self.assertEqual(q['subjectNumber'],q['number']if q['number']<=40 else q['number']-40);self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
 def test_all_eighty_prompts_and_four_hundred_choices_match_source_pdf(self):
  doc=m.fitz.open(ROOT/self.r['sourceFile']);norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—]','',unicodedata.normalize('NFKC',s))
  self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,13)))
  for q in self.r['questions']:
   regs=[dict(page=q['page'],bounds=q['bounds'])]+q.get('continuationBounds',[]);text='\n'.join(doc[a['page']-1].get_text(clip=m.fitz.Rect(a['bounds']),sort=True)for a in regs);parts=re.split('[①②③④⑤]',text);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(original,own)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(original),norm(own),(q['number'],i+1))
  for n,page in [(4,1),(18,3),(25,4),(32,5),(50,8),(57,9),(63,10),(70,11)]:self.assertEqual(self.q[n]['continuationBounds'][0]['page'],page)
  self.assertEqual(self.q[40]['page'],6)
 def test_original_table_choices_do_not_conflate_economic_and_physical_concepts(self):
  q=self.q[1];self.assertEqual(len(q['content']['options']),5)
  for i,option in enumerate(q['content']['options']):
   table=option[0][0];self.assertEqual(table['type'],'table');self.assertEqual(table['rows'][0],['경제적 개념','물리적(기술적) 개념']);self.assertEqual(table['sourceText'],q['options'][i])
  self.assertEqual(q['content']['options'][1][0][0]['rows'][1],['ㄱ, ㄴ, ㄹ, ㅂ','ㄷ, ㅁ, ㅅ'])
 def test_tax_employment_probability_and_standard_land_tables_keep_cells(self):
  tables={}
  for n in [6,16,26,39]:
   tokens=[t for paragraph in self.q[n]['content']['prompt']for t in paragraph if t['type']=='table'];self.assertEqual(len(tokens),1);tables[n]=tokens[0]['rows'];self.assertTrue(tokens[0]['sourceText'])
  self.assertEqual(tables[6],[['구분','보유단계','취득단계','처분단계'],['국세','(ㄱ)','상속세','(ㄷ)'],['지방세','(ㄴ)','취득세','-']])
  self.assertEqual(tables[16][1],['X산업','고용자수','100','140','240']);self.assertEqual(tables[16][3],['Y산업','고용자수','100','60','160']);self.assertEqual(tables[16][-1][-3:],['200','200','400'])
  self.assertEqual(tables[26][2],['정상적','40','( )','8']);self.assertEqual(tables[39][2],['2','C동 110','일반상업지역','상업용','2,000,000']);self.assertEqual(tables[39][1][2],'일반공업지역')
 def test_elasticity_quantity_lq_and_expected_returns_use_original_inputs(self):
  check=lambda n:self.q[n]['numericCheck'];self.assertEqual(-D('.6')*3+D('.4')*3+D('.2')*3,check(8)['totalChangePercent']);self.assertEqual(800-2*200,check(10)['oldQuantity']);self.assertEqual(800-2*300,check(10)['newQuantity']);self.assertEqual(200-400,check(10)['quantityChange'])
  self.assertEqual(round((100/200)/(240/400),2),check(16)['aX']);self.assertEqual(round((60/200)/(160/400),2),check(16)['bY']);self.assertEqual((D(8)-D('.2')*4-D('.4')*10)/D('.4'),check(26)['normalReturnPercent'])
  self.assertEqual(self.q[11]['answer'],1);self.assertIn('건축기간이 짧을수록',self.q[11]['choiceNotes'][4]);self.assertIn('비체계적',self.q[27]['explanation']);self.assertIn('0으로',self.q[28]['explanation'])
 def test_ratio_analysis_keeps_possible_and_effective_income_distinct(self):
  c=self.q[29]['numericCheck'];gross=20000000;vacancy=gross*D('.25');effective=gross-vacancy;expense=gross*D('.5');noi=effective-expense;debt=5000000
  for k,v in [('potentialGrossIncome',gross),('vacancy',vacancy),('effectiveGrossIncome',effective),('operatingExpense',expense),('netOperatingIncome',noi)]:self.assertEqual(c[k],v)
  self.assertEqual(noi/debt,c['dcr']);self.assertEqual(debt/D(12500000),D(str(c['dti'])));self.assertEqual((expense+debt)/effective,c['defaultRatio']);self.assertEqual(expense/effective,D(c['operatingExpenseRatioNumerator'])/D(c['operatingExpenseRatioDenominator']));self.assertEqual(self.q[29]['answer'],5)
 def test_discounted_income_percentage_rent_and_capitalization_are_recomputed(self):
  check=lambda n:self.q[n]['numericCheck'];noi=[(50000000+2000000*t)-(20000000+1000000*t)for t in range(3)];pv=[D(a)*b for a,b in zip(noi,[D('.95'),D('.90'),D('.85')])];self.assertEqual(noi,check(32)['annualNetOperatingIncome']);self.assertEqual(pv,check(32)['annualPresentValue']);self.assertEqual(sum(pv),check(32)['totalPresentValue'])
  sales=500*200000;base=500*60000;additional=(sales-50000000)*D('.1');self.assertEqual(base+additional,check(34)['totalRent']);self.assertEqual(additional,check(34)['additionalRent'])
  effective=D(80000000)*D('.9');expense=4000000+1000000+2000000;self.assertEqual(effective-expense,check(37)['netOperatingIncome']);self.assertEqual((effective-expense)/D('.1'),check(37)['value']);self.assertEqual(check(37)['excluded'],['영업소득세','부채서비스액'])
  self.assertEqual(D(2000000)*D('1.05')*D('1.10'),check(39)['valuePerSquareMeter']);self.assertEqual(check(39)['selectedStandard'],2)
 def test_every_legal_and_official_receipt_is_preserved_and_available_at_exam(self):
  for n in [3,4,5,6,18,19,20,23,30,31,35,36,37,38,39,40]+list(range(41,81)):
   self.assertTrue(self.q[n]['legalEvidence'],n)
   for e in self.q[n]['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],'2019-10-26');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2019-10-26')
    if e.get('textFile'):
     for line in (ROOT/e['textFile']).read_text().splitlines():
      if '개정'not in line and '신설'not in line:continue
      for y,mo,d in re.findall(r'(20\d{2})\.\s*(\d{1,2})\.\s*(\d{1,2})',line):self.assertLessEqual(f'{y}-{int(mo):02}-{int(d):02}','2019-10-26',(n,e['law'],e['article']))
  e=next(e for e in self.q[18]['legalEvidence']if e.get('caseNumber')=='2002두2383');self.assertIn('1998. 9. 19.',(ROOT/e['rawFile']).with_suffix('.txt').read_text());self.assertEqual(e['decisionDate'],'2002-08-27')
  e=next(e for e in self.q[30]['legalEvidence']if e.get('sourceType')=='official-financial-explanation');text=(ROOT/e['rawFile']).with_suffix('.txt').read_text();self.assertIn('2012-09-25',text);self.assertIn('상법상 SPC 유한회사',text);self.assertIn('등록 및 공시의무가 없습니다',text)
 def test_reit_controls_valuation_date_and_public_land_exceptions_use_2019_law(self):
  self.assertIn('자기관리 부동산투자회사 및 자산관리회사',self.evidence_text(31,'부동산투자회사법','47'));self.assertIn('100분의 50',self.evidence_text(31,'부동산투자회사법','15'));self.assertIn('3억원 이상',self.evidence_text(31,'부동산투자회사법','6'));self.assertEqual(self.q[31]['answer'],2)
  self.assertIn('가격조사를 완료한 날짜',self.evidence_text(35,'감정평가에 관한 규칙','9'));self.assertIn('비교하여 합리성을 검토',self.evidence_text(36,'감정평가에 관한 규칙','12'));self.assertIn('개별공시지가를 결정ㆍ공시하지 아니할 수 있다',self.evidence_text(38,'부동산 가격공시에 관한 법률','10'));self.assertIn('같은 용도지역 지가변동률',self.evidence_text(39,'감정평가에 관한 규칙','14'))
 def test_wrong_key_booklet_pending_scope_and_future_evidence_are_rejected(self):
  for change in ['key','booklet','pending','complete','evidence','future']:
   r=copy.deepcopy(self.r)
   if change=='key':r['questions'][0]['answer']=5
   if change=='booklet':r['booklet']='B'
   if change=='pending':r['pendingOriginalNumbers']=[80]
   if change=='complete':r['fullPaperReviewed']=False
   if change=='evidence':r['questions'][2]['legalEvidence']=[];r['questions'][2]['explanation']=''
   if change=='future':r['questions'][2]['legalEvidence'][0]['observedEffectiveDate']='2019-10-27'
   with self.subTest(change=change),self.assertRaises(ValueError):m.validate(r,self.k)
 def test_civil_final_key_and_all_answer_decision_cannot_be_collapsed(self):
  self.assertEqual(self.k['answers'][40:],[5,3,3,4,1,2,3,5,3,5,4,2,1,4,2,1,5,2,4,5,1,3,2,2,5,4,3,3,1,5,4,3,5,4,1,5,2,3,5,[1,2,3,4,5]])
  r=copy.deepcopy(self.r);r['questions'][-1]['answer']=2
  with self.assertRaises(ValueError):m.validate(r,self.k)
  _,rows=m.paper_rows(self.r);self.assertEqual(rows[-1]['acceptedAnswers'],[0,1,2,3,4]);self.assertIn('공식 최종정답',rows[-1]['explanation']);self.assertIn('추정하여 단정하지 않는다',rows[-1]['explanation'])
  for note in rows[-1]['choiceNotes']:self.assertIn('공식 채점은①~⑤모두 정답',note)
 def test_primary_civil_cases_are_pre_exam_and_support_distinct_rules(self):
  expected={41:'97다45532',43:'2005다67353',50:'96다3982',53:'2010다107408',55:'2011다78200,78217',56:'2015다36167',57:'2009다15602',58:'2006다31887',59:'2006다586',60:'2012다17479',65:'80다2784',66:'2002다37405',67:'2000다22850',70:'2004다8210',72:'90다카16914',78:'96다6974',80:'2008다55290,55306'}
  for n,case in expected.items():
   e=next(e for e in self.q[n]['legalEvidence']if e.get('caseNumber')==case);self.assertLessEqual(e['decisionDate'],'2019-10-26');text=(ROOT/e['rawFile']).with_suffix('.txt').read_text();self.assertIn(case,re.sub(r'\s+','',text));self.assertIn('대법원',text)
  self.assertIn('과실',self.q[70]['explanation']);self.assertIn('매수인',self.q[70]['explanation']);self.assertIn('보상',self.q[60]['explanation']);self.assertIn('등기',self.q[72]['explanation'])
 def test_2019_shop_ten_year_period_and_condominium_four_fifths_are_historical(self):
  self.assertIn('10년',self.evidence_text(77,'상가건물 임대차보호법','10'));self.assertIn('2018. 10. 16.',self.evidence_text(77,'상가건물 임대차보호법','10'));self.assertIn('5분의 4',self.evidence_text(79,'집합건물의 소유 및 관리에 관한 법률','47'));self.assertIn('참가하지 아니하겠다는',self.evidence_text(79,'집합건물의 소유 및 관리에 관한 법률','48'))
  self.assertIn('정하지',self.q[61]['explanation']);self.assertIn('인도하지',self.q[76]['explanation'])
 def test_future_civil_case_and_wrong_all_answer_are_rejected(self):
  r=copy.deepcopy(self.r);e=next(e for e in r['questions'][40]['legalEvidence']if e.get('sourceType')=='court-decision');e['decisionDate']='2019-10-27'
  with self.assertRaises(ValueError):m.validate(r,self.k)
  for answer in [[],[2,1],[1,1],6]:
   r=copy.deepcopy(self.r);r['questions'][-1]['answer']=answer
   with self.subTest(answer=answer),self.assertRaises(ValueError):m.validate(r,self.k)
if __name__=='__main__':unittest.main()
