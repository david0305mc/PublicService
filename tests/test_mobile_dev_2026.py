import copy
import importlib.util
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'scripts'))
spec = importlib.util.spec_from_file_location('dev26', ROOT/'scripts/prepare-mobile-dev-2026.py')
dev = importlib.util.module_from_spec(spec)
spec.loader.exec_module(dev)


class DevPapers(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.papers = [dev.build(p) for p in dev.REVIEWS]

    def test_sources_and_final_rows(self):
        stored = {q['id']: q for q in dev.read('mobile/content/questions.json')['questions']}
        assets = {a['path']: a for a in dev.read('mobile/content/assets.json')['images']}
        for (qs, images), count in zip(self.papers, [0, 1, 20, 20]):
            self.assertEqual([q['number'] for q in qs], dev.NUMBERS)
            self.assertEqual(len(images), count)
            for a in images:
                self.assertEqual(assets[a['path']], a)
                self.assertTrue(a['lossless'])
            for q in qs:
                self.assertEqual(stored[q['id']], q)
                self.assertEqual(len(q['choiceNotes']), 4)
                self.assertEqual(len(q['options']), 4)
                self.assertTrue(all(q['options']))
                self.assertFalse(q['verification']['expertReviewed'])

    def test_refuse_wrong_key_booklet_or_unreviewed_choice(self):
        for p in dev.REVIEWS:
            review = dev.read(p)
            for key in ('answers', 'booklet', 'solutions'):
                bad = copy.deepcopy(review)
                if key == 'answers':
                    bad[key][0] = bad[key][0] % 4 + 1
                elif key == 'booklet':
                    bad[key] = 'B'
                else:
                    bad[key][0]['choiceNotes'].pop()
                with self.subTest(p=p, key=key), self.assertRaises(ValueError):
                    dev.validate(bad)

    def test_native_objects(self):
        computer = self.papers[0][0]
        security = self.papers[1][0]
        self.assertIn('    while low < high:\n        while p >', computer[17]['prompt'])
        self.assertIn('7  3  2  19  13  5  11  17', computer[17]['prompt'])
        table = computer[12]['content']['prompt'][1][-1]['rows']
        self.assertEqual(table[0], list('ABCD'))
        self.assertEqual(table[2:4], [list('2856'), list('2656')])
        self.assertTrue(any(t.get('sub') and t['text']=='26'
                            for t in security[14]['content']['prompt'][0]))
        self.assertEqual(len(security[13]['media']), 1)
        self.assertEqual(security[16]['prompt'].count('(가)'), 3)

    def test_independent_calculations(self):
        computer = self.papers[0][0]
        frames = []
        misses = []
        for i, page in enumerate([8,1,2,3,1,4,5,3,4,1,4,3], 1):
            if page not in frames:
                frames = (frames + [page])[-3:]
                misses.append(i)
        self.assertEqual(misses, [1,2,3,4,6,7,10,12])
        self.assertEqual(computer[13]['options'][computer[13]['answer']], f'{len(misses)}회')
        self.assertEqual(computer[3]['options'][computer[3]['answer']], format((-25+4)%256, '08b'))
        time = total = 0
        for arrival, duration in [(0,3),(2,8),(5,4),(8,3)]:
            time = max(time, arrival)+duration
            total += time-arrival
        local = self.papers[2][0][15]
        self.assertEqual(int(local['options'][local['answer']]), total/4)

    def test_history(self):
        for year, counts in {2025: [1, 0, 5, 1], 2024: [20, 20, 5, 0], 2023: [20]*4}.items():
            papers = [dev.build(path.replace('2026', str(year))) for path in dev.REVIEWS]
            self.assertEqual([len(images) for _, images in papers], counts)
            for rows, images in papers:
                self.assertEqual([q['number'] for q in rows], dev.NUMBERS)
                for q in rows:
                    self.assertEqual(len(q['options']), 4)
                    self.assertTrue(all(q['options']))
                self.assertTrue(all(a['lossless'] for a in images))
            if year == 2025:
                national, security, local, _ = [rows for rows, _ in papers]
                self.assertEqual(national[5]['answer'], 2)
                self.assertIn('Cᵢ₋₁', security[19]['prompt'])
                self.assertEqual(len(local[19]['media']), 4)
                self.assertEqual(local[15]['answer'], 1)
            if year == 2024:
                local = papers[2][0]
                self.assertTrue(local[8]['original']['includesChoices'])
                self.assertEqual([m['alt'][0] for m in local[8]['media']], list('초①②③④'))
                self.assertEqual(local[17]['options'], ['Θ(n)', 'Θ(n²)', 'Θ(log n)', 'Θ(n log n)'])
            if year == 2023:
                self.assertEqual(papers[0][0][16]['acceptedAnswers'], [0, 1])
                bad = dev.read(dev.REVIEWS[0].replace('2026', '2023'))
                del bad['solutions'][16]['acceptedAnswers']
                with self.assertRaises(ValueError):
                    dev.validate(bad)

    def test_nursing_crops_contain_exact_question(self):
        self.check_pdf_crops(dev.NURSING[0])

    def test_localtax(self):
        published = [n for n in dev.NUMBERS if n != 17]
        rows, = self.check_papers(dev.LOCALTAX, (19,), (None, 2), published)
        key = '12421124433433142343'
        for q in rows:
            self.assertEqual(q['answer']+1, int(key[q['number']-1]))
            self.assertIn('제주특별자치도', q['prompt'])
            self.assertEqual(q['verification']['pendingOriginalNumbers'], [17])
        bad = dev.read(dev.LOCALTAX[0])
        bad['pending'][0]['officialAnswer'] = 3
        with self.assertRaisesRegex(ValueError, '보류 원장'):
            dev.validate(bad)

    def test_tax(self):
        rows, = self.check_papers(dev.TAX, (0,), (2, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '33211322432424143231')
        self.assertIn('700만 원', rows[9]['choiceNotes'][2])
        self.assertIn('분할납부', rows[4]['prompt'])
        bad = dev.read(dev.TAX[0])
        del bad['solutions'][9]['periodEvidence']
        with self.assertRaisesRegex(ValueError, '사업연도'):
            dev.validate(bad)

    def test_laborintro(self):
        rows, = self.check_papers(dev.LABORINTRO, (0,), (2, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '32143412442134423313')
        self.assertIn('별표 1', rows[8]['references'][0]['label'])
        self.assertIn('5회', rows[11]['choiceNotes'][0])
        bad = dev.read(dev.LABORINTRO[0])
        bad['solutions'][11]['legalEvidence'][0]['observedEffectiveDate'] = '2025-10-01'
        with self.assertRaisesRegex(ValueError, '시험일 시행본'):
            dev.validate(bad)

    def test_algorithms(self):
        rows, = self.check_papers(dev.ALGORITHMS, (8,), (2, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '43431344222133332121')
        self.assertEqual(len(rows[4]['media']), 5)
        self.assertIn('Θ(2ⁿ)', rows[5]['options'])
        self.assertIn('totalVal += val[max_i] * (나);', rows[11]['prompt'])
        self.assertIn('h(x) = x mod 13', rows[15]['prompt'])
        costs = list(range(7))
        for i, a in enumerate('algorithm', 1):
            previous, costs = costs, [i]
            for j, b in enumerate('anthem', 1):
                costs.append(min(previous[j]+1, costs[-1]+1, previous[j-1]+(a != b)))
        q = rows[16]
        self.assertEqual(q['options'][q['answer']], str(costs[-1]))

    def test_database(self):
        import sqlite3
        rows, = self.check_papers(dev.DATABASE, (6,), (2, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '43134332421314313422')
        self.assertEqual([sum(bool(t.get('underline')) for line in option for t in line)
                          for option in rows[7]['content']['options']], [2, 3, 2, 3])
        self.assertEqual(len(rows[15]['media']), 4)
        self.assertIn('Tⱼ는 대기한다', rows[18]['options'][1])
        for n in (6, 11, 13):
            q = rows[n-1]
            db = sqlite3.connect(':memory:')
            tables = [t for line in q['content']['prompt'] for t in line if t['type'] == 'table']
            for t in tables:
                cols, *records = t['rows']
                if n == 6:
                    self.assertEqual(t['underlinedColumns'], [0])
                db.execute(f"CREATE TABLE {t['caption']} ({', '.join(cols)})")
                for record in records:
                    values = [int(v) if v.isdigit() else v.replace('－', '-') for v in record]
                    db.execute(f"INSERT INTO {t['caption']} VALUES ({', '.join('?' for _ in cols)})", values)
            query = q['prompt'].split('<SQL문>')[1]
            if n == 6:
                db.execute(query)
                self.assertEqual(db.execute('SELECT 부서코드 FROM 사원 EXCEPT SELECT 부서코드 FROM 부서').fetchall(), [(180,)])
            else:
                result = [['NULL' if v is None else str(v) for v in row] for row in db.execute(query)]
                option = q['content']['options'][q['answer']]
                self.assertEqual(result, next(t['rows'][1:] for line in option for t in line if t['type'] == 'table'))
            db.close()
        db = sqlite3.connect(':memory:')
        db.execute('PRAGMA foreign_keys=ON')
        db.executescript(rows[16]['prompt'].split('\n', 1)[1])
        self.assertEqual(db.execute('SELECT count(*) FROM department').fetchone(), (2,))
        self.assertEqual(db.execute('SELECT sno FROM student').fetchall(), [(300,)])
        db.close()

    def test_wireless(self):
        rows, = self.check_papers(dev.WIRELESS, (0,), (2, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '33441211431124224223')
        self.assertIn('M(f-f_(c))+M(f+f_(c))', rows[6]['options'][0])
        self.assertIn('(1)/(4)', rows[10]['options'][3])
        self.assertTrue(any(t.get('sup') and t['text'] == '8' for t in rows[10]['content']['prompt'][0]))
        self.assertEqual(rows[13]['options'][0], '(1)/(2)배')
        for n, result in [(10, 16000*8//(2*8000)), (13, 2*(100+10)), (14, (9//3)**2)]:
            q = rows[n-1]
            self.assertEqual(q['options'][q['answer']].rstrip('배'), str(result))
        self.assertIn('철회', rows[19]['references'][0]['label'])

    def test_systemsecurity(self):
        rows, = self.check_papers(dev.SYSTEMSECURITY, (0,), (3, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '32111234324442424313')
        self.assertTrue(rows[14]['prompt'].startswith('SET('))
        self.assertIn('HTTPS', rows[18]['explanation'])
        self.assertIn(':(가):(나):(다):(라)::', rows[19]['prompt'])

    def test_landscapeplan(self):
        rows, = self.check_papers(dev.LANDSCAPEPLAN, (0,), (3, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '13223221424434332131')
        self.assertIn('『산림경제』', rows[18]['prompt'])
        table, = [t for line in rows[17]['content']['prompt'] for t in line if t['type'] == 'table']
        self.assertEqual([len(row) for row in table['rows']], [3]*5)
        self.assertEqual(table['rows'][4][0], table['rows'][3][0])
        self.assertIn('60cm', rows[8]['choiceNotes'][3])

    def test_landscape(self):
        rows, = self.check_papers(dev.LANDSCAPE, (0,), (3, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '44244312411143213433')
        self.assertIn('표 5', rows[3]['references'][1]['label'])
        self.assertIn('15%', rows[18]['explanation'])
        q = rows[16]
        self.assertEqual(q['options'][q['answer']], str(30*(8+12)//8))
        marks = [t for t in rows[4]['content']['options'][0] if any(v.get('sub') for v in t)]
        self.assertTrue(marks)

    def test_network(self):
        rows, = self.check_papers(dev.NETWORK, (1,), (1, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '12443143123124443134')
        self.assertIn('물리 계층', rows[2]['prompt'])
        self.assertIn('ESP 터널 모드', str(rows[3]['content']))
        self.assertIn('재현', rows[5]['choiceNotes'][0])
        self.assertIn('(마)', rows[6]['prompt'])
        self.assertIn('상세히', rows[8]['prompt'])

    def test_international(self):
        rows, = self.check_papers(dev.INTERNATIONAL, (0,), (1, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '21241331424343224421')
        self.assertIn('윔블던호', rows[7]['references'][1]['label'])
        self.assertEqual(rows[12]['references'][-1]['label'], '국적법')
        bad = dev.read(dev.INTERNATIONAL[0])
        del bad['solutions'][7]['references']
        with self.assertRaisesRegex(ValueError, '국제법 근거'):
            dev.validate(bad)

    def test_corrections(self):
        rows, = self.check_papers(dev.CORRECTIONS, (0,), (1, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '43144211333122312342')
        self.assertEqual(len(rows[15]['references']), 4)
        self.assertIn('검찰집행사무규칙', rows[16]['references'][1]['label'])
        bad = dev.read(dev.CORRECTIONS[0])
        del bad['solutions'][7]['legalEvidence']
        with self.assertRaisesRegex(ValueError, '시행본'):
            dev.validate(bad)

    def test_customs(self):
        rows, = self.check_papers(dev.CUSTOMS, (0,), (1, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '14134242243322313334')
        for n in (11, 13, 17):
            self.assertIn('ㄹ.', rows[n-1]['prompt'])
        bad = dev.read(dev.CUSTOMS[0])
        bad['solutions'][10]['legalEvidence'][1]['observedEffectiveDate'] = '2026-04-05'
        with self.assertRaisesRegex(ValueError, '관세법령'):
            dev.validate(bad)
        bad = dev.read(dev.CUSTOMS[0])
        bad['solutions'][2]['supplement']['effectiveDate'] = '2026-01-01'
        with self.assertRaisesRegex(ValueError, '정부조직법'):
            dev.validate(bad)

    def test_election(self):
        rows, = self.check_papers(dev.ELECTION, (0,), (1, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '41324422132423134141')
        for n in (7, 11, 12, 15, 18):
            for mark in 'ㄱㄴㄷㄹ':
                self.assertIn(mark + '.', rows[n-1]['prompt'])
        for n in (6, 13):
            bad = dev.read(dev.ELECTION[0])
            del bad['solutions'][n-1]['cases']
            with self.assertRaisesRegex(ValueError, '판례'):
                dev.validate(bad)

    def test_health_administration(self):
        local, = self.check_papers(dev.HEALTH, (20,), (None, 1))
        self.assertEqual(''.join(str(q['answer']+1) for q in local), '13121342131433442411')
        self.check_pdf_crops(dev.HEALTH[0])
        self.assertEqual(len(local[14]['references']), 7)
        bad = dev.read(dev.HEALTH[0])
        bad['solutions'][14]['supplement']['asOf'] = '2026-06-21'
        with self.assertRaisesRegex(ValueError, '특수건강진단'):
            dev.validate(bad)

    def test_public_health(self):
        local, = self.check_papers(dev.PUBLIC_HEALTH, (20,), (None, 1))
        self.assertEqual(''.join(str(q['answer']+1) for q in local), '42142444324133311243')
        self.check_pdf_crops(dev.PUBLIC_HEALTH[0])
        self.assertEqual(int(local[15]['options'][local[15]['answer']]), 10 * 1000 * 10 * 300 // 1000000)
        self.assertEqual(len(local[11]['references']), 6)
        for n in (10, 19, 20):
            bad = dev.read(dev.PUBLIC_HEALTH[0])
            bad['solutions'][n-1]['supplement']['asOf'] = '2026-07-15'
            with self.assertRaisesRegex(ValueError, '고시·별표'):
                dev.validate(bad)

    def check_pdf_crops(self, path):
        review = dev.read(path)
        scale = review['pdfRenderScale']
        with dev.fitz.open(ROOT / review['sourceFile']) as doc:
            for region, solution in zip(review['regions'], review['solutions']):
                rect = dev.fitz.Rect(*(v / scale for v in region['pixels']))
                page = doc[region['page'] - 1]
                text = page.get_text(clip=rect)
                expected = str(solution['number']) + '.' + solution['indexPrompt']
                expected += ''.join(k+v for k, v in zip('①②③④', solution['indexOptions']))
                # The PDF draws law title brackets separately from the text layer.
                expected = expected.replace('｢', '').replace('｣', '')
                self.assertEqual(''.join(text.split()), ''.join(expected.split()))

    def test_statistics_paper(self):
        rows, = self.check_papers(dev.STATISTICS, (3,), (3, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '34321322221443411432')
        for n, value in [(3, '∪'), (5, '회귀  1 20 10'), (8, 'k!(10−k)!'),
                         (10, 'P(X=x) 1/4'), (11, '교수법 / 등급'), (12, 'Cov(X,Y)=0'),
                         (13, 'X̄ − μ'), (17, 'ŷ_(i)'), (20, '1 1/4 3/8')]:
            self.assertIn(value, rows[n-1]['prompt'])
        self.assertIn('≠', rows[18]['options'][3])
        self.assertIn('[SSA×(나)] / [SSE×(가)]', rows[14]['options'][2])
        self.assertAlmostEqual(sum((x-15)**2/15 for x in (20,15,10,15)), 10/3)
        self.assertEqual(((180-54)/2)/(54/9), 10.5)
        self.assertEqual(3/8-(5/8)**2, -1/64)

    def test_economics_paper(self):
        with self.assertRaises(ValueError):
            dev.main(True, 2025, 'economics')
        rows, = self.check_papers(dev.ECONOMICS, (2,), (1, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '21243413242432312431')
        self.assertEqual([q['number'] for q in rows if q['media']], [8, 17])
        self.assertIn('Q̅₁̅Q̅₂̅', rows[7]['options'][1])
        for n, expected in [
            (7, [['', '의류', '반도체'], ['A국', '2명', '1명'], ['B국', '3명', '6명']]),
            (13, [['', '통화정책', '재정정책'], ['내부시차', '(가)', '(나)'], ['외부시차', '(다)', '(라)']]),
        ]:
            table, = [t for line in rows[n-1]['content']['prompt'] for t in line if t['type'] == 'table']
            self.assertEqual(table['rows'], expected)
        self.assertIn('Q^(D)=20-(1)/(2)P', rows[14]['prompt'])
        self.assertIn('π_(t)^(e)=π_(t-1)', rows[18]['prompt'])
        self.assertIn('—0.5', rows[19]['prompt'])

    def test_economics_calculations(self):
        rows, _ = dev.build(dev.ECONOMICS[0])
        def answer(n):
            q = rows[n-1]
            return ''.join(q['options'][q['answer']].split())
        self.assertEqual(answer(2), f'{30+(22+18-30)+(40-22)+(35-18)}억원')
        self.assertEqual(answer(5), f'{11000/1.1:,.0f}원')
        self.assertEqual(answer(7), f'{1/2:g}{6/3:g}A')
        self.assertEqual(answer(11), f'{10*5.9-9*6:g}원')
        def profit(q):
            return q*((40-2*q)-(q*q-6*q+24))
        self.assertEqual(int(answer(15)), max(range(21), key=profit))
        self.assertEqual(answer(18), f'{100*(1+0.2)/(0.2+0.1):.0f}조원')
        self.assertEqual(-2*(int(answer(19)[:-1])-2), -4)
        self.assertEqual(answer(20), f'{1.5*4+0.5*6:g}%감소')

    def test_communications(self):
        rows, = self.check_papers(dev.COMMUNICATIONS, (20,), (None, 3))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '31224221314344331112')
        review = dev.read(dev.COMMUNICATIONS[0])
        with dev.fitz.open(ROOT / review['sourceFile']) as doc:
            for region in review['regions']:
                rect = dev.fitz.Rect(*(v/review['pdfRenderScale'] for v in region['pixels']))
                text = doc[region['page']-1].get_text(clip=rect)
                self.assertTrue(text.startswith(str(region['number'])+'.'))
                self.assertEqual([x for x in text if x in '①②③④'], list('①②③④'))
        selected = lambda n: rows[n-1]['options'][rows[n-1]['answer']]
        self.assertAlmostEqual(float(selected(1)), .3*.4/.6)
        self.assertEqual(int(selected(13)), 100*7/(18+7))
        self.assertEqual(selected(18), '½[δ(f−f_c−f_m)＋δ(f＋f_c＋f_m)]')

    def test_cadastral_survey(self):
        local, = self.check_papers(dev.CADASTRAL_SURVEY, (20,), (None, 3))
        self.assertEqual(''.join(str(q['answer']+1) for q in local), '22141343114424424332')
        self.check_pdf_crops(dev.CADASTRAL_SURVEY[0])
        self.assertEqual(local[3]['options'][3], f'{100+50*.9:g} {100+50*.5:g}')
        angle = 150 - (360 - 130 - 60 - 100)
        self.assertEqual(local[14]['options'][3], f'S {angle} ° W')
        bad = dev.read(dev.CADASTRAL_SURVEY[0])
        bad['solutions'][18]['table'] = bad['solutions'][11]['table']
        with self.assertRaisesRegex(ValueError, '관측 기준표'):
            dev.validate(bad)

    def test_accounting_principles(self):
        rows, = self.check_papers(dev.ACCOUNTING_PRINCIPLES, (0,), (4, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '43122134421423214331')
        national, _ = dev.build(dev.ACCOUNTING[0])
        for a, b in zip(rows, national):
            self.assertNotEqual(a['id'], b['id'])
            self.assertIn('한국채택국제회계기준', a['prompt'])
            self.assertEqual(a['prompt'] == b['prompt'], a['number'] not in (6, 7, 16, 17, 18, 19, 20))
        self.assertIn('220,000', rows[6]['options'][rows[6]['answer']])
        self.assertIn('100,000', rows[18]['options'][rows[18]['answer']])

    def test_criminology(self):
        rows, = self.check_papers(dev.CRIMINOLOGY, (0,), (4, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '12312432243322231314')
        draft = dev.read('data/expansion/pending/criminology-national-2026-review.json')
        for q, transcribed in zip(rows, draft['questions']):
            self.assertEqual(q['prompt'].split(), transcribed['prompt'].split())
            for option, expected in zip(q['options'], transcribed['options']):
                self.assertEqual(option.split(), expected.split())
        bad = dev.read(dev.CRIMINOLOGY[0])
        bad['solutions'][19]['legalEvidence'].pop()
        with self.assertRaisesRegex(ValueError, '분할 시행'):
            dev.validate(bad)

    def test_procedure_intro(self):
        rows, = self.check_papers(dev.PROCEDURE_INTRO, (0,), (4, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '32132344441413211412')
        self.assertIn('실황조사서', rows[17]['prompt'])
        original, _ = dev.build(dev.PROCEDURE[0])
        for a, b in zip(original[:13], rows[:13]):
            self.assertNotEqual(a['id'], b['id'])
            for key in ('prompt', 'options', 'answer', 'choiceNotes', 'references'):
                self.assertEqual(a[key], b[key])

    def test_procedure(self):
        rows, = self.check_papers(dev.PROCEDURE, (0,), (4, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '32132344441412231131')
        self.assertIn('단독판사', rows[8]['prompt'])
        self.assertIn('제120조', rows[14]['choiceNotes'][2])
        bad = dev.read(dev.PROCEDURE[0])
        bad['solutions'][7]['legalEvidence'][-1]['observedEffectiveDate'] = '2024-01-01'
        with self.assertRaisesRegex(ValueError, '형사소송법 시험일'):
            dev.validate(bad)

    def test_criminal_general(self):
        rows, = self.check_papers(dev.CRIMINAL_GENERAL, (0,), (4, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '43141334124221414323')
        self.assertIn('영장전담판사', rows[17]['prompt'])
        original, _ = dev.build(dev.CRIMINAL[0])
        for a, b in zip(original[:13], rows[:13]):
            self.assertNotEqual(a['id'], b['id'])
            for key in ('prompt', 'options', 'answer', 'choiceNotes', 'references'):
                self.assertEqual(a[key], b[key])

    def test_criminal(self):
        rows, = self.check_papers(dev.CRIMINAL, (0,), (4, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '43141334124222312334')
        self.assertIn('국가유공자증', rows[16]['prompt'])
        self.assertEqual(rows[15]['references'][0]['label'], '대법원 2024도7611')
        bad = dev.read(dev.CRIMINAL[0])
        bad['solutions'][15]['cases'][0]['decided'] = '2026-04-05'
        with self.assertRaisesRegex(ValueError, '시험일 판례'):
            dev.validate(bad)

    def test_management(self):
        stored = {q['id']: q for q in dev.read('mobile/content/questions.json')['questions']}
        images = {a['path']: a for a in dev.read('mobile/content/assets.json')['images']}
        for path, count, answers in zip(dev.MANAGEMENT, [0, 20], ['32233221333311144124', '14143231234441233234']):
            rows, assets = dev.build(path)
            self.assertEqual(len(assets), count)
            for a in assets:
                self.assertEqual(images[a['path']], a)
            self.assertEqual([q['number'] for q in rows], list(dev.NUMBERS))
            for q in rows:
                self.assertEqual(q, stored[q['id']])
                self.assertEqual(q['answer']+1, int(answers[q['number']-1]))
                self.assertEqual(q['verification']['pendingOriginalNumbers'], [])
                self.assertEqual(len(q['choiceNotes']), 4)
        self.assertEqual(stored['official-2026-national-management-14']['answer'], 0)
        incomplete = dev.read(dev.MANAGEMENT[0])
        incomplete['solutions'][13]['legalEvidence'].pop()
        with self.assertRaisesRegex(ValueError, '수립 대상'):
            dev.validate(incomplete)
        self.assertIn('『산림기본통계』', rows[17]['prompt'])
        bad = dev.read(dev.MANAGEMENT[0])
        bad['solutions'][9]['supplements'].clear()
        with self.assertRaisesRegex(ValueError, '별표'):
            dev.validate(bad)

    def test_counseling(self):
        rows, = self.check_papers(dev.COUNSELING, (0,), (3, None))
        self.assertEqual(''.join(str(q['answer']+1) for q in rows), '32423432231431212313')
        self.assertIn('70 30 35 40 40 80', rows[16]['prompt'])
        self.assertIn('50 65 35 65', rows[19]['prompt'])
        bad = dev.read(dev.COUNSELING[0])
        bad['solutions'][18]['legalEvidence'].pop()
        with self.assertRaisesRegex(ValueError, '진로교육법'):
            dev.validate(bad)

    def test_cadastral_computing(self):
        local, = self.check_papers(dev.CADASTRAL_COMPUTING, (20,), (None, 2))
        self.assertEqual(''.join(str(q['answer']+1) for q in local), '42412142324213344311')
        self.check_pdf_crops(dev.CADASTRAL_COMPUTING[0])
        bad = dev.read(dev.CADASTRAL_COMPUTING[0])
        bad['solutions'][17]['supplement']['asOf'] = '2026-06-21'
        with self.assertRaisesRegex(ValueError, '규정 출처'):
            dev.validate(bad)

    def test_community_nursing(self):
        local, = self.check_papers(dev.COMMUNITY_NURSING, (20,), (None, 2))
        self.assertEqual(''.join(str(q['answer']+1) for q in local), '41341243242132433234')
        self.assertTrue(all(q['examId'] == 'local-8-2026' for q in local))
        self.check_pdf_crops(dev.COMMUNITY_NURSING[0])
        bad = dev.read(dev.COMMUNITY_NURSING[0])
        bad['solutions'][19]['legalEvidence'].pop()
        with self.assertRaisesRegex(ValueError, '근거 조문'):
            dev.validate(bad)

    def test_nursing_paper(self):
        with self.assertRaises(ValueError):
            dev.main(True, 2025, 'nursing')
        local, = self.check_papers(dev.NURSING, (20,), (None, 1))
        self.assertEqual(''.join(str(q['answer']+1) for q in local), '23314121242243241343')
        self.assertTrue(all(q['examId'] == 'local-8-2026' for q in local))
        self.assertEqual(local[11]['options'][1], '수술기록')
        self.assertEqual([a['label'] for a in local[16]['references']], ['간호법', '의료법'])
        for index in (11, 16):
            bad = dev.read(dev.NURSING[0])
            bad['solutions'][index]['legalEvidence'].pop()
            with self.assertRaisesRegex(ValueError, '근거 조문'):
                dev.validate(bad)

    def test_accounting_papers(self):
        with self.assertRaises(ValueError):
            dev.main(True, 2025, 'accounting')
        national, local = self.check_papers(dev.ACCOUNTING, (0, 20), (4, 3))
        for q in national + local:
            self.assertIn('한국채택국제회계기준', q['prompt'])
        bad = dev.read(dev.ACCOUNTING[1])
        bad['scope'] = '회계학(감사)'
        with self.assertRaisesRegex(ValueError, '출제 범위'):
            dev.validate(bad)
        ledgers = [t for line in national[8]['content']['prompt'] for t in line if t['type'] == 'table']
        self.assertEqual([t['caption'] for t in ledgers], ['매출채권', '소모품비'])
        self.assertEqual(ledgers[0]['rows'][1][1].split(), ['현금', '42,000'])
        self.assertEqual(ledgers[1]['rows'][1][0].split(), ['현금', '10,000'])
        self.assertEqual(national[19]['prompt'].count('□'), 2)
        self.assertEqual(national[19]['answer'], 0)
        self.assertEqual(len(local[13]['references']), 4)
        self.assertIn('joNo=002900', national[17]['references'][0]['url'])
        self.assertIn('joNo=000900', local[14]['references'][0]['url'])
        ex_rights = (9000*1000 + 2000*500)/11000
        shares = round((9000*1000/ex_rights + 11000)/2)
        self.assertEqual(local[19]['options'][local[19]['answer']], f'{shares:,}주')
        self.assertEqual(local[12]['options'][local[12]['answer']], '￦17,000')

    def test_environment_papers(self):
        with self.assertRaises(ValueError):
            dev.main(True, 2025, 'environment')
        national, local = self.check_papers(dev.ENVIRONMENT, (0, 20), (4, 3))
        self.assertTrue(national[3]['content']['options'][1][0][-1]['sub'])
        self.assertIn(') / (폐수 시료의 부피)', national[4]['prompt'])
        self.assertIn('e^(-kt)', national[13]['options'][3])
        for paper, number, result in [
                (national, 5, (9.2-3.2)*50*0.1),
                (national, 7, 100*28/22.4),
                (national, 11, round(0.04/(3.14*0.1**2), 2)),
                (local, 13, 9*32/100),
                (local, 17, round((16*0.7+44*0.3)/(0.082*273), 2)),
                (local, 19, (400-50)*10000/1000/(1000*0.05))]:
            q = paper[number-1]
            self.assertAlmostEqual(float(q['options'][q['answer']]), result)
        for paper, number, article in [(national, 8, '001100'), (national, 10, '000102'),
                                       (local, 8, '003400'), (local, 18, '000200'), (local, 20, '000200')]:
            q = paper[number-1]
            self.assertIn('joNo='+article, q['references'][-1]['url'])
            self.assertIn('efYd='+q['examDate'].replace('-', ''), q['references'][-1]['url'])
            if q != national[7]:
                self.assertIn('flDownload', q['references'][0]['url'])

    def test_chemistry_papers(self):
        with self.assertRaises(ValueError):
            dev.main(True, 2025, 'chemistry')
        national, local = self.check_papers(dev.CHEMISTRY, (3, 20), (4, 3))
        self.assertEqual(national[0]['options'][national[0]['answer']], 'CH₂O')
        self.assertIn('cFe(OH)₂(s)', national[1]['prompt'])
        isotope = national[5]['content']['prompt'][1][-1]['rows']
        self.assertEqual(isotope[0][1:], ['ᵐA', 'ᵐ⁺¹A', 'ᵐ⁺²A'])
        self.assertEqual(int(national[5]['options'][national[5]['answer']]), 30 - 2 * int(isotope[1][-1]))
        self.assertIn('2p⁵ 3s¹', national[6]['prompt'])
        self.assertIn('Ag⁺(aq)', national[8]['prompt'])
        self.assertIn('ln(10^(−9.8))', national[8]['options'][national[8]['answer']])
        rates = national[9]['content']['prompt'][1][-1]['rows']
        self.assertEqual(rates[1:], [['0.1', '0.01', '2 × 10⁻⁵'],
                                    ['0.1', '0.02', '4 × 10⁻⁵'],
                                    ['0.2', '0.01', '8 × 10⁻⁵']])
        self.assertIn('Sn²⁺(aq), Sn⁴⁺(aq) ‖ Ag⁺(aq)', national[11]['prompt'])
        self.assertEqual(national[12]['prompt'].count('⇌'), 3)
        self.assertEqual(local[9]['options'][local[9]['answer']], '0.00800')
        self.assertEqual(local[12]['options'][local[12]['answer']], '−200')
        with self.assertRaises(ValueError):
            dev.chemistry_text('unsupported{X}')

    def test_electronics_papers(self):
        with self.assertRaises(ValueError):
            dev.main(True, 2025, 'electronics')
        national, local = self.check_papers(dev.ELECTRONICS, (18, 20), (3, 2))
        truth = national[5]
        rows = truth['content']['prompt'][1][-1]['rows']
        self.assertEqual(rows[0], list('ABCDF'))
        self.assertEqual(truth['options'][truth['answer']], 'A̅+B·C̅·D̅+B·C·D')
        for a, b, c, d, value in rows[1:]:
            if value != '×':
                self.assertEqual(int(value), int(a == '0' or (b == '1' and c == d)))
        self.assertIn('V_(out)', national[8]['prompt'])
        self.assertEqual([m['optionIndex'] for m in national[15]['media']], [None, None, 0, 1, 2, 3])
        self.assertEqual(national[1]['options'][national[1]['answer']], format(256-15, '08b'))
        voltage = 10 - (10 - 0.7) / 2e6 * 100 * 1e4
        self.assertAlmostEqual(float(local[17]['options'][local[17]['answer']]), voltage)

    def test_safety_papers(self):
        with self.assertRaises(ValueError):
            dev.main(True, 2025, 'safety')
        safety, local = self.check_papers(dev.SAFETY[::2], (0, 20), (2, 1))
        disaster, regional = self.check_papers(dev.SAFETY[1::2], (0, 20), (2, 2))
        self.assertIn('θ파', safety[8]['options'][safety[8]['answer']])
        self.assertEqual(len(safety[18]['references']), 2)
        self.assertIn('사고대비물질', local[16]['options'][local[16]['answer']])
        self.assertIn('취약성(Vulnerability)] / (가)', disaster[6]['prompt'])
        self.assertIn('joNo=003302', regional[18]['references'][0]['url'])

    def test_chemical_papers(self):
        with self.assertRaises(ValueError):
            dev.main(True, 2025, 'chemical')
        for i, pages in enumerate([(1, 1), (4, 3)]):
            national, local = self.check_papers(dev.CHEMICAL[i::2], (2-i, 20), pages)
            if i == 0:
                self.assertIn('Fe₂O₃ㆍnH₂O', national[13]['prompt'])
                self.assertIn('M̄w', national[6]['prompt'])
                self.assertEqual(len(national[17]['media']), 1)
                self.assertEqual(local[6]['options'][local[6]['answer']], '1,100')
            else:
                self.assertTrue(all('∑' in value for value in national[2]['options']))
                self.assertIn('C₃H₈(g)+5O₂(g)→3CO₂(g)+4H₂O(l)', national[9]['prompt'])
                self.assertIn('A ─(k₁)→ B ─(k₂)→ C', national[16]['prompt'])
                self.assertEqual(local[18]['options'][local[18]['answer']], str(200-50-30))

    def test_library_paper(self):
        with self.assertRaises(ValueError):
            dev.main(True, 2025, 'library')
        paper, = self.check_papers(dev.LIBRARY, (20,), (None, 2))
        self.assertEqual(paper[9]['options'][paper[9]['answer']], 'BIBFRAME')
        self.assertTrue(all(q['examType'] == 'local' for q in paper))

    def test_food_papers(self):
        with self.assertRaises(ValueError):
            dev.main(True, 2025, 'food')
        national, local = self.check_papers(dev.FOOD, (0, 20), (2, 1))
        for n in (10, 14, 18):
            self.assertIn('ㄹ.', national[n-1]['prompt'])
        self.assertEqual(local[14]['options'][local[14]['answer']], '벼멸구')

    def test_machine_papers(self):
        with self.assertRaises(ValueError):
            dev.main(True, 2024, 'machine')
        general, design, local_general, local_design = self.check_papers(dev.MACHINE, (1, 1, 20, 20), (1, 1))
        self.assertEqual(design[7]['options'][1].count('|'), 2)
        self.assertIn('초음파탐상법', general[8]['prompt'])
        for paper, number, value in [
                (general, 7, 80/(8*2)), (design, 5, 100*9.8/(20**2/4)),
                (design, 13, 100000/25/500), (design, 17, 300*600/2000),
                (design, 19, 8*3000*50**3*10/(80000*10**4)),
                (local_general, 15, 180/(3+6)), (local_design, 6, 4*(34+110)/2),
                (local_design, 13, (10/2)**3), (local_design, 16, 0.25*2000*0.05*60)]:
            q = paper[number-1]
            self.assertAlmostEqual(float(q['options'][q['answer']].replace(',', '')), value)

    def test_electric_papers(self):
        with self.assertRaises(ValueError):
            dev.main(True, 2025, 'electric')
        theory, motors, local_theory, local_motors = self.check_papers(dev.ELECTRIC, (13, 7, 20, 20), (3, 2))
        equations = [t for q in theory + motors
                     for blocks in [q['content']['prompt'], *q['content']['options']]
                     for line in blocks for t in line if t['type'] == 'equation']
        self.assertEqual(len(equations), 128)
        for t in equations:
            self.assertEqual(t['math'], dev.convert(t['sourceScript']))
            self.assertEqual(t['label'], dev.math_label(t['math']))
        symbols = motors[5]
        self.assertEqual([m['optionIndex'] for m in symbols['media']], list(range(4)))
        self.assertEqual([m['path'] for m in symbols['media']],
                         [t['path'] for o in symbols['content']['options'] for line in o
                          for t in line if t['type'] == 'image'])
        self.assertEqual(symbols['answer'], 2)
        for paper, number, value in [
                (theory, 2, 2*3**2), (theory, 18, 220/4),
                (motors, 12, 333/(4.44*50*50)), (motors, 14, 5/(7250/145)),
                (local_theory, 5, 4.2/(4*9)**0.5), (local_theory, 19, 96-72*0.75),
                (local_motors, 2, 120*60*0.95/855), (local_motors, 17, 1000*0.005)]:
            q = paper[number-1]
            self.assertAlmostEqual(float(q['options'][q['answer']]), value)

    def check_papers(self, reviews, counts, pages, numbers=dev.NUMBERS):
        stored = {q['id']: q for q in dev.read('mobile/content/questions.json')['questions']}
        assets = {a['path']: a for a in dev.read('mobile/content/assets.json')['images']}
        papers = []
        for path, count in zip(reviews, counts):
            rows, images = dev.build(path)
            papers.append(rows)
            self.assertEqual([q['number'] for q in rows], numbers)
            self.assertEqual(len(images), count)
            for image in images:
                self.assertEqual(assets[image['path']], image)
                self.assertTrue(image['lossless'])
            for q in rows:
                self.assertEqual(stored[q['id']], q)
                self.assertEqual(q['answerPage'], pages[q['examType'] == 'local'])
                self.assertEqual(len(q['options']), 4)
                self.assertTrue(all(q['options']))
                self.assertFalse(q['verification']['expertReviewed'])
                self.assertEqual(len(q['choiceNotes']), 4)
        return papers

    def test_building_papers(self):
        papers = self.check_papers(dev.BUILDING, (1, 6, 20, 20), (1, 1))
        plan, structure, local_plan, local_structure = papers
        self.assertEqual(plan[13]['prompt'].count('(다)미터'), 1)
        self.assertIn('0.75 × 2 × 126.7 × 400 × 500', structure[8]['options'][2])
        for paper, number, value in [
                (structure, 8, 4 * 0.5 * 4 - 3),
                (structure, 15, 1.5 * 160000 / (300 * 400) * (1 - (100 / 200)**2)),
                (structure, 19, 20 + 20 * 0.5 * 6),
                (local_plan, 20, (18+2)*(8+2)),
                (local_structure, 5, 3*40/2*3/4),
                (local_structure, 7, 2.5*600/200000)]:
            q = paper[number-1]
            self.assertAlmostEqual(float(q['options'][q['answer']]), value)
        bad = dev.read(dev.BUILDING[1])
        bad['subjectName'] = '건죽구조'
        with self.assertRaises(ValueError):
            dev.validate(bad)
