import io
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
import fitz
from scripts.hwp import extract_hwp
from scripts.pdf_civil import extract_pdf,merge_regions
from scripts.hwp_math import convert,plain

class CivilFormatTests(unittest.TestCase):
    def test_old_equation_roots_and_unbraced_torsion_denominators(self):
        self.assertEqual(plain(convert('240 over root3')),'(240)/(√(3))')
        self.assertEqual(plain(convert('rmTL over GJ')),'(TL)/(GJ)')
        self.assertEqual(plain(convert('root {3} of {f _{cm}}')),'root_3(f_(cm))')
        self.assertEqual(plain(convert('rm{under{``V _{A}``}')),'V_(A)')
        for unsupported in ['root {3} of','unknown {x}']:
            with self.assertRaises(ValueError):convert(unsupported)

    def test_hwp_protected_flags_stop_before_parser_is_launched(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);source=root/'paper.hwp';source.write_bytes(b'fixture')
            ole=unittest.mock.MagicMock();ole.__enter__.return_value=ole
            ole.openstream.return_value=io.BytesIO(b'\0'*36+b'\2\0\0\0')
            with patch('scripts.hwp.olefile.OleFileIO',return_value=ole),patch('scripts.hwp.subprocess.check_output') as launch:
                with self.assertRaisesRegex(ValueError,'Protected HWP'):extract_hwp(source,root)
                launch.assert_not_called()

    def test_pdf_text_stays_text_and_split_number_spans_keep_twenty_boundaries(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);source=root/'paper.pdf';doc=fitz.open()
            for page_no in range(2):
                page=doc.new_page(width=600,height=900)
                for side in range(2):
                    x=20+side*300
                    for row in range(5):
                        n=page_no*10+side*5+row+1;y=70+row*150
                        if n==13:
                            page.insert_text((x,y),'13',fontsize=11)
                            page.insert_text((x+13,y),'.',fontsize=11)
                            page.insert_text((x+18,y),' sample',fontsize=11)
                        else:page.insert_text((x,y),str(n)+'. sample',fontsize=11)
                        # Literal circled markers use the standard CJK fallback.
                        for j,marker in enumerate('①②③④'):
                            page.insert_text((x+15,y+23+j*20),marker+' option '+str(j+1),fontname='china-s',fontsize=10)
            doc.save(source);doc.close();result=extract_pdf(source,root)
            self.assertEqual([q['number'] for q in result['questions']],list(range(1,21)))
            self.assertTrue(all([o['number'] for o in q['options']]==[1,2,3,4] for q in result['questions']))
            self.assertEqual(result['imageCandidates'],[])
            self.assertEqual(source.read_bytes()[:5],b'%PDF-')

    def test_source_region_union_is_transitive_without_redrawing(self):
        rows=[dict(bbox=[0,0,10,10]),dict(bbox=[20,0,30,10]),dict(bbox=[10,0,20,10])]
        groups=merge_regions(rows,1,1)
        self.assertEqual(len(groups),1);self.assertEqual(groups[0]['bbox'],[0,0,30,10])
