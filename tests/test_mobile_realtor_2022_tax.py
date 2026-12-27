# coding: utf-8
"""2022 final session: all-choice decision, historical tax limits and native table."""
import copy,importlib.util,re,unicodedata,unittest
from decimal import Decimal as D
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('tax2022',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2022TaxTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2022-stage2-session2-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']}
 def text(self,n,law,a):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e.get('article')==a);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_forty_keys_correct_second_answer_page_and_full_year(self):
  m.validate(self.r,self.k);self.assertEqual(self.k['answers'],[1,3,1,4,5,[1,2,3,4,5],3,3,3,4,2,1,2,3,2,1,5,1,2,3,4,4,5,5,4,2,5,2,5,4,2,1,5,1,3,3,4,2,4,1]);self.assertEqual(self.r['answerPage'],2);self.assertEqual(self.r['answerPublished'],'2022-11-30');prefix,rows=m.paper_rows(self.r);self.assertEqual(prefix,'realtor-33-stage2-session2-A-');self.assertEqual(len(rows),40);self.assertEqual(rows[5]['acceptedAnswers'],list(range(5)));year=[q for name in m.REVIEW_FILES for q in m.common.read(name)['questions']if m.common.read(name)['year']==2022];self.assertEqual(len(year),200)
  for q in rows:self.assertEqual(q['subjectId'],'realtor-disclosure-tax');self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
 def test_original_prompts_two_hundred_options_and_all_continuations(self):
  norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—「」]','',unicodedata.normalize('NFKC',s));doc=m.fitz.open(ROOT/self.r['sourceFile']);self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,7)));self.assertEqual([q['number']for q in self.q.values()if q.get('continuationBounds')],[4,19,38])
  for q in self.q.values():
   regions=[dict(page=q['page'],bounds=q['bounds']),*q.get('continuationBounds',[])];t='\n'.join(doc[a['page']-1].get_text(clip=m.fitz.Rect(a['bounds']),sort=True)for a in regions);parts=re.split('[①②③④⑤]',t);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
 def test_primary_receipts_and_no_later_amendments(self):
  for q in self.q.values():
   self.assertEqual(len(q['choiceNotes']),5)
   for e in q['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],'2022-10-29');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2022-10-29')
    if e.get('sourceType'):continue
    for line in (ROOT/e['textFile']).read_text().splitlines():
     if '개정'not in line and'신설'not in line:continue
     for y,mo,d in re.findall(r'(20\d{2})\.\s*(\d{1,2})\.\s*(\d{1,2})',line):self.assertLessEqual(f'{y}-{int(mo):02}-{int(d):02}','2022-10-29')
 def test_official_all_choice_decision_is_not_given_an_invented_reason(self):
  c=self.q[6]['officialDecisionCheck'];self.assertEqual(c['acceptedChoices'],[1,2,3,4,5]);self.assertFalse(c['officialReasonProvided']);self.assertFalse(c['inferDecisionReason']);self.assertIn('추정하지',self.q[6]['explanation']);self.assertIn('개인의사생활침해여부',self.text(6,'공간정보의 구축 및 관리 등에 관한 법률 시행령','62'))
 def test_cadastral_change_uses_notification_date_and_month_limits(self):
  t=self.text(2,'공간정보의 구축 및 관리 등에 관한 법률 시행령','77');self.assertEqual(t.count('1개월이내'),2);self.assertIn('시행공고일현재',self.text(7,'공간정보의 구축 및 관리 등에 관한 법률 시행령','73'));self.assertIn('토지이동현황조사계획은시ㆍ군ㆍ구별',self.text(3,'공간정보의 구축 및 관리 등에 관한 법률 시행규칙','59'));self.assertEqual(self.q[11]['answer'],2)
 def test_registration_information_precedes_owning_account_notes(self):
  self.assertIn('면적',self.text(13,'부동산등기규칙','43'));self.assertIn('거래가액',self.text(17,'부동산등기규칙','124'));self.assertIn('권리자및기타사항란',self.text(17,'부동산등기규칙','125'));self.assertIn('기록하지아니한다',self.text(18,'부동산등기법','64'));self.assertIn('공유물분할금지',self.text(19,'부동산등기법','52'));self.assertIn('동시에',self.q[20]['explanation'])
 def test_inheritance_case_and_2021_jeonse_exclusion_case_are_pre_exam(self):
  e=next(e for e in self.q[16]['legalEvidence']if e.get('caseNumber')=='63마54');self.assertEqual(e['decisionDate'],'1964-04-03');self.assertIn('단순승인',re.sub(r'\s','',(ROOT/e['textFile']).read_text()));e=next(e for e in self.q[22]['legalEvidence']if e.get('caseNumber')=='2018다40235,40242');self.assertEqual(e['decisionDate'],'2021-12-30');self.assertIn('물권법정주의',re.sub(r'\s','',(ROOT/e['textFile']).read_text()));e=next(e for e in self.q[22]['legalEvidence']if e.get('sourceType')=='official-registration-precedent');self.assertEqual(e['observedEffectiveDate'],'2007-07-30');self.assertIn('특정층전부',re.sub(r'\s','',(ROOT/e['textFile']).read_text()));self.assertIn('첨부할필요가없다',re.sub(r'\s','',(ROOT/e['textFile']).read_text()))
 def test_delivery_seven_day_trigger_and_appeal_under_ten_million(self):
  t=self.text(26,'지방세기본법','31');self.assertIn('7일이내',t);self.assertIn('14일이지난날',t);self.assertIn('1천만원미만',self.text(25,'지방세기본법','93'));self.assertIn('결정기간에포함하지아니한다',self.text(25,'지방세기본법','95'))
 def test_business_rent_excludes_land_cost_and_security_disposal_gain(self):
  c=self.q[31]['numericCheck'];rent=c['monthlyRentWon']*c['months'];deemed=D(c['depositWon']-c['buildingCostWon'])*D(c['rate'])-c['interestWon'];self.assertEqual(deemed,c['deemedRentWon']);self.assertEqual(rent+deemed,c['totalRevenueWon']);self.assertEqual(c['totalRevenueWon'],29000000);self.assertIn('토지가액을제외',self.text(31,'소득세법 시행령','53'));self.assertIn('유가증권처분이익',self.q[31]['explanation'])
 def test_native_sale_table_and_taxable_base_recompute_without_long_term_deduction(self):
  c=self.q[32]['numericCheck'];self.assertEqual(c['heldYears'],2);self.assertEqual(c['longTermDeductionWon'],0);base=c['saleWon']-c['acquisitionWon']-c['sellingCostsWon']-c['basicDeductionWon'];self.assertEqual(base,c['taxableBaseWon']);self.assertEqual(base,18500000);table=self.q[32]['content']['prompt'][1][0];self.assertEqual(table['rows'][1],['양도가액','40,000,000원','67,000,000원']);self.assertEqual(table['rows'][2],['취득가액','35,000,000원','42,000,000원']);self.assertIn('연250만원',self.text(32,'소득세법','103'))
 def test_2022_gift_anti_avoidance_and_housing_special_deadlines(self):
  t=self.text(34,'소득세법','101');self.assertIn('증여일부터5년이내',t);self.assertIn('증여세를부과하지아니한다',t);self.assertNotIn('2022.12.31',t);self.assertIn('3억원을초과',self.text(36,'소득세법','25'));t=self.text(39,'소득세법 시행령','155');self.assertIn('혼인한날부터5년이내',t);self.assertEqual(self.q[39]['answer'],4);self.assertIn('1천만원을초과',self.text(33,'소득세법','112'))
 def test_wrong_key_page_future_hash_and_incomplete_review_rejected(self):
  for change in ['key','page','future','hash','complete']:
   r=copy.deepcopy(self.r)
   if change=='key':r['questions'][5]['answer']=1
   if change=='page':r['answerPage']=1
   if change=='future':r['questions'][21]['legalEvidence'][-2]['decisionDate']='2022-10-30'
   if change=='hash':r['questions'][21]['legalEvidence'][-1]['sha256']='0'*64
   if change=='complete':r['fullPaperReviewed']=False
   with self.subTest(change=change),self.assertRaises(ValueError):m.paper_rows(r)if change=='hash'else m.validate(r,self.k)
if __name__=='__main__':unittest.main()
