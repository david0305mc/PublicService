import importlib.util,re,unicodedata,unittest
from decimal import Decimal as D
from fractions import Fraction as F
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('history',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2024RealtyTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2024-stage1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']if q['number']<=40}
 def text(self,n,law,article):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e.get('article')==article);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_exact_forty_keys_complete_subject_and_complete_eighty_question_paper(self):
  m.validate(self.r,self.k);_,rows=m.paper_rows(self.r);self.assertEqual(len(rows),80);rows=[q for q in rows if q['number']<=40];self.assertEqual(list(self.q),list(range(1,41)));self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertTrue(self.r['fullPaperReviewed']);self.assertEqual(self.k['answers'][66],[1,2,3,4,5])
  for q in rows:self.assertEqual(q['subjectId'],'realtor-realty');self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed');self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
 def test_all_original_choices_and_nonformula_prompts_match_source(self):
  doc=m.fitz.open(ROOT/self.r['sourceFile']);norm=lambda s:re.sub(r'\s','',unicodedata.normalize('NFKC',s));self.assertEqual([q['number']for q in self.q.values()if q.get('continuationBounds')],[18,25,32])
  for q in self.q.values():
   t='\n'.join(doc[x['page']-1].get_text(clip=m.fitz.Rect(x['bounds']),sort=True)for x in [dict(page=q['page'],bounds=q['bounds']),*q.get('continuationBounds',[])]);parts=re.split('[①②③④⑤]',t);self.assertEqual(len(parts),6,q['number'])
   if q['number']!=11:self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
  self.assertTrue(self.q[11]['formulaTranscriptionSelfChecked']);self.assertIn('Q_D1 = 900',self.q[11]['prompt']);self.assertIn('(3/2)P',self.q[11]['prompt']);self.assertNotRegex(str([q['prompt']for q in self.q.values()]),r'[\ue000-\uf8ff]')
 def test_independent_equilibria_elasticity_breakpoint_and_information_value(self):
  self.assertEqual(-F('0.9')*2+F('0.5')*5,F('.7'));p1=F(900-100)/(1+F(1,4));p2=F(1500-100)/(F(3,2)+F(1,4));self.assertEqual((p1,p2,p2-p1),(640,800,160));self.assertEqual((100+p2/4)-(100+p1/4),40);self.assertEqual(F(45)/(1+F(1,2)),30)
  d=self.q[17]['numericCheck'];expected=(D(d['developedPriceWon'])*D(d['developmentProbability'])+D(d['undevelopedPriceWon'])*(1-D(d['developmentProbability'])))/(1+D(d['discountRate']));known=D(d['developedPriceWon'])/(1+D(d['discountRate']));self.assertEqual(known-expected,d['informationValueWon']);self.assertEqual(known-expected,200000000)
 def test_independent_financial_income_risk_rent_and_lending_computations(self):
  d=self.q[23]['numericCheck'];noi=7000-500+100-(200+100+100+200);self.assertEqual(noi,6000);self.assertEqual(F(60000,noi),10);self.assertEqual(F(60000*60//100,noi-1500),8)
  d=self.q[24]['numericCheck']
  for returns,mean,var in zip(d['returnsPercent'],d['meansPercent'],d['variancePercentSquared']):self.assertEqual(sum(F(p)*r for p,r in zip(d['probabilities'],returns)),mean);self.assertEqual(sum(F(p)*(r-mean)**2 for p,r in zip(d['probabilities'],returns)),F(var))
  self.assertEqual(300*5*12+max(300*19-3500,0)*F('.1')*6,19320);self.assertEqual(min(F(500000000)*F('.7'),F(60000000)*F('.6')/F('.1'))-50000000,300000000);self.assertEqual((F(50000000)*(1-F('.1')-F('.2')))/500000000,F('.07'));self.assertEqual(F(625000000)*F('.8')/200*F('1.04')*F('1.1')*100,286000000)
 def test_pre_exam_statutes_and_annex_hashes_with_specific_housing_rules(self):
  for q in self.q.values():
   for e in q['legalEvidence']:
    self.assertEqual(e['asOf'],'2024-10-26');self.assertLessEqual(e['observedEffectiveDate'],'2024-10-26');m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
    if e.get('extractionFile'):m.common.preserved(e['extractionFile'],e['extractionSha256'],'data/staging/law-review/')
  self.assertIn('660제곱미터이하',self.text(3,'건축법 시행령','별표 1'));self.assertIn('4개층이하',self.text(3,'건축법 시행령','별표 1'));self.assertIn('총톤수20톤이상',self.text(4,'선박등기법','2'));self.assertIn('12억원',self.text(32,'한국주택금융공사법 시행령','28-9'));self.assertIn('55세',self.text(32,'한국주택금융공사법 시행령','3-2'));self.assertIn('양도ㆍ압류',self.text(32,'한국주택금융공사법','43-6'));self.assertIn('가격조사가가능한경우에만',self.text(35,'감정평가에 관한 규칙','9'))
 def test_native_math_and_table_preserve_the_original_distinctions(self):
  equations=[t for p in self.q[11]['content']['prompt']for t in p if t['type']=='equation'];self.assertEqual(len(equations),3);self.assertTrue(any('mfrac'in str(e['math'])for e in equations));self.assertTrue(all('msub'in str(e['math'])for e in equations));table=self.q[24]['content']['prompt'][1][0];self.assertEqual(table['rows'][3][3],'−2%');self.assertEqual(table['rows'][5][4],'0.71%');self.assertIn('지구단위계획은 도시·군관리계획',self.q[18]['explanation']);self.assertIn('5년',self.text(33,'부동산투자회사법','22'));self.assertIn('수익환원법',self.text(40,'감정평가에 관한 규칙','23'))
