import sys,unittest,tempfile,copy
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent.parent/'scripts'))
import fitz
from expansion_source import pdf_text,reviewed_title_objects,publication_numbers,reviewed_characters,reviewed_tables

class PublicationGateTest(unittest.TestCase):
 def test_table_relayout_preserves_every_cell_value_and_order(self):
  content=dict(prompt=[[dict(type='text',text='Day 1 2 Count 3 4')]])
  spec=dict(target='prompt',paragraphIndex=0,rows=[['Day','1','2'],['Count','3','4']],caption='Original table',pdfVisualSelfChecked=True)
  reviewed_tables(content,[spec]);self.assertEqual(content['prompt'][0][0]['type'],'table')
  for rows in [[['Day','2','1'],['Count','3','4']],[['Day','1','2'],['Count','3','5']]]:
   with self.assertRaises(ValueError):reviewed_tables(dict(prompt=[[dict(type='text',text='Day 1 2 Count 3 4')]]),[dict(spec,rows=rows)])
 def test_pending_paper_cannot_be_published_without_explicit_verified_subset(self):
  review=dict(publishReady=False,pendingQuestions=[dict(number=2)],questions=[dict(number=1,publishReady=True),dict(number=2,publishReady=False)])
  with self.assertRaises(ValueError):publication_numbers({},review)
  self.assertEqual(publication_numbers(dict(publishedQuestionNumbers=[1]),review),{1})
  for selected in [[2],[1,2],[1,1],[0],[True],[]]:
   with self.assertRaises(ValueError):publication_numbers(dict(publishedQuestionNumbers=selected),review)
 def test_glyph_mapping_requires_visual_source_count_and_private_use_character(self):
  from xml.etree import ElementTree as ET
  tree=ET.fromstring('<root><Text>\U000f0854서명</Text></root>');raw=dict(sourceSha256='a'*64)
  review=dict(sourceSha256='a'*64,fullPageVisualSelfChecked=True,sourceCharacterReplacements=[dict(sourceCount=1,pdfPage=1,reason='Official PDF visible title quote',**{'from':'\U000f0854','to':'『'})])
  self.assertEqual(reviewed_characters(tree,raw,review),{'\U000f0854':'『'})
  for field,value in [('sourceCount',2),('from','서'),('to','changed text')]:
   bad=copy.deepcopy(review);bad['sourceCharacterReplacements'][0][field]=value
   with self.assertRaises(ValueError):reviewed_characters(tree,raw,bad)
  bad=copy.deepcopy(review);bad['fullPageVisualSelfChecked']=False
  with self.assertRaises(ValueError):reviewed_characters(tree,raw,bad)

class ReviewedTitleTest(unittest.TestCase):
 def fixture(self,title='사회복지학개론',extra=''):
  import hashlib
  xml='<GShapeObjectControl><Text>'+title+'</Text>'+extra+'</GShapeObjectControl>'
  raw=dict(sourceSha256='a'*64,nativeObjects=[dict(sourceXml=xml)])
  review=dict(sourceSha256='a'*64,subjectName='사회복지학개론',preambleDecorationSha256=[hashlib.sha256(xml.encode()).hexdigest()])
  return raw,review
 def test_title_requires_source_bound_explicit_review(self):
  raw,review=self.fixture();reviewed_title_objects(raw,{})
  self.assertEqual(len(raw['nativeObjects']),1)
  reviewed_title_objects(raw,review);self.assertEqual(raw['nativeObjects'],[])
  self.assertEqual(len(raw['ignoredPreambleNativeObjects']),1)
  raw,review=self.fixture();review['sourceSha256']='b'*64
  with self.assertRaises(ValueError):reviewed_title_objects(raw,review)
 def test_question_objects_and_unmatched_approvals_are_rejected(self):
  for title,extra in [('문항 그림',''),('사회복지학개론','<PictureInfo/>'),('사회복지학개론','<EqEdit/>'),('사회복지학개론','<TableControl/>')]:
   raw,review=self.fixture(title,extra)
   with self.assertRaises(ValueError):reviewed_title_objects(raw,review)
  raw,review=self.fixture();review['preambleDecorationSha256']=['b'*64]
  with self.assertRaises(ValueError):reviewed_title_objects(raw,review)
class PdfExpansionTest(unittest.TestCase):
 def setUp(self):
  self.tmp=tempfile.TemporaryDirectory();self.file=Path(self.tmp.name)/'sample.pdf'
  doc=fitz.open();self.questions=[]
  for n in range(1,21):
   p=doc.new_page();p.insert_text((30,40),f'{n}. Test\nA first\nB second\nC third\nD fourth')
   # Use a mock page below for the Unicode source markers, independent of font coverage.
  doc.save(self.file);doc.close()
 def tearDown(self):self.tmp.cleanup()
 def run_source(self,original,own):
  from unittest.mock import patch
  class Page:
   rect=fitz.Rect(0,0,600,800)
   def get_text(self,**kwargs):return original
  class Doc:
   needs_pass=False
   def __getitem__(self,index):return Page()
  review=dict(figures=0,fullPageVisualSelfChecked=True,questions=[dict(own,number=n,page=n)for n in range(1,21)])
  class NumberedPage(Page):
   def __init__(self,n):self.n=n
   def get_text(self,**kwargs):return str(self.n)+'. '+original
  class NumberedDoc(Doc):
   def __getitem__(self,index):return NumberedPage(index+1)
  with patch('expansion_source.fitz.open',return_value=NumberedDoc()):return pdf_text(self.file,review)
 def own(self):return dict(prompt='Question',options=['first','second','third','fourth'],page=1,bounds=[0,0,500,700],underlines=[])
 def test_option_order_is_verified_despite_identical_character_counts(self):
  self.assertEqual(len(self.run_source('Question①first②second③third④fourth',self.own())),20)
  with self.assertRaises(AssertionError):self.run_source('Question①second②first③third④fourth',self.own())
 def test_missing_pdf_quotes_need_explicit_visual_confirmation(self):
  own=self.own();own['prompt']='「Question」'
  with self.assertRaises(AssertionError):self.run_source('Question①first②second③third④fourth',own)
  own['legalTitleCornerQuotesVisualSelfChecked']=True
  self.assertEqual(len(self.run_source('Question①first②second③third④fourth',own)),20)
 def test_missing_literal_is_rejected_even_when_visual_checked(self):
  with self.assertRaises(AssertionError):self.run_source('Questio①first②second③third④fourth',self.own())
