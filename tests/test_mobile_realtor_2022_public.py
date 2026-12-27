# coding: utf-8
"""2022 public-law originals and statutory changes available by the exam."""
import copy,importlib.util,re,unicodedata,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('public2022',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2022PublicTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2022-stage2-session1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']if q['number']>40}
 def text(self,n,law,a):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e.get('article')==a);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_forty_keys_full_first_session_and_false_expert_flags(self):
  m.validate(self.r,self.k);self.assertEqual(self.k['answers'][40:],[5,3,2,1,5,3,1,4,4,5,1,3,2,3,3,2,2,4,5,3,4,2,1,5,4,2,3,1,1,2,1,5,2,5,4,3,2,3,4,1]);self.assertEqual(len(self.q),40);self.assertTrue(self.r['fullPaperReviewed']);self.assertEqual(self.r['pendingOriginalNumbers'],[]);prefix,rows=m.paper_rows(self.r);self.assertEqual(prefix,'realtor-33-stage2-session1-A-');self.assertEqual(len(rows),80)
  for q in rows[40:]:self.assertEqual(q['subjectId'],'realtor-public-law');self.assertEqual(q['subjectNumber'],q['number']-40);self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
 def test_all_original_regions_keep_circled_statutory_paragraph_markers(self):
  norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—「」]','',unicodedata.normalize('NFKC',s));doc=m.fitz.open(ROOT/self.r['sourceFile']);self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,13)));self.assertEqual([q['number']for q in self.q.values()if q.get('continuationBounds')],[56])
  for q in self.q.values():
   regions=[dict(page=q['page'],bounds=q['bounds']),*q.get('continuationBounds',[])];t='\n'.join(doc[a['page']-1].get_text(clip=m.fitz.Rect(a['bounds']),sort=True)for a in regions);marks=list(re.finditer('[①②③④⑤]',t))[-5:];self.assertEqual(len(marks),5);head=t[:marks[0].start()];self.assertEqual(norm(re.sub(r'^\s*\d+\.','',head)),norm(q['prompt']),q['number'])
   for i,mark in enumerate(marks):self.assertEqual(norm(t[mark.end():marks[i+1].start()if i<4 else len(t)]),norm(q['options'][i]),(q['number'],i+1))
  for n in [50,58,73]:self.assertIn('①',self.q[n]['prompt'])
 def test_primary_hashes_no_future_amendments_and_hwp_xml_integrity(self):
  for q in self.q.values():
   for e in q['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],'2022-10-29');self.assertLessEqual(e['observedEffectiveDate'],'2022-10-29')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
    if e.get('extractionFile'):m.common.preserved(e['extractionFile'],e['extractionSha256'],'data/staging/law-review/');self.assertGreater(len((ROOT/e['textFile']).read_text()),1000)
    if e.get('sourceType'):continue
    for line in (ROOT/e['textFile']).read_text().splitlines():
     if '개정'not in line and'신설'not in line:continue
     for y,mo,d in re.findall(r'(20\d{2})\.\s*(\d{1,2})\.\s*(\d{1,2})',line):self.assertLessEqual(f'{y}-{int(mo):02}-{int(d):02}','2022-10-29')
 def test_growth_plan_relaxation_and_fourteen_day_public_reading(self):
  self.assertIn('30퍼센트이하',self.text(43,'국토의 계획 및 이용에 관한 법률','75-3'));self.assertIn('14일이상',self.text(43,'국토의 계획 및 이용에 관한 법률 시행령','70-13'));self.assertIn('생산녹지지역',self.text(43,'국토의 계획 및 이용에 관한 법률 시행령','70-14'));self.assertEqual(self.q[43]['answer'],2)
 def test_public_facility_transfer_depends_on_administrative_actor(self):
  self.assertIn('그통지한날',self.text(44,'국토의 계획 및 이용에 관한 법률','65'));self.assertIn('무상',self.q[44]['explanation']);self.assertIn('기존면적을포함',re.sub(r'\s','',self.q[47]['choiceNotes'][0]));self.assertIn('33제곱미터이하',self.text(47,'국토의 계획 및 이용에 관한 법률 시행령','별표24'))
 def test_land_bond_key2_is_supported_by_half_area_and_required_price_estimate(self):
  self.assertEqual(self.q[53]['answer'],2);self.assertIn('2분의1을초과하지',self.text(53,'도시개발법 시행령','45'));self.assertIn('토지가격의추산방법',self.text(53,'도시개발법 시행령','47'));self.assertIn('60일',self.q[54]['explanation']);self.assertIn('30일이내',self.text(56,'도시개발법 시행령','32'))
 def test_replotting_2022_ten_three_ten_and_ninety_sixty_compensation(self):
  t=self.text(58,'도시개발법 시행령','7');self.assertIn('2022.6.21',t);self.assertIn('각각3만제곱미터이상',t);self.assertIn('100분의10이상',t);self.assertIn('90일이내',self.text(61,'도시 및 주거환경정비법','73'));self.assertIn('60일이내',self.text(61,'도시 및 주거환경정비법','73'))
 def test_small_housing_2022_sixty_square_metres_and_boiler_room_wording(self):
  t=self.text(65,'주택법 시행령','10');self.assertIn('60제곱미터이하',t);self.assertIn('욕실및보일러실을제외',t);self.assertIn('보일러실',self.q[65]['choiceNotes'][1]);self.assertIn('부엌',self.q[65]['prompt']);self.assertEqual(self.q[65]['answer'],4);self.assertIn('발행조건',self.text(66,'주택법 시행규칙','33'));self.assertIn('업무의위탁',self.text(71,'주택법 시행령','91'))
 def test_building_annex_and_escape_widths_are_not_generalized(self):
  t=self.text(74,'건축법 시행령','별표1');self.assertIn('산후조리원',t);self.assertIn('파출소',t);self.assertIn('1천제곱미터미만',t);self.assertEqual(self.q[74]['answer'],5);self.assertIn('0.9미터',self.text(73,'건축법 시행령','41'));self.assertIn('500제곱미터',self.text(73,'건축법 시행령','41'));self.assertIn('1.5미터',self.text(73,'건축법 시행령','41'))
 def test_farmland_deferred_august_2022_rules_and_sixty_day_changes(self):
  t=self.text(80,'농지법','제49조의2·2021년 개정 부칙');self.assertIn('[시행2022.8.18.]',t);self.assertIn('60일이내',t);self.assertIn('1년이경과',t);self.assertIn('모든농지',self.text(80,'농지법 시행령','70'));self.assertIn('10년간보존',self.text(80,'농지법 시행규칙','56'));self.assertIn('농업진흥지역밖',self.text(79,'농지법','6'))
 def test_false_key_future_receipt_and_coverage_rejected(self):
  for change in ['key','future','coverage','hash']:
   r=copy.deepcopy(self.r)
   if change=='key':r['questions'][52]['answer']=4
   if change=='future':r['questions'][64]['legalEvidence'][0]['observedEffectiveDate']='2022-10-30'
   if change=='coverage':r['pendingOriginalNumbers']=[4]
   if change=='hash':r['questions'][73]['legalEvidence'][-1]['sha256']='0'*64
   with self.subTest(change=change),self.assertRaises(ValueError):m.paper_rows(r)if change=='hash'else m.validate(r,self.k)
if __name__=='__main__':unittest.main()
