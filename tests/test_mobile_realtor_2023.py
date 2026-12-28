import copy,importlib.util,json,re,unicodedata,unittest
from fractions import Fraction as F
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('history',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2023Tests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2023-stage1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.rows={q['number']:q for q in self.r['questions']}
 def test_primary_hashes_pending_boundary_and_all_answer_keys(self):
  m.validate(self.r,self.k)
  self.assertEqual(len(self.rows),80);self.assertEqual(self.rows[29]['answer'],4)
  self.assertTrue(self.r['fullPaperReviewed']);self.assertEqual(self.r['pendingOriginalNumbers'],[])
  for n in [15,27]:self.assertEqual(self.k['answers'][n-1],[1,2,3,4,5]);self.assertEqual(self.rows[n]['answer'],[1,2,3,4,5])
  self.assertNotIn('pendingQuestions',self.r);self.assertTrue(self.rows[29]['effectiveDateCheck']['exceptionVerified'])
  for path,sha in [(self.r['sourceFile'],self.r['sourceSha256']),(self.k['sourceFile'],self.k['sourceSha256'])]:m.common.preserved(path,sha,'data/originals/qnet/')
 def test_all_options_match_independent_original_extraction_without_footer(self):
  doc=m.fitz.open(ROOT/self.r['sourceFile']);norm=lambda t:re.sub(r'\s','',unicodedata.normalize('NFKC',t))
  for q in self.rows.values():
   regions=[dict(page=q['page'],bounds=q['bounds'])]+q.get('continuationBounds',[])
   text='\n'.join(doc[e['page']-1].get_text(clip=m.fitz.Rect(e['bounds']),sort=True)for e in regions)
   parts=re.split('[①②③④⑤]',text);self.assertEqual(len(parts),6,q['number'])
   for i,(original,option)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(original),norm(option),(q['number'],i+1))
   self.assertNotIn('년제',q['prompt']+''.join(q['options']))
 def test_independent_financial_and_valuation_calculations(self):
  self.assertEqual((F(40-20)/(1+F(2,3)),F(40-10)/(1+F(2,3))),(12,18))
  shares=[F(750,5**x)/(F(750,5**x)+F(2500,10**x)+F(500,5**x))for x in [1,2]]
  self.assertEqual((shares[1]-shares[0])*3000000000,self.rows[12]['numericCheck']['increaseWon'])
  lq=[F(a,320)/F(b,540)for a,b in zip([30,50,60,100,80],[80,90,110,120,140])];self.assertEqual(sum(x>1 for x in lq),1)
  self.assertEqual(F(45000000)/F('0.09'),self.rows[18]['numericCheck']['valueWon'])
  self.assertEqual(F(50000000)*F('.9')*F('.72')/(500000000*F('.5')*F('.12')),F(self.rows[22]['numericCheck']['dcr']))
  self.assertEqual(F(36000)/(F(6000)*F('.85')-500-600-400),10)
  self.assertEqual(F(200000000-20000000)/800000000,F('.225'))
  self.assertEqual(F(12000-750*10)/(750*(100-60)),F('.15'))
  self.assertEqual(8000000*F('1.05')*F('.97')*F('1.5'),12222000)
  self.assertEqual(1200000*250*F(150,100)*(1-F(8,50)),378000000)
 def test_native_formula_tables_and_primary_appraisal_method_evidence(self):
  self.assertTrue(any(t['type']=='equation'for p in self.rows[6]['content']['prompt']for t in p))
  for n in [11,12,35]:self.assertEqual(sum(t['type']=='table'for p in self.rows[n]['content']['prompt']for t in p),1)
  self.assertEqual(self.rows[12]['prompt'].count('750'),1)
  self.assertEqual(self.rows[35]['numericCheck']['standardLand'],2)
  statutes={e['article']:Path(e['textFile']).read_text()for e in self.rows[37]['legalEvidence']}
  self.assertIn('거래사례비교법',statutes['18']);self.assertIn('광업재단',statutes['19']);self.assertIn('수익환원법',statutes['19'])
 def test_incomplete_review_or_wrong_official_alternatives_fail(self):
  for n in [15,27]:
   r=copy.deepcopy(self.r);next(q for q in r['questions']if q['number']==n)['answer']=1
   with self.assertRaises(ValueError):m.validate(r,self.k)

 def test_reit_dividend_amendment_uses_immediate_provision_not_general_effective_date(self):
  q=self.rows[29];e=next(e for e in q['legalEvidence']if e.get('sourceType')=='official-amending-law');m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');t=re.sub(r'\s','',Path(e['textFile']).read_text());self.assertIn('제28조제2항의개정규정은공포한날부터시행한다',t);self.assertIn('같은개정규정시행이후자기관리부동산투자회사가이익배당을정하는경우부터적용',t);self.assertEqual(e['publicationDate'],'2023-08-16');self.assertEqual(e['provisionEffectiveDate'],'2023-08-16');self.assertEqual(e['generalEffectiveDate'],'2024-02-17');self.assertLessEqual(e['provisionEffectiveDate'],self.r['examDate']);self.assertGreater(e['generalEffectiveDate'],self.r['examDate']);self.assertIn('주주총회 특별결의',q['choiceNotes'][4]);self.assertEqual(q['checkedAt'],'2026-12-28')
