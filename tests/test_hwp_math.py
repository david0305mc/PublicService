import sys
import unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'scripts'))
from hwp_math import convert, plain


class HwpMathTests(unittest.TestCase):
    def test_relation_does_not_become_fraction_numerator(self):
        actual = convert('phi M _{n} < {4} over {3} M _{u}')
        self.assertEqual(plain(actual), 'φM_(n)<(4)/(3)M_(u)')
        self.assertEqual(actual[4][0], 'mfrac')

    def test_nested_subscripts_and_product_exponents(self):
        self.assertEqual(convert('rm I it _{x _{2}} - rm 3Ad ^{2} it'),
            ['mrow', ['msub', ['mi','I'], ['mrow', ['msub', ['mi','x'], ['mrow',['mn','2']]]]],
             ['mo','-'], ['mn','3'], ['mi','A'], ['msup',['mi','d'],['mrow',['mn','2']]]])

    def test_greek_root_and_braced_fraction(self):
        self.assertEqual(plain(convert('{varepsilon _{cu}} over {varepsilon _{cu}+varepsilon _{y}}')),
                         '(ε_(cu))/(ε_(cu)+ε_(y))')
        self.assertEqual(plain(convert('f _{t} LEQ 0.63 sqrt {f _{ck}}')), 'f_(t)≤0.63√(f_(ck))')
        self.assertEqual(plain(convert('x ÷ R _{1 ∙ }')), 'x÷R_(1∙)')

    def test_unsupported_and_incomplete_input_is_rejected(self):
        for source in ('', '{x', 'x}', 'over {3}', 'x ^', 'matrix {x}', '<script>'):
            with self.assertRaises(ValueError, msg=source):
                convert(source)

    def test_reviewed_hwp_variants_keep_fraction_scope_and_underlined_headers(self):
        self.assertEqual(plain(convert('rmlambda_e = 4L over D')),'λ_(e)=(4L)/(D)')
        self.assertEqual(plain(convert('2 OVER 7')),'(2)/(7)')
        self.assertEqual(convert('under{``rmF``}')[1][0],'munder')
        self.assertEqual(plain(convert('1 over6 lambda sqrt {f_ck}b_w d')),'(1)/(6)λ√(f_(ck))b_(w)d')
        self.assertEqual(plain(convert('{rm2P} over {rmL')),'(2P)/(L)')

    def test_epsilon_and_quarter_space_do_not_invent_prime_symbols(self):
        self.assertEqual(plain(convert('2 epsilon _b - epsilon _a - epsilon _c')),'2ε_(b)-ε_(a)-ε_(c)')
        self.assertEqual(plain(convert("rho'")),'ρ')
        self.assertEqual(plain(convert('rho prime')),'ρ′')

    def test_older_official_vector_trig_and_product_notation(self):
        self.assertEqual(convert('rm bold{i')[1][0], 'mbold')
        self.assertEqual(plain(convert('bold{rmM_A')), 'M_(A)')
        self.assertEqual(plain(convert('{rm{M`cos theta } over {a}')), '(Mcosθ)/(a)')
        self.assertEqual(plain(convert('0LEQ theta <90`°')), '0≤θ<90°')
        self.assertEqual(plain(convert('gamma TIMES 2 ＝ nA ㆍt')), 'γ×2=nA·t')
        self.assertEqual(plain(convert('cos theta APPROX 1')), 'cosθ≈1')
