import importlib.util,re,unicodedata,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('history',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2024PublicTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2024-stage2-session1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']if q['number']>40}
 def text(self,n,law,article):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e['article']==article);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_independent_pdf_all_forty_prompts_two_hundred_choices_and_legal_paragraph_marker(self):
  doc=m.fitz.open(ROOT/self.r['sourceFile']);norm=lambda s:re.sub(r'\s','',unicodedata.normalize('NFKC',s));self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,13)));self.assertEqual([n for n,q in self.q.items()if q.get('continuationBounds')],[43,57,64])
  for n,q in self.q.items():
   t='\n'.join(doc[x['page']-1].get_text(clip=m.fitz.Rect(x['bounds']),sort=True)for x in [dict(page=q['page'],bounds=q['bounds']),*q.get('continuationBounds',[])]);head,tail=t.rsplit('①',1);parts=re.split('[②③④⑤]',tail);self.assertEqual(len(parts),5,n);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',head)),norm(q['prompt']),n)
   for i,(a,b)in enumerate(zip(parts,q['options'])):self.assertEqual(norm(a),norm(b),(n,i+1))
  self.assertIn('①',self.q[67]['prompt']);self.assertLess(len(self.q[64]['options'][4]),30)
 def test_official_keys_partial_paper_and_pending_33_remain_separate(self):
  m.validate(self.r,self.k);_,rows=m.paper_rows(self.r);self.assertEqual(len(rows),79);self.assertEqual(self.k['answers'][40:],[1,2,4,5,2,3,2,5,3,2,4,3,2,5,1,4,3,4,5,4,5,1,2,2,4,1,3,1,2,1,3,1,5,3,5,3,4,5,5,4]);self.assertEqual(self.r['pendingOriginalNumbers'],[33]);self.assertEqual(self.k['answers'][32],5);self.assertFalse(self.r['fullPaperReviewed']);self.assertNotIn(33,[q['number']for q in rows])
  for q in rows:
   self.assertEqual(q['verification']['paperReviewStatus'],'partial-review-pending');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
   if q['number']>40:self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed')
 def test_pre_exam_evidence_hashes_and_all_five_explanations(self):
  seen=set()
  for q in self.q.values():
   self.assertTrue(q['legalBasisSelfChecked']);self.assertEqual(len(q['choiceNotes']),5)
   for e in q['legalEvidence']:
    self.assertEqual(e['asOf'],'2024-10-26');self.assertLessEqual(e['observedEffectiveDate'],'2024-10-26');m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');seen.add(e['sha256'])
  self.assertGreater(len(seen),90)
 def test_new_special_building_deeming_and_mandatory_conduit_contents(self):
  l='국토의 계획 및 이용에 관한 법률';e=l+' 시행령';self.assertIn('특별건축구역',self.text(45,l,'83-3'));self.assertIn('제83조의3',self.text(45,l,'83-4'));t=self.text(46,e,'35-3');self.assertIn('쓰레기수송관',t);self.assertIn('가스관',t);self.assertIn('협의회',t);self.assertIn('200만제곱미터',self.text(46,e,'35-2'));self.assertIn('용적률',self.text(51,e,'62'));self.assertIn('50퍼센트',self.text(51,e,'62'));self.assertIn('자연녹지지역과생산녹지지역',self.text(52,e,'70-14'))
  self.assertIn('지방도시계획위원회의심의',self.text(43,l,'22-2'));self.assertIn('기본계획이수립또는변경',self.text(43,l,'19-2'));self.assertIn('견본주택건축기준',self.text(71,'주택공급에 관한 규칙','22'));self.assertIn('분양가격산정방식',self.text(71,'공동주택 분양가격의 산정 등에 관한 규칙','1'));self.assertIn('ㄱ·ㄷ·ㄹ',self.q[71]['explanation'])
 def test_urban_development_consent_and_bond_exceptions(self):
  u='도시개발법';e=u+' 시행령';self.assertIn('국공유지를포함',self.text(53,e,'6'));self.assertIn('기존토지소유자',self.text(53,e,'6'));self.assertIn('제5호부터제11호',self.text(55,e,'47'));self.assertIn('한국토지주택공사',self.text(55,e,'18'));self.assertIn('다음날부터',self.text(57,u,'14'));self.assertIn('공고된날이끝나는때',self.text(56,u,'42'));self.assertIn('60일이지나면',self.text(56,u,'48'))
 def test_housing_2024_inspection_and_product_recognition(self):
  h='주택법';he=h+' 시행령';hs=h+' 시행규칙';self.assertIn('15층이상',self.text(67,he,'13'));self.assertIn('3개층',self.text(67,he,'13'));self.assertIn('14층이하',self.text(67,he,'13'));t=self.text(68,h,'41');self.assertIn('바닥충격음성능등급인정기관은',t);self.assertIn('인정을취소할수있다',t);self.assertIn('인정받은내용과다르게판매ㆍ시공',t);self.assertIn('고용자가건설하는주택은100퍼센트',self.text(68,he,'46'));t=self.text(69,hs,'20-2');self.assertIn('45일전까지',t);self.assertIn('2일이상',t);self.assertIn('1개월',t)
 def test_public_space_and_agricultural_boundary_values(self):
  b='건축법 시행령';self.assertIn('60일이내',self.text(74,b,'27-2'));self.assertIn('제3호부터제9호',self.text(78,b,'32-2'));self.assertIn('문화유산',self.text(78,b,'32'));t=self.text(80,'농지법 시행규칙','3-2');self.assertIn('20제곱미터이하',t);self.assertIn('33제곱미터이하',t);self.assertIn('200톤이하',t);self.assertFalse(33<=20);self.assertTrue(33<=33 and 200<=200);self.assertEqual(self.q[80]['answer'],4)
