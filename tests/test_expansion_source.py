import sys,unittest,tempfile,copy
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent.parent/'scripts'))
import fitz
from expansion_source import pdf_text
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
