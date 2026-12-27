"""2021 public-law originals, exam-date amendments and official HWP table cells."""
import copy,importlib.util,re,unicodedata,unittest
from decimal import Decimal as D
from pathlib import Path
from xml.etree import ElementTree as E
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('realtor2021public',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2021PublicTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2021-stage2-session1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']if q['number']>40}
 def text(self,n,law,a):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e.get('article')==a);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_complete_eighty_key_coverage_and_honest_review_flags(self):
  m.validate(self.r,self.k);self.assertEqual(self.k['answers'][40:],[2,1,1,4,1,5,4,3,2,2,5,2,4,4,2,4,1,5,1,3,3,1,5,2,2,3,2,1,4,1,3,3,5,3,1,5,2,4,5,3]);self.assertTrue(self.r['fullPaperReviewed']);self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertFalse(self.r['professionalReviewComplete']);self.assertFalse(self.r['currentLawFullyReviewed']);prefix,rows=m.paper_rows(self.r);self.assertEqual(len(rows),80);self.assertEqual(rows[33]['acceptedAnswers'],[0,3]);self.assertEqual(rows[39]['acceptedAnswers'],list(range(5)))
  for q in rows[40:]:self.assertEqual(q['subjectId'],'realtor-public-law');self.assertEqual(q['subjectNumber'],q['number']-40);self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
 def test_original_forty_prompts_all_two_hundred_options_and_continued_boxes(self):
  norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—「」]','',unicodedata.normalize('NFKC',s));doc=m.fitz.open(ROOT/self.r['sourceFile']);self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,13)));self.assertEqual([q['number']for q in self.q.values()if q.get('continuationBounds')],[46,54,61])
  for q in self.q.values():
   regions=[{'page':q['page'],'bounds':q['bounds']},*q.get('continuationBounds',[])];t='\n'.join(doc[r['page']-1].get_text(clip=m.fitz.Rect(r['bounds']),sort=True)for r in regions);parts=re.split('[①②③④⑤]',t);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
 def test_primary_receipt_checksums_and_exam_date_boundaries(self):
  for q in self.q.values():
   for e in q['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],'2021-10-30');self.assertLessEqual(e['observedEffectiveDate'],'2021-10-30')
    for file,sha in [('selectionFile','selectionSha256'),('extractionFile','extractionSha256')]:
     if e.get(file):m.common.preserved(e[file],e[sha],'data/staging/law-review/')
 def test_planning_authorities_effective_day_and_2021_temporary_building_exception(self):
  self.assertIn('관할시장또는군수가공동으로수립',self.text(41,'국토의 계획 및 이용에 관한 법률','11'));self.assertIn('지형도면을고시한날부터',self.text(44,'국토의 계획 및 이용에 관한 법률','31'));self.assertIn('공사기간중이용하는공사용가설건축물',self.text(45,'국토의 계획 및 이용에 관한 법률 시행령','50-2'));self.assertIn('주거지역',self.q[48]['explanation']);self.assertIn('녹지지역,관리지역,농림지역및자연환경보전지역',self.text(48,'국토의 계획 및 이용에 관한 법률','75-2'))
 def test_public_facility_transfer_and_infrastructure_deadlines(self):
  self.assertIn('설치비용에상당하는범위',self.text(46,'국토의 계획 및 이용에 관한 법률','65'));self.assertIn('무상으로양도할수있다',self.text(46,'국토의 계획 및 이용에 관한 법률','65'));self.assertIn('1년이되는날의다음날',self.text(47,'국토의 계획 및 이용에 관한 법률 시행령','65'));t=self.text(47,'국토의 계획 및 이용에 관한 법률','69');self.assertIn('2개월이내',t);self.assertIn('신청시까지',t)
 def test_floor_area_ratios_are_sorted_using_primary_statutory_caps(self):
  c=self.q[52]['numericCheck'];ratios=c['maximumFloorAreaRatios'];self.assertEqual(list(ratios.values()),[900,500,400,100,80]);t=self.text(52,'국토의 계획 및 이용에 관한 법률 시행령','85')
  for name,maximum in ratios.items():self.assertRegex(t,re.escape(name)+r':[^\n]{0,18}?'+str(maximum)+r'퍼센트')
  self.assertEqual(c['descendingLabels'],['ㄱ','ㄷ','ㄴ','ㅁ','ㄹ']);self.assertEqual(list(ratios.values()),sorted(ratios.values(),reverse=True))
 def test_development_modes_raw_land_and_bond_periods(self):
  t=self.text(54,'도시개발법 시행령','55-2');self.assertIn('기간중먼저끝나는기간',t);self.assertIn('공사완료공고일부터5년',t);self.assertIn('공급계약일부터10년',t);self.assertIn('5년부터10년까지',self.text(56,'도시개발법 시행령','83'));self.assertIn('행정안전부장관',self.text(56,'도시개발법 시행령','82'));self.assertIn('토지의합병',re.sub(r'\s','',self.q[57]['options'][0]))
 def test_undisclosed_information_fine_uses_ten_hundred_million_exception(self):
  c=self.q[58]['numericCheck'];five=c['profitWon']*c['upperMultiplier'];self.assertEqual(five,750000000);self.assertEqual(five,c['fivefoldProfitWon']);self.assertLessEqual(five,c['exceptionThresholdWon']);self.assertEqual(c['maximumFineWon'],1000000000);t=self.text(58,'도시개발법','79-2');self.assertIn('5배에해당하는금액이10억원이하',t);self.assertIn('상한액을10억원',t);self.assertEqual(self.q[58]['answer'],5)
 def test_redevelopment_general_meeting_and_small_land_strict_threshold(self):
  self.assertIn('사업완료로인한해산의경우는제외',self.text(60,'도시 및 주거환경정비법 시행령','43'));self.assertIn('5분의1이상',self.text(62,'도시 및 주거환경정비법','78'));self.assertIn('15일이내',self.text(62,'도시 및 주거환경정비법','78'));self.assertIn('90제곱미터미만',self.text(62,'도시 및 주거환경정비법 시행령','71'));self.assertIn('다음날부터5년',self.text(64,'도시 및 주거환경정비법','90'))
 def test_public_redevelopment_application_day_thirty_plus_thirty(self):
  t=self.text(61,'도시 및 주거환경정비법 시행령','80-2');self.assertIn('신청일부터30일이내',t);self.assertIn('30일의범위에서한차례연장',t);self.assertEqual(self.q[61]['answer'],3);self.assertIn('신청일이다',self.q[61]['choiceNotes'][4])
 def test_official_hwp_table_cells_fill_missing_pdf_rows_without_claiming_full_pdf(self):
  e=next(e for e in self.q[65]['legalEvidence']if e.get('sourceType')=='official-annex-hwp');self.assertTrue(e['tableExtractionSelfChecked']);root=E.parse(ROOT/e['extractionFile']);bodies=[b for b in root.iter('TableBody')if b.attrib.get('cols')=='3'];self.assertEqual(len(bodies),2);row=bodies[1].findall('TableRow')[4];cells={int(c.attrib['col']):re.sub(r'\s','',''.join(c.itertext()))for c in row.findall('TableCell')};self.assertEqual(cells[1],'3년이상4년미만');self.assertIn('매입비용의25퍼센트',cells[2]);self.assertIn('주택매매가격의75퍼센트',cells[2]);c=self.q[65]['numericCheck'];self.assertEqual([c['sourceTable'],c['sourceRow']],[1,4]);self.assertEqual(c['costWeightPercent']+c['localPriceWeightPercent'],100);self.assertEqual(D(c['costWeightPercent'])/100,D('.25'));self.assertFalse(any(x['rawFile'].endswith('.pdf')for x in self.q[65]['legalEvidence']))
 def test_housing_exact_three_hundred_and_speculation_indicators(self):
  self.assertIn('300세대미만',self.text(67,'주택법','2'));t=self.text(68,'주택법 시행규칙','25');self.assertIn('2개월동안',t);self.assertIn('10대1을초과',t);self.assertIn('분양계획이직전월보다30퍼센트이상',t);self.assertIn('5년이내',self.text(69,'주택법','16'));self.assertIn('주택건설자재의구입',self.text(70,'주택법 시행령','87'))
 def test_building_cantilever_and_precommencement_structural_review(self):
  t=self.text(72,'건축법 시행령','2');self.assertIn('3미터이상돌출',t);self.assertIn('20미터이상',t);self.assertIn('착공신고를하기전에',self.text(72,'건축법 시행령','6-3'));self.assertIn('200제곱미터미만',self.text(75,'건축법','14'));self.assertIn('3층미만',self.text(75,'건축법','14'));self.assertIn('1년이내',self.text(75,'건축법','14'))
 def test_farmland_scope_excludes_future_paragraphs_and_preserves_agency(self):
  e=next(e for e in self.q[79]['legalEvidence']if e['law']=='농지법'and e['article']=='8');self.assertIn('제8조제1항',e['reviewScope']);self.assertIn('적용하지않음',re.sub(r'\s','',e['reviewScope']));t=re.sub(r'\s','',(ROOT/e['selectionFile']).with_suffix('.txt').read_text());self.assertIn('9개월이경과한날',t);self.assertIn('1년이경과한날',t);self.assertIn('농업진흥지역밖',self.text(79,'농지법','6'));t=self.text(80,'농지법','20');self.assertIn('직권으로지정',t);self.assertIn('임차권자',t);self.assertIn('경작을게을리',t);self.assertIn('따로정하지아니하면3년',t)
 def test_wrong_final_key_future_evidence_false_completion_and_bad_hwp_hash_are_rejected(self):
  for change in ['key','future','complete','hash']:
   r=copy.deepcopy(self.r)
   if change=='key':r['questions'][57]['answer']=4
   if change=='future':r['questions'][60]['legalEvidence'][0]['observedEffectiveDate']='2021-10-31'
   if change=='complete':r['fullPaperReviewed']=False
   if change=='hash':next(e for e in r['questions'][64]['legalEvidence']if e.get('sourceType')=='official-annex-hwp')['sha256']='0'*64
   with self.subTest(change=change),self.assertRaises(ValueError):m.paper_rows(r)if change=='hash'else m.validate(r,self.k)
if __name__=='__main__':unittest.main()
