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
if __name__=='__main__':unittest.main()
