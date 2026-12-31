import json
import runpy
import unittest
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'scripts'))
import mobile_reviewed_layout as scope_layout

builder = runpy.run_path(str(ROOT/'scripts/prepare-mobile-nine-history.py'))
read = builder['read']


class ReviewedNineHistory(unittest.TestCase):
    def test_rebuild(self):
        builder['main'](True)
        rows = read('mobile/content/nine-history/national-2025-machine.json')['questions']
        self.assertEqual([q['answer']+1 for q in rows], list(map(int, '23131231232321444423')))
        self.assertTrue(any(t.get('sup') and t['text']=='2' for line in rows[10]['content']['prompt'] for t in line))
        self.assertEqual(len({q['id'] for q in rows}), 20)
        for row in rows:
            self.assertEqual(len(row['options']), 4)
            self.assertEqual(len(row['choiceNotes']), 4)
            self.assertFalse(row['verification']['expertReviewed'])

    def test_shared_table_rules_keep_earlier_papers(self):
        # A rule written for one paper must not change another paper's tables.
        for paper in ('local-2024-crop', 'local-2025-crop',
                      'local-2024-libraryorganization', 'local-2025-libraryorganization'):
            with self.subTest(paper=paper):
                rows, _ = builder['build'](read(f'mobile/content/reviews/nine-{paper}.json'), check=True)
                self.assertEqual(json.loads(json.dumps(rows)),
                                 read(f'mobile/content/nine-history/{paper}.json')['questions'])

    def test_landscape_plan_units_and_citation(self):
        rows = read('mobile/content/nine-history/national-2025-landscapeplan.json')['questions']
        units = rows[18]['content']['prompt'][1]
        self.assertEqual([t['text'] for t in units if t.get('sup')], ['2'] * 3)
        self.assertIn('『대동사강』', rows[19]['content']['prompt'][1][1]['text'])
        self.assertEqual([q['answer'] + 1 for q in rows[-2:]], [1, 2])

    def test_ammonium_ratio(self):
        question = read('mobile/content/nine-history/national-2025-engineering.json')['questions'][8]
        tokens = question['content']['prompt'][0]
        self.assertIn('[NH₄⁺] / [NH₃]', [t.get('text') for t in tokens])
        self.assertTrue(any(t.get('sup') and t['text'] == '-10' for t in tokens))
        self.assertEqual(question['answer'], 0)

    def test_accounting_principles_stems_and_balances(self):
        rows = read('mobile/content/nine-history/national-2025-accountingprinciples.json')['questions']
        self.assertEqual([q['number'] for q in rows], list(range(1, 21)))
        self.assertTrue(rows[1]['text'].startswith('충당부채의 인식'))
        balances = rows[4]['content']['prompt'][-1][-1]
        self.assertEqual(balances['caption'], '자산·부채 잔액')
        self.assertEqual([row[0] for row in balances['rows']], ['구분', '자산', '부채'])
        adjusted = rows[13]['content']['prompt'][-1][-1]
        self.assertEqual(adjusted['rows'][0], ['계정과목', '수정전시산표 잔액', '수정후시산표 잔액'])
        self.assertEqual([row[0] for row in adjusted['rows'][1:]], ['선급비용', '미지급비용', '선수수익', '미수수익'])
        self.assertTrue(adjusted['rows'][-1][-1].endswith('4,000'))

    def test_accounting_cost_tables(self):
        rows = read('mobile/content/nine-history/national-2025-accounting.json')['questions']
        def tables(number):
            return [t for line in rows[number-1]['content']['prompt'] for t in line if t['type'] == 'table']
        drivers, usage = tables(13)
        self.assertEqual(drivers['rows'][1][0], '제품준비')
        self.assertEqual(usage['rows'][1][-1], '10회')
        self.assertEqual(tables(17)[0]['caption'], '수정 전후 시산표')
        self.assertEqual(tables(19)[0]['rows'][1][-1], '120시간')
        self.assertTrue(tables(20)[0]['rows'][-1][1].endswith('500,000'))

    def test_local_accounting_journal_options(self):
        rows = read('mobile/content/nine-history/local-2025-accounting.json')['questions']
        self.assertEqual([len(v) for v in rows[0]['content']['options']], [1, 1, 1, 2])
        self.assertIn('재고자산', rows[0]['options'][3])
        self.assertNotIn('재고자산', rows[0]['options'][2])
        self.assertIn('(차) 보험료', rows[9]['options'][0])
        self.assertIn('(대) 선급보험료', rows[9]['options'][0])
        for number, count in [(8, 6), (9, 5), (17, 4), (20, 3)]:
            table, = [t for line in rows[number-1]['content']['prompt'] for t in line if t['type'] == 'table']
            self.assertEqual(len(table['rows']), count)
            self.assertTrue(all(len(row) == len(table['rows'][0]) for row in table['rows']))

    def test_local_library_tables_and_book_titles(self):
        rows = read('mobile/content/nine-history/local-2025-libraryorganization.json')['questions']
        for number, height, width in [(5, 3, 2), (7, 2, 2), (13, 3, 1), (15, 2, 1), (19, 9, 6)]:
            table, = [t for line in rows[number-1]['content']['prompt'] for t in line if t['type'] == 'table']
            self.assertEqual(len(table['rows']), height)
            self.assertTrue(all(len(row) == width for row in table['rows']))
        for n in [13, 15, 19]:
            self.assertIn('『', rows[n-1]['prompt'])
            self.assertIn('』', rows[n-1]['prompt'])
        for option in rows[3]['content']['options']:
            self.assertEqual([t['text'] for line in option for t in line if t.get('underline')], ['1'])
        self.assertIn('Lincoln, G.', rows[18]['text'])

    def test_local_construction_housing_act(self):
        rows = read('mobile/content/nine-history/local-2025-construction.json')['questions']
        self.assertTrue(rows[15]['prompt'].strip().startswith('｢주택법｣상 용어의 정의이다.'))
        self.assertIn('300', rows[15]['text'])

    def test_local_cadastral_logic_table(self):
        rows = read('mobile/content/nine-history/local-2025-cadastralcomputing.json')['questions']
        table, = [t for line in rows[15]['content']['prompt'] for t in line if t['type'] == 'table']
        self.assertEqual(table['rows'], [
            ['A', 'B', 'AND', 'OR', 'XOR'],
            ['0', '0', '', '', ''],
            ['0', '1', '(가)', '', ''],
            ['1', '0', '', '(나)', ''],
            ['1', '1', '', '', '(다)'],
        ])

    def test_local_safety_education_table(self):
        rows = read('mobile/content/nine-history/local-2025-safety.json')['questions']
        table, = [t for line in rows[16]['content']['prompt'] for t in line if t['type'] == 'table']
        self.assertEqual(table['caption'], '작업내용 변경 시 교육')
        self.assertEqual(table['rows'][0], ['교육대상', '교육시간'])
        for row, mark in zip(table['rows'][1:], ['(가)', '(나)']):
            self.assertTrue(row[1].strip().startswith(mark))

    def test_local_public_health_gamma(self):
        rows = read('mobile/content/nine-history/local-2025-publichealth.json')['questions']
        self.assertIn('γ-globulin', rows[1]['prompt'])
        self.assertNotIn('gamma', rows[1]['prompt'])
        self.assertIn('CO₂', rows[9]['prompt'])

    def test_local_tax_paper_instructions(self):
        rows = read('mobile/content/nine-history/local-2025-localtax.json')['questions']
        for row in rows:
            self.assertIn('제주특별자치도', row['paperInstructions'])
            self.assertTrue(row['paperInstructions'].endswith('위임 조례는 고려하지 않음'))

    def test_national_election_instructions(self):
        rows = read('mobile/content/nine-history/national-2025-election.json')['questions']
        for row in rows:
            self.assertEqual(row['paperInstructions'], '지문의 내용에 대해 학설의 대립 등 다툼이 있는 경우 판례에 의함')

    def test_national_customs_valuation(self):
        rows = read('mobile/content/nine-history/national-2025-customs.json')['questions']
        marked = [t['text'] for line in rows[7]['content']['prompt'] for t in line if t.get('underline')]
        self.assertEqual(marked, ['다음 각 호의 금액'])

    def test_national_tax_deductions(self):
        rows = read('mobile/content/nine-history/national-2025-tax.json')['questions']
        for row in rows:
            self.assertIn('세부담 최소화', row['paperInstructions'])
            self.assertTrue(row['paperInstructions'].endswith('판례에 의함'))
        table, = [t for line in rows[11]['content']['prompt'] for t in line if t['type'] == 'table']
        self.assertEqual(table['caption'], '부양가족 자료')
        self.assertEqual([r[1] for r in table['rows']], ['나이', '47세', '80세', '68세', '68세', '23세', '18세'])
        self.assertIn('500만 원', table['rows'][1][2])
        self.assertIn('300만 원', table['rows'][5][2])

    def test_local_machine(self):
        rows = read('mobile/content/nine-history/local-2025-machine.json')['questions']
        self.assertEqual([q['number'] for q in rows], list(range(1, 21)))
        self.assertEqual([q['answer']+1 for q in rows], list(map(int, '24132212413323144441')))
        self.assertIn('지름의 1/10,000이', rows[14]['options'][2])
        self.assertIn(rows[14]['options'][2], rows[14]['text'])

    def test_database_2025(self):
        rows = read('mobile/content/nine-history/national-2025-database.json')['questions']

        def tokens(number, kind):
            return [t for line in rows[number - 1]['content']['prompt'] for t in line if t['type'] == kind]

        self.assertEqual([t['caption'] for t in tokens(3, 'table')], ['R', 'S'])
        self.assertEqual([t['underlinedColumns'] for t in tokens(7, 'table')], [[0], [0, 1]])
        self.assertEqual([t['text'] for t in tokens(7, 'text') if t.get('sub')],
                         ['Name, CID', "Dept＝'컴퓨터공학'∨Grade＝'B'", 'N'])
        self.assertEqual(tokens(12, 'table')[0]['rows'][5], ['', '(가)', ''])
        self.assertEqual(tokens(12, 'table')[0]['rows'][15], ['', '', '(나)'])
        self.assertEqual(tokens(14, 'image')[0]['alt'], '직원과 과제의 할당 관계')
        self.assertEqual(len(tokens(18, 'table')[0]['rows']), 11)
        self.assertIn('HAVING SUM(B) > 10', rows[17]['text'])

    def test_national_construction_2025(self):
        rows = read('mobile/content/nine-history/national-2025-construction.json')['questions']
        self.assertEqual([m['optionIndex'] for m in rows[3]['media']], [0, 1, 2, 3])
        self.assertEqual([m['alt'] for m in rows[3]['media']], [n+' 환기방식' for n in '①②③④'])
        self.assertIn('m³/h', rows[10]['prompt'])
        self.assertIn('0.3미터', rows[14]['options'][2])
        table, = [t for line in rows[18]['content']['prompt'] for t in line if t['type'] == 'table']
        self.assertIn('평행주차', table['caption'])
        self.assertEqual(table['rows'][2], ['일반형', '(나)미터 이상', '6.0미터 이상'])

    def test_libraryreference_2025(self):
        rows = read('mobile/content/nine-history/local-2025-libraryreference.json')['questions']
        self.assertEqual([m['optionIndex'] for m in rows[1]['media']], [0, 1, 2, 3])
        self.assertEqual([m['alt'] for m in rows[1]['media']],
                         ['① CC BY NC SA', '② CC BY NC ND', '③ CC BY SA', '④ CC BY ND'])
        self.assertIn('120개', rows[7]['prompt'])
        self.assertIn('(가)은/는', rows[17]['prompt'])

    def test_economics_2025(self):
        rows = read('mobile/content/nine-history/national-2025-economicsintro.json')['questions']
        choices = rows[4]['content']['options']
        games = [t for choice in choices for line in choice for t in line if t['type'] == 'table']
        self.assertEqual([t['caption'] for t in games], ['게임 '+c for c in 'ABCD'])
        self.assertTrue(all(len(t['rows']) == 3 and all(len(r) == 3 for r in t['rows']) for t in games))
        self.assertEqual(games[3]['rows'][2], ['전략 2', '(6, 10)', '(15, 3)'])
        gdp, costs = [[t['rows'] for line in rows[i]['content']['prompt']
                       for t in line if t['type'] == 'table'][0] for i in (16, 19)]
        self.assertEqual(gdp[0], ['', 'X재 생산량', 'X재 가격', 'Y재 생산량', 'Y재 가격'])
        self.assertEqual(gdp[2], ['2025년', '10', '10', '100', '5'])
        self.assertEqual(costs[-1], ['4', '10', '12'])

    def test_food(self):
        for exam, key in [('national', '41332432411422243342'), ('local', '12441322333134131144')]:
            rows = read(f'mobile/content/nine-history/{exam}-2025-food.json')['questions']
            self.assertEqual(''.join(str(q['answer']+1) for q in rows), key)
        image, = rows[7]['media']
        self.assertEqual(image['target'], 'prompt')
        self.assertEqual(image['path'], rows[7]['content']['prompt'][1][1]['path'])
        self.assertIn('γ선', rows[18]['options'][2])
        self.assertIn(rows[18]['options'][2], rows[18]['text'])

    def test_forestry_formulae(self):
        rows = read('mobile/content/nine-history/national-2025-management.json')['questions']
        self.assertEqual(rows[12]['options'][1], '(S)/(S′)×(L)/(L′)')
        self.assertIn('G′', rows[12]['prompt'])
        self.assertEqual(rows[19]['options'], [
            '(R(1+p)^(n-m))/((1+p)^(n)-1)',
            '(R((1+p)^(mn)-1))/((1+p)^(m)-1)',
            '(R((1+p)^(m-n)-1))/((1+p)^(mn)((1+p)^(m)-1))',
            '(R((1+p)^(n-m)-1))/((1+p)^(n)((1+p)^(m)-1))',
        ])
        for option in rows[19]['content']['options']:
            token, = [t for line in option for t in line if t['type'] == 'equation']
            self.assertIn('over', token['sourceScript'])

    def test_local_forest_income_and_matrix(self):
        rows = read('mobile/content/nine-history/local-2025-management.json')['questions']
        self.assertIn('임업소득 / 임업조수익', rows[1]['prompt'])
        self.assertIn('π', rows[11]['prompt'])
        table, = [t for line in rows[19]['content']['prompt'] for t in line if t['type']=='table']
        self.assertEqual(table['caption'], '임상 분류 오차행렬')
        cells = table['rows']
        self.assertEqual(sum(int(cells[i][i]) for i in range(1, 4)), 255)
        self.assertEqual(cells[-1][-1], '300')

    def test_selection_cutting_table(self):
        rows = read('mobile/content/nine-history/national-2025-forest.json')['questions']
        table, = [t for line in rows[18]['content']['prompt'] for t in line if t['type']=='table']
        self.assertEqual(table['caption'], '순환택벌 모식도')
        for start, ages in enumerate(table['rows'][1], 1):
            self.assertEqual(list(map(int, ages.split(','))), list(range(start, 31, 5)))

    def test_algorithms_nested_heap(self):
        rows = read('mobile/content/nine-history/national-2025-algorithms.json')['questions']
        self.assertIn('Ω(n²)', rows[10]['options'][0])
        q = rows[15]
        self.assertEqual([a['target'] for a in q['media']], ['prompt'] + ['option'] * 4)
        parts = [q['content']['prompt'], *q['content']['options']]
        for part, media in zip(parts, q['media']):
            token, = [t for line in part for t in line if t['type'] == 'image']
            self.assertEqual(token['path'], media['path'])
        self.assertIn('1b9283c14ca6', q['media'][0]['path'])

    def test_design_limits_and_tolerances(self):
        rows = read('mobile/content/nine-history/national-2025-design.json')['questions']
        table, = [t for line in rows[6]['content']['prompt'] for t in line if t['type'] == 'table']
        self.assertIn('μm', table['caption'])
        self.assertEqual(table['rows'][2], ['50 초과 80 이하', '13', '19', '30', '46'])
        self.assertIn('tl^(2)', rows[10]['options'][1])
        self.assertIn('≥40', rows[19]['prompt'])
        self.assertIn('GEQ', str(rows[19]['content']['prompt']))

    def test_chemical_engineering_cycle_and_feedback(self):
        rows = read('mobile/content/nine-history/national-2025-chemicalengineering.json')['questions']
        self.assertIn('1+G_(1)G_(2)G_(3)G_(4)G_(5)', rows[13]['options'][2])
        self.assertIn('As₄O₆', rows[14]['prompt'])
        self.assertIn('⇌', rows[14]['prompt'])
        table, = [t for line in rows[15]['content']['prompt'] for t in line if t['type'] == 'table']
        cells = table['rows']
        self.assertEqual([cells[2][1], cells[4][2], cells[5][3]], ['(가)', '(나)', '(다)'])
        self.assertIn('∆Uᵗ', cells[5][1])
        self.assertTrue(any(t.get('sup') for line in rows[18]['content']['options'][1] for t in line))

    def test_wireless_waveforms_and_logarithm(self):
        rows = read('mobile/content/nine-history/national-2025-wireless.json')['questions']
        for i, prefix in [(3, 'de71b9ca'), (7, 'b1321cd6')]:
            media, = rows[i]['media']
            self.assertIn(prefix, media['path'])
            self.assertEqual(media['target'], 'prompt')
        self.assertEqual(rows[12]['options'][0], 'Blog_(2)(1+SNR)')
        self.assertEqual(rows[12]['options'][3], '(1)/(B)log_(2)(1+(1)/(SNR))')
        self.assertTrue(any(t.get('sup') for line in rows[18]['content']['prompt'] for t in line))

    def test_machine_speed_and_phasor_formulas(self):
        rows = read('mobile/content/nine-history/national-2025-machines.json')['questions']
        self.assertTrue(any(t.get('sup') and t['text'].strip() == '-5'
                            for line in rows[10]['content']['prompt'] for t in line))
        self.assertIn('동기속도 N_(s)', rows[14]['prompt'])
        self.assertIn('회전자속도 N', rows[14]['prompt'])
        self.assertIn('eqalign', str(rows[14]['content']['prompt']))
        self.assertIn('sinθ', rows[18]['options'][3])
        self.assertIn('sin {theta', str(rows[18]['content']['options'][3]))
        self.assertIn('Ṽ', rows[18]['options'][2])

    def test_electronics_group_complement_and_gray_code(self):
        rows = read('mobile/content/nine-history/national-2025-electronics.json')['questions']
        self.assertEqual(rows[1]['options'][0], '¬(AB)')
        self.assertEqual(rows[1]['options'][3], 'A̅B+AB̅')
        self.assertEqual(rows[4]['options'][3], '10∠110°')
        self.assertEqual(len(rows[6]['media']), 5)
        table, = [t for line in rows[18]['content']['prompt'] for t in line if t['type'] == 'table']
        cells = table['rows']
        for ab, row in zip(['00', '01', '11', '10'], cells[1:]):
            self.assertEqual(ab, row[0])
            a, b = map(int, ab)
            for cd, value in zip(cells[0][1:], row[1:]):
                c, d = map(int, cd)
                self.assertEqual(int(value), (not a and not b and c) or (b and not c) or not d)

    def test_electrical_stacked_fractions_and_products(self):
        rows = read('mobile/content/nine-history/national-2025-electrical.json')['questions']
        self.assertIn('1/2배', rows[1]['options'][3])
        self.assertIn('1/3배', rows[7]['options'][1])
        self.assertIn('5√(3)', rows[5]['options'][0])
        self.assertIn('5{sqrt3', str(rows[5]['content']['options'][0]))
        self.assertIn('Z_(Δ)', rows[17]['prompt'])
        self.assertIn('2πft+θ', rows[18]['prompt'])
        self.assertEqual(sum(len(q['media']) for q in rows), 14)

    def test_statistics_distribution_and_regression(self):
        rows = read('mobile/content/nine-history/national-2025-statisticsintro.json')['questions']
        self.assertNotIn('LDOTS', ''.join(row['text'] for row in rows))
        self.assertIn('Y / X', rows[6]['prompt'])
        self.assertIn('1/2,  2 ≤ x < 4', rows[7]['prompt'])
        self.assertIn('1,  x ≥ 6', rows[7]['prompt'])
        self.assertIn('β̂₁ = 2', rows[10]['prompt'])
        self.assertIn('∑_(i=1)^(20)', rows[11]['options'][3])
        self.assertIn('X̄≥4.4', rows[18]['prompt'])
        self.assertEqual(len(rows[1]['media']), 4)

    def test_chemistry_reactions_and_charges(self):
        rows = read('mobile/content/nine-history/national-2025-chemistry.json')['questions']
        self.assertIn('ClO₄⁻', rows[0]['options'][2])
        self.assertIn('＋1/2', rows[3]['prompt'])
        self.assertIn('N₂O₂(g)', rows[9]['prompt'])
        self.assertEqual([m['target'] for m in rows[9]['media']], ['prompt']*3 + ['option']*4)
        self.assertEqual([m['target'] for m in rows[12]['media']], ['prompt']*2 + ['option'])
        self.assertIn('NO₂⁻', rows[16]['options'][3])
        self.assertEqual(sum(len(q['media']) for q in rows), 18)
        for q in rows:
            self.assertNotRegex(q['text'], r'rm[A-Z]|REL|TRIANGLE')

    def test_structure_diagrams_include_choices(self):
        rows = read('mobile/content/nine-history/national-2025-structure.json')['questions']
        self.assertTrue(all('KDS 41 00 00' in q['paperInstructions'] for q in rows))
        self.assertTrue(rows[-1]['original']['includesChoices'])
        self.assertEqual(len(rows[-1]['media']), 5)
        self.assertEqual(rows[-1]['options'], list('①②③④'))
        self.assertIn('8P', rows[16]['options'][2])

    def test_industrial_chemistry_phases_and_structures(self):
        rows = read('mobile/content/nine-history/national-2025-industrialchemistry.json')['questions']
        self.assertEqual([len(rows[i-1]['media']) for i in (10, 12, 13, 14, 18)], [5, 4, 4, 1, 1])
        self.assertIn('n-heptane', rows[3]['text'])
        self.assertIn('p-xylene', rows[4]['text'])
        for choice in rows[14]['options']:
            self.assertIn('(aq)', choice)
            self.assertIn('(s)', choice)
        self.assertTrue(all('구조식' in t['alt'] for t in rows[12]['media']))

    def test_network_packet_layout(self):
        rows = read('mobile/content/nine-history/national-2025-network.json')['questions']
        self.assertEqual([q['number'] for q in rows if q['media']], [8, 9, 11])
        self.assertIn('(가)', rows[16]['text'])
        self.assertIn('(나)', rows[16]['text'])
        self.assertIn('(가) │ (나) │ (다) │ TCP │ 데이터 │ …', rows[-1]['text'])

    def test_security_split_numbers_and_empty_box(self):
        rows = read('mobile/content/nine-history/national-2025-systemsecurity.json')['questions']
        self.assertTrue(rows[1]['text'].startswith('침입자'))
        self.assertTrue(rows[12]['text'].startswith('TLS'))
        self.assertIn('그중 □은 프로세스', rows[18]['text'])

    def test_local_structure_subscripts(self):
        rows = read('mobile/content/nine-history/local-2025-structure.json')['questions']
        self.assertTrue(all('KDS 14 00 00' in q['paperInstructions'] for q in rows))
        self.assertEqual([q['number'] for q in rows if q['media']], [3, 5, 11, 12, 16, 19])
        self.assertIn('b₀', rows[12]['prompt'])
        self.assertEqual([t['text'].strip() for line in rows[18]['content']['prompt']
                          for t in line if t.get('sub')], ['A', 'B'])

    def test_local_industrial_equations_and_figures(self):
        rows = read('mobile/content/nine-history/local-2025-industrialchemistry.json')['questions']
        self.assertIn('2Na(s) ＋ Cl₂(g) → 2NaCl(s)', rows[4]['options'][0])
        self.assertEqual(rows[6]['prompt'].count('→'), 2)
        self.assertIn('SN1', rows[16]['prompt'])
        self.assertEqual([len(rows[i-1]['media']) for i in (11, 17, 19, 20)], [1, 4, 1, 5])

    def test_local_design_coefficients(self):
        rows = read('mobile/content/nine-history/local-2025-design.json')['questions']
        table, = [t for line in rows[14]['content']['prompt'] for t in line if t['type'] == 'table']
        self.assertEqual(table['rows'][-1][1:], ['1', '0', '0.41', '0.87', '0.68'])
        self.assertIn('≤', table['rows'][0][2])
        self.assertIn('>', table['rows'][0][3])
        self.assertIn('cot', rows[18]['options'][3])
        self.assertIn('mm', rows[12]['prompt'])

    def test_local_machines_delta(self):
        rows = read('mobile/content/nine-history/local-2025-machines.json')['questions']
        self.assertIn('Δ-Δ', rows[2]['prompt'])
        self.assertNotIn('TRIANGLE', rows[2]['prompt'])
        self.assertEqual([q['number'] for q in rows if q['media']], [10])
        self.assertIn('√', rows[11]['options'][2])

    def test_local_electrical_phasors(self):
        rows = read('mobile/content/nine-history/local-2025-electrical.json')['questions']
        self.assertEqual(sum(len(q['media']) for q in rows), 16)
        self.assertIn('Żab', rows[5]['prompt'])
        self.assertIn('Δ-Δ', rows[14]['prompt'])
        self.assertEqual([t['text'] for line in rows[4]['content']['prompt']
                          for t in line if t.get('sub') and t['text'] == 'L'], ['L'] * 3)
        self.assertTrue(all('TRIANGLE' not in q['text'] and 'dot{' not in q['text'] for q in rows))

    def test_local_electronics_truth_and_exponent(self):
        rows = read('mobile/content/nine-history/local-2025-electronics.json')['questions']
        table, = [t for line in rows[0]['content']['prompt'] for t in line if t['type'] == 'table']
        self.assertEqual([r[-1] for r in table['rows'][1:]], list('0110'))
        self.assertEqual([t['text'].strip() for line in rows[4]['content']['prompt']
                          for t in line if t.get('sup')], ['5'])
        self.assertEqual(rows[-1]['options'][3], '¬(AB)')

    def test_local_cadastral_scale_and_segment(self):
        rows = read('mobile/content/nine-history/local-2025-cadastralsurvey.json')['questions']
        self.assertTrue(all('over' not in a for a in rows[5]['options']))
        self.assertIn('10,000', rows[5]['options'][2])
        self.assertIn('A̅Q̅', rows[17]['prompt'])
        self.assertEqual([q['number'] for q in rows if q['media']], [18, 20])

    def test_local_communications_units_and_convolution(self):
        rows = read('mobile/content/nine-history/local-2025-communications.json')['questions']
        self.assertIn('μs', rows[7]['prompt'])
        self.assertIn('0 ≤ x < 2', rows[15]['prompt'])
        self.assertIn('∫', rows[16]['prompt'])
        self.assertEqual(rows[17]['options'][3].count('∗'), 3)
        self.assertIn('bit/symbol', rows[18]['prompt'])
        self.assertTrue(any(t.get('sup') and t.get('text', '').strip() == '8'
                            for line in rows[7]['content']['prompt'] for t in line))

    def test_local_chemistry_charges_and_reactions(self):
        rows = read('mobile/content/nine-history/local-2025-chemistry.json')['questions']
        self.assertIn('ΔG', rows[8]['prompt'])
        self.assertIn('hν', rows[15]['prompt'])
        ions = [t for line in rows[17]['content']['prompt'] for t in line]
        self.assertEqual([t['text'] for t in ions if t.get('sup')], ['＋', '＋'])
        self.assertEqual([t['text'] for t in ions if t.get('sub')], ['2', '2'])

    def test_local_chemical_engineering_rates(self):
        rows = read('mobile/content/nine-history/local-2025-chemicalengineering.json')['questions']
        self.assertIn('k₋₁', rows[5]['prompt'])
        self.assertIn('k_(-1)+k_(2)', rows[5]['options'][2])
        self.assertIn('(2N_(A0)X)/(V)', rows[6]['options'][3])
        self.assertIn('ln 10', rows[8]['prompt'])
        self.assertIn('ΔS', rows[18]['prompt'])

    def test_regional_2025_history(self):
        r = read('mobile/content/reviews/nine-regional9-2025-history.json')
        self.assertEqual(''.join(map(str, r['answers'])), '41122231242143343124')
        rows = read('mobile/content/nine-history/regional9-2025-history.json')['questions']
        self.assertEqual([v['answer'] + 1 for v in rows], r['answers'])
        self.assertTrue(all(q['original']['includesChoices'] for q in rows))
        self.assertTrue(all('2025년 지역인재' in q['media'][0]['alt'] for q in rows))
        r['answers'][0] = 1 + r['answers'][0] % 4
        with self.assertRaisesRegex(ValueError, '정답표'):
            builder['build'](r)

    def test_regional_2025_english(self):
        r = read('mobile/content/reviews/nine-regional9-2025-english.json')
        self.assertEqual(''.join(map(str, r['answers'])), '13222141344423244314')
        rows = read('mobile/content/nine-history/regional9-2025-english.json')['questions']
        self.assertEqual([v['answer'] + 1 for v in rows], r['answers'])
        self.assertTrue(all(q['original']['includesChoices'] for q in rows))
        self.assertTrue(all('2025년 지역인재' in q['media'][0]['alt'] for q in rows))
        r['answers'][0] = 1 + r['answers'][0] % 4
        with self.assertRaisesRegex(ValueError, '정답표'):
            builder['build'](r)

    def test_regional_2025_korean(self):
        r = read('mobile/content/reviews/nine-regional9-2025-korean.json')
        self.assertEqual(''.join(map(str, r['answers'])), '14241333243124213322')
        rows = read('mobile/content/nine-history/regional9-2025-korean.json')['questions']
        self.assertEqual([v['answer'] + 1 for v in rows], r['answers'])
        self.assertTrue(all(q['original']['includesChoices'] for q in rows))
        self.assertTrue(all('2025년 지역인재' in q['media'][0]['alt'] for q in rows))
        r['answers'][0] = 1 + r['answers'][0] % 4
        with self.assertRaisesRegex(ValueError, '정답표'):
            builder['build'](r)

    def test_2024_national_construction_hwp(self):
        questions = read('mobile/content/nine-history/national-2024-construction.json')['questions']
        self.assertEqual([q['number'] for q in questions if q['media']], [7, 14])
        self.assertTrue(all(q['verification']['sourceFormat'] == 'hwp' for q in questions))
        table, = questions[17]['content']['prompt'][1]
        self.assertEqual(table['rows'][1][1], '(가) 미터 이상')
        self.assertEqual(table['rows'][2][2], '(나) 미터 이상')
        self.assertTrue(any(t.get('sup') and t['text'] == '2'
                            for line in questions[4]['content']['options'][3] for t in line))

    def test_2024_structure_design_codes(self):
        rows = read('mobile/content/nine-history/national-2024-structure.json')['questions']
        self.assertTrue(all('KDS 42 00 00' in q['paperInstructions'] for q in rows))
        self.assertEqual([q['number'] for q in rows if q['media']], [4, 6, 17])
        self.assertIn('ℓₙ', rows[7]['prompt'])
        self.assertIn('0.00096', rows[11]['options'][3])
        self.assertIn('∛34', rows[15]['options'][2])

    def test_2024_economics_fractions_and_payoffs(self):
        rows = read('mobile/content/nine-history/national-2024-economicsintro.json')['questions']
        self.assertEqual(rows[15]['options'][3].count('생산량의 변화율 / '), 2)
        self.assertEqual(rows[17]['content']['prompt'][1][0]['rows'][1],
                         ['H', '(5, －1)', '(a, 0)'])

    def test_2024_industrial_chemistry_boundary(self):
        rows = read('mobile/content/nine-history/national-2024-industrialchemistry.json')['questions']
        self.assertNotIn('①', rows[7]['prompt'])
        self.assertEqual(rows[7]['options'][0], '페놀 수지(phenol resin)')
        self.assertEqual([m['optionIndex'] for m in rows[13]['media']], [None, 0, 1, 2, 3])
        self.assertIn('−1.6 V vs. SHE', rows[17]['prompt'])
        self.assertIn('B⁺(aq)', rows[17]['prompt'])

    def test_2024_election_instructions(self):
        rows = read('mobile/content/nine-history/national-2024-election.json')['questions']
        self.assertTrue(all(q['paperInstructions'].endswith('판례에 의함') for q in rows))
        self.assertIn('제122조의2', rows[8]['options'][2])
        self.assertIn('재외투표관리관', rows[19]['prompt'])

    def test_2024_customs_statutory_limits(self):
        rows = read('mobile/content/nine-history/national-2024-customs.json')['questions']
        self.assertIn('시리아, 소말리아, 바티칸', rows[5]['options'][3])
        self.assertIn('제240조의6', rows[9]['prompt'])
        self.assertIn('31명 이내', rows[17]['options'][2])
        self.assertIn('22명 이내', rows[17]['choiceNotes'][2])

    def test_2024_corrections_time_limits(self):
        rows = read('mobile/content/nine-history/national-2024-corrections.json')['questions']
        self.assertIn('24시간', rows[4]['options'][1])
        self.assertIn('소멸한 날의 전날', rows[10]['choiceNotes'][2])
        self.assertIn('휴업일', rows[16]['choiceNotes'][0])
        self.assertIn('1개월 이내', rows[17]['choiceNotes'][1])

    def test_2024_international_treaties(self):
        rows = read('mobile/content/nine-history/national-2024-international.json')['questions']
        self.assertIn('상소나 재심', rows[1]['options'][2])
        self.assertIn('제61조', rows[1]['explanation'])
        self.assertIn('uti possidetis', rows[7]['options'][3])
        self.assertIn('precautionary principle', rows[19]['prompt'])

    def test_2024_design_equation_repairs(self):
        rows = read('mobile/content/nine-history/national-2024-design.json')['questions']
        self.assertEqual([q['number'] for q in rows if q['media']], [6, 7, 11, 17])
        self.assertIn('인장하중(P)', rows[6]['prompt'])
        self.assertIn('/(x_(2))', rows[6]['options'][3])
        self.assertIn('(pr)/(4t)', rows[15]['options'][3])
        self.assertIn('(πd^(4)G)/(32L)', rows[16]['options'][2])

    def test_2024_machine_taper_equations(self):
        rows = read('mobile/content/nine-history/national-2024-machine.json')['questions']
        self.assertEqual([q['number'] for q in rows if q['media']], [7])
        self.assertIn('(πTN)/(30)', rows[5]['options'][0])
        self.assertIn('Lsin[tan^(-1)((D-d)/(2l))]', rows[6]['options'][0])
        self.assertIn('2lsin[tan^(-1)((D-d)/(L))]', rows[6]['options'][3])

    def test_network_paper(self):
        review = read('mobile/content/reviews/nine-national-2024-network.json')
        rows = read('mobile/content/nine-history/national-2024-network.json')['questions']
        self.assertEqual([q['number'] for q in rows], list(range(1, 21)))
        for q in rows:
            self.assertEqual(q['answer'] + 1, review['answers'][q['number']-1])
            self.assertEqual(bool(q['media']), q['number'] == 20)

    def test_held_numbers(self):
        path = 'mobile/content/reviews/nine-local-2022-libraryorganization.json'
        review = read(path)
        self.assertEqual([p['number'] for p in review['pending']], [5, 8, 9])
        review['pending'].pop()
        with self.assertRaisesRegex(ValueError, '보류 번호'):
            builder['build'](review)
        review = read(path)
        review['pending'][0]['officialAnswer'] = 0
        with self.assertRaisesRegex(ValueError, '보류 근거'):
            builder['build'](review)

    def test_2024_labor_instructions_and_emphasis(self):
        rows = read('mobile/content/nine-history/national-2024-laborintro.json')['questions']
        self.assertTrue(all(q['paperInstructions'].endswith('판례에 의함') for q in rows))
        self.assertTrue(any(t.get('underline') and '대통령령으로 정하는 업무' in t.get('text', '')
                            for line in rows[0]['content']['prompt'] for t in line))
        self.assertIn('최저임금액', rows[8]['prompt'])

    def test_2024_database_tables(self):
        rows = read('mobile/content/nine-history/national-2024-database.json')['questions']
        self.assertEqual([len(q['media']) for q in rows if q['media']], [4, 1, 1, 1])
        self.assertEqual(rows[6]['media'][2]['alt'], '③ 교수 1 소속 N 학과')
        self.assertEqual(rows[8]['content']['options'][0][0][0]['rows'][0], ['A', '10100'])
        self.assertEqual([t[0]['underlinedColumns'] for t in rows[11]['content']['prompt'][1:3]], [[0], [0]])
        self.assertIn('πd_code', rows[11]['prompt'])
        student, group = rows[14]['content']['prompt'][1:]
        self.assertEqual(student[0]['rows'][-1], ['400', 'F'])
        self.assertEqual(group[0]['rows'][-1], ['E', '50'])
        self.assertEqual(rows[16]['content']['prompt'][1][0]['rows'][-1][:2], ['5', 'U4'])

    def test_2024_wireless_functions(self):
        rows = read('mobile/content/nine-history/national-2024-wireless.json')['questions']
        self.assertEqual([q['number'] for q in rows if q['media']], [10, 18])
        self.assertIn('1+am_(n)(t)', rows[5]['prompt'])
        self.assertIn('sinc(2t)', rows[10]['prompt'])
        self.assertIn('1 (t = 0)', rows[10]['prompt'])
        self.assertIn('30√(3)', rows[9]['options'])
        self.assertIn('−6 dB', rows[17]['media'][0]['alt'])

    def test_2024_tax_tables(self):
        rows = read('mobile/content/nine-history/national-2024-tax.json')['questions']
        self.assertNotIn('paperInstructions', rows[0])
        self.assertEqual(rows[6]['content']['prompt'][2][0]['rows'][2], ['선입선출법', '1,800,000원', '600,000원'])
        self.assertIn('2023.10.4.', rows[6]['prompt'])
        rates = rows[19]['content']['prompt'][1][0]['rows']
        self.assertEqual(rates[2], ['수출대금 수령 및 원화 환가일(2023.1.12.)', 'USD 1 ＝ 1,150원'])

    def test_2024_food_symbols(self):
        rows = read('mobile/content/nine-history/national-2024-food.json')['questions']
        self.assertTrue(any(t.get('sup') and t.get('text') == '2'
                            for line in rows[3]['content']['prompt'] for t in line))
        self.assertIn('β-glucan', rows[4]['options'][0])
        self.assertEqual(rows[19]['answer'], 0)

    def test_2024_safety_formula_and_motion(self):
        rows = read('mobile/content/nine-history/national-2024-safety.json')['questions']
        self.assertEqual(rows[3]['options'][0], '√(도수율 × 강도율)')
        self.assertEqual(rows[3]['options'][3], '도수율 × 연천인율')
        self.assertIn('기준 물체', rows[17]['content']['prompt'][1][0]['rows'][2][1])

    def test_2024_algorithm_notation_and_code(self):
        rows = read('mobile/content/nine-history/national-2024-algorithms.json')['questions']
        self.assertIn('n₀', rows[0]['prompt'])
        self.assertIn('Ω(n² log n)', rows[3]['options'][3])
        self.assertEqual(rows[2]['content']['prompt'][1][0]['rows'][1], ['무게', '10 kg', '6 kg', '4 kg'])
        self.assertEqual(rows[8]['content']['prompt'][1][0]['rows'][1][-1], '12')
        self.assertEqual(len(rows[9]['content']['prompt']), 4)
        self.assertIn('C→B', rows[11]['media'][2]['alt'])
        self.assertEqual(rows[19]['options'][1], 'T(n) = T(n/2) + c, Θ(log₂ n)')

    def test_2024_forest_units_and_compounding(self):
        rows = read('mobile/content/nine-history/national-2024-management.json')['questions']
        for n, powers in ((7, ['2', '3']), (13, ['3'] * 4), (14, ['33']), (18, ['8'])):
            self.assertEqual([t['text'] for line in rows[n-1]['content']['prompt']
                              for t in line if t.get('sup') and t['text'].strip()], powers)

    def test_2024_disaster_terms(self):
        rows = read('mobile/content/nine-history/national-2024-disaster.json')['questions']
        self.assertIn('통합관리방식', rows[6]['prompt'])
        self.assertIn('국가지진위험지도', rows[11]['prompt'])
        self.assertIn('재난대비훈련', rows[16]['options'])
        self.assertEqual(rows[19]['answer'], 2)

    def test_2024_machines_rotors(self):
        rows = read('mobile/content/nine-history/national-2024-machines.json')['questions']
        self.assertEqual([q['number'] for q in rows if q['media']], [12, 13])
        self.assertIn('철심 안', rows[11]['media'][0]['alt'])
        self.assertIn('병렬', rows[12]['media'][0]['alt'])
        self.assertIn('V_(i)=100', rows[12]['prompt'])
        self.assertIn('3+j4', rows[16]['prompt'])

    def test_2024_electrical_phasors(self):
        rows = read('mobile/content/nine-history/national-2024-electrical.json')['questions']
        self.assertEqual([q['number'] for q in rows if q['media']],
                         [1, 2, 3, 5, 7, 8, 10, 13, 14, 15, 16, 18, 19, 20])
        self.assertIn('V̇', rows[5]['prompt'])
        self.assertIn('R_(2)', rows[9]['prompt'])
        self.assertEqual([o.count('∫') for o in rows[16]['options']], [1, 1, 1, 2])
        self.assertIn('48te^(-2t)', rows[19]['options'][3])

    def test_2024_electronics_minterms(self):
        rows = read('mobile/content/nine-history/national-2024-electronics.json')['questions']
        self.assertIn('Σm(1,2,4,6)', rows[5]['prompt'])
        self.assertIn('Σm(1,6)', rows[5]['options'][3])
        self.assertIn('5√(2)cos(100t+45°)', rows[10]['options'][0])
        self.assertIn('V_(out)', rows[12]['prompt'])
        images = rows[19]['media']
        self.assertEqual([m['optionIndex'] for m in images], [None, 0, 1, 2, 3])
        self.assertEqual(images[1]['alt'], 'BC + ABD + ¬A·¬D')

    def test_system_security_paper(self):
        review = read('mobile/content/reviews/nine-national-2024-systemsecurity.json')
        rows = read('mobile/content/nine-history/national-2024-systemsecurity.json')['questions']
        self.assertEqual([q['number'] for q in rows], list(range(1, 21)))
        self.assertIn('(다)에 저장', rows[4]['media'][0]['alt'])
        for q in rows:
            self.assertEqual(q['answer'] + 1, review['answers'][q['number']-1])

    def test_2024_landscapeplan_titles(self):
        rows = read('mobile/content/nine-history/national-2024-landscapeplan.json')['questions']
        for index in (5, 10):
            self.assertTrue(any(t.get('sup') and t.get('text') == '2'
                                for option in rows[index]['content']['options']
                                for line in option for t in line))
        self.assertIn('『삼국사기』', rows[13]['options'][0])
        self.assertIn('『일본서기』', rows[13]['options'][1])
        self.assertIn('『궁궐지』', rows[17]['prompt'])

    def test_2024_landscape_pruning(self):
        rows = read('mobile/content/nine-history/national-2024-landscape.json')['questions']
        self.assertEqual([q['number'] for q in rows if q['media']], [11])
        self.assertIn('가지의 아래에 A', rows[10]['media'][0]['alt'])
        self.assertIn('㉡', rows[10]['options'][3])
        self.assertIn('소은병', rows[19]['prompt'])

    def test_2024_counseling_rows(self):
        rows = read('mobile/content/nine-history/national-2024-counseling.json')['questions']
        question = rows[5]
        self.assertIn('상담전략', question['prompt'])
        self.assertNotIn('CASVE', question['prompt'])
        self.assertEqual([o.split()[0] for o in question['options']],
                         ['진로의사결정이론', '사회인지진로이론', '직업적응진로이론', '사회학습진로이론'])
        self.assertIn('진로검사를 시행한다.', question['options'][3])

    def test_2024_statistics_tables(self):
        rows = read('mobile/content/nine-history/national-2024-statisticsintro.json')['questions']
        tokens = [t for q in rows for section in [q['content']['prompt'], *q['content']['options']]
                  for line in section for t in line]
        self.assertEqual(sum(('sourceScript' in t) + len(t.get('sourceScripts', [])) for t in tokens), 165)
        tables = [t['rows'] for t in tokens if t['type'] == 'table']
        self.assertEqual([len(table[0]) for table in tables], [5, 4, 7, 5, 5, 6])
        self.assertEqual(tables[1][1], ['남학생', '(가)', '', '100'])
        self.assertEqual(tables[5][1], ['회귀', '420', '', '(가)', '(다)', '< 0.001'])
        self.assertEqual(tables[5][2][3], '(나)')
        self.assertIn('A∩B^(c)∩C', rows[1]['prompt'])
        self.assertIn('μ̂_(1)', rows[6]['prompt'])
        self.assertIn('e_(i)^(2)', rows[17]['prompt'])

    def test_2024_criminal_cases(self):
        rows = read('mobile/content/nine-history/national-2024-criminal.json')['questions']
        self.assertIn('제271조제3항', rows[13]['options'][1])
        self.assertIn('ㄹ.', rows[17]['prompt'])
        self.assertIn('굴삭기', rows[19]['prompt'])
        self.assertEqual(rows[19]['options'][3].split(), ['ㄴ,', 'ㄷ,', 'ㄹ'])

    def test_2024_common_criminal_questions(self):
        general = read('mobile/content/nine-history/national-2024-criminalgeneral.json')['questions']
        criminal = read('mobile/content/nine-history/national-2024-criminal.json')['questions']
        for a, b in zip(general[:13], criminal[:13]):
            self.assertNotEqual(a['id'], b['id'])
            self.assertNotEqual(a['sourceSha256'], b['sourceSha256'])
            for k in ('content', 'answer', 'choiceNotes', 'explanation'):
                self.assertEqual(a[k], b[k])
        self.assertNotEqual(general[13]['prompt'], criminal[13]['prompt'])
        self.assertIn('전동킥보드', general[19]['prompt'])

    def test_2024_procedure_charges(self):
        rows = read('mobile/content/nine-history/national-2024-procedure.json')['questions']
        self.assertIn('증거보전청구', rows[0]['options'][0])
        self.assertIn('검찰청법', rows[13]['prompt'])
        self.assertIn('면소판결', rows[19]['prompt'])

    def test_2024_common_procedure_questions(self):
        general = read('mobile/content/nine-history/national-2024-procedureintro.json')['questions']
        procedure = read('mobile/content/nine-history/national-2024-procedure.json')['questions']
        for a, b in zip(general[:13], procedure[:13]):
            self.assertNotEqual(a['id'], b['id'])
            self.assertNotEqual(a['sourceSha256'], b['sourceSha256'])
            for k in ('content', 'answer', 'choiceNotes', 'explanation'):
                self.assertEqual(a[k], b[k])
        self.assertNotEqual(general[13]['prompt'], procedure[13]['prompt'])
        self.assertIn('공소기각', general[19]['prompt'])

    def test_2024_criminology_terms(self):
        rows = read('mobile/content/nine-history/national-2024-criminology.json')['questions']
        self.assertIn('암수범죄', rows[0]['prompt'])
        self.assertIn('48시간', rows[5]['options'][2])
        self.assertIn('스토킹범죄', rows[19]['prompt'])

    def test_2024_chemicalengineering_gradients(self):
        rows = read('mobile/content/nine-history/national-2024-chemicalengineering.json')['questions']
        self.assertEqual([q['number'] for q in rows if q['media']],
                         [9, 10, 13, 20])
        self.assertIn('y_(A)^(*)', rows[8]['options'][3])
        self.assertIn('(12μv̄L)/(H^(2))', rows[9]['options'][3])
        self.assertIn('∇w_(A)', rows[13]['options'][3])
        self.assertIn('ΔH', rows[15]['prompt'])
        self.assertIn('βT', rows[18]['prompt'])

    def test_2024_criminal_paper_instructions(self):
        for subject in ('criminal', 'criminalgeneral', 'procedure', 'procedureintro'):
            path = f'mobile/content/nine-history/national-2024-{subject}.json'
            for q in read(path)['questions']:
                self.assertEqual(q['paperInstructions'], '지문의 내용에 대해 학설의 대립 등 다툼이 있는 경우 판례에 의함')

    def test_2024_accounting_principles_columns(self):
        rows = read('mobile/content/nine-history/national-2024-accountingprinciples.json')['questions']
        self.assertTrue(all('한국채택국제회계기준' in q['paperInstructions'] for q in rows))
        data = rows[12]['content']['prompt'][1][0]['rows']
        self.assertEqual(data[3], ['○ 기초 매입채무', '￦50'])
        self.assertEqual(data[-1], ['○ 당기 매입액 중 외상매입 비율', '60%'])
        self.assertEqual(len(rows[15]['content']['prompt']), 5)
        self.assertEqual(len(rows[18]['content']['prompt']), 5)
        self.assertEqual(rows[19]['content']['prompt'][1][0]['rows'][-1], ['○ 기중 발생한 재평가잉여금', '￦50'])

    def test_2024_accounting_cost_and_revenue_columns(self):
        rows = read('mobile/content/nine-history/national-2024-accounting.json')['questions']
        basic = read('mobile/content/nine-history/national-2024-accountingprinciples.json')['questions']
        for a, b in zip(rows[:13], basic[:13]):
            self.assertNotEqual(a['id'], b['id'])
            # In item 9 the same sentence is split into two plain text runs in one HWP.
            if a['number'] != 9:
                self.assertEqual(a['content'], b['content'])
            for k in ('prompt', 'options', 'answer', 'choiceNotes', 'explanation', 'paperInstructions'):
                self.assertEqual(a[k], b[k])
        self.assertEqual(rows[14]['content']['prompt'][1][0]['rows'][-1], ['판매량', '80개', '20개'])
        costs, income = [line[0]['rows'] for line in rows[17]['content']['prompt'][2:]]
        self.assertEqual([r[3] for r in costs[1:]], ['30,000', '1,000', '500', '300', '200', '40,000'])
        self.assertEqual([r[-1] for r in income[1:]], ['프로그램수익', '비배분수익', '비교환수익'])

    def test_2024_local_construction(self):
        rows = read('mobile/content/nine-history/local-2024-construction.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [3, 2, 4, 2, 1, 4, 1, 2, 4, 3, 2, 1, 2, 3, 4, 2, 1, 3, 4, 3])
        self.assertEqual([q['number'] for q in rows if q['media']], [7])
        self.assertIn('서까래', rows[6]['media'][0]['alt'])
        self.assertIn('루이스', rows[16]['options'][0])
        self.assertIn('페리', rows[16]['options'][3])
        self.assertIn('ㄹ.', rows[18]['prompt'])

    def test_2024_local_structure(self):
        rows = read('mobile/content/nine-history/local-2024-structure.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [1, 2, 4, 2, 1, 2, 1, 3, 4, 2, 2, 1, 3, 3, 1, 3, 4, 2, 4, 3])
        self.assertTrue(all('지반설계기준: KDS 11 00 00' in q['paperInstructions'] for q in rows))
        self.assertEqual([q['number'] for q in rows if q['media']], [6, 11, 13, 18])
        self.assertIn('ε_(cu)', rows[2]['prompt'])
        self.assertEqual(rows[10]['options'][1], '(ωℓ^(4))/(8EI)')
        self.assertIn('ℓ/10', rows[16]['options'][3])
        self.assertIn('활동(미끄러짐)', rows[18]['prompt'])

    def test_2024_local_industrialchemistry(self):
        rows = read('mobile/content/nine-history/local-2024-industrialchemistry.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [4, 2, 1, 2, 1, 2, 3, 2, 4, 1, 3, 3, 3, 2, 4, 1, 1, 2, 3, 4])
        self.assertEqual([m['optionIndex'] for m in rows[7]['media']], [None, 0, 1, 2, 3])
        self.assertEqual({q['examName'] for q in rows}, {'지방직 9급'})
        self.assertIn('2-메틸사이클로헥사논', rows[7]['options'][1])
        self.assertEqual(rows[12]['options'], ['1/3', '2/3', '3/2', '3'])
        self.assertIn('A－B 12개', rows[12]['media'][0]['alt'])

    def test_2024_local_publichealth(self):
        rows = read('mobile/content/nine-history/local-2024-publichealth.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [3, 3, 2, 2, 4, 1, 3, 1, 2, 1, 1, 2, 3, 3, 2, 4, 4, 2, 3, 4])
        self.assertIn('따라 □개 등급', rows[16]['prompt'])
        self.assertEqual(rows[16]['options'], ['5', '7', '10', '14'])
        self.assertIn('여자 100명', rows[17]['prompt'])
        self.assertIn('여자 10명', rows[17]['prompt'])

    def test_2024_local_design(self):
        rows = read('mobile/content/nine-history/local-2024-design.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [3, 4, 2, 1, 2, 1, 2, 3, 2, 1, 1, 3, 4, 1, 2, 3, 4, 1, 3, 4])
        self.assertEqual(rows[4]['options'][1], '(2T)/(bld)')
        self.assertEqual(rows[13]['options'][0], 'π+2sin^(-1)((D_(1)+D_(2))/(2C))')
        self.assertEqual(rows[16]['options'][3], 'root_3(400)')
        self.assertEqual(rows[19]['options'][3], '(T_(1))/(cosα)')
        self.assertEqual(len(rows[19]['media']), 1)

    def test_2024_local_machine(self):
        rows = read('mobile/content/nine-history/local-2024-machine.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [1, 2, 3, 1, 4, 4, 3, 1, 2, 2, 3, 1, 2, 2, 1, 1, 1, 2, 4, 4])
        self.assertIn('축방향 거리', rows[4]['prompt'])
        self.assertEqual(rows[5]['options'][3], '(tanλ)/(tan(λ+ρ))')
        self.assertEqual(rows[16]['options'][0], '(π×D×N)/(1000)')
        self.assertIn('카운터싱킹', rows[19]['options'][3])

    def test_2024_local_health(self):
        rows = read('mobile/content/nine-history/local-2024-health.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [2, 1, 2, 4, 2, 3, 3, 4, 4, 4, 1, 2, 2, 2, 3, 3, 4, 1, 1, 1])
        table = rows[1]['content']['prompt'][1][1]
        self.assertEqual(table['caption'], '사회보험방식과 국가보건서비스방식')
        self.assertEqual(table['rows'][1], ['(가)', '재원조달', '보험료', '조세'])
        self.assertIn('100분의 □이다', rows[14]['prompt'])
        self.assertEqual(rows[14]['options'], ['5', '10', '15', '20'])

    def test_2024_local_food(self):
        rows = read('mobile/content/nine-history/local-2024-food.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [4, 2, 2, 1, 2, 3, 2, 1, 3, 2, 4, 4, 1, 1, 4, 1, 3, 2, 1, 4])
        self.assertIn('수전기', rows[6]['prompt'])
        self.assertEqual(rows[6]['options'][1].split(), ['10', '40', '80'])
        self.assertIn('IR8//Yukara', rows[10]['prompt'])
        self.assertIn('ㅁ.', rows[11]['prompt'])
        self.assertIn('청예사료', rows[19]['prompt'])

    def test_2024_local_safety(self):
        rows = read('mobile/content/nine-history/local-2024-safety.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [2, 1, 2, 4, 3, 1, 2, 4, 2, 4, 4, 2, 3, 2, 3, 4, 4, 3, 1, 3])
        self.assertIn('600회', rows[5]['prompt'])
        self.assertIn('화학물질평가위원회', rows[10]['prompt'])
        self.assertIn('1년 이내에 B명', rows[11]['prompt'])
        self.assertIn('양곡관리법', rows[16]['prompt'])
        self.assertIn('중요행사', rows[19]['prompt'])

    def test_2024_local_management(self):
        rows = read('mobile/content/nine-history/local-2024-management.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [1, 2, 4, 4, 2, 2, 3, 1, 1, 1, 2, 3, 4, 3, 2, 4, 1, 3, 4, 2])
        self.assertIn('⋯', rows[1]['options'][3])
        self.assertNotIn('CDOTS', rows[1]['text'])
        self.assertIn('2Gₐ / U', rows[2]['prompt'])
        self.assertEqual(rows[16]['options'][0], 'X=A-B(1+5p)')
        self.assertEqual(rows[15]['options'][rows[15]['answer']], f'{5 * (500 - 400) * 102 // (7 - 2):,}')

    def test_2024_local_libraryorganization(self):
        rows = read('mobile/content/nine-history/local-2024-libraryorganization.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [1, 2, 2, 3, 4, 4, 2, 3, 3, 1, 2, 4, 1, 4, 2, 3, 2, 4, 3, 1])
        self.assertTrue(all(ord(c) < 0xf0000 for q in rows for c in q['text']))
        self.assertIn('388.15', rows[5]['prompt'])
        self.assertIn('『영국문학전집』\n820', rows[7]['options'][2])
        self.assertEqual(rows[9]['options'][0], '김16김')
        tables = [t for q in rows for line in q['content']['prompt'] for t in line if t['type'] == 'table']
        self.assertEqual([t['caption'] for t in tables], ['저자기호표', '본표제 전사', '저자와 저작', '서지 레코드'])
        self.assertIn('The world in [d]anger', rows[14]['prompt'])
        self.assertIn('▾aMacbeth', rows[16]['prompt'])

    def test_2024_local_disaster(self):
        rows = read('mobile/content/nine-history/local-2024-disaster.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [4, 1, 3, 1, 2, 4, 2, 2, 4, 1, 4, 3, 4, 1, 3, 3, 4, 4, 2, 3])
        self.assertIn('중앙방사능방재대책본부', rows[1]['options'][3])
        self.assertIn('우수유출저감시설', rows[6]['prompt'])
        self.assertIn('관측기관협의회', rows[14]['options'][2])
        self.assertIn('사업연속성확보계획', rows[17]['prompt'])
        self.assertEqual(rows[19]['options'][2].split(), ['5년', '1년', '5년'])

    def test_2024_local_crop(self):
        rows = read('mobile/content/nine-history/local-2024-crop.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [2, 1, 4, 4, 2, 3, 3, 4, 2, 1, 1, 3, 2, 1, 4, 2, 4, 3, 4, 1])
        self.assertIn('S₁S₂, S₁S₃', rows[2]['prompt'])
        self.assertEqual(int(rows[3]['options'][3]), round(50 / .46))
        self.assertEqual(rows[13]['prompt'].count('¼'), 8)
        self.assertIn('¼WwGg  ¼Wwgg  ¼wwGg  ¼wwgg', rows[13]['prompt'])
        self.assertIn('B₁₂', rows[17]['prompt'])

    def test_2024_local_machines(self):
        rows = read('mobile/content/nine-history/local-2024-machines.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [4, 2, 1, 3, 3, 4, 3, 1, 4, 2, 1, 1, 3, 2, 1, 2, 1, 2, 4, 3])
        self.assertEqual([q['number'] for q in rows if q['media']], [13, 19, 20])
        self.assertEqual(rows[3]['options'][2], str(int(10000 / 1000 * abs(6 + 8j) / 1000 * 100)))
        self.assertIn('150', rows[9]['options'][1])
        self.assertIn('d축', rows[18]['media'][0]['alt'])
        self.assertIn('S₃', rows[19]['media'][0]['alt'])

    def test_2024_local_electrical(self):
        rows = read('mobile/content/nine-history/local-2024-electrical.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [2, 1, 4, 3, 2, 2, 4, 3, 3, 4, 3, 3, 3, 1, 4, 1, 2, 3, 2, 1])
        self.assertEqual(sum(len(q['media']) for q in rows), 12)
        self.assertIn('25t−30°', rows[0]['prompt'])
        self.assertIn('t≥0', rows[2]['prompt'])
        self.assertEqual(rows[7]['options'][2], '20√(2)cos(120πt-36.9°)')
        self.assertIn('cos(θ−φ)', rows[8]['options'][2])
        self.assertEqual(rows[18]['options'][1], f'{3 * 7**2 * 10:,}')
        self.assertIn('3i₀', rows[19]['media'][0]['alt'])

    def test_2024_local_electronics(self):
        rows = read('mobile/content/nine-history/local-2024-electronics.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [2, 4, 2, 2, 4, 2, 2, 3, 1, 3, 3, 2, 1, 2, 1, 4, 1, 4, 3, 4])
        self.assertEqual(sum(len(q['media']) for q in rows), 25)
        for n in (12, 13, 18):
            media = [m for m in rows[n - 1]['media'] if m['target'] == 'option']
            self.assertEqual([m['optionIndex'] for m in media], list(range(4)))
            self.assertEqual(len({m['alt'] for m in media}), 4)
        self.assertIn('β/(β＋1)', rows[3]['prompt'])
        self.assertIn('BC / A 0 1', rows[4]['prompt'])
        self.assertIn('A̅B̅C', rows[12]['prompt'])
        self.assertEqual(round(1e6 / (.01 * 2000 * 60)), int(rows[19]['options'][3]))

    def test_2024_local_libraryreference(self):
        rows = read('mobile/content/nine-history/local-2024-libraryreference.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [2, 4, 4, 2, 1, 3, 1, 1, 4, 1, 4, 3, 4, 3, 2, 3, 2, 2, 4, 3])
        self.assertIn('KOLIS-NET', rows[2]['prompt'])
        self.assertIn('기계 가독', rows[6]['prompt'])
        self.assertEqual(rows[7]['options'][0], 'dCollection')
        self.assertIn('Velocity', rows[11]['prompt'])
        self.assertIn('OWL', rows[17]['prompt'])
        self.assertIn('PLoS', rows[19]['options'][2])

    def test_2024_local_forest(self):
        rows = read('mobile/content/nine-history/local-2024-forest.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [2, 2, 3, 1, 2, 1, 3, 4, 3, 2, 4, 4, 1, 3, 1, 4, 1, 3, 4, 2])
        self.assertIn('Pinus koraiensis', rows[0]['options'][1])
        self.assertIn('프랑스법', rows[4]['prompt'])
        self.assertEqual([q['number'] for q in rows if q['media']], [9])
        self.assertIn('하층', rows[8]['media'][0]['alt'])
        self.assertIn('1.5세대', rows[17]['options'][2])

    def test_2024_local_localtax(self):
        rows = read('mobile/content/nine-history/local-2024-localtax.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [1, 2, 4, 1, 2, 4, 2, 3, 3, 1, 2, 3, 4, 2, 4, 3, 4, 3, 4, 4])
        self.assertIn('3개월 이하', rows[1]['options'][1])
        self.assertIn('5백만원', rows[2]['prompt'])
        self.assertIn('지방소비세', rows[10]['prompt'])
        self.assertIn('3개월 이내', rows[12]['options'][3])
        self.assertIn('100분의 80', rows[15]['options'][2])
        self.assertIn('합유물', rows[16]['options'][3])

    def test_2024_local_cadastralcomputing(self):
        rows = read('mobile/content/nine-history/local-2024-cadastralcomputing.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [1, 4, 3, 3, 2, 2, 3, 2, 2, 4, 1, 2, 4, 2, 3, 3, 1, 1, 2, 4])
        self.assertEqual(rows[16]['options'][0].split(), ['10', '1/10,000'])
        self.assertIn('m²', rows[16]['prompt'])
        q = rows[17]
        a, b = [t['rows'] for line in q['content']['prompt'] for t in line if t['type'] == 'table']
        expected = [[str(int((x == 'B') != (y == '8'))) for x, y in zip(u, v)] for u, v in zip(a, b)]
        answers = [t['rows'] for option in q['content']['options'] for line in option for t in line if t['type'] == 'table']
        self.assertEqual([i for i, grid in enumerate(answers) if grid == expected], [q['answer']])

    def test_2024_local_cadastralsurvey(self):
        rows = read('mobile/content/nine-history/local-2024-cadastralsurvey.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [3, 4, 3, 1, 4, 1, 2, 3, 2, 4, 1, 3, 2, 3, 2, 1, 2, 4, 1, 4])
        self.assertIn('59.98', rows[6]['options'][1])
        self.assertIn('θ', rows[16]['prompt'])
        self.assertNotIn('theta', rows[16]['prompt'])
        self.assertEqual(rows[18]['options'][0].split(), ['1.0', 'mm이하', '0.4', 'mm'])
        self.assertIn('A̅B̅', rows[19]['prompt'])
        self.assertIn('기지점 B Y(E)', rows[19]['prompt'])
        self.assertEqual(rows[19]['options'][3], '315°')

    def test_2024_local_communications(self):
        rows = read('mobile/content/nine-history/local-2024-communications.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [1, 4, 1, 3, 2, 4, 2, 1, 3, 2, 4, 2, 4, 1, 3, 4, 3, 1, 2, 2])
        self.assertIn('a ≠ 0', rows[10]['options'][2])
        self.assertIn('X(f)*H(f)', rows[11]['options'][0])
        self.assertIn('{ (1/√2, 1/√2), (−1/√2, 1/√2), (−1/√2, −1/√2), (1/√2, −1/√2) }', rows[14]['prompt'])
        self.assertIn('Δf', rows[19]['prompt'])
        self.assertIn('f_(c)', rows[19]['prompt'])

    def test_2024_local_chemistry(self):
        rows = read('mobile/content/nine-history/local-2024-chemistry.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [3, 1, 2, 2, 4, 1, 3, 2, 4, 4, 3, 2, 2, 4, 3, 1, 3, 1, 1, 1])
        self.assertIn('11,577', rows[0]['prompt'])
        self.assertIn('P(H₂)', rows[4]['prompt'])
        self.assertIn('⇌(정 k₁, 역 k₋₁)', rows[12]['prompt'])
        self.assertIn({'type': 'text', 'text': '2', 'sup': True}, rows[12]['content']['options'][1][0])
        self.assertIn('1/2O2', rows[15]['prompt'])
        self.assertIn('비공유 전자쌍', rows[17]['media'][0]['alt'])
        self.assertIn('sp²', rows[17]['options'][3])

    def test_2024_local_chemicalengineering(self):
        rows = read('mobile/content/nine-history/local-2024-chemicalengineering.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [3, 1, 4, 2, 3, 2, 2, 2, 1, 4, 1, 2, 4, 3, 4, 4, 3, 4, 1, 3])
        self.assertIn('운동량 확산도 / 열 확산도', rows[18]['prompt'])
        self.assertIn('유체의 전도에 의한 열전달 / 유체의 대류에 의한 열전달', rows[18]['prompt'])
        self.assertIn('표면에서의 대류 열전달 / 물체 내부에서의 전도 열전달', rows[18]['prompt'])
        self.assertIn('세공입구', rows[19]['prompt'])

    def test_2024_local_engineering(self):
        rows = read('mobile/content/nine-history/local-2024-engineering.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [4, 3, 1, 3, 4, 2, 2, 1, 1, 1, 2, 2, 1, 3, 3, 4, 2, 4, 4, 2])
        self.assertIn('비점오염원', rows[0]['prompt'])
        self.assertIn('0.21', rows[13]['prompt'])
        self.assertIn('5.0', rows[16]['options'][1])
        self.assertIn('이하', rows[16]['options'][1])
        self.assertIn('Halon-1301', rows[17]['options'][3])

    def test_2024_local_accounting(self):
        rows = read('mobile/content/nine-history/local-2024-accounting.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [4, 1, 3, 4, 1, 1, 3, 4, 3, 2, 2, 1, 2, 3, 3, 3, 3, 2, 4, 1])
        self.assertTrue(all('한국채택국제회계기준' in row['paperInstructions'] for row in rows))
        self.assertIn('12,000,000', rows[4]['prompt'])
        self.assertIn('재평가손실', rows[4]['options'][0])
        self.assertIn('구분 직접재료 재공품 제품', rows[14]['prompt'])
        self.assertIn('매출총이익률 60%', rows[14]['prompt'])
        self.assertIn('54,000', rows[16]['prompt'])

    def test_2024_regional_korean(self):
        r = read('mobile/content/reviews/nine-regional9-2024-korean.json')
        rows = read('mobile/content/nine-history/regional9-2024-korean.json')['questions']
        self.assertEqual([row['answer'] + 1 for row in rows], [1, 2, 3, 3, 2, 3, 1, 2, 4, 4, 1, 1, 3, 4, 3, 2, 4, 4, 2, 4])
        self.assertEqual([v['number'] for v in r['regions'] if 'continuation' in v], [])
        self.assertTrue(all(row['booklet'] == '나' and row['original']['includesChoices']
                            and len(row['media']) == 1 for row in rows))
        self.assertIn('入場', rows[9]['options'][3])
        self.assertIn('공공기관', rows[14]['options'][2])

    def test_2024_regional_english(self):
        r = read('mobile/content/reviews/nine-regional9-2024-english.json')
        rows = read('mobile/content/nine-history/regional9-2024-english.json')['questions']
        self.assertEqual([row['answer'] + 1 for row in rows], [1, 1, 4, 2, 2, 1, 3, 2, 4, 4, 2, 4, 1, 3, 3, 4, 3, 2, 4, 2])
        self.assertEqual([v['number'] for v in r['regions'] if 'continuation' in v], [1, 2, 3, 4, 19, 20])
        self.assertTrue(all(row['booklet'] == '나' and row['original']['includesChoices']
                            and len(row['media']) == 1 for row in rows))
        self.assertIn('④', rows[11]['prompt'])
        self.assertIn('kept try hard', rows[8]['options'][3])
        self.assertTrue(all('a table for twelve' in q['prompt'] for q in rows[18:]))

    def test_2024_regional_history(self):
        r = read('mobile/content/reviews/nine-regional9-2024-history.json')
        rows = read('mobile/content/nine-history/regional9-2024-history.json')['questions']
        self.assertEqual([row['answer'] + 1 for row in rows], [3, 2, 1, 3, 4, 4, 1, 4, 1, 3, 4, 4, 4, 3, 2, 2, 3, 2, 1, 2])
        self.assertEqual([v['number'] for v in r['regions'] if 'continuation' in v], [])
        self.assertTrue(all(row['booklet'] == '나' and row['original']['includesChoices']
                            and len(row['media']) == 1 for row in rows))
        self.assertIn('경천사지', rows[10]['prompt'])
        self.assertIn('검모잠', rows[11]['prompt'])
        self.assertIn('㉢ → 광주', rows[16]['prompt'])

    def test_2023_local_construction(self):
        rows = read('mobile/content/nine-history/local-2023-construction.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [4, 1, 3, 2, 3, 4, 4, 3, 3, 4, 2, 2, 4, 1, 2, 2, 2, 4, 3, 1])
        self.assertIn('l′/2', rows[4]['media'][0]['alt'])
        self.assertIn("l'/2", rows[4]['options'][2])
        self.assertIn('기둥', rows[13]['media'][0]['alt'])
        self.assertIn('안허리곡', rows[13]['options'][0])

    def test_2023_local_structure(self):
        rows = read('mobile/content/nine-history/local-2023-structure.json')['questions']
        self.assertEqual([q['answer'] + 1 for q in rows], [3, 1, 2, 2, 1, 1, 3, 3, 2, 4, 4, 4, 1, 1, 2, 3, 3, 4, 3, 3])
        self.assertTrue(all('지반설계기준: KDS 11 00 00' in q['paperInstructions'] for q in rows))
        self.assertEqual(len(rows[5]['media']), 5)
        self.assertTrue(all('휨모멘트도' in v for v in rows[5]['options']))
        self.assertIn('ω', rows[6]['prompt'])
        self.assertIn('δ', rows[6]['prompt'])
        self.assertIn('480 mm', rows[9]['media'][0]['alt'])

    def test_reviewed_layouts(self):
        for path in sorted((ROOT/'mobile/content/reviews').glob('nine-*.json')):
            review = read(path)
            if 'layout' not in review:
                continue
            with self.subTest(path.name):
                rows = read('mobile/content/nine-history/' + path.name[5:])['questions']
                pending = [p['number'] for p in review.get('pending', [])]
                self.assertEqual([q['number'] for q in rows], [n for n in range(1, 21) if n not in pending])
                self.assertEqual([q['answer'] + 1 for q in rows], [review['answers'][q['number']-1] for q in rows])
                layout = review['layout']
                figures = [n for _, _, n, _ in layout['figures'] if n not in [*pending, *layout.get('fragments', [])]]
                figures += [g['number'] for g in layout.get('drawings', {}).get('regions', [])]
                self.assertEqual(sorted(figures), [q['number'] for q in rows for _ in q['media']])
                for q in rows:
                    self.assertTrue(all(o.strip() for o in q['options']) and len(set(q['options'])) == 4)
                    # Leftover equation markup. The printed English word "form", also in "Platform", is not markup.
                    self.assertNotRegex(q['text'], r'[_^]\{|(?<![Ff]o)(?<!\bwo)(?<![Tt]e)rm |itrm|[\ue000-\uf8ff]')
                    self.assertTrue(q['choiceNotes'][q['answer']].strip())

    def test_layout_checks(self):
        layout = runpy.run_path(str(ROOT/'scripts/mobile_reviewed_layout.py'))
        def show(script):
            return ''.join({'sub': '_', 'sup': '^'}.get(next((k for k in ('sub', 'sup') if t.get(k)), ''), '')
                           + t['text'] for t in layout['inline'](script))
        self.assertEqual(show('rm TRIANGLE  it S`+` rm TRIANGLE  it S _{rm surr it} `>`0'), 'ΔS + ΔS_surr > 0')
        self.assertEqual(show('rmZn(its)`rarrow {} {} `rmZn ^{2+} (itaq)`+rm2e ^{-}'), 'Zn(s) → Zn^2+(aq) +2e^−')
        self.assertEqual(show('it R LEFT { (1+p) ^{n} -1 RIGHT }'), 'R{(1+p)^n−1}')
        token, = layout['stacked']('{R LEFT { (1+p) ^{nm} -1 RIGHT }} over {(1+p) ^{m} -1}', '')
        self.assertEqual(token['label'], '(R{(1+p)^(nm)-1})/((1+p)^(m)-1)')
        for script in ('LEFT { a', '{1} over {2}', 'sqrt {2}', 'V _{CH _{4}}', '{a', 'Rarrow', '{bar{AB}}'):
            with self.assertRaises(ValueError, msg=script):
                layout['inline'](script)
        for script in ('DELTAH', 'DELTAS'):
            with self.assertRaises(ValueError, msg=script):
                layout['inline'](script)
        for script in ('vec{ED}', '{bar{AB}} over {2}', 'cases{1#2}'):
            with self.assertRaises(ValueError, msg=script):
                layout['stacked'](script, '')
        paths, styles = {}, {'0': {}}
        text = lambda v: [dict(type='text', text=v, charStyle='0')]
        question = dict(number=1, promptBlocks=[text('1.\t표'), text('구분 값 가 10')],
                        options=[dict(number=i, blocks=[text(m + v)]) for i, (m, v) in enumerate(zip('①②③④', 'abcd'), 1)])
        table = dict(number=1, paragraph=1, parts=[dict(caption='표', rows=[['구분', '값'], ['가', '10']])])
        plain = lambda lines: '\n'.join(''.join(t.get('text', '') for t in line) for line in lines)
        prompt, _ = layout['Layout']({'layout': dict(tables=[table])}, styles, paths).question(question, plain)
        self.assertEqual(prompt[1][0]['rows'][1], ['가', '10'])
        table['parts'][0]['rows'][1][1] = '11'
        with self.assertRaises(ValueError):
            layout['Layout']({'layout': dict(tables=[table])}, styles, paths).question(question, plain)
        with self.assertRaises(ValueError):
            layout['Layout']({'layout': dict(equations={'x': 'y'})}, styles, paths).finish()
        # Choices printed inside one table keep every character and need all four rows.
        question = dict(number=1, promptBlocks=[text('1.\t표'), text('Q ① 0 1 ② 1 0 ③ 0 0 ④ 1 1')], options=[])
        choices = dict(number=1, paragraph=1, heading=['Q'], options=['0  1', '1  0', '0  0', '1  1'])
        build = lambda q, item: layout['Layout']({'layout': dict(choices=[item])}, styles, paths).question(q, plain)
        prompt, options = build(question, choices)
        self.assertEqual((plain(prompt[1:]), [plain(o) for o in options]), ('Q', choices['options']))
        for bad in (dict(choices, options=['0  1', '1  0', '0  0', '1  0']), dict(choices, options=choices['options'][:3]),
                    dict(choices, paragraph=0)):
            with self.assertRaises(ValueError):
                build(question, bad)
        with self.assertRaises(ValueError):
            layout['Layout']({'layout': {}}, styles, paths).question(question, plain)

    def test_2023_regional_korean(self):
        r = read('mobile/content/reviews/nine-regional9-2023-korean.json')
        rows = read('mobile/content/nine-history/regional9-2023-korean.json')['questions']
        self.assertEqual([row['answer'] + 1 for row in rows], [2, 4, 2, 1, 4, 1, 3, 1, 1, 3, 2, 4, 2, 2, 3, 4, 1, 3, 4, 4])
        self.assertEqual([v['number'] for v in r['regions'] if 'continuation' in v], [])
        self.assertTrue(all(row['booklet'] == '가' and row['original']['includesChoices']
                            and len(row['media']) == 1 for row in rows))
        self.assertIn('곱다¹', rows[12]['options'][0])
        self.assertIn('亡羊之歎', rows[15]['options'][3])
        first = runpy.run_path(str(ROOT / 'scripts/prepare-mobile-first.py'))
        with self.assertRaises(ValueError):
            first['verify_parallel_text'](ROOT / r['archiveFile'], ROOT / r['sourceFile'], '한국사', suffix=' 한국사-가.hwp')

    def test_2023_regional_english(self):
        r = read('mobile/content/reviews/nine-regional9-2023-english.json')
        rows = read('mobile/content/nine-history/regional9-2023-english.json')['questions']
        self.assertEqual([row['answer'] + 1 for row in rows], [4, 1, 4, 4, 4, 2, 2, 3, 1, 3, 2, 3, 3, 2, 3, 4, 4, 1, 2, 2])
        self.assertEqual([v['number'] for v in r['regions'] if 'continuation' in v], [1, 2, 3, 4, 10, 11, 15, 16])
        self.assertTrue(all(row['booklet'] == '가' and row['original']['includesChoices']
                            and len(row['media']) == 1 for row in rows))
        self.assertEqual([v['number'] for v in r['regions'] if 'continuationPage' in v], [11])
        self.assertIn('④', rows[11]['prompt'])
        self.assertIn('The tension is gone.', rows[19]['prompt'])

    def test_2023_regional_history(self):
        r = read('mobile/content/reviews/nine-regional9-2023-history.json')
        rows = read('mobile/content/nine-history/regional9-2023-history.json')['questions']
        self.assertEqual([row['answer'] + 1 for row in rows], [3, 1, 2, 3, 3, 3, 4, 4, 3, 3, 4, 2, 4, 1, 2, 4, 4, 2, 4, 1])
        self.assertEqual([v['number'] for v in r['regions'] if 'continuation' in v], [])
        self.assertTrue(all(row['booklet'] == '가' and row['original']['includesChoices']
                            and len(row['media']) == 1 for row in rows))
        self.assertIn('『속대전』', rows[4]['options'][1])
        self.assertTrue(all('\uf000' not in row['text'] for row in rows))

    def test_2023_national_terms(self):
        r = read('mobile/content/reviews/nine-national-2023-construction.json')
        terms = read('mobile/content/reviews/terms-national-2023.json')
        source, = [s for s in read('data/expansion/sources.json')['entries'] if s['path'] == r['sourceFile']]
        path = builder['notice_terms'](terms, r, source)
        self.assertEqual(path, f"data/originals/browser/{source['archiveSha256']}.zip")
        for k, v in [('stdrDe', '04/02/2022'), ('useScopeCode', 'COEX01'), ('dataCpyrhtensureAt', 'Y'),
                     ('dataUrl', 'https://www.gosi.kr/cop/bbs/selectBoardList.do?bbsId=OTHER')]:
            with self.subTest(k), self.assertRaises(ValueError):
                builder['notice_terms']({**terms, 'record': {**terms['record'], k: v}}, r, source)
        with self.assertRaises(ValueError):
            builder['notice_terms'](terms, r, {**source, 'archiveSha256': 'a'*64})

    def test_ministry_originals_terms(self):
        terms = read('mobile/content/reviews/terms-ministry-originals.json')
        r = dict(examType='national', year=2022, catalogUrl=terms['catalogUrl'], termsNote=terms['termsNote'],
                 sourceSha256=terms['files']['national-2022'][0]['sha256'])
        builder['ministry_terms'](terms, r)
        for bad in (dict(r, sourceSha256='a'*64), dict(r, year=2021), dict(r, examType='local'),
                    dict(r, termsNote=''), dict(r, catalogUrl='https://www.data.go.kr/data/1/fileData.do')):
            with self.subTest(bad), self.assertRaises(ValueError):
                builder['ministry_terms'](terms, bad)
        for k, v in [('useScopeCode', 'COEX01'), ('dataCpyrhtensureAt', 'Y'), ('insttNm', '다른 기관')]:
            with self.subTest(k), self.assertRaises(ValueError):
                builder['ministry_terms']({**terms, 'record': {**terms['record'], k: v}}, r)
        # Every regular paper kept from the 2020-2022 notices is in the bundle.
        for s in read('data/expansion/sources.json')['entries']:
            files = terms['files'].get(f"{s['examType']}-{s['year']}")
            if files and s['examType'] == 'national' and s['path'].endswith('.hwp'):
                self.assertIn(s['sha256'], [f['sha256'] for f in files])

    def test_tall_bracket_marks(self):
        text = '\U000f000c 가 \U000f000d\U000f0018 나 \U000f0019 × 100'
        layout = scope_layout.Layout(dict(layout={}), {'0': {}}, {})
        got = layout.paragraphs([[dict(type='text', text=text, charStyle='0')]], '')
        self.assertEqual(''.join(t['text'] for t in got[0]).split(), ['(', '가', ')', '나', '×', '100'])

    def test_choices_left_in_prompt(self):
        split = scope_layout.split_embedded
        text = lambda *v: [dict(type='text', text=t) for t in v]
        q = dict(number=14, promptBlocks=[text('물음'), text('① ', '가', '② ', '나')],
                 options=[dict(number=n, blocks=[text(m)]) for n, m in ((3, '③ 다'), (4, '④ 라'))])
        done = split(q)
        self.assertEqual([[t['text'] for t in b] for b in done['promptBlocks']], [['물음'], []])
        self.assertEqual([o['number'] for o in done['options']], [1, 2, 3, 4])
        self.assertEqual([t['text'] for t in done['options'][1]['blocks'][0]], ['② ', '나'])
        with self.assertRaises(ValueError):
            split(dict(q, promptBlocks=[text('물음'), text('① ', '가')]))

    def test_printed_question_label(self):
        layout = scope_layout.Layout(dict(layout={}), {'0': {}}, {})
        def line(text):
            return [dict(type='text', text=text, charStyle='0')]
        def question(first):
            return dict(number=1, promptBlocks=[line(first)],
                        options=[dict(number=i, blocks=[line(m + ' 보기')]) for i, m in enumerate('①②③④', 1)])
        for first in ('1.\t물음', '문  1.\t물음', ' 문 1. 물음'):
            prompt, options = layout.question(question(first), lambda v: '')
            self.assertEqual((prompt[0][0]['text'], len(options)), ('물음', 4))
        for first in ('문 2. 물음', '문항 1. 물음', '물음'):
            with self.subTest(first), self.assertRaises(ValueError):
                layout.question(question(first), lambda v: '')

    def test_numbered_paragraph_inside_question(self):
        parts = [dict(number=5, promptBlocks=['물음'], options=[]), dict(number=3, promptBlocks=['3. 정의'], options=['가']),
                 dict(number=6, promptBlocks=['다음'], options=['나'])]
        joined = scope_layout.join_numbered(parts, [dict(number=5, heading=3)])
        self.assertEqual([q['number'] for q in joined], [5, 6])
        self.assertEqual((joined[0]['promptBlocks'], joined[0]['options']), (['물음', '3. 정의'], ['가']))
        self.assertEqual(parts[0]['promptBlocks'], ['물음'])
        for bad in (dict(number=5, heading=4), dict(number=6, heading=3)):
            with self.subTest(bad), self.assertRaises((ValueError, IndexError)):
                scope_layout.join_numbered(parts, [bad])

    def test_explanations_are_plain_text(self):
        # The app prints explanations as they are, so index marks must be real characters.
        for path in sorted((ROOT/'mobile/content/nine-history').glob('*.json')):
            for q in read(path)['questions']:
                for text in [q['explanation'], *q['choiceNotes']]:
                    self.assertNotRegex(text, r'[_^]\{|__\{', f"{path.name} {q['number']}")

    def test_accepted_answers(self):
        # A final key with two right choices must be kept whole, never cut to one.
        review = read('mobile/content/reviews/nine-national-2025-machine.json')
        scope = builder['build'].__globals__
        rows = scope['key_rows']
        first = review['answers'][8]
        other = first % 4 + 1
        both = (first, other)

        def patched(exam, year):
            for name, book, page, values in rows(exam, year):
                if (name, book, page) == (review['subjectName'], review['booklet'], review['answerPage']):
                    values = [both if i == 8 else v for i, v in enumerate(values)]
                yield name, book, page, values
        scope['key_rows'] = patched
        try:
            built, _ = builder['build'](dict(review, accepted={'9': list(both)}))
            for bad in ({}, {'9': [first]}, {'9': [other, first]}, {'8': list(both)}):
                with self.subTest(bad), self.assertRaises(ValueError):
                    builder['build'](dict(review, accepted=bad))
        finally:
            scope['key_rows'] = rows
        self.assertEqual(built[8]['acceptedAnswers'], [first-1, other-1])
        self.assertEqual([q['number'] for q in built if 'acceptedAnswers' in q], [9])

    def test_printed_structures(self):
        # The HWP keeps only bare rings of these structures, so the printed page supplies the figures.
        review = read('mobile/content/reviews/nine-national-2021-industrialchemistry.json')
        rows, images = builder['build'](review)
        self.assertEqual({q['number']: len(q['media']) for q in rows if q['media']}, {14: 1, 15: 5, 17: 1})
        self.assertEqual(len({m['path'] for m in rows[14]['media']}), 5)
        self.assertTrue(all(i['sourceFile'].endswith('.pdf') for i in images))
        self.assertEqual(rows[14]['options'], [m['alt'] for m in rows[14]['media'][1:]])
        self.assertIn(rows[13]['media'][0]['alt'], rows[13]['prompt'])
        layout = review['layout']
        first, *rest = layout['drawings']['regions']
        for bad in (dict(fragments=[14, 15]), dict(fragments=[14, 15, 16, 17]), dict(drawings={}),
                    dict(drawings=dict(layout['drawings'], pdfSha256='a'*64)),
                    dict(drawings=dict(layout['drawings'], regions=rest)),
                    dict(drawings=dict(layout['drawings'], regions=[first, first, *rest])),
                    dict(drawings=dict(layout['drawings'], regions=[dict(first, alt=' '), *rest]))):
            # An unlisted fragment was never saved as a reviewed picture, so its file is missing.
            with self.subTest(list(bad)), self.assertRaises((ValueError, FileNotFoundError)):
                builder['build'](dict(review, layout=dict(layout, **bad)))
        with self.assertRaises(AssertionError):
            builder['build'](dict(review, layout=dict(layout, drawings=dict(
                layout['drawings'], regions=[dict(first, pixelSha256='a'*64), *rest]))))

    def test_repeated_picture(self):
        # The voting-mark figure of question 11 is one source file printed twice.
        review = read('mobile/content/reviews/nine-national-2023-election.json')
        built, _ = builder['build'](review)
        media = [m['path'] for m in built[10]['media']]
        self.assertEqual((len(media), len(set(media))), (2, 1))
        first = review['layout']['figures'][0]
        for bad in ([first], [first]*3, [first, [*first[:2], 12, 'prompt']], [first, [first[0], 'a'*64, 11, 'prompt']]):
            with self.subTest(bad), self.assertRaises(ValueError):
                builder['build'](dict(review, layout=dict(review['layout'], figures=bad)))

    def test_2022_regional_korean(self):
        r = read('mobile/content/reviews/nine-regional9-2022-korean.json')
        rows = read('mobile/content/nine-history/regional9-2022-korean.json')['questions']
        self.assertEqual([row['answer'] + 1 for row in rows], [2, 3, 4, 1, 2, 1, 1, 3, 3, 2, 4, 1, 2, 3, 1, 4, 4, 2, 4, 4])
        self.assertEqual([v['number'] for v in r['regions'] if 'continuation' in v], [])
        self.assertTrue(all(row['booklet'] == '나' and row['original']['includesChoices']
                            and len(row['media']) == 1 for row in rows))
        self.assertIn('『서포만필』', rows[6]['prompt'])
        self.assertIn('(가)이다', rows[14]['prompt'])
        for edited in (dict(r, hwpSha256='a'*64), dict(r, termsNote='')):
            with self.assertRaises(ValueError):
                builder['build'](edited)

    def test_2022_regional_english(self):
        r = read('mobile/content/reviews/nine-regional9-2022-english.json')
        rows = read('mobile/content/nine-history/regional9-2022-english.json')['questions']
        self.assertEqual([row['answer'] + 1 for row in rows], [3, 2, 1, 3, 4, 2, 4, 2, 4, 1, 1, 1, 4, 3, 3, 2, 1, 1, 3, 3])
        self.assertEqual([v['number'] for v in r['regions'] if 'continuation' in v], [1, 2, 3, 4, 5, 6, 7, 19, 20])
        self.assertTrue(all(row['booklet'] == '나' and row['original']['includesChoices']
                            and len(row['media']) == 1 for row in rows))
        self.assertEqual(rows[14]['options'], list('①②③④'))
        self.assertIn('A: ____ B: Thank you!', rows[4]['prompt'])

    def test_2022_regional_history(self):
        r = read('mobile/content/reviews/nine-regional9-2022-history.json')
        rows = read('mobile/content/nine-history/regional9-2022-history.json')['questions']
        self.assertEqual([row['answer'] + 1 for row in rows], [3, 4, 3, 2, 1, 4, 3, 3, 1, 4, 3, 4, 1, 1, 2, 4, 4, 2, 2, 3])
        self.assertEqual([v['number'] for v in r['regions'] if 'continuation' in v], [])
        self.assertTrue(all(row['booklet'] == '나' and row['original']['includesChoices']
                            and len(row['media']) == 1 for row in rows))
        self.assertIn('『기기도설』', rows[5]['options'][2])
        self.assertIn('(가)의 장군 살리타', rows[13]['prompt'])

    def test_2020_2021_regional_papers(self):
        keys = {
            (2021, 'korean'): '31224344334432112433', (2021, 'history'): '31343224143112344322',
            (2021, 'english'): '31322331424112144314', (2020, 'korean'): '12234132142231313432',
            (2020, 'history'): '41224241341243312433', (2020, 'english'): '32244321121342344241',
        }
        shared = {(2021, 'english'): [3, 4], (2020, 'english'): [2, 3, 11, 12]}
        papers = {}
        for (year, subject), key in keys.items():
            r = read(f'mobile/content/reviews/nine-regional9-{year}-{subject}.json')
            rows = papers[year, subject] = read(
                f'mobile/content/nine-history/regional9-{year}-{subject}.json')['questions']
            self.assertEqual(''.join(str(row['answer'] + 1) for row in rows), key)
            self.assertEqual([v['number'] for v in r['regions'] if 'continuation' in v],
                             shared.get((year, subject), []))
            self.assertTrue(all(row['booklet'] == {2021: '가', 2020: '나'}[year]
                                and row['original']['includesChoices'] and len(row['media']) == 1
                                for row in rows))
            for edited in (dict(r, hwpSha256='a'*64), dict(r, termsNote=''), dict(r, answers=[1]*20)):
                with self.assertRaises(ValueError):
                    builder['build'](edited)
        self.assertEqual([row['number'] for row in papers[2021, 'english'] if row['options'] == list('①②③④')], [18, 19])
        self.assertEqual([row['number'] for row in papers[2020, 'english'] if row['options'] == list('①②③④')], [4, 14, 20])
        self.assertIn('『동아일보』 등', papers[2021, 'history'][16]['options'][3])
        self.assertIn('황토현', papers[2021, 'history'][14]['prompt'])
        self.assertIn('귀주에서', papers[2020, 'history'][4]['prompt'])
        self.assertIn('즌\u1103\u11a1', papers[2020, 'korean'][17]['prompt'])

    def test_bad_review(self):
        review = read('mobile/content/reviews/nine-national-2025-machine.json')
        for k, v in [('booklet', '가'), ('answers', [1]*20), ('sourceSha256', 'a'*64),
                     ('termsNote', ''), ('subjectId', 'design')]:
            with self.assertRaises(ValueError):
                builder['build'](dict(review, **{k: v}))
        review['solutions'][0]['choiceNotes'].pop()
        with self.assertRaises(ValueError):
            builder['build'](review)
