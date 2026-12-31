import copy,importlib.util,json,re,unicodedata,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('history',ROOT/'scripts/prepare-mobile-realtor-history.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class HistoricalRealtorTests(unittest.TestCase):
 def setUp(self):
  self.review=json.loads((ROOT/'mobile/content/reviews/2017-stage1-a-review.json').read_text())
  self.key=json.loads((ROOT/'mobile/content/reviews/2017-stage1-a-key.json').read_text())
 def test_preserved_booklet_originals_key_and_pending_coverage(self):
  m.validate(self.review,self.key)
  self.assertEqual(self.review['booklet'],'A');self.assertEqual(len(self.key['answers']),80)
  self.assertEqual([q['number']for q in self.review['questions']],list(range(1,81)))
  self.assertEqual(self.review['pendingOriginalNumbers'],[])
  self.assertTrue(self.review['fullPaperReviewed'])
  m.build(check=True)
 def test_wrong_booklet_key_and_future_law_are_rejected(self):
  for change in ['booklet','answer','effective','pending','claim']:
   r=copy.deepcopy(self.review)
   if change=='booklet':r['booklet']='B'
   if change=='answer':r['questions'][0]['answer']=1
   if change=='effective':r['questions'][3]['legalEvidence'][0]['observedEffectiveDate']='2026-01-01'
   if change=='pending':r['pendingOriginalNumbers'].append(41)
   if change=='claim':r['fullPaperReviewed']=False
   with self.subTest(change=change),self.assertRaises(ValueError):m.validate(r,self.key)
 def test_all_four_hundred_options_match_independent_pdf_text(self):
  doc=m.fitz.open(ROOT/self.review['sourceFile'])
  def normalized(text):return re.sub(r'[\s,ㆍ·․/\-–—]','',unicodedata.normalize('NFKC',text))
  for q in self.review['questions']:
   regions=[dict(page=q['page'],bounds=q['bounds'])]+q.get('continuationBounds',[])
   text='\n'.join(doc[r['page']-1].get_text(clip=m.fitz.Rect(r['bounds']),sort=True)for r in regions)
   parts=re.split('[①②③④⑤]',text)
   self.assertEqual(len(parts),6,q['number'])
   if q['number']>40:
    prompt=re.sub(r'^\s*\d+\.','',parts[0])
    self.assertEqual(normalized(prompt),normalized(q['prompt']),q['number'])
   for i,(source,own)in enumerate(zip(parts[1:],q['options'])):
    self.assertEqual(normalized(source),normalized(own),(q['number'],i+1))
 def test_judgment_date_cannot_be_replaced_with_a_statute_date(self):
  for change in ['future','missing','wrong-exam','empty-evidence']:
   r=copy.deepcopy(self.review)
   q=next(q for q in r['questions']if q['number']==41)
   evidence=next(e for e in q['legalEvidence']if e.get('sourceType')=='court-decision')
   if change=='future':evidence['decisionDate']='2017-10-29'
   if change=='missing':
    evidence.pop('decisionDate');evidence['observedEffectiveDate']='2017-01-01'
   if change=='wrong-exam':evidence['asOf']='2026-10-31'
   if change=='empty-evidence':q['legalEvidence']=[]
   with self.subTest(change=change),self.assertRaises(ValueError):m.validate(r,self.key)
 def test_independent_financial_calculations_match_reviewed_original_values(self):
  rows={q['number']:q for q in self.review['questions']}
  self.assertEqual(500_000_000//20+(500_000_000-8*25_000_000)*5//100,rows[11]['numericCheck']['ninthPayment'])
  self.assertEqual((500_000_000-12*25_000_000)*5//100,rows[11]['numericCheck']['thirteenthInterest'])
  attraction=[500/5**2,300/10**2,450/15**2];p=attraction[0]/sum(attraction)
  self.assertEqual(p,rows[13]['numericCheck']['probability'])
  self.assertEqual(4000*350000*p,rows[13]['numericCheck']['monthlySales'])
  self.assertAlmostEqual((8-0.6*10)/5,rows[18]['numericCheck']['crossElasticity'])
  self.assertEqual(min(500_000_000*0.5,60_000_000*0.4/0.1)-70_000_000,rows[27]['numericCheck']['additionalLoan'])
  self.assertEqual(36+(10000-3000-2000-2000)/(6000/12),rows[29]['numericCheck']['paybackMonths'])
  self.assertEqual(round(100_000_000/1.07**5/1_000_000)*1_000_000,rows[32]['numericCheck']['presentValueRounded'])
  self.assertAlmostEqual((1-0.1)/30,rows[34]['numericCheck']['annualDepreciationRate'])
  self.assertEqual((50_000_000*(1-0.05-0.03)-1_000_000)/0.05,rows[37]['numericCheck']['value'])
  self.assertAlmostEqual(80_000_000*125/100*0.7**2,rows[40]['numericCheck']['value'])
 def test_second_stage_keys_keep_booklet_sessions_and_all_answer_ruling(self):
  reviews=[m.common.read(p)for p in m.REVIEW_FILES if m.common.read(p)['stage']==2 and m.common.read(p)['year']==2017]
  for review in reviews:
   key=m.common.read(review['keyFile']);m.validate(review,key)
   self.assertEqual(review['answerPage'],review['session']+1)
  self.assertEqual([len(m.common.read(r['keyFile'])['answers'])for r in reviews],[80,40])
  self.assertEqual(m.common.read(reviews[1]['keyFile'])['answers'][11],[1,2,3,4,5])
  self.assertEqual([q['number']for q in reviews[0]['questions']],list(range(1,81)))
  self.assertEqual(sum(len(r['pendingOriginalNumbers'])for r in reviews),0)
  self.assertEqual([r['fullPaperReviewed']for r in reviews],[True,True])
  for bad in [[],[1,1],[2,1],[True],0,[0,1],[1,6],None]:
   with self.subTest(bad=bad),self.assertRaises(ValueError):m.answer_choices(bad)
 def test_second_stage_original_prompts_and_options_match_independent_pdf(self):
  review=m.common.read(m.REVIEW_FILES[1]);doc=m.fitz.open(ROOT/review['sourceFile'])
  norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—]','',unicodedata.normalize('NFKC',s))
  for q in review['questions']:
   regions=[dict(page=q['page'],bounds=q['bounds'])]+q.get('continuationBounds',[])
   text='\n'.join(doc[r['page']-1].get_text(clip=m.fitz.Rect(r['bounds']),sort=True)for r in regions)
   parts=re.split('[①②③④⑤]',text);self.assertEqual(len(parts),6,q['number'])
   self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(original,own)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(original),norm(own),(q['number'],i+1))
 def test_second_stage_missing_key_page_wrong_session_and_missing_evidence_rejected(self):
  base=m.common.read(m.REVIEW_FILES[1]);key=m.common.read(base['keyFile'])
  for kind in ['session','page','evidence','answer','pending','claim']:
   r=copy.deepcopy(base)
   if kind=='session':r['session']=2
   if kind=='page':r['answerPage']=3
   if kind=='evidence':r['questions'][0]['legalEvidence']=[]
   if kind=='answer':r['questions'][0]['answer']=1
   if kind=='pending':r['pendingOriginalNumbers'].append(1)
   if kind=='claim':r['fullPaperReviewed']=False
   with self.subTest(kind=kind),self.assertRaises(ValueError):m.validate(r,key)
 def test_historical_form_and_split_commencement_are_preserved(self):
  review=m.common.read(m.REVIEW_FILES[1]);rows={q['number']:q for q in review['questions']}
  form=next(e for e in rows[3]['legalEvidence']if e.get('sourceType')=='official-form-pdf')
  path=m.common.preserved(form['rawFile'],form['sha256'],'data/staging/law-review/')
  pdf=m.fitz.open(path);text=re.sub(r'\s','',pdf[0].get_text())
  self.assertIn('분사무소설치신고서',text);self.assertIn('등록번호',text)
  self.assertIn('공인중개사자격증발급시ㆍ도',text);self.assertNotIn('설치사유',text)
  self.assertEqual(form['formRevisionDate'],'2014-07-29')
  exclusive=next(e for e in rows[19]['legalEvidence']if e.get('sourceType')=='official-form-pdf')
  path=m.common.preserved(exclusive['rawFile'],exclusive['sha256'],'data/staging/law-review/')
  text=re.sub(r'\s','',m.fitz.open(path)[0].get_text())
  self.assertIn('계약체결후7일이내',text)
  self.assertIn('2주일에1회이상',text)
  law=next(e for e in rows[10]['legalEvidence']if e['article']=='14')
  self.assertEqual(law['observedEffectiveDate'],'2017-05-30')
  path=m.common.preserved(law['rawFile'],law['sha256'],'data/staging/law-review/')
  source=path.read_text();self.assertIn('임대차 기간에 관한 분쟁',source)
  self.assertIn('제14조부터 제29조까지',source)
 def test_completed_broker_uses_historical_discipline_explanation_and_trade_forms(self):
  review=m.common.read(m.REVIEW_FILES[1]);rows={q['number']:q for q in review['questions']}
  def form(n):
   e=next(e for e in rows[n]['legalEvidence']if e.get('sourceType')=='official-form-pdf')
   return e,m.fitz.open(m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/'))
  norm=lambda t:re.sub(r'\s','',t)
  evidence,pdf=form(28);text=norm(pdf[0].get_text())
  self.assertIn('등록하지아니한인장을사용한경우',text)
  self.assertIn('업무정지3월',text)
  evidence,pdf=form(34)
  self.assertEqual(evidence['formRevisionDate'],'2017-06-08')
  self.assertIn('내진설계적용여부',norm(pdf[0].get_text()))
  self.assertIn('단독경보형감지기',norm(pdf[1].get_text()))
  evidence,pdf=form(39)
  self.assertEqual(evidence['formRevisionDate'],'2017-09-26')
  self.assertNotIn('공법상',norm(pdf[0].get_text()))
  self.assertIn('부가가치세를포함한금액',norm(pdf[1].get_text()))
  self.assertEqual(review['pendingOriginalNumbers'],[])
  self.assertTrue(review['fullPaperReviewed'])
 def test_public_law_historical_numeric_limits_and_appendix_match_primary_evidence(self):
  review=m.common.read(m.REVIEW_FILES[1]);rows={q['number']:q for q in review['questions']}
  norm=lambda s:re.sub(r'\s','',s)
  def article(n,a):
   e=next(e for e in rows[n]['legalEvidence']if e['article']==a)
   self.assertLessEqual(e['observedEffectiveDate'],review['examDate'])
   path=m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
   # Read the preserved primary text independently of the authoring script.
   raw=path.read_text();text=norm(re.sub('<[^>]+>','',raw))
   return text
  self.assertIn('주차장설치기준을100퍼센트까지완화',article(45,'46'))
  self.assertIn('고시일부터10년이내에',article(48,'47'))
  self.assertIn('고시일부터20년이되는날의다음날',article(48,'48'))
  e=next(e for e in rows[47]['legalEvidence']if e.get('sourceType')=='official-form-pdf')
  self.assertEqual(e['formRevisionDate'],'2017-09-19')
  self.assertEqual(e['visuallyInspectedPages'],[1])
  path=m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
  text=norm(m.fitz.open(path)[0].get_text())
  self.assertIn('9.의료시설:0.9',text);self.assertIn('10.교육연구시설:0.7',text)
  source=article(52,'85')
  for label,limit in [('제3종일반주거지역','300'),('일반공업지역','350'),('준공업지역','400'),('준주거지역','500')]:
   self.assertRegex(source,label+r'[^\n]{0,40}?'+limit+'퍼센트이하')
  for n in [44,51]:self.assertEqual(len(rows[n]['continuationBounds']),1)
 def test_renewal_evidence_uses_effective_articles_instead_of_future_consolidation(self):
  review=m.common.read(m.REVIEW_FILES[1]);rows={q['number']:q for q in review['questions']}
  for n,a,title in [(59,'12','주택재건축사업의 안전진단 및 시행여부 결정 등'),(61,'50','주택의 공급 등')]:
   e=next(e for e in rows[n]['legalEvidence']if e['article']==a)
   self.assertIn('lsLinkProc.do?',e['sourceUrl'])
   self.assertEqual(e['observedEffectiveDate'],'2017-10-24')
   self.assertIn('시행 전 통합 본문',e['checkedScope'])
   path=m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
   self.assertIn(title,path.with_suffix('.txt').read_text())
  e=next(e for e in rows[60]['legalEvidence']if e.get('sourceType')=='official-form-pdf')
  self.assertEqual(e['visuallyInspectedPages'],[1,2])
  path=m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
  self.assertIn('철거민이50세대이상',re.sub(r'\s','',m.fitz.open(path)[0].get_text()))
 def test_remodel_permission_and_exam_date_temporary_building_exception_are_preserved(self):
  review=m.common.read(m.REVIEW_FILES[1]);rows={q['number']:q for q in review['questions']}
  e=next(e for e in rows[65]['legalEvidence']if e.get('sourceType')=='official-form-pdf')
  self.assertEqual(e['formRevisionDate'],'2017-02-13')
  path=m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
  text=re.sub(r'\s','',m.fitz.open(path)[0].get_text())
  self.assertIn('입주자전체의동의',text);self.assertIn('75퍼센트',text)
  e=next(e for e in rows[77]['legalEvidence']if e['article']=='15')
  path=m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
  text=path.with_suffix('.txt').read_text()
  self.assertIn('2016년 7월 1일부터 2019년 6월 30일까지',text)
  self.assertIn('공장의 옥상',text)
  self.assertEqual(rows[78]['continuationBounds'][0]['page'],12)
  self.assertNotIn('공정거래',rows[80]['prompt'])
 def test_second_session_originals_and_all_answer_ruling_match_independently(self):
  review=m.common.read(m.REVIEW_FILES[2]);doc=m.fitz.open(ROOT/review['sourceFile'])
  norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—]','',unicodedata.normalize('NFKC',s))
  for q in review['questions']:
   regions=[dict(page=q['page'],bounds=q['bounds'])]+q.get('continuationBounds',[])
   text='\n'.join(doc[a['page']-1].get_text(clip=m.fitz.Rect(a['bounds']),sort=True)for a in regions)
   parts=re.split('[①②③④⑤]',text);self.assertEqual(len(parts),6,q['number'])
   self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(original,own)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(original),norm(own),(q['number'],i+1))
  _,rows=m.paper_rows(review);q=next(q for q in rows if q['number']==12)
  self.assertEqual(q['answer'],0);self.assertEqual(q['acceptedAnswers'],[0,1,2,3,4])
  self.assertEqual(q['answerPage'],3);self.assertEqual(q['subjectId'],'realtor-disclosure-tax')
  self.assertTrue(q['id'].startswith('realtor-28-stage2-session2-A-'))
 def test_2017_tax_calculation_and_historical_formula_receipts(self):
  review=m.common.read(m.REVIEW_FILES[2]);rows={q['number']:q for q in review['questions']};q=rows[30];c=q['numericCheck']
  converted=1_000_000_000*350_000_000//500_000_000
  expenses=350_000_000*3//100
  gain=(1_000_000_000-converted-expenses)*(1_000_000_000-900_000_000)//1_000_000_000
  self.assertEqual(converted,c['convertedAcquisition']);self.assertEqual(expenses,c['estimatedExpenses'])
  self.assertEqual(gain,28_950_000);self.assertEqual(gain,c['taxableGain']);self.assertEqual(q['answer'],3)
  table=next(t for line in q['content']['prompt']for t in line if t['type']=='table')
  self.assertEqual(table['rows'][1],['양도','10억원','5억원','2017.3.2.'])
  self.assertEqual(table['rows'][2],['취득','확인 불가능','3억5천만원','2013.2.4.'])
  formulae=[e for e in q['legalEvidence']if e.get('sourceType')=='official-law-formula-image']
  self.assertEqual({e['article']for e in formulae},{'160','176-2'})
  for e in formulae:
   m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
   m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
   self.assertTrue(e['visuallyInspected']);self.assertLessEqual(e['observedEffectiveDate'],review['examDate'])
  self.assertIn('2018-12-31',rows[33]['choiceNotes'][3]);self.assertIn('2천만원',rows[33]['choiceNotes'][3])
  self.assertIn('월 임대차금액',rows[35]['choiceNotes'][3]);self.assertIn('다음 날',rows[36]['choiceNotes'][3])

class PendingRealtorTests(unittest.TestCase):
    def test_pending_legal_drafts_keep_key_and_review_status(self):
        for prefix, validate, number, answer in [
            ('2024-stage2-session1-a', m.validate, 33, 5),
            ('2026-stage2-session2', m.common.validate, 24, 3),
        ]:
            review = m.common.read(f'mobile/content/reviews/{prefix}-review.json')
            key = m.common.read(review.get('keyFile', 'mobile/content/reviews/2026-stage2-key.json'))
            validate(review, key)
            self.assertEqual(review['pendingOriginalNumbers'], [])
            # Both papers are complete now; withhold one question again to test the rules.
            row = next(q for q in review['questions'] if q['number'] == number)
            draft = {**row, 'publishReady': False, 'pendingReason': '근거 확인 전',
                     'legalBasisSelfChecked': False, 'choiceAnalysisSelfChecked': False,
                     'explanationSelfChecked': False}
            review = dict(review, questions=[q for q in review['questions'] if q is not row],
                          pendingOriginalNumbers=[number], pendingQuestions=[draft], fullPaperReviewed=False)
            validate(review, key)
            self.assertEqual(draft['answer'], answer)
            for field, value in [('answer', 1), ('publishReady', True), ('pendingReason', ' '),
                                 ('legalBasisSelfChecked', True), ('choiceAnalysisSelfChecked', True),
                                 ('explanationSelfChecked', True)]:
                changed = dict(review, pendingQuestions=[{**draft, field: value}])
                with self.subTest(prefix=prefix, field=field), self.assertRaises(ValueError):
                    validate(changed, key)
            with self.assertRaises(ValueError):
                validate(dict(review, pendingQuestions=[draft, draft]), key)
            changed = copy.deepcopy(review)
            decision = next(e for e in changed['pendingQuestions'][0]['legalEvidence'] if 'decisionDate' in e)
            decision['decisionDate'] = '2027-01-01'
            with self.assertRaises(ValueError):
                validate(changed, key)

if __name__=='__main__':unittest.main()
