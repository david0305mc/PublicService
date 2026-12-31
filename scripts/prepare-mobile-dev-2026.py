"""Rebuild the reviewed grade-9 papers in the Flutter bank."""
import argparse
import hashlib
import importlib.util
import io
import json
import re
import zipfile
from pathlib import Path
from xml.etree import ElementTree as ET

import fitz
from PIL import Image

from hwp_math import convert, plain as math_label
from hwpx import extract_hwpx, inline_text
from mobile_reviewed_layout import Layout, join_numbered
from mobile_subject_gaps import ROOT, read, verified, normalize, original

spec = importlib.util.spec_from_file_location('civil', ROOT/'scripts/prepare-mobile-civil-history.py')
civil = importlib.util.module_from_spec(spec)
spec.loader.exec_module(civil)

REVIEWS = [f'mobile/content/reviews/dev-2026-{exam}-{subject}.json'
           for exam in ('national', 'local') for subject in ('computer', 'security')]
BUILDING = [f'mobile/content/reviews/building-2026-{exam}-{subject}.json'
            for exam in ('national', 'local') for subject in ('construction', 'structure')]
ELECTRIC_SUBJECTS = ('electrical', 'machines')
ELECTRIC = [f'mobile/content/reviews/electric-2026-{exam}-{subject}.json'
            for exam in ('national', 'local') for subject in ELECTRIC_SUBJECTS]
MACHINE_SUBJECTS = ('machine', 'design')
MACHINE = [f'mobile/content/reviews/machine-2026-{exam}-{subject}.json'
           for exam in ('national', 'local') for subject in MACHINE_SUBJECTS]
FOOD = [f'mobile/content/reviews/food-2026-{exam}-food.json' for exam in ('national', 'local')]
LIBRARY = ['mobile/content/reviews/library-2026-local-libraryreference.json']
CHEMICAL_SUBJECTS = ('industrialchemistry', 'chemicalengineering')
CHEMICAL = [f'mobile/content/reviews/chemical-2026-{exam}-{subject}.json'
            for exam in ('national', 'local') for subject in CHEMICAL_SUBJECTS]
SAFETY_SUBJECTS = ('safety', 'disaster')
SAFETY = [f'mobile/content/reviews/safety-2026-{exam}-{subject}.json'
          for exam in ('national', 'local') for subject in SAFETY_SUBJECTS]
ELECTRONICS = [f'mobile/content/reviews/electronics-2026-{exam}-electronics.json'
               for exam in ('national', 'local')]
CHEMISTRY = [f'mobile/content/reviews/chemistry-2026-{exam}-chemistry.json'
             for exam in ('national', 'local')]
ENVIRONMENT = [f'mobile/content/reviews/environment-2026-{exam}-engineering.json'
               for exam in ('national', 'local')]
ACCOUNTING = [f'mobile/content/reviews/accounting-2026-{exam}-accounting.json'
              for exam in ('national', 'local')]
NURSING = ['mobile/content/reviews/nursing-2026-local-nursing.json']
ECONOMICS = ['mobile/content/reviews/economics-2026-national-economicsintro.json']
PUBLIC_HEALTH = ['mobile/content/reviews/publichealth-2026-local-publichealth.json']
ELECTION = ['mobile/content/reviews/election-2026-national-election.json']
CUSTOMS = ['mobile/content/reviews/customs-2026-national-customs.json']
CORRECTIONS = ['mobile/content/reviews/corrections-2026-national-corrections.json']
INTERNATIONAL = ['mobile/content/reviews/international-2026-national-international.json']
NETWORK = ['mobile/content/reviews/network-2026-national-network.json']
LABORINTRO = ['mobile/content/reviews/laborintro-2026-national-laborintro.json']
DATABASE = ['mobile/content/reviews/database-2026-national-database.json']
WIRELESS = ['mobile/content/reviews/wireless-2026-national-wireless.json']
HEALTH = ['mobile/content/reviews/health-2026-local-health.json']
TAX = ['mobile/content/reviews/tax-2026-national-tax.json']
ALGORITHMS = ['mobile/content/reviews/algorithms-2026-national-algorithms.json']
SYSTEMSECURITY = ['mobile/content/reviews/systemsecurity-2026-national-systemsecurity.json']
LANDSCAPEPLAN = ['mobile/content/reviews/landscapeplan-2026-national-landscapeplan.json']
LANDSCAPE = ['mobile/content/reviews/landscape-2026-national-landscape.json']
LOCALTAX = ['mobile/content/reviews/localtax-2026-local-localtax.json']
COMMUNITY_NURSING = ['mobile/content/reviews/communitynursing-2026-local-communitynursing.json']
CADASTRAL_COMPUTING = ['mobile/content/reviews/cadastralcomputing-2026-local-cadastralcomputing.json']
CADASTRAL_SURVEY = ['mobile/content/reviews/cadastralsurvey-2026-local-cadastralsurvey.json']
COUNSELING = ['mobile/content/reviews/counseling-2026-national-counseling.json']
STATISTICS = ['mobile/content/reviews/statisticsintro-2026-national-statisticsintro.json']
COMMUNICATIONS = ['mobile/content/reviews/communications-2026-local-communications.json']
CRIMINAL = ['mobile/content/reviews/criminal-2026-national-criminal.json']
CRIMINAL_GENERAL = ['mobile/content/reviews/criminalgeneral-2026-national-criminalgeneral.json']
PROCEDURE = ['mobile/content/reviews/procedure-2026-national-procedure.json']
PROCEDURE_INTRO = ['mobile/content/reviews/procedureintro-2026-national-procedureintro.json']
CRIMINOLOGY = ['mobile/content/reviews/criminology-2026-national-criminology.json']
ACCOUNTING_PRINCIPLES = ['mobile/content/reviews/accountingprinciples-2026-national-accountingprinciples.json']
MANAGEMENT = [f'mobile/content/reviews/management-2026-{exam}-management.json'
              for exam in ('national', 'local')]
TRACKS = {
    'management': MANAGEMENT,
    'accountingprinciples': ACCOUNTING_PRINCIPLES,
    'criminology': CRIMINOLOGY,
    'procedureintro': PROCEDURE_INTRO,
    'procedure': PROCEDURE,
    'criminalgeneral': CRIMINAL_GENERAL,
    'criminal': CRIMINAL,
    'communications': COMMUNICATIONS,
    'statisticsintro': STATISTICS,
    'counseling': COUNSELING,
    'cadastralsurvey': CADASTRAL_SURVEY,
    'cadastralcomputing': CADASTRAL_COMPUTING,
    'communitynursing': COMMUNITY_NURSING,
    'localtax': LOCALTAX,
    'landscape': LANDSCAPE,
    'landscapeplan': LANDSCAPEPLAN,
    'systemsecurity': SYSTEMSECURITY,
    'algorithms': ALGORITHMS,
    'tax': TAX,
    'health': HEALTH,
    'wireless': WIRELESS,
    'database': DATABASE,
    'laborintro': LABORINTRO,
    'network': NETWORK,
    'international': INTERNATIONAL,
    'corrections': CORRECTIONS, 'customs': CUSTOMS, 'election': ELECTION, 'publichealth': PUBLIC_HEALTH, 'economics': ECONOMICS, 'nursing': NURSING, 'accounting': ACCOUNTING, 'environment': ENVIRONMENT, 'electronics': ELECTRONICS, 'chemistry': CHEMISTRY,
          'dev': REVIEWS, 'building': BUILDING, 'electric': ELECTRIC, 'machine': MACHINE,
          'food': FOOD, 'library': LIBRARY, 'chemical': CHEMICAL, 'safety': SAFETY}
MATH_SUBJECTS = ELECTRIC_SUBJECTS + MACHINE_SUBJECTS + CHEMICAL_SUBJECTS + SAFETY_SUBJECTS + ('electronics', 'chemistry', 'engineering', 'economicsintro', 'wireless', 'statisticsintro')
NUMBERS = list(range(1, 21))


# Subjects available in earlier years with previously missing 2026 papers.
BACKFILL = {
    'libraryorganization': ['mobile/content/reviews/libraryorganization-2026-local-libraryorganization.json'],
    'forest': [f'mobile/content/reviews/forest-2026-{exam}-forest.json' for exam in ('national', 'local')],
    'crop': [f'mobile/content/reviews/crop-2026-{exam}-crop.json' for exam in ('national', 'local')],
}
TRACKS.update(BACKFILL)


def validate(r):
    y = r["year"]
    exam, subject = r['examType'], r['subjectId']
    grade = 8 if subject in ('nursing', 'communitynursing') else 9
    expected = {
        2026: [('가', '04-04', '04-13'), ('D', '06-20', '06-29')],
        2023: [('나', '04-08', '04-17'), ('B', '06-10', '06-19')],
        2024: [('가', '03-23', '04-01'), ('C', '06-22', '07-01')],
        2025: [('나', '04-05', '04-14'), ('B', '06-21', '06-30')],
    }[y][exam == 'local']
    if (r['booklet'], r['examDate'], r['answerPublished']) != (expected[0], f'{y}-{expected[1]}', f'{y}-{expected[2]}') or r['examId'] != f'{exam}-{grade}-{y}':
        raise ValueError('시험일 또는 책형 불일치')
    source, = [x for x in read('data/expansion/sources.json')['entries']
               if x['examType'] == exam and x['year'] == y and x['path'] == r['sourceFile']]
    if subject in ('construction', 'structure'):
        # The national filename says 건죽구조. original() verifies the title in section0.xml.
        title = {'construction': '건축계획', 'structure': '건축구조'}[subject]
        if y != 2026 or original(source) != (title, r['booklet']) or r['subjectName'] != title:
            raise ValueError('건축 원본 표제 또는 책형 불일치')
    elif (source['subjectId'], source['subjectName']) != (subject, r['subjectName']):
        raise ValueError('시험 과목 불일치')
    if subject in (*MATH_SUBJECTS, *BACKFILL, 'food', 'libraryreference', 'accounting', 'accountingprinciples', 'nursing', 'publichealth', 'election', 'customs', 'corrections', 'international', 'laborintro', 'database', 'health', 'tax', 'algorithms', 'landscape', 'localtax', 'communitynursing', 'cadastralcomputing', 'cadastralsurvey', 'communications', 'management') and (y != 2026 or original(source) != (r['subjectName'], r['booklet'])):
        raise ValueError('전문과목 원본 표제 또는 책형 불일치')
    if not source['path'].endswith('.'+r['format']) or source['sha256'] != r['sourceSha256']:
        raise ValueError('시험 원본 불일치')
    if subject == 'management':
        national = exam == 'national'
        pending = r.get('pending', [])
        if r['answerPage'] != 2 or pending:
            raise ValueError('임업경영 보류 문항 또는 정답표 불일치')
        if national:
            act = '국유림의 경영 및 관리에 관한 법률'
            if [(a['law'], a['article'], a['observedEffectiveDate'])
                    for a in r['solutions'][13].get('legalEvidence', [])] != [
                        (act, '000800', '2024-07-24'), (act+' 시행규칙', '000500', '2025-09-15')]:
                raise ValueError('국유림경영계획 수립 대상 근거 불일치')
        articles = {9: ('000200', '2024-02-17'), 10: ('000700', '2026-02-01')} if national else {
            17: ('000200', '2026-03-31')}
        rules = {10: ['161284069'], 11: ['2100000263252'], 13: ['2100000220714'],
                 14: ['2100000220714'], 18: ['2100000238836']} if national else {
            15: ['2100000220714', '126083453']}
        for item in r['solutions']:
            n = item['number']
            if n in articles and [(a['article'], a['observedEffectiveDate'])
                                  for a in item.get('legalEvidence', [])] != [articles[n]]:
                raise ValueError('임업경영 시험일 조문 불일치')
            if not national and n == 7 and [a['article'] for a in item.get('legalEvidence', [])] != [
                    '001900', '000900', '001200']:
                raise ValueError('탄소흡수원법 인용 누락')
            files = item.get('supplements', [])
            if len(files) != len(rules.get(n, [])):
                raise ValueError('임업경영 별표 또는 예규 누락')
            for a, seq in zip(files, rules.get(n, [])):
                verified(a['rawFile'], a['sha256'])
                if (a['asOf'] != r['examDate'] or a['observedEffectiveDate'] > a['asOf']
                        or seq not in a['sourceUrl'] or a['sourceUrl'] not in [v['url'] for v in item['references']]):
                    raise ValueError('임업경영 별표 또는 예규 불일치')
    if subject == 'landscape':
        if exam != 'national' or r['answerPage'] != 3:
            raise ValueError('조경학 국가직 정답표 불일치')
        for n, term in {3: '육교형 생태통로', 4: '지주목 세우기', 10: '물질경이', 11: '관수량',
                        14: '계단돌 쌓기', 19: '고운자갈'}.items():
            a = r['solutions'][n-1]['standard']
            date = '2023-06-20' if n == 4 else '2024-12-10'
            if (a['asOf'] != r['examDate'] or a['observedEffectiveDate'] != date
                    or term not in verified(a['rawFile'], a['sha256']).read_text()):
                raise ValueError('조경학 기준 원문 불일치')
        table = r['solutions'][3]['supplement']
        if table['asOf'] != r['examDate'] or table['sourceUrl'] != r['solutions'][3]['references'][1]['url']:
            raise ValueError('지주목 표 5 출처 불일치')
        with Image.open(verified(table['rawFile'], table['sha256'])) as image:
            if image.size != (605, 617):
                raise ValueError('지주목 표 5 크기 불일치')
        if [x['article'] for x in r['solutions'][5].get('legalEvidence', [])] != ['000800']:
            raise ValueError('도시농업 유형 조문 누락')
    if subject == 'landscapeplan':
        for number, count in {4: 1, 5: 1, 8: 5, 10: 2, 11: 1, 13: 2}.items():
            if len(r['solutions'][number-1].get('legalEvidence', [])) != count:
                raise ValueError('조경계획 법령 근거 누락')
        for number, date, term in [(9, '2024-12-10', '심근성 교목'), (12, '2024-12-10', '적정파종량'),
                                   (14, '2024-10-23', '다층식재'), (18, '2025-10-23', '생태면적률')]:
            standard = r['solutions'][number-1]['standard']
            body = verified(standard['rawFile'], standard['sha256']).read_text()
            if (standard['asOf'] != r['examDate'] or standard['observedEffectiveDate'] != date
                    or term not in body):
                raise ValueError('조경설계 기준 원문 불일치')
        annex = r['solutions'][17]['supplement']
        if annex['asOf'] != r['examDate'] or annex['sourceUrl'] != r['solutions'][17]['references'][1]['url']:
            raise ValueError('생태면적률 별표 불일치')
        with fitz.open(verified(annex['rawFile'], annex['sha256'])) as pdf:
            body = normalize(''.join(page.get_text() for page in pdf))
            if '30이상구도심개발사업' not in body or '50이상매립시설' not in body:
                raise ValueError('생태면적률 권장달성목표 불일치')
    if subject == 'localtax':
        if exam != 'local' or r['answerPage'] != 2:
            raise ValueError('지방세법 지방직 정답표 불일치')
        pending, = r['pending']
        if (pending['number'], pending['officialAnswer']) != (17, 2) or not pending['reason']:
            raise ValueError('지방세법 17번 보류 원장 불일치')
        with fitz.open(verified(r['sourceFile'], r['sourceSha256'])) as pdf:
            if normalize(r['instructions']) not in normalize(pdf[0].get_text()):
                raise ValueError('지방세법 공통 조건 불일치')
        versions = {'지방세법': '2026-01-01', '지방세법 시행령': '2026-06-01',
                    '지방세기본법': '2026-02-05', '지방세기본법 시행령': '2026-02-05',
                    '지방세징수법': '2026-02-05', '지방세특례제한법': '2026-06-02'}
        for item in [*r['solutions'], pending]:
            if not item.get('legalEvidence') or any(
                    versions.get(x['law']) != x['observedEffectiveDate'] for x in item['legalEvidence']):
                raise ValueError('지방세법 시험일 시행본 불일치')
    if subject == 'tax':
        if exam != 'national' or r['answerPage'] != 2:
            raise ValueError('세법개론 국가직 정답표 불일치')
        counts = (4, 2, 5, 4, 2, 2, 4, 3, 3, 3, 3, 3, 3, 4, 4, 2, 1, 3, 4, 3)
        for item, count in zip(r['solutions'], counts):
            laws = item.get('legalEvidence', [])
            if len(laws) != count or any(x['observedEffectiveDate'] != (
                    '2026-02-27' if x['law'].endswith('시행령') else '2026-01-01') for x in laws):
                raise ValueError('세법 시험일 시행본 불일치')
        period = r['solutions'][9].get('periodEvidence', [])
        if [(a['law'], a['article'], a['observedEffectiveDate']) for a in period] != [
                ('법인세법', '25', '2025-10-01'), ('법인세법 시행령', '41', '2025-11-28'),
                ('법인세법 시행령', '42', '2025-11-28')]:
            raise ValueError('기업업무추진비 사업연도 근거 불일치')
        for a in period:
            if a['asOf'] != '2025-12-31' or '기업업무추진비' not in verified(a['rawFile'], a['sha256']).read_text():
                raise ValueError('기업업무추진비 사업연도 원본 불일치')
    if subject == 'laborintro':
        if exam != 'national' or r['answerPage'] != 2:
            raise ValueError('노동법개론 국가직 정답표 불일치')
        versions = {'근로기준법': '2025-10-23', '근로기준법 시행령': '2025-10-23',
                    '노동조합 및 노동관계조정법': '2026-03-10',
                    '최저임금법': '2020-05-26', '최저임금법 시행령': '2019-01-01'}
        for item in r['solutions']:
            n = item['number']
            laws = item.get('legalEvidence', [])
            if not laws or any(versions.get(x['law']) != x['observedEffectiveDate'] for x in laws):
                raise ValueError('노동법 시험일 시행본 불일치')
            if n in (2, 3, 4, 7, 11, 14, 18) and not item.get('cases'):
                raise ValueError('노동법 판례 누락')
            if n == 9:
                annex = item['supplement']
                if annex['asOf'] != r['examDate'] or item['references'][0]['url'] != annex['sourceUrl']:
                    raise ValueError('근로기준법 시행령 별표 불일치')
                with fitz.open(verified(annex['rawFile'], annex['sha256'])) as pdf:
                    if '제55조제1항' not in normalize(pdf[0].get_text()):
                        raise ValueError('주휴일 적용 근거 누락')
            if n == 12 and [x['article'] for x in laws] != ['004303', '004304', '004307', '004308']:
                raise ValueError('개정 임금체불 조문 불일치')
    if subject in ('network', 'systemsecurity', 'landscapeplan') and (exam != 'national' or y != 2026
            or r['answerPage'] != {'network': 1, 'systemsecurity': 3, 'landscapeplan': 3}[subject]
            or original(source) != (normalize(r['subjectName']), r['booklet'])):
        raise ValueError(r['subjectName']+' 원본 불일치')
    if subject == 'criminology':
        if (y != 2026 or exam != 'national' or r['answerPage'] != 4
                or original(source) != (r['subjectName'], r['booklet'])):
            raise ValueError('형사정책개론 원본 불일치')
        for item in r['solutions']:
            n = item['number']
            laws = item.get('legalEvidence', [])
            if n in (5, 6, 7, 12, 13, 15, 16, 17, 18, 19, 20) and not laws:
                raise ValueError('형사정책개론 조문 누락')
            if n in (18, 19) and (len(item.get('cases', [])) != {18: 3, 19: 2}[n] or any(
                    not c.get('decided') or c['decided'] > r['examDate'] for c in item['cases'])):
                raise ValueError('형사정책개론 판례 불일치')
            if n == 20 and [(a['article'], a['observedEffectiveDate']) for a in laws] != [
                    ('001200', '2023-07-11'), ('000200', '2023-07-11'), ('000700', '2023-07-11'),
                    ('001704', '2024-01-12')]:
                raise ValueError('스토킹처벌법 분할 시행 불일치')
    if subject in ('procedure', 'procedureintro'):
        if (y != 2026 or exam != 'national' or r['answerPage'] != 4
                or original(source) != (r['subjectName'], r['booklet'])):
            raise ValueError('형사소송법 원본 불일치')
        versions = {'형사소송법': '2025-09-19', '형사소송규칙': '2025-09-19', '소년법': '2021-04-21',
                    '국민의 형사재판 참여에 관한 법률': '2017-07-26', '검찰청법': '2022-09-10',
                    '통신비밀보호법': '2025-08-01'}
        for item in r['solutions']:
            if not item.get('legalEvidence') or any(
                    versions.get(a['law']) != a['observedEffectiveDate'] for a in item['legalEvidence']):
                raise ValueError('형사소송법 시험일 조문 불일치')
            if (item['number'] != 8 and not item.get('cases')) or any(
                    not c.get('decided') or c['decided'] > r['examDate']
                    or not c['url'].startswith('https://www.law.go.kr/LSW/')
                    for c in item.get('cases', [])):
                raise ValueError('형사소송법 판례 불일치')
    if subject in ('criminal', 'criminalgeneral'):
        if (y != 2026 or exam != 'national' or r['answerPage'] != 4
                or original(source) != (r['subjectName'], r['booklet'])):
            raise ValueError('형법 원본 불일치')
        for item in r['solutions']:
            if not item.get('cases') or any(
                    not c.get('decided') or c['decided'] > r['examDate']
                    or not c['url'].startswith('https://www.law.go.kr/LSW/precInfoP.do?')
                    for c in item['cases']):
                raise ValueError('시험일 판례 불일치')
            if not item.get('legalEvidence') or any(
                    {'형법': '2025-12-31', '병역법': '2025-04-01'}.get(a['law']) != a['observedEffectiveDate']
                    for a in item['legalEvidence']):
                raise ValueError('형법 시험일 조문 불일치')
    if subject == 'counseling':
        if (y != 2026 or exam != 'national' or r['answerPage'] != 3
                or original(source) != (normalize(r['subjectName']), r['booklet'])):
            raise ValueError('직업상담 원본 불일치')
        evidence = r['solutions'][18].get('legalEvidence', [])
        if [(a['law'], a['article']) for a in evidence] != [('진로교육법', f'{n:04}00') for n in (2, 4, 9)]:
            raise ValueError('진로교육법 조문 불일치')
    if subject == 'international':
        if exam != 'national' or r['answerPage'] != 1:
            raise ValueError('국제법개론 국가직 정답표 불일치')
        domestic = {9: ('형법', '000400', '2025-12-31'), 13: ('국적법', '001500', '2022-10-01')}
        for item in r['solutions']:
            refs = item.get('references', [])
            if not refs or any(not ref['label'] or not ref['url'].startswith('https://') for ref in refs):
                raise ValueError('국제법 근거 누락')
            if item['number'] in domestic:
                if [(x['law'], x['article'], x['observedEffectiveDate'])
                    for x in item.get('legalEvidence', [])] != [domestic[item['number']]]:
                    raise ValueError('국제법 국내 조문 불일치')
    if subject == 'corrections':
        base = '형의 집행 및 수용자의 처우에 관한 법률'
        versions = {base: '2022-12-27', base + ' 시행령': '2026-01-02',
                    base + ' 시행규칙': '2026-02-05', '자유형등에 관한 검찰집행사무규칙': '2023-08-21'}
        if exam != 'national' or r['answerPage'] != 1:
            raise ValueError('교정학개론 국가직 정답표 불일치')
        if len(r.get('historySources', [])) != 4:
            raise ValueError('근대 행형제도 사료 누락')
        for item in r['solutions']:
            if item['number'] in (5, 15, 16, 20):
                if not item.get('reference'):
                    raise ValueError('교정학 이론·사료 누락')
                continue
            if not item.get('legalEvidence') or any(
                versions.get(law['law']) != law['observedEffectiveDate']
                for law in item['legalEvidence']
            ):
                raise ValueError('교정학개론 시행본 불일치')
    if subject == 'customs':
        versions = {'관세법': '2026-01-01', '관세법 시행령': '2026-04-03',
                    '관세법 시행규칙': '2026-04-01'}
        if exam != 'national' or r['answerPage'] != 1:
            raise ValueError('관세법개론 국가직 정답표 불일치')
        for item in r['solutions']:
            if not item.get('legalEvidence') or any(
                versions.get(law['law']) != law['observedEffectiveDate']
                for law in item['legalEvidence']
            ):
                raise ValueError('관세법령 시행본 불일치')
            if item['number'] in (3, 13, 14):
                annex = item['supplement']
                text = verified(annex['rawFile'], annex['sha256']).read_text(encoding='utf8')
                if (annex['asOf'] != r['examDate'] or annex['effectiveDate'] != '2026-01-02'
                        or annex['sourceUrl'] != item['reference']
                        or '⑨ 관세법 일부를' not in text or '“기획재정부령”을 각각 “재정경제부령”' not in text):
                    raise ValueError('정부조직법 부칙 불일치')
    if subject == 'election':
        if exam != 'national' or r['answerPage'] != 1:
            raise ValueError('공직선거법 국가직 정답표 불일치')
        for item in r['solutions']:
            if not item.get('legalEvidence') or any(
                law['law'] != '공직선거법' or law['observedEffectiveDate'] != '2026-03-19'
                for law in item['legalEvidence']
            ):
                raise ValueError('공직선거법 시험일 시행본 누락')
            if len(item.get('cases', [])) != {6: 3, 13: 1}.get(item['number'], 0):
                raise ValueError('공직선거법 판례 불일치')
    if subject == 'health':
        if exam != 'local' or r['answerPage'] != 1:
            raise ValueError('보건행정 지방직 정답표 불일치')
        for n, count in {11: 1, 13: 6, 14: 3, 15: 6, 16: 2, 19: 4}.items():
            if len(r['solutions'][n-1].get('legalEvidence', [])) != count:
                raise ValueError('보건행정 조문 누락')
        item = r['solutions'][14]
        annex = item['supplement']
        if annex['asOf'] != r['examDate'] or item['reference'] != annex['sourceUrl']:
            raise ValueError('특수건강진단 별표 불일치')
        with fitz.open(verified(annex['rawFile'], annex['sha256'])) as pdf:
            if '석면분진' not in normalize(''.join(page.get_text() for page in pdf)):
                raise ValueError('석면분진 근거 누락')
    if subject == 'publichealth':
        if exam != 'local' or r['answerPage'] != 1:
            raise ValueError('공중보건 지방직 정답표 불일치')
        for n, expected_articles in {7: [3], 9: [2], 10: [2], 11: [7],
                                     12: [15, 22, 56, 88, 89, 90], 13: [9], 19: [4], 20: [14]}.items():
            solution = r['solutions'][n-1]
            if [a['article'] for a in solution.get('legalEvidence', [])] != [f'{v:04}00' for v in expected_articles]:
                raise ValueError('공중보건 검토 조문 불일치')
            if n in (10, 19, 20):
                annex = solution['supplement']
                if annex['asOf'] != r['examDate'] or annex['sourceUrl'] != solution['reference']:
                    raise ValueError('공중보건 고시·별표 불일치')
                verified(annex['rawFile'], annex['sha256'])
    if subject == 'communications':
        if exam != 'local' or r['answerPage'] != 3:
            raise ValueError('통신이론 지방직 정답표 불일치')
        for item in r['solutions']:
            if re.search(r'[\ue000-\uf8ff]', item['indexPrompt'] + ''.join(item['indexOptions'])):
                raise ValueError('통신이론 수식 검색어 확인 필요')
    if subject == 'cadastralsurvey':
        if exam != 'local' or r['answerPage'] != 3:
            raise ValueError('지적측량 지방직 정답표 불일치')
        for n, article in {1: 55, 2: 12, 3: 19, 6: 20, 10: 10, 11: 2}.items():
            law = '공간정보의 구축 및 관리 등에 관한 법률 시행령' if n == 1 else '지적측량 시행규칙'
            evidence = r['solutions'][n-1].get('legalEvidence', [])
            if [(a['law'], a['article']) for a in evidence] != [(law, f'{article:04}00')]:
                raise ValueError('지적측량 근거 조문 불일치')
        for n, term in {5: '보정지오이드고', 7: '경계및현황추출', 8: '동시수신위성수',
                        12: '관측시간및관측횟수', 14: '0.001미터', 16: '지번색인표',
                        17: '위치현황', 19: '수평각과수평거리'}.items():
            item = r['solutions'][n-1]
            annex = item['supplement']
            body = verified(annex['rawFile'], annex['sha256']).read_text(encoding='utf8')
            if annex['asOf'] != r['examDate'] or annex['sourceUrl'] != item['reference'] or term not in normalize(body):
                raise ValueError('지적측량 행정규칙 불일치')
            if n in (12, 19):
                table = item['table']
                if table['sourceUrl'].removeprefix('https://www.law.go.kr') not in body:
                    raise ValueError('지적측량 관측 기준표 불일치')
                verified(table['rawFile'], table['sha256'])
    if subject == 'cadastralcomputing':
        if exam != 'local' or r['answerPage'] != 2:
            raise ValueError('지적전산학개론 지방직 정답표 불일치')
        base = '공간정보의 구축 및 관리 등에 관한 법률'
        for n, law, article in [(1, base+' 시행규칙', 69), (6, base, 2), (7, base+' 시행령', 7),
                                (8, base, 76), (19, '국가공간정보센터 운영규정', 4)]:
            evidence = r['solutions'][n-1].get('legalEvidence', [])
            if [(a['law'], a['article']) for a in evidence] != [(law, f'{article:04}00')]:
                raise ValueError('지적전산학개론 근거 조문 불일치')
        for n, term in [(4, '행정경계전산파일'), (7, '직각좌표의기준'), (18, '위치정확성확보')]:
            item = r['solutions'][n-1]
            annex = item['supplement']
            if annex['asOf'] != r['examDate'] or annex['sourceUrl'] != item['reference']:
                raise ValueError('지적전산학개론 규정 출처 불일치')
            path = verified(annex['rawFile'], annex['sha256'])
            if path.suffix == '.pdf':
                with fitz.open(path) as pdf:
                    body = pdf[0].get_text()
            else:
                body = path.read_text(encoding='utf8')
            if term not in normalize(body):
                raise ValueError('지적전산학개론 규정 내용 누락')
    if subject == 'communitynursing':
        if exam != 'local' or r['answerPage'] != 2:
            raise ValueError('지역사회간호 지방직 정답표 불일치')
        for number, law, articles in [(4, '농어촌 등 보건의료를 위한 특별조치법', [16]),
                                      (6, '국민건강보험법', [5, 6, 13, 69]),
                                      (20, '감염병의 예방 및 관리에 관한 법률', [24])]:
            evidence = r['solutions'][number-1].get('legalEvidence', [])
            if [(a['law'], a['article']) for a in evidence] != [(law, f'{n:04}00') for n in articles]:
                raise ValueError('지역사회간호 근거 조문 불일치')
        item = r['solutions'][6]
        annex = item['supplement']
        if annex['asOf'] != r['examDate'] or annex['sourceUrl'] != item['reference']:
            raise ValueError('근로자 건강진단 별표 불일치')
        with fitz.open(verified(annex['rawFile'], annex['sha256'])) as pdf:
            if 'C1직업성질병으로진전될우려' not in normalize(pdf[0].get_text()):
                raise ValueError('직업병 요관찰자 기준 누락')
    if subject == 'nursing':
        if exam != 'local' or r['answerPage'] != 1:
            raise ValueError('간호관리 지방직 정답표 불일치')
        for number, articles in {12: [('의료법 시행규칙', '001500')],
                                 17: [('간호법', '001200'), ('의료법', '000200')]}.items():
            evidence = r['solutions'][number-1].get('legalEvidence', [])
            if [(a['law'], a['article']) for a in evidence] != articles:
                raise ValueError('간호관리 근거 조문 불일치')
    verified(r['sourceFile'], r['sourceSha256'])
    filename = f'{exam}-{y}-answers.pdf'
    if r['answerFile'] != 'public/exams/'+filename or r['answerSha256'] != read('data/exam-hashes.json')[filename]:
        raise ValueError('최종정답 출처 불일치')
    with fitz.open(verified(r['answerFile'], r['answerSha256'])) as doc:
        words = doc[r['answerPage']-1].get_text('words')
        if subject in ('network', 'systemsecurity', 'landscapeplan'):
            label, = [w for w in words if w[4] == r['subjectName'].split()[0]]
            names = [w[4] for w in sorted(words) if 60 < w[0] < 170 and abs(w[1]-label[1]) < 4]
            if ' '.join(names) != r['subjectName']:
                raise ValueError(r['subjectName']+' 정답표 과목 불일치')
        elif subject == 'counseling':
            # The answer sheet uses a middle dot in place of the HWPX araea.
            label, = [w for w in words if w[4] == r['subjectName'].replace('ㆍ', '·')]
        else:
            label, = [w for w in words if w[4] == r['subjectName']]
        if subject == 'accountingprinciples' and (exam != 'national' or r['answerPage'] != 4):
            raise ValueError('회계원리 정답표 불일치')
        if subject in ('accounting', 'accountingprinciples'):
            # The local answer row is aligned with the second of three title lines.
            if exam == 'local':
                scope = normalize(r['scope'])
                with fitz.open(ROOT/r['sourceFile']) as paper:
                    header = normalize(paper[0].get_text())
                names = sorted((w for w in words if 54 < w[0] < 180 and -2 < w[1]-label[1] < 27),
                               key=lambda w: (round(w[1]/5), w[0]))
                if scope != normalize(''.join(w[4] for w in names)) or scope not in header:
                    raise ValueError('회계학 출제 범위 불일치')
                label, = [w for w in names if w[4] == '(회계원리,']
            else:
                with zipfile.ZipFile(ROOT/r['sourceFile']) as archive:
                    root = ET.fromstring(archive.read('Contents/section0.xml'))
                    header = normalize(''.join(t.text or '' for t in root.iterfind('.//{*}t'))[:400])
            if not r['instructions'] or normalize(r['instructions']) not in header:
                raise ValueError('회계학 공통 조건 불일치')
        book, *key = [normalize(w[4]) for w in sorted(words) if w[0] > 170 and abs(w[1]-label[1]) < 4]
        # The PDF splits the two accepted choices in one cell into two words.
        if key[16:18] == ['1,', '2']:
            key[16:18] = ['1,2']
        accepted = {i: list(map(int, cell.split(','))) for i, cell in enumerate(key, 1) if ',' in cell}
        reviewed = {s['number']: s['acceptedAnswers'] for s in r['solutions'] if 'acceptedAnswers' in s}
        if accepted != reviewed:
            raise ValueError('복수정답 불일치')
        if book != r['booklet'] or len(key) != 20 or [int(cell.split(',')[0]) for cell in key] != r['answers']:
            raise ValueError('최종정답 행 불일치')
    pending = r.get('pending', []) if subject in ('localtax', 'management') else []
    numbers = [n for n in NUMBERS if n not in {p['number'] for p in pending}]
    if [s['number'] for s in r['solutions']] != numbers:
        raise ValueError('원본 번호 누락')
    for s in [*r['solutions'], *pending]:
        if s not in pending and (len(s['choiceNotes']) != 4 or not all(v.strip() for v in [s['summary'], *s['choiceNotes']])):
            raise ValueError('선지별 검토 누락')
        for law in s.get('legalEvidence', []):
            raw = verified(law['rawFile'], law['sha256']).read_text(encoding='utf8')
            year, month, day = map(int, law['observedEffectiveDate'].split('-'))
            article, branch = int(law['article'][:4]), int(law['article'][4:])
            title = f'제{article}조' + (f'의{branch}' if branch else '') + '('
            compact = re.sub(r'\s+|<[^>]+>|&nbsp;', '', raw)
            if title not in compact or f'시행{year}.{month}.{day}.' not in compact:
                raise ValueError('인용 조문과 시행일 대조 실패')
            if law['asOf'] != r['examDate'] or law['observedEffectiveDate'] > law['asOf']:
                raise ValueError('법령 시행일 불일치')


def equation(script):
    symbols = {'gamma': 'γ', 'phi': 'φ', 'l': 'l', 't': 't', 'delta   _{A}': 'δA', 'delta   _{B}': 'δB',
               'd  _{b}': 'dᵦ', 'phi V  _{s}': 'φVₛ'}
    if script.strip() in symbols:
        return symbols[script.strip()]
    if script.startswith('phi V'):
        match = re.fullmatch(r'phi V  _\{s\} = \{([0-9. TIMES]+)\} over \{(\d+)\}', script)
        if not match:
            raise ValueError('전단강도 수식 오류')
        return 'φVₛ = (' + match[1].replace(' TIMES ', ' × ') + ') / ' + match[2]
    if script.strip() == 'log  _{2} n':
        return 'log₂ n'
    if script.strip() in ('T  _{1}', 'T  _{2}', 'T  _{3}', 'T  _{i}', 'T  _{j}'):
        return 'T' + dict(zip('123ij', '₁₂₃ᵢⱼ'))[script.strip()[-2]]
    complexity = {'O': 'O', 'O(nlogn)': 'O(n log n)', '3nlogn+2n+1': '3n log n + 2n + 1',
                  '3n+logn+2': '3n + log n + 2', 'n^{2}+2nlogn+3': 'n² + 2n log n + 3',
                  'THETA(2^{n})': 'Θ(2ⁿ)', 'THETA(n^{3})': 'Θ(n³)', 'THETA(n!)': 'Θ(n!)',
                  'THETA(nlogn)': 'Θ(n log n)', 'h(x)=xmod13': 'h(x) = x mod 13'}
    compact = ''.join(script.replace(chr(96), '').split())
    complexity.update({
        'O(logn)': 'O(log n)', 'h(k)=kmod8': 'h(k) = k mod 8',
        'f(n)=7nlogn+logn-20n+6': 'f(n) = 7n log n + log n − 20n + 6',
        'f(n)=OMEGA(n^{2})': 'f(n) = Ω(n²)', 'f(n)=O(n^{2})': 'f(n) = O(n²)',
        'f(n)=THETA(nlogn)': 'f(n) = Θ(n log n)', 'f(n)+n^{2}=O(n^{2})': 'f(n) + n² = O(n²)'})
    if compact in complexity:
        return complexity[compact]
    if 'THETA' in script:
        return {'THETA(n)': 'Θ(n)', 'THETA (n^2})': 'Θ(n²)',
                'THETA(logn)': 'Θ(log n)', 'THETA(n {rm log}n)': 'Θ(n log n)'}[script.strip()]
    value = script.strip().replace('`', '').replace('OPLUS', '⊕')
    value = re.sub(r' _\{([^}]+)\}', lambda m: {
        '1': '₁', '2': '₂', '3': '₃', 'K': 'ₖ', 'i': 'ᵢ', 'i-1': 'ᵢ₋₁', 'j': 'ⱼ', 'N': '₍N₎'
    }[m[1]], value)
    return ' '.join(value.replace(' )', ')').replace('=D', '= D').replace('=E', '= E').split())


def table(xml, accounting=False, algorithms=False):
    root = ET.fromstring(xml)
    # Nested blanks in security #17 are part of their parent paragraph.
    scripts = [e.text for e in root.iterfind('.//{*}script')]
    if [''.join(v.replace(chr(96), '').split()) for v in scripts] == [
            'S', 'Sprime', 'L', 'Lprime', 'G', 'Gprime']:
        # Keep the six indices in the order used in the forest appraisal table.
        paragraphs = root.findall('./{*}tr/{*}tc/{*}subList/{*}p')
        assert len(paragraphs) == 6
        lines = []
        for paragraph, symbol in zip(paragraphs, ('S', 'S′', 'L', 'L′', 'G', 'G′')):
            parts = [inline_text(t) for t in paragraph.iterfind('.//{*}t')]
            label = ''.join(parts)
            assert label.count(':') == 1
            lines.append(label.replace(':', symbol+' :', 1))
        return dict(type='text', text='\n'.join(lines))
    if scripts == ['s _{1} (t)=sin(2 pi f _{c} t)', 's _{2} (t)=cos(2 pi f _{c} t)']:
        return dict(type='text', text='s₁(t)＝sin(2πf_c t)\ns₂(t)＝cos(2πf_c t)')
    if scripts == ['f _{X} (x)= {cases{{1} over {2} x,`&0 LEQ x<2#0,&rm otherwise}}']:
        return dict(type='text', text='f_X(x)＝x/2  (0 ≤ x < 2)\nf_X(x)＝0  (그 밖의 경우)')
    if scripts == ['R', 'Q  _{1}', 'I  _{rm B it}', 'V  _{CC}']:
        return dict(type='text', text='ㄱ. 저항 R\nㄴ. Q₁의 이미터 면적\nㄷ. 바이어스 전류 I_B\nㄹ. 바이어스 전압 V_CC')
    if len(scripts) == 1 and scripts[0].strip() == 'mu' and 'IT5' in xml:
        cells = [[''.join(c.itertext()).strip() for c in tr.findall('./{*}tc')]
                 for tr in root.findall('./{*}tr')]
        assert cells[1][1:] == ['IT5', 'IT6', 'IT7', 'IT8']
        assert len(cells) == 4 and all(len(row) == 6 for row in cells[2:])
        return dict(type='table', caption='치수 구분(mm)과 공차 등급별 공차(μm)',
                    rows=[['치수 구분', *cells[1][1:]],
                          *[[' '.join(row[:2]), *row[2:]] for row in cells[2:]]])
    if scripts == ['v(t)=10+5cos(25t+30 `° )', 'i(t)=30+20cos(25t-30` ° )']:
        return dict(type='text', text='v(t)＝10＋5cos(25t＋30°), i(t)＝30＋20cos(25t−30°)')
    if len(scripts) == 1 and scripts[0].startswith('q(t)= {cases'):
        assert ''.join(scripts[0].replace('`', '').split()) == 'q(t)={cases{0&(t<0)#30te^{0.1t}&(tGEQ0)}}'
        return dict(type='text', text='q(t)＝0  (t＜0)\nq(t)＝30t e^(0.1t)  (t≥0)')
    if scripts == ['{beta } over {beta +1']:
        assert ',' in xml
        return dict(type='text', text='β/(β＋1), ')
    if scripts == ['A', 'BC']:
        grid = [[''.join(c.itertext()) for c in tr.findall('./{*}tc')]
                for tr in root.findall('./{*}tr')]
        assert grid[0][1:] == ['0', '1'] and [r[0] for r in grid[1:]] == ['00', '01', '11', '10']
        grid[0][0] = 'BC / A'
        return dict(type='table', caption='카르노 맵 (행 BC, 열 A)', rows=grid)
    if len(scripts) == 1 and scripts[0].startswith('F`=A`B`C'):
        assert ''.join(scripts[0].replace('`', '').split()) == 'F=ABC+bar{A}BC+ABbar{C}+bar{A}bar{B}C'
        return dict(type='text', text='F＝ABC＋A̅BC＋ABC̅＋A̅B̅C')
    if scripts == ['{2G_{a}} over {U`}']:
        assert '표준연벌채량' in xml
        return dict(type='text', text='표준연벌채량 ＝ 2Gₐ / U')
    if scripts == ['C`D``', 'A`B']:
        cells = [[''.join(c.itertext()).strip() for c in tr.findall('./{*}tc')]
                 for tr in root.findall('./{*}tr')]
        gray = ['00', '01', '11', '10']
        assert cells[0][1:] == [row[0] for row in cells[1:]] == gray
        assert all(len(row) == 5 for row in cells)
        cells[0][0] = 'AB / CD'
        return dict(type='table', caption='카르노 맵 (행 AB, 열 CD)', rows=cells)
    if algorithms and len(scripts) == 1:
        assert scripts[0].startswith('f(n)=7n')
        return dict(type='text', text=equation(scripts[0]))
    if scripts and scripts not in (list('ABCDF'), list('ABF')) and '단열 베어링' not in xml:
        labels = [inline_text(t) for t in root.iterfind('.//{*}t') if inline_text(t).strip()]
        assert len(scripts) == 7 and len(labels) == 5
        lines = [equation(v) + label for v, label in zip(scripts, labels)]
        return dict(type='text', text='\n'.join(lines + list(map(equation, scripts[5:]))))

    def cell(c):
        return '\n'.join(''.join(inline_text(t) for t in p.iterfind('.//{*}t'))
                          for p in c.findall('./{*}subList/{*}p'))
    rows = [[cell(c) for c in row.findall('./{*}tc')] for row in root.findall('./{*}tr')]
    if rows[0] == ['자음기호', '모음기호']:
        assert list(map(len, rows)) == [2, 2, 3]
        return dict(type='table', caption='저자기호표',
                    rows=[['자음기호', *['모음기호 · ' + v for v in rows[1]]], rows[2]])
    if rows[0] == ['(가)', '열성친(P)', '×', '이형접합체(F1)']:
        # The eight probabilities are nested two-row tables, not the number 14.
        fractions = [[cell(tr.find('./{*}tc')) for tr in tbl.findall('./{*}tr')]
                     for tbl in root.iterfind('.//{*}tbl')]
        assert fractions == [['1', '4']] * 8 and len(rows) == 7
        pairs = [['WG', 'Wg', 'wG', 'wg'], ['WwGg', 'Wwgg', 'wwGg', 'wwgg']]
        for i, names in zip((2, 4), pairs):
            assert rows[i][-1].split() == ['14' + name for name in names]
            rows[i][-1] = '  '.join('¼' + name for name in names)
        rows[0][3] = '이형접합체(F₁)'
        lines = [rows[0][0] + '  ' + rows[0][1] + ' ' + rows[1][0] + ' × ' + rows[0][3] + ' ' + rows[1][1],
                 '배우자  ' + rows[2][1] + rows[3][0] + ' × ' + rows[2][-1] + rows[3][1]]
        return dict(type='text', text='\n'.join(lines + ['  '.join(row) for row in rows[4:]]))
    if '근류균에는' in xml and 'B12' in rows[0][0]:
        return dict(type='text', text=rows[0][0].replace('B12', 'B₁₂'))
    if '포자체형 자가불화합성' in xml and 'S1S2, S1S3' in rows[0][0]:
        return dict(type='text', text=rows[0][0].replace('S1S2, S1S3', 'S₁S₂, S₁S₃'))
    header = [v.strip() for v in rows[0]]
    if header == ['기지점 A', '기지점 B']:
        assert list(map(len, rows)) == [2, 4, 4]
        return dict(type='table', caption='기지점 좌표',
                    rows=[[header[i // 2]+' '+v for i, v in enumerate(rows[1])], rows[2]])
    if header in (['', '본표제', '전사'], ['저자', '저작']) or header[:1] == ['245'] and len(rows) != 3:
        caption = {'': '본표제 전사', '저자': '저자와 저작', '245': '서지 레코드'}[rows[0][0]]
        return dict(type='table', caption=caption, rows=rows)
    if len(rows) > 1 and header and header[0].startswith(('380\t풍습', '523.3\tMoon')):
        assert all(len(row) == 1 for row in rows)
        return dict(type='text', text='\n'.join(row[0].replace('\t', '  ') for row in rows))
    if rows[0] == ['', '구분', 'NHI', 'NHS']:
        assert len(rows) == 5 and all(len(row) == 4 for row in rows)
        return dict(type='table', caption='사회보험방식과 국가보건서비스방식', rows=rows)
    if '장기요양보험가입자가 재가급여' in xml:
        blank, = root.iterfind('.//{*}tbl')
        assert not ''.join(blank.itertext()).strip() and len(rows) == len(rows[0]) == 1
        assert rows[0][0].count('100분의 이다') == 1
        return dict(type='text', text=rows[0][0].replace('100분의 이다', '100분의 □이다'))
    if '장해보상일시금' in xml and '장해등급표' in xml:
        blank, = root.iterfind('.//{*}tbl')
        assert not ''.join(blank.itertext()).strip() and len(rows) == len(rows[0]) == 1
        assert rows[0][0].count('따라 개 등급') == 1
        return dict(type='text', text=rows[0][0].replace('따라 개 등급', '따라 □개 등급'))
    if '프로세스 로직이 실행되는 데 필요한' in xml:
        blank, = root.iterfind('.//{*}tbl')
        assert not ''.join(blank.itertext()).strip() and len(rows) == len(rows[0]) == 1
        value, count = re.subn(r'그중\s*은 프로세스', '그중 □은 프로세스', rows[0][0])
        assert count == 1
        return dict(type='text', text=value)
    if rows[0][0].startswith('위험단면의 둘레길이 b0'):
        assert len(rows) == len(rows[0]) == 1
        assert any(''.join(run.itertext()) == '0' and run.get('charPrIDRef') == '22'
                   for run in root.iterfind('.//{*}run'))
        return dict(type='text', text=rows[0][0].replace('b0', 'b₀'))
    if rows[0] == ['베어링 형식', '단열 베어링']:
        assert ''.join(rows[1][0].split()) == '앵귤러볼베어링'
        assert [''.join(t.split()) for t in scripts] == ['{F_{a}}over{F_{r}}LEQe', '{F_{a}}over{F_{r}}>e', 'e']
        assert rows[2] == ['접촉각', 'X', 'Y', 'X', 'Y'] and len(rows) == 5
        assert all(len(r) == 6 for r in rows[3:])
        return dict(type='table', caption='베어링 형식 · 단열 베어링 · 앵귤러볼 베어링',
                    rows=[['접촉각', 'X (Fa/Fr ≤ e)', 'Y (Fa/Fr ≤ e)', 'X (Fa/Fr > e)', 'Y (Fa/Fr > e)', 'e'], *rows[3:]])
    if rows[0] == ['INPUT', '', 'OUTPUT']:
        assert rows[1] == ['A', '', 'B', '→', 'AND', '', 'OR', '', 'XOR']
        assert [r[:2] for r in rows[2:]] == [['0', '0'], ['0', '1'], ['1', '0'], ['1', '1']]
        return dict(type='table', caption='INPUT → OUTPUT',
                    rows=[['A', 'B', 'AND', 'OR', 'XOR'], *rows[2:]])
    if len(rows) == len(rows[0]) == 1 and '고습, 체취 등의 냄새, CO2' in rows[0][0]:
        assert any(run.get('charPrIDRef') == '24' and ''.join(run.itertext()) == '2'
                   for run in root.iterfind('.//{*}run'))
        return dict(type='text', text=rows[0][0].replace('CO2', 'CO₂'))
    if len(rows) == len(rows[0]) == 1 and '1인당 이산화탄소 배출량' in rows[0][0]:
        assert any(run.get('charPrIDRef') == '25' and ''.join(run.itertext()) == '3'
                   for run in root.iterfind('.//{*}run'))
        return dict(type='text', text=rows[0][0].replace('m3/h', 'm³/h'))
    if rows[0] == ['구분', '너비', '길이']:
        assert [row[0] for row in rows[1:]] == ['경형', '일반형']
        return dict(type='table', caption='평행주차형식의 주차단위구획', rows=rows)
    if rows[0] == ['구분', '나이', '비고']:
        assert [row[0] for row in rows[1:]] == ['배우자', '부친', '모친', '장모', '아들', '딸']
        assert all(len(row) == 3 for row in rows)
        return dict(type='table', caption='부양가족 자료', rows=rows)
    if rows[0] == ['교육대상', '교육시간']:
        assert len(rows) == 3 and all(len(row) == 2 for row in rows)
        return dict(type='table', caption='작업내용 변경 시 교육', rows=rows)
    if rows[0][0] == '245' and len(rows) == 3:
        assert [row[0] for row in rows] == ['245', '(가)', '(나)']
        return dict(type='table', caption='통합서지용 레코드', rows=rows)
    if rows[0] == ['<표제면>', '<판권기>']:
        return dict(type='table', caption='자료의 정보원', rows=rows)
    if rows[0][0].strip().startswith('810 American literature'):
        assert len(rows) == 3 and all(len(row) == 1 for row in rows)
        return dict(type='table', caption='DDC 본표와 보조표', rows=rows)
    if rows[0][0].strip().startswith('360 법률'):
        assert len(rows) == 2 and all(len(row) == 1 for row in rows)
        return dict(type='table', caption='법학 분류와 표준구분표', rows=rows)
    if rows[0][:3] == ['Basi', '311', 'Lape']:
        assert len(rows) == 9 and all(len(row) == 6 for row in rows)
        return dict(type='table', caption='도서기호표', rows=rows)
    if '임업소득임업조수익' in rows[0][0]:
        # A two-row nested table with a shared horizontal border is a fraction.
        fraction, = [t for t in root.iterfind('.//{*}tbl') if len(t.findall('./{*}tr')) == 2]
        fields = [cell(row.find('./{*}tc')) for row in fraction.findall('./{*}tr')]
        assert fields == ['임업소득', '임업조수익'] and len(rows) == len(rows[0]) == 1
        return dict(type='text', text=rows[0][0].replace(''.join(fields), ' / '.join(fields)))
    if rows[0] == ['임분 '+letter for letter in 'ABCDE']:
        assert len(rows) == 2 and len(rows[1]) == 5
        return dict(type='table', caption='순환택벌 모식도', rows=rows)
    if rows[0][1:] == ['침엽수림', '활엽수림', '혼효림', '합계']:
        assert len(rows) == 5 and all(len(row) == 5 for row in rows)
        return dict(type='table', caption='임상 분류 오차행렬', rows=rows)
    if rows[0] == ['개발사업 유형', '권장달성목표', '세부내용']:
        assert [len(row) for row in rows] == [3, 3, 2, 3, 2]
        for i in (2, 4):
            rows[i].insert(0, rows[i-1][0])
        return dict(type='table', caption='생태면적률 적용기준', rows=rows)
    if algorithms and len(rows) > 1:
        if rows[0][0] == '배열':
            assert rows[0] == ['배열', '65', '40', '80', '15'] and len(rows[1]) == 2
            return dict(type='text', text='  '.join(rows[0]) + '\n' + ''.join(rows[1]))
        caption = {'분말 종류': '분말별 무게와 이익', '위치': '배열', '버킷 번호': '해시 테이블', '인덱스': '해시 테이블',
                   '초기 상태': '정렬 단계', '문자': '문자별 빈도수'}[rows[0][0]]
        assert all(len(row) == len(rows[0]) for row in rows)
        return dict(type='table', caption=caption, rows=rows)
    if accounting:
        if rows[0] == ['구분', '20×1년 말', '20×2년 말'] and rows[1][0] == '공정가치':
            return dict(type='table', caption='연도별 공정가치', rows=rows)
        if rows[0] == ['자산', '장부금액', '공정가치', '부채 및 자본', '장부금액', '공정가치']:
            assert len(rows) == 6 and all(len(row) == 6 for row in rows)
            return dict(type='table', caption='장부금액과 공정가치', rows=rows)
        if '기초 및 기말 재고자산' in xml:
            nested, = root.iterfind('.//{*}tbl')
            amounts = [[cell(c).strip() for c in tr.findall('./{*}tc')] for tr in nested.findall('./{*}tr')]
            assert amounts[0] == ['구분', '직접재료', '재공품', '제품']
            assert len(amounts) == 3 and all(len(row) == 4 for row in amounts)
            nested.clear()
            lines = [' '.join(''.join(p.itertext()).split()) for p in root.findall('./{*}tr/{*}tc/{*}subList/{*}p')]
            return [dict(type='text', text=lines[0]+'\n'), dict(type='table', caption='재고자산', rows=amounts),
                    dict(type='text', text='\n'+'\n'.join(lines[1:]))]
        if rows[0] == ['일자', '구분', '수량', '단가']:
            assert len(rows) == 6
            return dict(type='table', caption='상품 거래', rows=rows)
        if len(rows) == 1 and len(rows[0]) == 2 and '기초총자산' in rows[0][0]:
            assert all(len(v.splitlines()) == 4 for v in rows[0])
            pairs = list(zip(*(v.splitlines() for v in rows[0])))
            return dict(type='table', caption='총자산과 수익성', rows=[['항목', '수치'], *map(list, pairs)])
        if rows[0] == ['구분', '보조부문', '제조부문']:
            assert rows[1] == ['S1', 'S2', 'P1', 'P2'] and len(rows) == 5
            assert ''.join(rows[3][0].split()) == '서비스제공비율' and rows[3][1] == 'S1' and rows[4][0] == 'S2'
            return dict(type='table', caption='부문원가와 서비스 제공 비율',
                        rows=[['구분', '보조부문 S1', '보조부문 S2', '제조부문 P1', '제조부문 P2'],
                              rows[2], ['S1 서비스 제공 비율', *rows[3][2:]],
                              ['S2 서비스 제공 비율', *rows[4][1:]]])
        if rows[0] == ['구분', '기초', '기말'] and [v[0] for v in rows[1:]] == ['재공품', '제품']:
            return dict(type='table', caption='재고 잔액', rows=rows)
        if '매출채권' in xml and '소모품비' in xml:
            ledgers = []
            for tbl in root.iterfind('.//{*}tbl'):
                title, *entries = [[cell(c).strip() for c in tr.findall('./{*}tc')]
                                   for tr in tbl.findall('./{*}tr')]
                assert len(title) == 1 and all(len(row) == 2 for row in entries)
                ledgers.append(dict(type='table', caption=title[0],
                                    rows=[['차변', '대변'], *[row for row in entries if any(row)]]))
            assert [t['caption'] for t in ledgers] == ['매출채권', '소모품비']
            return ledgers
        if rows == [['']]:
            return dict(type='text', text='□')
        if len(rows) > 1:
            headers = [''.join(value.split()) for value in rows[0]]
            if headers == ['활동', '원가동인', '최대활동량', '총원가']:
                return dict(type='table', caption='활동별 원가', rows=rows)
            if headers == ['기초원가', '제품준비횟수', '기계작업시간', '검사수행횟수']:
                return dict(type='table', caption='제품 원가와 활동량', rows=rows)
            if headers == ['제조간접원가예산', '예정직접노무시간', '실제직접노무시간']:
                return dict(type='table', caption='제조간접원가 배부 자료', rows=rows)
            if headers[0] == '○기초원가' and len(rows) == 4:
                assert len(rows[0]) == 2 and '당기제품제조원가' in rows[-1][0]
                return dict(type='table', caption='제조원가 자료', rows=[['항목', '금액'], *rows])
            if headers == ['구분', '기초잔액', '기말잔액']:
                assert [row[0].strip() for row in rows[1:]] == ['자산', '부채']
                return dict(type='table', caption='자산·부채 잔액', rows=rows)
            if headers == ['계정과목', '수정전시산표잔액', '수정후시산표잔액']:
                assert len(rows) == 5 and all(len(row) == 3 for row in rows)
                return dict(type='table', caption='수정 전후 시산표', rows=rows)
            caption = {(5, 4): '원가자료', (3, 2): '생산량별 고정원가', (3, 3): '자본 변동',
                       (4, 3): '재무 자료', (5, 2): '생산 자료'}[len(rows), len(rows[0])]
            if caption == '생산 자료':
                assert rows[0][1].endswith('완성도 )')
                rows[0][1] = rows[0][1].replace('완성도 )', '완성도 □)')
            return dict(type='table', caption=caption, rows=rows)
    if rows in ([['1'], ['4']], [['1'], ['2']]):
        script = '{1} over {' + rows[1][0] + '}'
        tree = convert(script)
        return dict(type='equation', sourceScript=script, math=tree, label=math_label(tree))
    if scripts == list('ABF'):
        assert rows[:2] == [['입력', '출력'], ['', '', '']]
        assert [''.join(row) for row in rows[2:]] == ['000', '011', '101', '110']
        return dict(type='table', caption='진리표', rows=[['입력 A', '입력 B', '출력 F'], *rows[2:]])
    if scripts == list('ABCDF'):
        assert len(rows) == 17 and all(len(row) == 5 for row in rows)
        assert [''.join(row[:4]) for row in rows[1:]] == [format(i, '04b') for i in range(16)]
        return dict(type='table', caption='진리표', rows=[scripts, *rows[1:]])
    if rows == [['[NH4+]'], ['[NH3]']]:
        # The only visible border between these HWP cells is the fraction bar.
        return dict(type='text', text='[NH₄⁺] / [NH₃]')
    if len(rows) == 2 and rows[1] == ['폐수 시료의 부피']:
        assert len(rows[0]) == 1 and ''.join(rows[0][0].split()) == '희석수의부피＋폐수시료의부피'
        return dict(type='text', text=f'({rows[0][0]}) / ({rows[1][0]})')
    if '위험도(Risk)' in xml:
        fraction, = [t for t in root.iterfind('.//{*}tbl') if len(t.findall('./{*}tr')) == 2]
        numerator, denominator = [cell(row.find('./{*}tc')).strip() for row in fraction.findall('./{*}tr')]
        assert ''.join(numerator.split()) == '위해성(Hazard)×취약성(Vulnerability)' and denominator == '(가)'
        return dict(type='text', text=f'위험도(Risk) ＝ [{numerator}] / {denominator}')
    if len(rows) > 1:
        assert all(len(row) == len(rows[0]) for row in rows)
        return dict(type='table', caption={4:'릴레이션', 2:'빈 공간'}.get(len(rows[0]), '프로토콜' if len(rows)==3 else '프로세스'), rows=rows)
    if rows == [['(가)', '(나)', '(다)', 'TCP', '데이터', '…']]:
        return dict(type='text', text=' │ '.join(rows[0]))
    assert len(rows[0]) in (1, 2, 9)
    return dict(type='text', text='  '.join(rows[0]))


def industrial_formula(script):
    # Local 2025 uses attached font commands even within phase symbols.
    code = ''.join(script.replace('`', '').split())
    code = code.replace('rarrow', '→').replace('rm', '').replace('RM', '').replace('(it', '(')
    assert re.fullmatch(r'[A-Za-z0-9_{}()+→]+', code)
    result = chemistry_text(code)
    return result.replace('→', ' → ').replace('+', ' ＋ ')


def chemical_box(xml, local_industrial=False):
    # One-cell source boxes also contain styled formula fragments and inline equations.
    root = ET.fromstring(xml)
    if 'Prandtl' in xml and 'Biot' in xml:
        # In local 2024 item 19, the three fractions use nested two-row tables.
        fractions = root.findall('.//{*}tbl')
        assert len(fractions) == 3
        for fraction in fractions:
            cells = fraction.findall('./{*}tr/{*}tc')
            assert [c.get('borderFillIDRef') for c in cells] == ['13', '14']
            value = ' / '.join(''.join(c.itertext()) for c in cells)
            fraction.clear()
            ET.SubElement(fraction, root.tag.rsplit('}', 1)[0] + '}t').text = value
    if '총 내부에너지 변화' in xml:
        rows = [[''.join(c.itertext()).strip() for c in tr.findall('./{*}tc')]
                for tr in root.findall('./{*}tr')]
        assert len(rows) == 6 and all(len(row) == 4 for row in rows)
        assert [rows[2][1], rows[4][2], rows[5][3]] == ['(가)', '(나)', '(다)']
        for row in rows:
            for i, cell in enumerate(row):
                row[i] = re.sub(r'^(∆Ut|Q|W)([1-4]→[1-4]|cycle)$',
                                lambda m: m[1].replace('∆Ut', '∆Uᵗ') + '₍' +
                                m[2].translate(str.maketrans('1234', '₁₂₃₄')) + '₎', cell)
        return dict(type='table', caption='공정별 에너지 변화', rows=rows)
    assert len(root.findall('.//{*}tc')) == 1
    lines = []
    for paragraph in root.findall('.//{*}p'):
        parts = []
        for node in paragraph.iter():
            tag = node.tag.split('}')[-1]
            if tag == 't':
                parts.append(inline_text(node))
            elif tag == 'script':
                if local_industrial:
                    parts.append(industrial_formula(node.text))
                elif node.text == 'REL EXARROW':
                    parts.append(' ⇌ ')
                elif node.text.startswith('DELTA H'):
                    parts.append('  ΔH°₂₉₈')
                else:
                    value = math_label(convert(node.text)).replace('->', '→')
                    parts.append(value.replace('(1)/(2)', '½'))
        line = ''.join(parts).strip()
        for digit in '1234567890':
            line = line.replace('_('+digit+')', digit)
        line = re.sub(r'(?<=[CHOe])([0-9]+)', lambda m: m[1].translate(str.maketrans(
            '0123456789', '₀₁₂₃₄₅₆₇₈₉')), line)
        lines.append(line.replace('As4', 'As₄'))
    return dict(type='text', text='\n'.join(lines))


def chemistry_text(script):
    """Render the reviewed HWP chemistry notation in plain text, including table cells."""
    formula = script.replace('`', ' ')
    formula = re.sub(r'\b(?:rm|it)\b', '', formula)
    words = set(re.findall(r'\b[a-z]{3,}\b', formula))
    if words - {'amine', 'ketone', 'over', 'vert', 'log'}:
        raise ValueError('미검토 화학 명령 ' + script)
    formula = ''.join(formula.split())
    special = {
        'DELTAG^{o}': 'ΔG°',
        'K_{sp}=10^{-9.8}': 'Ksp = 10^(−9.8)',
        'm_{l}': 'mₗ', 'pi': 'π',
        'Pt(s)vertSn^{2+}(aq),Sn^{4+}(aq)DLINEAg^{+}(aq)vertAg(s)':
            'Pt(s) │ Sn²⁺(aq), Sn⁴⁺(aq) ‖ Ag⁺(aq) │ Ag(s)',
    }
    if formula in special:
        return special[formula]
    formula = formula.replace('EXARROW', ' ⇌ ').replace('TIMES', ' × ')
    formula = formula.replace('{1}over{2}', '½').replace('10^{-9.8}', '(10^(−9.8))')
    formula = formula.replace('{}^', '^').replace('-', '−')
    sub = str.maketrans('0123456789', '₀₁₂₃₄₅₆₇₈₉')
    sup = str.maketrans('0123456789+−m', '⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻ᵐ')
    formula = re.sub(r'_\{(\d+)\}', lambda m: m[1].translate(sub), formula)
    formula = re.sub(r'\^\{([0-9+−m]+)\}', lambda m: m[1].translate(sup), formula)
    formula = re.sub(r'(?<=[⁰¹²³⁴⁵⁶⁷⁸⁹])(?=[23][sp])', ' ', formula)
    if '{' in formula or '}' in formula or re.search('[A-Z]{5}', formula):
        raise ValueError('미검토 화학 수식 ' + script)
    return formula


def local_chemistry_2024(script):
    key = ''.join(script.replace('`', '').split())
    formulas = {
        'rmP_{rmH_{2}it}': 'P(H₂)', 'rmP_{rmN_{2}it}': 'P(N₂)',
        'under{rmP_{rmH_{2}it}': 'P(H₂)', '{under{rmP_{rmN_{2}itrm}it}}': 'P(N₂)',
        'rmTRIANGLE': 'Δ', 'Triangle': 'Δ', 'LEFT|TRIANGLErmGRIGHT|': '│ΔG│',
        'RELEXARROW': '⇌', 'RELEXARROW{k_{1}}{k_{-1}}': ' ⇌(정 k₁, 역 k₋₁) ',
        'RELrarrow{k_{2}}': ' ─(k₂)→ ', 'K_c': 'Kc', 'k_{1}': 'k₁', 'k_{2}': 'k₂',
        'k_{-1}': 'k₋₁', 'sp^2': 'sp²', 'pi': 'π', '{1}over{2}': '1/2', 'rmG': 'G', 'x': 'x',
    }
    return formulas[key] if key in formulas else chemistry_2025(script)


def chemistry_2025(script):
    key = ''.join(script.replace('`', '').split())
    formulas = {
        'rmDELTAitG': 'ΔG', 'rmDELTAitH': 'ΔH', 'rmDELTAitS': 'ΔS',
        'sp^3': 'sp³', '3d_xy': '3dₓᵧ',
        **{'{1}over{' + str(d) + '}': '1/' + str(d) for d in (10, 20, 30, 40)},
        'rmNO_{2}(itg)RELrarrow{ithnu}{}rmNO(itg)+rmO(itg)': 'NO₂(g) ─(hν)→ NO(g) ＋ O(g)',
        'rmO(itg)rm+O_{2}(itg)rarrowrmO_{3}(itg)': 'O(g) ＋ O₂(g) → O₃(g)',
        'rmSO_4{}^2-': 'SO₄²⁻', 'rmNO_{3}^-': 'NO₃⁻', 'rmClO_{4}^-': 'ClO₄⁻',
        'rmPO_{4}^3-': 'PO₄³⁻', 'rmCO_2': 'CO₂', 'rmO_3': 'O₃', 'rmXeF_2': 'XeF₂',
        'rmNO_2': 'NO₂', 'm_{s}': 'mₛ', 'rmNi^2+': 'Ni²⁺', 'TRIANGLEH': 'ΔH',
        'K_{c}': 'Kc', 'rmHNO_{2}(itaq)': 'HNO₂(aq)', 'rmH_{2}O(itl)': 'H₂O(l)',
        'rmH_{3}O^{+}(itaq)': 'H₃O⁺(aq)', 'rmNO_{2}^{-}(itaq)': 'NO₂⁻(aq)',
        'k[rmNO]^{2}[H_{2}]': 'k[NO]²[H₂]', 'k[rmNO_{2}]^{2}': 'k[NO₂]²',
        'rmN_{2}O_{2}(itg)+rmH_{2}(itg)REL->{k_{2}}{}rmN_{2}O(itg)+rmH_{2}O(itg)':
            'N₂O₂(g) ＋ H₂(g) ─(k₂)→ N₂O(g) ＋ H₂O(g)',
        'rmN_{2}O_{}(itg)+rmH_{2}(itg)REL->{k_{3}}{}rmN_{2}(itg)+rmH_{2}O(itg)':
            'N₂O(g) ＋ H₂(g) ─(k₃)→ N₂(g) ＋ H₂O(g)',
    }
    if key in formulas:
        return formulas[key]
    return chemistry_text(script.removeprefix('rm'))


def chemistry_2025_box(xml, image, styles):
    root = ET.fromstring(xml)
    if image.get('chemistry_2024') and root.get('rowCnt') == '2':
        header, values = [[''.join(c.itertext()).strip() for c in tr.findall('./{*}tc')]
                          for tr in root.findall('./{*}tr')]
        assert header == ['구분', '1차', '2차', '3차', '4차'] and values[0] == '이온화 에너지[kJmol-1]'
        return [dict(type='table', caption='이온화 에너지', rows=[header, ['이온화 에너지[kJ mol⁻¹]', *values[1:]]])]
    if root.get('rowCnt') == '5':
        rows = [[''.join(c.itertext()).strip() for c in tr.findall('./{*}tc')]
                for tr in root.findall('./{*}tr')]
        assert all(len(row) == 6 and not row[-1] for row in rows)
        assert all('under' in v for v in rows[0][1:5])
        assert [row[4] for row in rows[1:]] == ['0', '＋12', '－12', '＋12']
        nested = root.findall('.//{*}tbl')
        assert len(nested) == 3 and all([''.join(c.itertext()) for c in t.findall('./{*}tr/{*}tc')]
                                         == ['1', '2'] for t in nested)
        return [dict(type='table', caption='양자수', rows=[['구분', 'n', 'l', 'mₗ', 'mₛ'],
                *[row[:4] + [row[4].replace('12', '1/2')] for row in rows[1:]]])]
    if root.get('rowCnt') == '4':
        rows = [[''.join(c.itertext()).strip() for c in tr.findall('./{*}tc')]
                for tr in root.findall('./{*}tr')]
        assert rows[0][0] == '실험' and all(len(row) == 4 for row in rows)
        return [dict(type='table', caption='초기 농도와 반응속도', rows=rows)]
    assert root.get('rowCnt') == '1'
    parts = []
    for p in root.findall('./{*}tr/{*}tc/{*}subList/{*}p'):
        for run, node in ((run, node) for run in p.findall('./{*}run') for node in run):
            marks = styles[run.get('charPrIDRef')] if image.get('local_chemistry') else {}
            tag = node.tag.split('}')[-1]
            if tag == 't':
                parts.append(dict(type='text', text=inline_text(node).replace('\t', '  '), **marks))
            elif tag == 'equation':
                script = node.find('./{*}script').text
                render = local_chemistry_2024 if image.get('chemistry_2024') else chemistry_2025
                parts.append(dict(type='text', text=render(script), sourceScript=script))
            elif tag == 'ctrl' and node.find('./{*}colPr') is not None:
                continue
            elif tag == 'pic':
                ref, = [t.get('binaryItemIDRef') for t in node.iter() if t.get('binaryItemIDRef')]
                label = {2: '화학 반응식', 4: '전체반응', 5: '1단계 반응', 10: 'H₂O의 O에 밑줄',
                         11: 'Fe₂O₃의 O에 밑줄', 12: 'SO₂의 O에 밑줄', 13: '1단계 반응', 14: '2단계 반응',
                         16: '평형 반응과 평형상수', 17: 'ㄷ의 반응식', 18: '산 염기 반응식'}[int(ref[5:])]
                parts.append(dict(type='image', path=image['BinData/'+ref+'.tif'], alt=label))
            else:
                raise ValueError(tag)
        parts.append(dict(type='text', text='\n'))
    return parts[:-1]


def chemistry_box(xml):
    root = ET.fromstring(xml)

    def cell(c):
        lines = []
        for p in c.findall('./{*}subList/{*}p'):
            parts = []
            for node in p.iter():
                if node.tag.endswith('}script'):
                    parts.append(chemistry_text(node.text))
                elif node.tag.endswith('}t'):
                    parts.append(inline_text(node))
            lines.append(''.join(parts).strip().replace('s-1', 's⁻¹').replace('\t', '  '))
        return '\n'.join(lines)

    rows = [[cell(c) for c in row.findall('./{*}tc')] for row in root.findall('./{*}tr')]
    if len(rows) == 1:
        assert len(rows[0]) == 1
        return dict(type='text', text=rows[0][0])
    caption = {(2, 4): '동위원소 존재 비율', (4, 3): '초기 농도와 생성 속도'}[len(rows), len(rows[0])]
    assert all(len(row) == len(rows[0]) and all(row) for row in rows)
    return dict(type='table', caption=caption, rows=rows)


def economics_box(xml):
    root = ET.fromstring(xml)
    count = len(root.findall('./{*}tr'))
    if count in (4, 6):
        rows = []
        for tr in root.findall('./{*}tr'):
            row = []
            for c in tr.findall('./{*}tc'):
                parts = []
                for node in c.iter():
                    if node.tag.endswith('}t'):
                        parts.append(inline_text(node))
                    elif node.tag.endswith('}script'):
                        symbol = node.text.replace('`', '').strip()
                        assert symbol in ('X', 'Y')
                        parts.append(symbol)
                row.append(''.join(parts).strip())
            rows.append(row)
        if rows[0][0] in ('게임 A', '게임 B', '게임 C', '게임 D'):
            (title, col), strategies, (player, *first), second = rows
            assert (player, col) == ('갑', '을') and strategies == ['전략 1', '전략 2']
            assert [first[0], second[0]] == strategies and len(first) == len(second) == 3
            return [dict(type='table', caption=title,
                         rows=[[player+' ＼ '+col, *strategies], first, second])]
        if rows[0] == ['', 'X재', 'Y재']:
            assert rows[1] == ['생산량', '가격'] * 2
            headers = [''] + [good+' '+label for good in rows[0][1:] for label in rows[1][:2]]
            return [dict(type='table', caption='생산량 및 가격', rows=[headers, *rows[2:]])]
        assert rows[0] == ['생산량(개)', '한계수입(만 원)', '한계비용(만 원)']
        return [dict(type='table', caption='생산량별 한계수입과 한계비용', rows=rows)]
    if count == 3:
        result = table(xml)
        assert result['rows'][0] == ['', '통화정책', '재정정책']
        return [dict(result, caption='정책시차')]

    # Keep the labour table separate from its surrounding paragraph and inline blanks.
    parts = []
    for p in root.findall('./{*}tr/{*}tc/{*}subList/{*}p'):
        for item in p.findall('./{*}run/*'):
            tag = item.tag.split('}')[-1]
            if tag == 'tbl':
                if len(item.findall('./{*}tr')) == 3:
                    data = table(ET.tostring(item, encoding='unicode'))
                    assert data['rows'][0] == ['', '의류', '반도체']
                    parts.append(dict(data, caption='1단위 생산에 필요한 노동력'))
                else:
                    blank = ''.join(inline_text(t) for t in item.iterfind('.//{*}t')).strip()
                    assert blank in ('(가)', '(나)', '(다)')
                    parts.append(dict(type='text', text=' '+blank+' '))
            elif tag == 'equation':
                script = item.find('./{*}script').text
                tree = convert(script)
                parts.append(dict(type='equation', sourceScript=script, math=tree, label=math_label(tree)))
            elif tag == 't':
                parts.append(dict(type='text', text=inline_text(item).replace('\t', ' ')))
            else:
                raise ValueError('경제학개론 상자 요소 확인 필요 ' + tag)
        parts.append(dict(type='text', text='\n'))
    return parts[:-1]


def database_2024(n, prompt, options):
    """Restore table boundaries flattened by the binary HWP reader."""
    def grid(values, width):
        assert len(values) % width == 0
        return [values[i:i+width] for i in range(0, len(values), width)]

    def relation(caption, rows, **kw):
        return dict(type='table', caption=caption, rows=rows, **kw)

    if n == 7:
        labels = ('학생 N 소속 M 학과', '학생 N 수강 M 교과목', '교수 1 소속 N 학과', '교수 1 강의 N 교과목')
        for mark, label, option in zip('①②③④', labels, options):
            icon, = [t for line in option for t in line if t['type'] == 'image']
            icon['alt'] = mark+' '+label
    if n not in (6, 9, 10, 12, 13, 14, 15, 17, 20):
        return
    words = plain([prompt[1]]).split()
    if n == 6:
        assert words[:3] == ['Transaction', 'ID', 'Items']
        rows = [['Transaction ID', 'Items']]
        for word in words[3:]:
            if word.isdigit():
                rows.append([word, ''])
            else:
                rows[-1][1] = (rows[-1][1]+' '+word).strip()
        assert len(rows) == 6
        tables = [relation('장바구니', rows)]
    elif n == 9:
        assert words[:2] == ['레코드번호', '학생성적']
        tables = [relation(words[1], grid(words[:1]+words[2:], 4))]
    elif n == 10:
        tables = [relation('함수 종속', grid(words, 3))]
    elif n in (12, 14):
        split = 3
        assert words[:2] == (['Emp', 'Dep'] if n == 12 else ['고객', '주문'])
        rows = grid(words[2:], 5 if n == 12 else 6)
        key = dict(underlinedColumns=[0]) if n == 12 else {}
        tables = [relation(words[0], [r[:split] for r in rows], **key),
                  relation(words[1], [r[split:] for r in rows], **key)]
        if n == 12:
            operators = {'sigma': 'σ', 'rho': 'ρ', 'pi': 'π'}
            assert [t['text'] for t in prompt[2] if t['text'] in operators] == ['sigma', 'sigma', 'rho', 'pi']
            for token in prompt[2]:
                token['text'] = operators.get(token['text'], token['text'])
    elif n == 15:
        # Right relation starts one row higher and has one more data row.
        assert words[:6] == ['그룹', '학생', 'GID', 'Score', 'SID', 'GID']
        rows = grid(words[4:], 4)
        tables = [relation(words[1], [r[:2] for r in rows]),
                  relation(words[0], [words[2:4]]+[r[2:] for r in rows])]
    elif n == 17:
        assert words[:5] == ['순번', '수행한', '사용자', '수행한', 'SQL문']
        rows = [['순번', '수행한 사용자', '수행한 SQL문']]
        for sql in ' '.join(words[5:]).split(';')[:-1]:
            idx, user, query = sql.strip().split(' ', 2)
            rows.append([idx, user, query+';'])
        assert len(rows) == 6
        tables = [relation('권한 부여와 회수', rows)]
    else:
        tables = [relation(words[0], grid(words[1:], 3 if n == 13 else 6))]
    prompt[1:2] = [[t] for t in tables]
    if n in (9, 13, 15):
        for option in options:
            rows = grid(plain(option).split(), 3 if n == 15 else 2)
            option[:] = [[relation('비트맵' if n == 9 else '질의 결과', rows)]]


def database_box(xml, image, styles):
    """Read nested relations separately and keep the printed schedule coordinates."""
    root = ET.fromstring(xml)

    def cell(c):
        lines = []
        for para in c.findall('./{*}subList/{*}p'):
            parts = []
            for node in para.iter():
                tag = node.tag.split('}')[-1]
                if tag == 't':
                    parts.append(inline_text(node))
                elif tag == 'script':
                    parts.append(equation(node.text))
            lines.append(''.join(parts).replace('\t', '  ').strip())
        return '\n'.join(lines).strip()

    def grid(tbl):
        rows = [[''] * int(tbl.get('colCnt')) for _ in range(int(tbl.get('rowCnt')))]
        for c in tbl.findall('./{*}tr/{*}tc'):
            addr = c.find('./{*}cellAddr')
            rows[int(addr.get('rowAddr'))][int(addr.get('colAddr'))] = cell(c)
        return rows

    nested = root.find('.//{*}tbl')
    if image.get('database_2025'):
        scripts = [n.text for n in root.iterfind('.//{*}script')]
        if scripts:
            assert scripts == ['pi', 'sigma']
            tokens = []
            for run in root.iterfind('.//{*}run'):
                for node in run.iter():
                    if node.tag.endswith('}script'):
                        tokens.append(dict(type='text', text={'pi': 'π', 'sigma': 'σ'}[node.text]))
                    elif node.tag.endswith('}t') and node.text:
                        tokens.append(dict(type='text', text=inline_text(node), **styles[run.get('charPrIDRef')]))
            return tokens
        if nested is not None and nested.get('rowCnt') == '12':
            title, *data = grid(nested)
            assert title == ['R', ''] and data[0] == ['A', 'B']
            return [dict(type='table', caption='R', rows=data),
                    dict(type='text', text='\n'+cell(root.findall('./{*}tr/{*}tc')[1]))]
        rows = grid(root)
        first = rows[0][0]
        if first == 'R':
            assert rows[0] == ['R', '', '', 'S', ''] and len(rows) == 5
            return [dict(type='table', caption=rows[0][i], rows=[r[i:i+2] for r in rows[1:]])
                    for i in (0, 3)]
        if first in ('학생', '수강', '사원'):
            headers = root.findall('./{*}tr')[1].findall('./{*}tc')
            keys = [i for i, c in enumerate(headers) if any(
                styles[r.get('charPrIDRef')].get('underline') for r in c.iterfind('.//{*}run'))]
            return [dict(type='table', caption=first, rows=rows[1:], underlinedColumns=keys)]
        if first in ('Name', 'S', 'T'):
            return [dict(type='table', caption='질의 결과', rows=rows)]
        if first == '시간':
            assert rows[0] == ['시간', 'T1', 'T2']
            return [dict(type='table', caption='실행 순서', rows=rows)]
        if len(rows) == 2 and len(rows[0]) == 4:
            assert all(not r[0] and not r[2] for r in rows)
            return [dict(type='table', caption='잠금 연산', rows=[['(가)', '(나)'], *[r[1::2] for r in rows]])]
        assert len(rows) == 1 and len(rows[0]) == 1
        return [dict(type='text', text=first)]

    if nested is not None:
        titles, *rows = grid(nested)
        result = [dict(type='text', text='<릴레이션>')]
        headers = nested.findall('./{*}tr')[1].findall('./{*}tc')
        for start, title in enumerate(titles):
            if not title:
                continue
            end = rows[0].index('', start) if '' in rows[0][start:] else len(titles)
            keys = [col-start for col in range(start, end)
                    if any(styles[r.get('charPrIDRef')].get('underline')
                           for r in headers[col].iterfind('.//{*}run'))]
            t = dict(type='table', caption=title, rows=[row[start:end] for row in rows])
            if keys:
                t['underlinedColumns'] = keys
            result.append(t)
        return result
    pics = root.findall('.//{*}img')
    if pics:
        assert [pic.get('binaryItemIDRef') for pic in pics] == ['image3']
        return [dict(type='image', path=image['BinData/image3.TIF'], alt='사원 개체와 세 속성의 ERD')]
    rows = grid(root)
    if rows[0][0] in ('시간', 'S:'):
        return [dict(type='table', caption='실행 순서', rows=rows)]
    if rows[0][0] in ('고객번호', '제품번호'):
        return [dict(type='table', caption='질의 결과', rows=rows)]
    return [dict(type='text', text='\n'.join(v for row in rows for v in row if v))]


def statistics_equation(script, national_2024=False):
    # Keep HWP scripts intact. The shared converter handles fractions, indices and powers.
    if script.startswith('P`(X`` LEQ `x)= {cases'):
        assert script == ('P`(X`` LEQ `x)= {cases{0,~~~~~&x<0#{1} over {6} x,&0 LEQ x<2#'
                          '{1} over {2} ,&2 LEQ x<4#{1} over {6} x,&4 LEQ x<6#1,&x GEQ 6}}')
        return dict(type='text', sourceScript=script, text='P(X ≤ x) =\n  0,  x < 0\n  x/6,  0 ≤ x < 2'
                    '\n  1/2,  2 ≤ x < 4\n  x/6,  4 ≤ x < 6\n  1,  x ≥ 6')
    if script in ('{hat  beta  _{1}}', '{hat{beta  _{1}}} =2'):
        return dict(type='text', sourceScript=script, text='β̂₁' + (' = 2' if '=' in script else ''))
    if script.startswith('P(N=k)= {cases'):
        assert script == 'P(N=k)= {cases{{c} over {k!(10-k)!} LEFT ( {1} over {2} RIGHT )  ^{10} ,~~k=0,1, CDOTS ,10##`0,~~그``외}}'
        return dict(type='text', sourceScript=script,
                    text='P(N=k) =\n  c/[k!(10−k)!] × (1/2)¹⁰,  k=0,1,…,10\n  0,  그 외')
    if script == 'P(X<(다))':
        return dict(type='text', sourceScript=script, text=script)
    if script in ('{bar{X}} `', '{bar{x}}', '{hat{y}}  _{i}'):
        return dict(type='text', sourceScript=script,
                    text={'{bar{X}} `': 'X̄', '{bar{x}}': 'x̄', '{hat{y}}  _{i}': 'ŷᵢ'}[script])
    if script.startswith('P` LEFT ( LEFT | {bar{X}}'):
        assert script == 'P` LEFT ( LEFT | {bar{X}} - mu  RIGHT |  LEQ 0.2 RIGHT )  GEQ 0.9544'
        return dict(type='text', sourceScript=script, text='P(|X̄ − μ| ≤ 0.2) ≥ 0.9544')
    # Reserve unused single-letter atoms in this paper for HWP commands
    # outside the common parser's vocabulary. Replace them only in this tree.
    symbols = {'CUP': ('mo', '∪'), 'GEQ': ('mo', '≥'), 'CDOTS': ('mo', '⋯'),
               'chi': ('mi', 'χ'), 'Var': ('mi', 'Var'), 'Cov': ('mi', 'Cov'),
               '!=': ('mo', '≠'), '{bar{y}}': ('mi', 'ȳ'), '{hat{y}}': ('mi', 'ŷ')}
    atoms = {}
    symbols.update({'{bar{x}}': ('mi', 'x̄'), '{bar{X`}}': ('mi', 'X̄'), 'ldots': ('mo', '…'), 'LDOTS': ('mo', '…')})
    display = script.replace('sum_i=1^20', 'sum_{i=1}^{20}')
    display = re.sub(r'bar *([xy])', lambda m: '{bar{' + m[1] + '}}', display)
    display = display.replace('leq', 'LEQ').replace('geq', 'GEQ').replace('times', 'TIMES')
    if national_2024:
        symbols.update({'CAP': ('mo', '∩'), 'Corr': ('mi', 'Corr'), 'vert': ('mo', '∣'), 'cdots': ('mo', '⋯'),
                        'hatmu': ('mi', 'μ̂'), 'hatbeta': ('mi', 'β̂'), 'bar{X``}': ('mi', 'X̄'),
                        'bar{x}': ('mi', 'x̄'), 'bar{y}': ('mi', 'ȳ')})
        display = display.replace('hat{beta_1}', 'hatbeta_1').replace('e_i^2', '{e_i}^2')
        display = re.sub(r'hat\{\s*(mu|beta)\s*(_\{\d\}\s*)?\}', r'hat\1\2', display)
        display = display.replace('TIMESz', 'TIMES z').replace('overn', 'over n').replace('~', ' ')
        display = display.replace('x_1i', 'x_{1 i}').replace('x_2i', 'x_{2 i}').replace('ij', 'i j')
        display = display.replace('xx', 'x x').replace('yy', 'y y')
    for command, symbol in symbols.items():
        if command in display:
            alias = next(ch for ch in 'JQLRTUVWD' if ch not in display)
            atoms[alias] = list(symbol)
            display = display.replace(command, ' '+alias+' ')

    def restore(node):
        if node[0] == 'mi' and node[1] in atoms:
            return atoms[node[1]]
        return [restore(x) for x in node] if isinstance(node, list) else node

    tree = restore(convert(display))
    return dict(type='equation', sourceScript=script, math=tree, label=math_label(tree))


def statistics_2024_table(n, prompt):
    # Binary HWP flattened the rows and omitted the empty cells. Check
    # the nonempty runs in reading order before restoring the printed grid.
    line = prompt[1]
    cells = [t.get('text', t.get('label', '')).strip() for t in line]
    cells = [v for v in cells if v]
    if n == 8:
        caption, rows = '확률분포', [cells[:5], cells[5:]]
    elif n == 10:
        assert cells[:2] == ['과목', '성별']
        caption = '성별과 선호 과목'
        rows = [['과목 / 성별', *cells[2:5]], [cells[5], cells[6], '', cells[7]],
                [cells[8], '', '', cells[9]], cells[10:]]
    elif n == 11:
        caption, rows = '교통사고 건수와 해당일 수', [cells[:7], cells[7:]]
    elif n == 14:
        caption = '연령대별 스마트폰 과의존'
        rows = [cells[:2] + [' '.join(cells[2:5]), ' '.join(cells[5:8]), cells[8]],
                [cells[9]] + [' '.join(cells[i:i+2]) for i in range(10, 18, 2)], cells[18:]]
    elif n == 15:
        caption = '진열대 높이와 폭의 분산분석표'
        rows = [[*cells[:4], ''.join(cells[4:7])]]
        rows.extend([cells[i] + ' ' + cells[i+1], cells[i+2], '', '', ''] for i in (7, 10, 13))
        rows.extend([[cells[16], cells[17], '', '', ''], [cells[18], '', '', '', '']])
    else:
        assert n == 16
        caption = '다중선형회귀 분산분석표'
        rows = [[*cells[:4], ''.join(cells[4:7]), ''.join(cells[7:10])],
                [cells[10], cells[11], '', cells[12], cells[13], ' '.join(cells[14:16])],
                [cells[16], '', '', cells[17], '', ''], [cells[18], cells[19], '', '', '', '']]
    assert all(len(row) == len(rows[0]) for row in rows)
    assert ''.join(''.join(''.join(row).split()) for row in rows).replace('/', '') == ''.join(''.join(cells).split())
    prompt[1] = [dict(type='table', caption=caption, rows=rows,
                      sourceScripts=[t['sourceScript'] for t in line if 'sourceScript' in t])]


def statistics_box(xml):
    root = ET.fromstring(xml)

    def grid(tbl):
        rows = []
        for tr in tbl.findall('./{*}tr'):
            row = []
            for cell in tr.findall('./{*}tc'):
                pieces = []
                for node in cell.iter():
                    tag = node.tag.split('}')[-1]
                    if tag == 'script':
                        value = math_label(convert(node.text))
                        pieces.append(re.sub(r'^\((\d+)\)/\((\d+)\)$', r'\1/\2', value))
                    elif tag == 't':
                        pieces.append(inline_text(node))
                row.append(''.join(pieces).strip())
            rows.append(row)
        if normalize(rows[0][0]) == '신상품성별':
            rows[0][0] = '성별 / 신상품'
        if normalize(rows[0][0]) == 'XY':
            assert rows[0][1:] == ['-1', '1'] and [r[0] for r in rows[1:]] == ['-1', '0', '1']
            rows[0][0] = 'Y / X'
        if normalize(rows[0][0]) == '등급교수법':
            rows[0][0] = '교수법 / 등급'
        if normalize(rows[0][0]) == 'YX':
            rows[0][0] = 'X / Y'
        if len(rows) == 2 and len(rows[0]) == 1:
            assert [normalize(row[0]) for row in rows] == ['SSA×(나)', 'SSE×(가)']
            return dict(type='text', text='[SSA×(나)] / [SSE×(가)]')
        return dict(type='table', rows=rows, caption='통계 자료')

    if root.get('rowCnt') != '1':
        return [grid(root)]
    parts = []
    for p in root.findall('./{*}tr/{*}tc/{*}subList/{*}p'):
        for item in p.findall('./{*}run/*'):
            tag = item.tag.split('}')[-1]
            if tag == 'tbl':
                if item.get('rowCnt') == '1':
                    blank = ''.join(inline_text(t) for t in item.iterfind('.//{*}t')).strip()
                    assert blank in ('(가)', '(나)')
                    parts.append(dict(type='text', text=' '+blank+' '))
                else:
                    parts.append(grid(item))
            elif tag == 'equation':
                parts.append(statistics_equation(item.find('./{*}script').text))
            elif tag == 't':
                parts.append(dict(type='text', text=inline_text(item).replace('\t', ' ')))
            else:
                raise ValueError('통계학개론 상자 요소 확인 필요 ' + tag)
        parts.append(dict(type='text', text='\n'))
    return parts[:-1]


def blocks(source, prefix, image, styles, *, forestry=False, statistics=False, native_math=False, chemical=False, chemistry=False, accounting=False, economics=False, database=False, algorithms=False):
    result = []
    for paragraph in source:
        line = []
        for t in paragraph:
            if t['type'] == 'text':
                line.append(dict(type='text', text=t['text'].replace('\t', '  '), **styles[t['charStyle']]))
            elif t['type'] == 'equation' and native_math:
                script = t['sourceScript']
                if forestry:
                    # LEFT/RIGHT braces are visible grouping delimiters, unlike HWP argument braces.
                    script = script.replace('LEFT {', '(').replace('RIGHT }', ')').replace('^{mn}', '^{m n}')
                if statistics:
                    line.append(statistics_equation(script, image.get('statistics_2024')))
                    continue
                if economics and script == '{bar{Q  _{1} Q  _{2}}}':
                    line.append(dict(type='text', text='Q̅₁̅Q̅₂̅', sourceScript=script))
                    continue
                if chemistry and ' over ' not in script:
                    render = chemistry_2025 if image.get('chemistry_2025') else chemistry_text
                    if image.get('chemistry_2024'):
                        render = local_chemistry_2024
                    line.append(dict(type='text', text=render(script), sourceScript=script))
                    continue
                if chemical and script in ('dP/dx', 'du/dx', '{UNDER{``dP/dx``}', '{UNDER{``du/dx``}'):
                    value = 'dP/dx' if 'dP/dx' in script else 'du/dx'
                    line.append(dict(type='text', text=value, sourceScript=script,
                                     underline='UNDER' in script))
                    continue
                if chemical and script == 'eta  _{M} != 1':
                    line.extend([dict(type='text', text='η', sourceScript=script),
                                 dict(type='text', text='M', sub=True), dict(type='text', text=' ≠ 1')])
                    continue
                if chemical and script.startswith('{bar{M'):
                    assert script in ('{bar{M  _{n}}}', '{bar{M  _{w}}}')
                    line.append(dict(type='text', text='M̄', sourceScript=script))
                    line.append(dict(type='text', text=script[-4], sub=True))
                    continue
                if image.get('local_industrial') and script == 'rm S _{N} 1':
                    line.extend([dict(type='text', text='S', sourceScript=script),
                                 dict(type='text', text='N', sub=True), dict(type='text', text='1')])
                    continue
                if image.get('local_industrial'):
                    line.append(dict(type='text', text=industrial_formula(script), sourceScript=script))
                    continue
                if image.get('industrial_2024'):
                    key = ''.join(script.replace('`', '').split())
                    value = {'rmE_{red}^{o}': 'E°', 'rmSHE': 'SHE',
                             'rmA^{2+}(itaq)+2rme^-': 'A²⁺(aq) + 2e⁻', 'rmA(its)': 'A(s)',
                             'rmB^{+}(itaq)+rme^-': 'B⁺(aq) + e⁻', 'rmB(its)': 'B(s)',
                             '-1.6rmVvs.rmSHE': '−1.6 V vs. SHE',
                             '-0.2rmVvs.rmSHE': '−0.2 V vs. SHE'}[key]
                    if key == 'rmE_{red}^{o}':
                        line.append(dict(type='text', text=value, sourceScript=script))
                        line.append(dict(type='text', text='red', sub=True))
                    else:
                        line.append(dict(type='text', text=value, sourceScript=script))
                    continue
                if image.get('industrial_2025') and script in ('s', 'aq'):
                    line.append(dict(type='text', text=script, sourceScript=script))
                    continue
                if chemical and 'REL ->' in script:
                    assert script.count('REL ->') == 2 and 'k  _{1}' in script and 'k  _{2}' in script
                    line.append(dict(type='text', text='A ─(k₁)→ B ─(k₂)→ C', sourceScript=script))
                    continue
                if image.get('electronics_2025') and '{bar{A`B``}}' in script:
                    # A single bar spans the product, not two independent complements.
                    assert script in ('{bar{A`B``}}', 'A`B+ {bar{A`B``}}')
                    value = script.replace('{bar{A`B``}}', '¬(AB)').replace('`', '')
                    line.append(dict(type='text', text=value, sourceScript=script))
                    continue
                if (image.get('electronics_2025') or image.get('local_electronics_2024')) and ' ANGLE ' in script:
                    assert re.fullmatch(r'(?:0|10?) ANGLE -?\d+ *` *°', script)
                    value = script.replace(' ANGLE ', '∠').replace('`', '').replace(' ', '')
                    line.append(dict(type='text', text=value, sourceScript=script))
                    continue
                if script == '{bar{AB`}}':
                    line.append(dict(type='text', text='¬(AB)', sourceScript=script))
                    continue
                if native_math and '{bar{' in script and not image.get('chemical_2024'):
                    # Complement bars apply to individual inputs in the Boolean expressions.
                    value = re.sub(r'\{bar\{([ABCD])\}\}', r'\1̅', script.replace('`', '').replace(' ', ''))
                    assert re.fullmatch(r'[ABCD̅+·]+', value)
                    line.append(dict(type='text', text=value, sourceScript=script))
                    continue
                # Separate the rate constant and time in the first-order decay exponent.
                display = 'e ^{-k t}' if script.strip() == 'e  ^{-kt}' else script
                if script == 'TRIANGLE-TRIANGLE':
                    line.append(dict(type='text', text='Δ-Δ', sourceScript=script))
                    continue
                if script == 'rmmm':
                    line.append(dict(type='text', text='mm', sourceScript=script))
                    continue
                if image.get('local_design_2024'):
                    display = display.replace('hld', 'h l d').replace('bld', 'b l d')
                    display = display.replace('LEFT', '').replace('RIGHT', '')
                if image.get('local_structure_2024'):
                    display = display.replace('LITER', 'ell').replace('liter', 'ell')
                if image.get('structure_2024'):
                    key = ''.join(script.split())
                    value = {'varepsilon_t': 'εₜ', 'varepsilon_{t}': 'εₜ', 'LITER_{n}': 'ℓₙ',
                             'rho': 'ρ', 'rhoprime': 'ρ′', 'lambda_Delta': 'λ_Δ',
                             'f_ck': 'f_ck', 'f_cm': 'f_cm', 'E_{c}': 'E_c', 'f_{y}': 'f_y'}.get(key)
                    if key.startswith('lambda_') and '=' in key:
                        assert key.split('=')[0] in ('lambda_{DELTA}', 'lambda_Delta')
                        display = 'lambda _{DELTA} = ' + script.split('=')[1]
                    if key.startswith('8,500root'):
                        assert key in {'8,500root{3}of{' + str(x) + '}' for x in (30, 33, 34, 35)}
                        value = '8,500 ∛' + key[-3:-1]
                    if value:
                        parts = value.split('_')
                        line.append(dict(type='text', text=parts[0], sourceScript=script))
                        if len(parts) == 2:
                            line.append(dict(type='text', text=parts[1], sub=True))
                        continue
                if image.get('local_communications'):
                    if script == 'int _{- INF } ^{INF } {x(t)e ^{-j omega t} dt}':
                        line.extend([dict(type='text', text='∫', sourceScript=script),
                                     dict(type='text', text='−∞', sub=True),
                                     dict(type='text', text='∞', sup=True),
                                     dict(type='text', text=' x(t)e'),
                                     dict(type='text', text='−jωt', sup=True),
                                     dict(type='text', text=' dt')])
                        continue
                    if script == '[ rm bit/symbol]':
                        line.append(dict(type='text', text='[bit/symbol]', sourceScript=script))
                        continue
                    if 'AST' in script:
                        value = ''.join(script.split()).replace('AST', '∗').replace('LEFT', '').replace('RIGHT', '')
                        for i, digit in enumerate('₁₂₃', 1):
                            value = value.replace('h_{%d}' % i, 'h'+digit)
                        assert not re.search('[A-Z_{}]', value)
                        line.append(dict(type='text', text=value, sourceScript=script))
                        continue
                if image.get('chemical_2024'):
                    # Empty HWP spacing indices are invisible on the paper.
                    display = display.replace('{}_{}', '').replace('^{}', '')
                    display = display.replace('cD ', 'c D ').replace('betaT', 'beta T')
                    display = display.replace('avg', 'a v g').replace('bar{v}', 'vbar')
                if image.get('local_chemical_engineering'):
                    key = ''.join(script.replace('`', '').split())
                    value = {
                        'rm6CO_{2}+6H_{2}OrarrowC_{6}H_{12}O_{6}+6O_{2}': '6CO₂ ＋ 6H₂O → C₆H₁₂O₆ ＋ 6O₂',
                        'rmArarrowB': 'A → B', 'rmA->B': 'A → B',
                        'rmA+BRELEXARROW{itk_{1}rm}{itk_{-1}rm}rmC': 'A ＋ B ⇄(k₁, k₋₁) C',
                        'rmRELrarrow{itk_{2}rm}{}rmD': ' ─(k₂)→ D',
                        'rmA+Brarrow2C+D': 'A ＋ B → 2C ＋ D',
                        'ln2': 'ln 2', 'ln10': 'ln 10', 'rmDELTAitS': 'ΔS',
                    }.get(key)
                    if value:
                        line.append(dict(type='text', text=value, sourceScript=script))
                        continue
                    display = display.replace('–', '-')
                if image.get('local_electronics_2024'):
                    display = display.replace('wt', 'w t').replace('ON', 'O N').replace('CQ', 'C Q')
                    if display == 'under{``R _{L}``':
                        display += '}'
                if image.get('local_electrical_2024'):
                    code = ''.join(script.replace(chr(96), '').split())
                    if 'vec{' in code or 'dot{' in code or 'eff' in code:
                        values = {
                            '{vec{E}}=3{hat{a_{x}}}+2{hat{a_{y}}}+1{hat{a_{z}}}': 'E⃗＝3â_x＋2â_y＋1â_z',
                            '{vec{r}}=-3{hat{a_{x}}}': 'r⃗＝−3â_x',
                            '{vec{H}}=xyz{hat{a_{x}}}': 'H⃗＝xyz â_x', '{vec{J}}': 'J⃗',
                            '{dot{rmI}}': 'İ', '{dot{rmV}}': 'V̇', 'rmZ={dot{rmV}}over{dot{rmI}}': 'Z＝V̇ / İ',
                            'V_{effit}ANGLEtheta': 'Veff∠θ', 'I_{eff}ANGLEphi': 'Ieff∠φ',
                            'V_{eff}': 'Veff', 'I_{eff}': 'Ieff',
                            '{V_{eff}I_{eff}}over{2}ANGLE(theta-phi)': '(Veff Ieff / 2)∠(θ−φ)',
                            '{V_{eff}I_{eff}}over{2}': 'Veff Ieff / 2',
                            'V_{eff}I_{eff}cos(theta-phi)': 'Veff Ieff cos(θ−φ)'}
                        for part in re.split('(eff|_[xyz])', values[code]):
                            if part:
                                line.append(dict(type='text', text=part.lstrip('_'), sourceScript=script,
                                                 sub=part == 'eff' or part.startswith('_')))
                        continue
                    display = display.replace('triangle', 'DELTA')
                if image.get('local_electrical'):
                    code = ''.join(script.replace('`', '').split())
                    if 'dot' in code or 'TRIANGLE' in code:
                        value = {
                            '{dot{Z_{L}}}=R_{L}+jX_{L}': 'ŻL＝RL＋jXL',
                            '{dot{Z_{ab}}}': 'Żab', '{dot{Z_{1}}}=8+j6': 'Ż₁＝8＋j6',
                            '{dot{Z_{2}}}=24+j18': 'Ż₂＝24＋j18', '{dot{Z}}=16+j12': 'Ż＝16＋j12',
                            '{dot{Z_{L}}}': 'ŻL', 'TRIANGLE': 'Δ', 'TRIANGLE-TRIANGLE': 'Δ-Δ'
                        }[code]
                        for part in re.split('(L|ab)', value):
                            if part:
                                line.append(dict(type='text', text=part, sourceScript=script, sub=part in ('L','ab')))
                        continue
                    display = display.replace('th', 't h')
                if image.get('electrical_2024'):
                    code = ''.join(script.replace(chr(96), '').split())
                    if 'dot' in code:
                        value = {'{dot{V}}=100+j50': 'V̇ = 100 + j50', '{dot{I}}=4+j3': 'İ = 4 + j3'}[code]
                        line.append(dict(type='text', text=value, sourceScript=script))
                        continue
                    if display in ('R_{1', 'R_{2'):
                        display += '}'
                    if 'int ' in display:
                        pieces = re.split(r'- *int ', display.replace(chr(96), ' '))
                        assert not pieces[0].strip() and len(pieces) in (2, 3)
                        tree = ['mrow']
                        for piece in pieces[1:]:
                            lower, upper, integrand = re.fullmatch(
                                r'_[{](INF|a) *[}] *[\^][{]([ab])[}] *(.+)', piece.strip()).groups()
                            sign = ['msub', ['mo', '∫'], convert(lower)]
                            tree.extend([['mo', '−'], ['msup', sign, convert(upper)],
                                         convert(integrand.replace('dr}', 'd r}'))])
                        line.append(dict(type='equation', sourceScript=script, math=tree, label=math_label(tree)))
                        continue
                    display = display.replace('te ^', 't e ^')
                    display = display.replace('RLCs','R L C s').replace('LCs','L C s').replace('Ls','L s')
                if image.get('electronics_2024'):
                    code = ''.join(script.replace(chr(96), '').split())
                    if re.fullmatch(r'(summ|SUMm[{])[(][0-9,]+[)]', code):
                        value = 'Σm' + code[code.index('('):]
                        line.append(dict(type='text', text=value, sourceScript=script))
                        continue
                    labels = {'under{FㆍG': 'FㆍG', '{under{F+G}}': 'F+G', 'inf': '∞',
                              "r'_{e}": 'r′ₑ', 'beta_{rmDC}': 'β_DC'}
                    if code in labels:
                        line.append(dict(type='text', text=labels[code], sourceScript=script))
                        continue
                    display = {'under{R_L': 'R_L', 'under{P_L': 'P_L', 'V_{rmin}': 'V_{i n}',
                               '{V_{rmoutit}}over{V_{rminit}}': '{V_{o u t}} over {V_{i n}}'}.get(code, display)
                    display = display.replace('{rm cos}', 'cos').replace('ㆍ', '·')
                if image.get('electrical_2025'):
                    # The HWP choices for 6 omit a closing group in 5√3.
                    display = display.replace('5{sqrt3', '5 sqrt {3}').replace('ft', 'f t')
                    display = display.replace('TRIANGLE', 'DELTA')
                if image.get('electronics_2025') and display in ('under{``tau  _{1}``', 'under{``tau  _{2}``'):
                    display += '}'
                if image.get('design_2024'):
                    # The printed paper shows P and a fraction with denominator x₂ in item 7.
                    if display == '{P`':
                        display += '}'
                    if display == '{(x _{1} + x_2 )} overx _{2}':
                        display = '{(x _{1} + x_2 )} over {x _{2}}'
                    display = display.replace('{pr}', '{p r}')
                if image.get('wireless_2024'):
                    display = display.replace('am _{n}', 'a m _{n}')
                    if 'sinc' in script:
                        labels = {
                            'g(t) = {rm sinc} (it 2t)': 'g(t) = sinc(2t)',
                            'rm sinc it (t)= {cases{{sin( pi t)} over {pi t}&,``t != 0#1,&`````t=0}}':
                                'sinc(t) = { sin(πt)/(πt) (t ≠ 0),  1 (t = 0) }',
                        }
                        line.append(dict(type='text', text=labels[script], sourceScript=script))
                        continue
                if image.get('safety_2024'):
                    labels = {'sqrt {도수율 `TIMES` 강도율}': '√(도수율 × 강도율)',
                              'sqrt {도수율 `TIMES`연천인율}': '√(도수율 × 연천인율)',
                              '도수율 `TIMES` 강도율': '도수율 × 강도율',
                              '도수율 `TIMES` 연천인율': '도수율 × 연천인율'}
                    line.append(dict(type='text', text=labels[script], sourceScript=script))
                    continue
                if image.get('com_2024'):
                    if script == 'a != 0':
                        line.append(dict(type='text', text='a ≠ 0', sourceScript=script))
                        continue
                    display = display.replace('aX', 'a X')
                    if script == 'f _{c':
                        display += '}'
                if image.get('machine_2024') and 'sin LEFT' in display:
                    # In item 7 the four grouping braces before sine lack their final close.
                    assert display.count('{') == display.count('}') + 1 and display.endswith('RIGHT ]')
                    display += '}'
                if image.get('machines_2025'):
                    # Keep sourceScript intact. Interpret the aligned subscripts in 15,
                    # and close the final angle group in the phasor diagram in 19.
                    if script.strip() in ('mho', 'tilde {I_a }', 'tilde {V_s }'):
                        if script.strip() == 'mho':
                            line.append(dict(type='text', text='mho', sourceScript=script))
                        else:
                            symbol, index = ('Ĩ', 'a') if 'I_a' in script else ('Ṽ', 's')
                            line.extend([dict(type='text', text=symbol, sourceScript=script),
                                         dict(type='text', text=index, sub=True)])
                        continue
                    display = display.replace('_{eqalign{s#\n}}', '_{s}').replace('_{eqalign{#\n}}', '')
                    display = display.replace('N _{s} _{}', 'N _{s}').replace('times', 'TIMES')
                    if display == 'X _{s} I _{a} sin {theta':
                        display += '}'
                display = display.replace('{tl ^{2}}', '{t l ^{2}}')
                tree = convert(display.replace('_{out}', '_{o u t}').replace('_{in}', '_{i n}'))
                line.append(dict(type='equation', sourceScript=t['sourceScript'], math=tree, label=math_label(tree)))
            elif t['type'] == 'equation' and image.get('survey_2025'):
                script = t['sourceScript']
                if script.startswith('1 over '):
                    assert script[7:] in ('1,000', '5,000', '10,000', '15,000')
                    tree = ['mfrac', ['mn', '1'], ['mn', script[7:]]]
                    line.append(dict(type='equation', sourceScript=script, math=tree, label=math_label(tree)))
                else:
                    value = {'M`': 'M', 'N`': 'N', 'rm{bar{AQ}}': 'A̅Q̅'}[script]
                    line.append(dict(type='text', text=value, sourceScript=script))
            elif t['type'] == 'equation' and image.get('algo_2024'):
                script = t['sourceScript']
                key = ''.join(script.replace(chr(96), '').split())
                labels = {
                    'n_{0}': 'n₀', 'cBULLETg(n)': 'c ∙ g(n)', 'GEQ': '≥', 'LEQ': '≤',
                    'n^{3}+10~->~THETA(n^{3})': 'n³ + 10 → Θ(n³)',
                    'n^{2}+100n~rarrow~O(n^{3})': 'n² + 100n → O(n³)',
                    '4nlogn+2logn~rarrow~THETA(nlogn)': '4n log n + 2 log n → Θ(n log n)',
                    '2n^{2}+logn+1000~->~OMEGA(n^{2}logn)': '2n² + log n + 1000 → Ω(n² log n)',
                    'nTIMESn': 'n × n', '0LEQi': '0 ≤ i', 'jLEQn-1': 'j ≤ n − 1',
                    'C_{ij}=sum_{k=0}^{n-1}A_{ik}B_{kj}': 'Cᵢⱼ = ∑(k=0,…,n−1) Aᵢₖ Bₖⱼ',
                    'THETA(n^{2})': 'Θ(n²)', 'O(n^{2})': 'O(n²)', 'O(n^{3})': 'O(n³)',
                    'THETA(log_{2}n)': 'Θ(log₂ n)', 'THETA(nlog_{2}n)': 'Θ(n log₂ n)',
                    'T(n)=T({n}over{2})+c': 'T(n) = T(n/2) + c',
                    'T(n)=2T({n}over{2})+c': 'T(n) = 2T(n/2) + c',
                    'T(n)=2T({n}over{2})+n': 'T(n) = 2T(n/2) + n',
                }
                line.append(dict(type='text', text=labels[key] if key in labels else equation(key),
                                 sourceScript=script))
            elif t['type'] == 'equation':
                line.append(dict(type='text', text=equation(t['sourceScript'])))
            elif t['type'] == 'sourceObject' and t['objectType'] == 'tbl':
                xml = t['sourceXml']
                ids = re.findall('binaryItemIDRef="(.*?)"', xml)
                if statistics:
                    assert not ids
                    line.extend(statistics_box(xml))
                elif database:
                    line.extend(database_box(xml, image, styles))
                elif economics:
                    assert not ids
                    line.extend(economics_box(xml))
                elif image.get('chemistry_2025'):
                    line.extend(chemistry_2025_box(xml, image, styles))
                elif chemistry:
                    assert not ids
                    line.append(chemistry_box(xml))
                elif ids in (['image10'], ['image11']) and 'BinData/image10.TIF' in image:
                    alt = '(가) 두 D 래치와 인버터' if ids == ['image10'] else '(나) 클록과 입력 파형'
                    line.append(dict(type='image', path=image['BinData/'+ids[0]+'.TIF'], alt=alt))
                elif algorithms and ids == ['image4']:
                    line.append(dict(type='image', path=image['BinData/image4.tif'], alt='삽입 전 최대 힙'))
                elif image.get('local_industrial_2024') and not ids and len(ET.fromstring(xml).findall('./{*}tr')) == 2:
                    cells = ET.fromstring(xml).findall('./{*}tr/{*}tc')
                    assert [c.get('borderFillIDRef') for c in cells] == ['14', '15']
                    fraction = '/'.join(''.join(c.itertext()) for c in cells)
                    assert fraction in ('1/3', '2/3', '3/2')
                    line.append(dict(type='text', text=fraction))
                elif image.get('com_2024'):
                    # Item 15 splits the constellation across four single-cell frames.
                    a, b = [''.join(x.text.split()) for x in ET.fromstring(xml).iterfind('.//{*}script')]
                    f = '{1}over{sqrt{2}}'
                    coords = {('LEFT{LEFT('+f, f+'RIGHT)'): '{ (1/√2, 1/√2), ',
                              ('LEFT.LEFT(-'+f, f+'RIGHT)'): '(−1/√2, 1/√2), ',
                              ('LEFT(-'+f, '-'+f+'RIGHT)'): '(−1/√2, −1/√2), ',
                              ('LEFT('+f, '-'+f+'RIGHT)RIGHT}'): '(1/√2, −1/√2) }'}
                    line.append(dict(type='text', text=coords[a, b]))
                elif image.get('electrical_2025'):
                    # Two stacked single cells share the printed fraction bar.
                    cells = ET.fromstring(xml).findall('./{*}tr/{*}tc')
                    assert [c.get('borderFillIDRef') for c in cells] == ['13', '14']
                    num, den = [''.join(c.itertext()) for c in cells]
                    assert num == '1' and den in ('2', '3', '4')
                    line.append(dict(type='text', text=num + '/' + den))
                elif ids == ['image3'] and image.get('wireless_2025'):
                    line.append(dict(type='image', path=image['BinData/image3.tif'], alt='메시지 m(t)와 비교할 파형 (가), (나), (다)'))
                elif image.get('local_industrial') and ids:
                    assert ids in (['image2'], ['image7'], ['image8'])
                    line.append(dict(type='image', path=image['BinData/'+ids[0]+'.tif'], alt=image['alt']))
                elif chemical and ids:
                    assert ids == ['image2']
                    line.append(dict(type='image', path=image['BinData/image2.TIF'], alt=image['alt']))
                elif chemical:
                    line.append(chemical_box(xml, image.get('local_industrial')))
                elif ids:
                    assert ids == ['image3','image4','image5','image6']
                    for mark, member in zip('ㄱㄴㄷㄹ', ids):
                        line.extend([dict(type='text', text=mark+'.'),
                                     dict(type='image', path=image['BinData/'+member+'.tif'], alt=mark+' 그래프')])
                else:
                    box = table(xml, accounting, algorithms)
                    if isinstance(box, list):
                        line.extend(box)
                        continue
                    if box.get('text', '').startswith('｢관세법｣ 제30조(과세가격 결정의 원칙)'):
                        marked, = [''.join(run.itertext()) for run in ET.fromstring(xml).iterfind('.//{*}run')
                                   if styles[run.get('charPrIDRef')].get('underline')]
                        assert marked == '다음 각 호의 금액'
                        before, after = box['text'].split(marked)
                        line.extend([dict(type='text', text=before), dict(type='text', text=marked, underline=True),
                                     dict(type='text', text=after)])
                        continue
                    if box.get('text', '').startswith('HMAC('):
                        box['text'] = box['text'].replace('K+', 'K⁺')
                    line.append(box)
            elif t['type'] == 'image':
                alt = image['alt']
                if image.get('local_communications') and t['sourceMember'] == 'BinData/image2.tif':
                    alt = '원 안의 더하기 기호'
                line.append(dict(type='image', path=image[t['sourceMember']], alt=alt))
            else:
                raise ValueError('미검토 HWPX 요소')
        result.append(line)
    while result[0] and not result[0][0]['text'].strip():
        result[0].pop(0)
    if result[0].pop(0)['text'].strip() != prefix:
        raise ValueError('문항·선지 경계 오류')
    return result


def plain(lines):
    def text(t):
        if t['type'] == 'table':
            caption = '\n' + t['caption'] + '\n' if t['caption'] in ('매출채권', '소모품비', '사원', '부서', '제품', '주문', '고객', 'R', 'S', '학생', '수강', '게임 A', '게임 B', '게임 C', '게임 D') else ''
            return caption + '\n'.join(' '.join(row) for row in t['rows'])
        return t.get('text', t.get('label', t.get('alt')))
    return '\n'.join(''.join(map(text, line)).strip() for line in lines)


def native_graphs(r, folder, members, *, check_images):
    with zipfile.ZipFile(ROOT/r['sourceFile']) as z:
        for member in members:
            raw = z.read(member)
            im = Image.open(io.BytesIO(raw)).convert('RGB')
            buf = io.BytesIO()
            im.save(buf, format='WEBP', lossless=True)
            assert im.tobytes() == Image.open(buf).convert('RGB').tobytes()
            data = buf.getvalue()
            digest = hashlib.sha256(data).hexdigest()
            path = folder+digest+'.webp'
            dest = ROOT/'mobile/content'/path
            if check_images or dest.exists():
                if dest.read_bytes() != data:
                    raise ValueError('원본 그림 불일치 '+path)
            else:
                dest.parent.mkdir(parents=True, exist_ok=True)
                dest.write_bytes(data)
            yield dict(path=path, sourceFile=r['sourceFile'], sourceSha256=r['sourceSha256'],
                       reviewedAt=r['checkedAt'], sourceCropPixels=[0,0,*im.size],
                       sha256=digest, bytes=len(data), width=im.width, height=im.height,
                       sourceMember=member, sourceMemberSha256=hashlib.sha256(raw).hexdigest(),
                       lossless=True, resized=False)


def journal_options(xml, number):
    groups = []
    for row in ET.fromstring(xml).findall('./{*}tr'):
        mark, debit, amount, gap, credit, other = [
            ''.join(inline_text(t) for t in c.iterfind('.//{*}t')).strip()
            for c in row.findall('./{*}tc')]
        assert not gap and amount == other and debit and credit
        if mark:
            assert mark == '①②③④'[len(groups)]
            groups.append([])
        else:
            assert number == 1 and len(groups) == 4
        groups[-1].append([dict(type='text', text=f'{debit} {amount}    {credit} {other}')])
    assert list(map(len, groups)) == [1, 1, 1, 2 if number == 1 else 1]
    return groups


def media_places(prompt, options):
    media = [dict(path=t['path'], alt=t['alt'], target='prompt', optionIndex=None, afterParagraph=i)
             for i, line in enumerate(prompt) for t in line if t['type'] == 'image']
    media.extend(dict(path=t['path'], alt=t['alt'], target='option', optionIndex=index, afterParagraph=i)
                 for index, option in enumerate(options) for i, line in enumerate(option)
                 for t in line if t['type'] == 'image')
    return media


def hwpx_paper(r, name, *, extract_root=ROOT, check_images=False):
    folder = "images/{examType}/{year}/{subjectId}/".format(**r)
    binary = r['format'] == 'hwp'
    if binary:
        from hwp import extract_hwp
        draft = extract_hwp(extract_root/r['sourceFile'], extract_root)
    else:
        draft = extract_hwpx(extract_root/r['sourceFile'], extract_root)
    verified(r['stagingFile'], r['stagingSha256'])
    queue = folder == 'images/local/2024/computer/'
    expected = ['option-boundary-review-required:9'] if queue else []
    journals = folder == 'images/local/2025/accounting/'
    beam = folder == 'images/national/2025/structure/'
    if beam:
        expected = ['option-boundary-review-required:20']
    industrial_2024 = folder == 'images/national/2024/industrialchemistry/'
    library_table = folder == 'images/local/2024/libraryorganization/'
    if industrial_2024 or library_table:
        expected = ['option-boundary-review-required:8']
    if folder == 'images/national/2024/counseling/':
        expected = ['option-boundary-review-required:6']
    if journals:
        expected = ['option-boundary-review-required:1', 'option-boundary-review-required:10']
    joined, embedded = (r.get('layout', {}).get(k, []) for k in ('joined', 'embedded'))
    if joined or embedded or r.get('layout', {}).get('choices'):
        assert not expected
        expected = ['question-boundary-review-required'] if joined else []
        expected += [f"option-boundary-review-required:{n}" for n in
                     sorted(embedded + [c['number'] for c in [*joined, *r['layout'].get('choices', [])]])]
    assert draft == read(r['stagingFile']) and draft['issues'] == expected
    draft['questions'] = join_numbered(draft['questions'], joined)
    assert [q['number'] for q in draft['questions']] == NUMBERS
    styles = {}
    for xml in draft['charStylesXml']:
        style = ET.fromstring(xml)
        marks = {}
        if style.find('./{*}subscript') is not None:
            marks['sub'] = True
        if style.find('./{*}supscript') is not None:
            marks['sup'] = True
        if any(u.get('type') != 'NONE' for u in style.findall('./{*}underline')):
            marks['underline'] = True
        styles[style.get('id')] = marks
    figures = []
    pending = {p['number'] for p in r.get('pending', [])}
    dropped = pending | set(r.get('layout', {}).get('fragments', []))
    for a in draft['imageCandidates']:
        if a['placements'] and all(t['number'] in dropped for t in a['placements']):
            continue
        if binary:
            raw = (extract_root/a['originalFile']).read_bytes()
        else:
            with zipfile.ZipFile(ROOT/r['sourceFile']) as z:
                raw = z.read(a['sourceMember'])
        assert hashlib.sha256(raw).hexdigest() == a['sourceMemberSha256']
        data = verified(a['optimizedFile'], a['sha256']).read_bytes()
        with Image.open(io.BytesIO(raw)) as original, Image.open(io.BytesIO(data)) as optimized:
            crop = original.crop(a['cropPixels'])
            assert crop.size == optimized.size and crop.convert('RGB').tobytes() == optimized.convert('RGB').tobytes()
        path = folder+a['sha256']+'.webp'
        dest = ROOT/'mobile/content'/path
        if check_images or dest.exists():
            if dest.read_bytes() != data:
                raise ValueError('원본 그림 불일치 '+path)
        else:
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(data)
        figures.append(dict(path=path, sourceFile=r['sourceFile'], sourceSha256=r['sourceSha256'],
                            reviewedAt=r['checkedAt'], sourceCropPixels=a['cropPixels'],
                            **{k: a[k] for k in ('sha256','bytes','width','height','sourceMember',
                                                 'sourceMemberSha256','lossless','resized')}))
    if folder == 'images/local/2025/computer/':
        figures.extend(native_graphs(r, folder, [f'BinData/image{i}.tif' for i in range(3, 7)], check_images=check_images))
    if folder == 'images/national/2026/industrialchemistry/':
        figures.extend(native_graphs(r, folder, ['BinData/image2.TIF'], check_images=check_images))
    if folder == 'images/national/2026/database/':
        figures.extend(native_graphs(r, folder, ['BinData/image3.TIF'], check_images=check_images))
    if r['year'] == 2026 and r['subjectId'] == 'electronics':
        figures.extend(native_graphs(r, folder, ['BinData/image10.TIF', 'BinData/image11.TIF'], check_images=check_images))
    if folder == 'images/national/2025/algorithms/':
        figures[2:2] = list(native_graphs(r, folder, ['BinData/image4.tif'], check_images=check_images))
    if folder == 'images/national/2025/wireless/':
        figures.extend(native_graphs(r, folder, ['BinData/image3.tif'], check_images=check_images))
    if folder == 'images/national/2025/chemistry/':
        members = [f'BinData/image{i}.tif' for i in (2, 4, 5, 10, 11, 12, 13, 14, 16, 17, 18)]
        figures.extend(native_graphs(r, folder, members, check_images=check_images))
        figures.sort(key=lambda a: int(re.search(r'image(\d+)', a['sourceMember'])[1]))
    local_industrial = folder == 'images/local/2025/industrialchemistry/'
    if local_industrial:
        members = [f'BinData/image{i}.tif' for i in (2, 7, 8)]
        figures.extend(native_graphs(r, folder, members, check_images=check_images))
        figures.sort(key=lambda a: int(re.search(r'image(\d+)', a['sourceMember'])[1]))
    paths = {a['sourceMember']: a['path'] for a in figures}
    paths['local_industrial'] = local_industrial
    paths['wireless_2025'] = folder == 'images/national/2025/wireless/'
    paths['design_2024'] = folder == 'images/national/2024/design/'
    paths['wireless_2024'] = folder == 'images/national/2024/wireless/'
    paths['safety_2024'] = folder == 'images/national/2024/safety/'
    paths['algo_2024'] = folder == 'images/national/2024/algorithms/'
    paths['com_2024'] = folder == 'images/local/2024/communications/'
    paths['machine_2024'] = folder == 'images/national/2024/machine/'
    paths['industrial_2024'] = industrial_2024
    paths['industrial_2025'] = folder == 'images/national/2025/industrialchemistry/'
    paths['chemistry_2024'] = folder == 'images/local/2024/chemistry/'
    paths['local_chemistry'] = paths['chemistry_2024'] or folder == 'images/local/2025/chemistry/'
    paths['chemistry_2025'] = paths['local_chemistry'] or folder == 'images/national/2025/chemistry/'
    paths['survey_2025'] = folder == 'images/local/2025/cadastralsurvey/'
    paths['structure_2024'] = folder == 'images/national/2024/structure/'
    paths['local_communications'] = folder == 'images/local/2025/communications/'
    paths['local_structure_2024'] = folder == 'images/local/2024/structure/'
    paths['local_industrial_2024'] = folder == 'images/local/2024/industrialchemistry/'
    paths['local_design_2024'] = folder == 'images/local/2024/design/'
    paths['chemical_2024'] = folder == 'images/national/2024/chemicalengineering/'
    paths['local_chemical_engineering'] = folder == 'images/local/2025/chemicalengineering/'
    paths['local_electronics_2024'] = folder == 'images/local/2024/electronics/'
    paths['local_electrical_2024'] = folder == 'images/local/2024/electrical/'
    paths['local_electrical'] = folder == 'images/local/2025/electrical/'
    paths['statistics_2024'] = folder == 'images/national/2024/statisticsintro/'
    paths['electrical_2024'] = folder == 'images/national/2024/electrical/'
    paths['electrical_2025'] = folder == 'images/national/2025/electrical/'
    paths['electronics_2024'] = folder == 'images/national/2024/electronics/'
    paths['electronics_2025'] = folder == 'images/national/2025/electronics/'
    paths['machines_2025'] = folder == 'images/national/2025/machines/'
    paths['database_2025'] = folder == 'images/national/2025/database/'
    paths['alt'] = {
        'images/national/2025/chemicalengineering/': '전달함수 G₁~G₅로 구성된 음의 피드백 블록선도',
        'images/national/2025/wireless/': '(가) 입력 정현파와 (나) 변조된 펄스열',
        'images/national/2025/database/': '직원과 과제의 할당 관계',
        'images/national/2026/database/': '3단계 스키마와 사상 관계',
        'images/national/2026/network/': 'ESP 터널 모드의 헤더와 보호 범위 (가)~(다)',
        'images/local/2024/construction/': '중앙의 보 위로 지붕 경사를 따라 서까래가 나란히 드러난 실내 천장',
        'images/local/2024/computer/': '선형 큐',
        'images/national/2026/security/': '블록 암호 복호화 원본 그림',
        'images/national/2025/computer/': '소켓 호출 순서',
        'images/local/2025/computer/': '중위 순회 이진 트리',
        'images/local/2025/food/': '벼의 뿌리와 종자 위치를 나타낸 그림 (가)~(다)',
        'images/local/2025/security/': 'Base64 부호화 표',
    }.get(folder)
    rows = []
    forestry = r['subjectId'] == 'management' and (r['year'] == 2025 or folder == 'images/local/2024/management/')
    flags = dict(forestry=forestry, statistics=r['subjectId'] == 'statisticsintro',
                 algorithms=r['subjectId'] == 'algorithms',
                 database=r['subjectId'] == 'database', economics=r['subjectId'] == 'economicsintro',
                 native_math=beam or folder in ('images/national/2024/structure/', 'images/local/2024/structure/') or folder in ('images/local/2024/communications/', 'images/local/2025/communications/') or folder in ('images/local/2025/structure/', 'images/local/2023/structure/') or forestry or r['subjectId'] in MATH_SUBJECTS, chemical=r['subjectId'] in CHEMICAL_SUBJECTS,
                 chemistry=r['subjectId'] == 'chemistry', accounting=r['subjectId'] in ('accounting', 'accountingprinciples'))
    included = [q for q in draft['questions'] if q['number'] not in pending]
    assert len(included) == len(r['solutions'])
    reviewed = Layout(r, styles, paths) if 'layout' in r else None
    if reviewed:
        reviewed.native(draft['nativeObjects'])
    for q, s in zip(included, r['solutions']):
        assert q['number'] == s['number']
        n = q['number']
        if reviewed:
            prompt, options = reviewed.question(q, plain)
            rows.append(civil.make_record(r, name, n, s, plain(prompt), list(map(plain, options)), prompt,
                                          options, media_places(prompt, options), pending))
            continue
        if r['subjectId'] in ('accountingprinciples', 'accounting') and r['year'] == 2025 and r['examType'] == 'national':
            # In some HWP runs the period is styled as the first character of the stem.
            first = q['promptBlocks'][0]
            if first[0]['text'].strip() == str(n) and first[1]['text'].startswith('.\t'):
                first[0]['text'] += '.'
                first[1]['text'] = first[1]['text'][1:]
        if folder == 'images/national/2024/counseling/' and n == 6:
            # The two headings and all four rows share the same HWP paragraph.
            row = q['promptBlocks'][1]
            starts = [i for i, token in enumerate(row) if token.get('text') in list('①②③④')]
            assert not q['options'] and [row[i]['text'] for i in starts] == list('①②③④')
            assert [t['text'] for t in row[:starts[0]] if t['text'].strip()] == ['이론', '상담전략']
            q['promptBlocks'][1] = row[:starts[0]]
            q['options'] = [dict(number=i, blocks=[row[a:b]])
                            for i, (a, b) in enumerate(zip(starts, starts[1:] + [len(row)]), 1)]
        if folder == 'images/local/2025/construction/' and n == 16:
            first = q['promptBlocks'][0]
            assert first[0]['text'] == '16.\t｢' and first[1]['text'].startswith('주택법｣')
            first[0]['text'] = '16.'
            first[1]['text'] = '｢' + first[1]['text']
        if folder == 'images/local/2025/libraryorganization/' and n in (13, 15, 19):
            title, = [t for line in q['promptBlocks'] for t in line if '\U000f0854' in t.get('text', '')]
            assert title['text'].count('\U000f0855') == 1
            title['text'] = title['text'].replace('\U000f0854', '『').replace('\U000f0855', '』')
        if folder == 'images/national/2024/landscapeplan/' and n in (14, 18):
            blocks_with_titles = [q['promptBlocks']] if n == 18 else [o['blocks'] for o in q['options'][:2]]
            for group in blocks_with_titles:
                marks = [t for line in group for t in line if t.get('text') in ('\U000f0854', '\U000f0855')]
                assert [t['text'] for t in marks] == ['\U000f0854', '\U000f0855']
                marks[0]['text'], marks[1]['text'] = '『', '』'
        if (r['subjectId'], r['year'], n) == ('landscapeplan', 2025, 20):
            citation = q['promptBlocks'][1][1]
            title = '\U000f0854대동사강\U000f0855'
            assert citation['sourceXml'].count(title) == 1
            citation['sourceXml'] = citation['sourceXml'].replace(title, '『대동사강』')
        if (r['subjectId'], r['year'], n) == ('landscapeplan', 2026, 19):
            first = q['promptBlocks'][0]
            assert (ord(first[3]['text']), ord(first[5]['text'])) == (0xf0854, 0xf0855)
            first[3]['text'], first[5]['text'] = '『', '』'
        if r['year'] == 2025 and r['subjectId'] == 'systemsecurity' and n in (2, 13):
            first = q['promptBlocks'][0]
            assert first[0]['text'].strip() == str(n) and first[1]['text'].startswith('.')
            first[0]['text'] += '.'
            first[1]['text'] = first[1]['text'][1:]
        if r['year'] == 2026 and r['subjectId'] in ('network', 'systemsecurity'):
            first = q['promptBlocks'][0]
            if r['subjectId'] == 'network' and n == 17:
                # HWP private-use double corner brackets.
                assert (first[1]['text'], first[3]['text']) == ('\U000f0854', '\U000f0855')
                first[1]['text'], first[3]['text'] = '『', '』'
            if (r['subjectId'], n) in (('network', 18), ('systemsecurity', 15)):
                assert first[0]['text'] == str(n) and first[1]['text'].startswith('.')
                first[0]['text'] += '.'
                first[1]['text'] = first[1]['text'][1:]
        if library_table and n in (1, 4, 6, 7, 9, 10):
            # HWP encodes the title brackets in the supplementary private-use area.
            for group in [q['promptBlocks'], *[o['blocks'] for o in q['options']]]:
                for line in group:
                    for token in line:
                        for key in ('text', 'sourceXml'):
                            if key in token:
                                token[key] = token[key].translate({0xf0854: '『', 0xf0855: '』'})
        if library_table and n == 8:
            # Each row of the source table pairs a title with its DDC notation.
            assert not q['options']
            indent, obj = q['promptBlocks'].pop()
            assert not indent['text'].strip() and obj['objectType'] == 'tbl'
            grid = [[''.join(c.itertext()) for c in tr.findall('./{*}tc')]
                    for tr in ET.fromstring(obj['sourceXml']).findall('./{*}tr')]
            assert grid[0] == ['', '서명', '분류기호 조합'] and len(grid) == 5
            entries = []
            for mark, (label, title, notation) in zip('①②③④', grid[1:]):
                assert mark == label and ord(title[0]) == 0xf0854 and ord(title[-1]) == 0xf0855
                entries.append([[dict(type='text', text='『'+title[1:-1]+'』')],
                                [dict(type='text', text=notation)]])
        if journals and n in (1, 10):
            # The last table stores the choices, including a continuation row for entry ④.
            assert not q['options']
            indent, obj = q['promptBlocks'].pop()
            assert not indent['text'].strip() and obj['objectType'] == 'tbl'
            entries = journal_options(obj['sourceXml'], n)
        if beam:
            paths['alt'] = {8: '등분포하중을 받는 내민보', 11: '절점 B와 C에 힘이 작용하는 트러스',
                            15: '보 단면과 변형률 분포', 17: '두 하중 조건의 캔틸레버보 처짐',
                            20: '단순보와 전단력도 및 휨모멘트도'}.get(n)
        if local_industrial:
            paths['alt'] = {11: '폴리프로필렌의 두 입체 구조', 19: '바이오에탄올 공정의 네 단계',
                            20: 'E2 반응의 반응물과 시약'}.get(n)
        if folder == 'images/local/2025/electronics/':
            paths['alt'] = {6: '다이오드와 연산증폭기의 연결', 10: '입력 파형과 다이오드 회로',
                            13: '트랜지스터와 저항의 배치', 15: '위상동기루프 구성도',
                            16: '연산증폭기의 두 입력단과 저항', 18: '전류원과 부하가 연결된 연산증폭기',
                            19: '교류 전원과 부하 임피던스', 20: '논리 게이트의 연결'}.get(n)
        if paths['survey_2025']:
            paths['alt'] = {18: '선분 PQ로 나눈 삼각형의 넓이와 변의 길이', 20: '필지 경계점 A, B, C, D의 좌표'}.get(n)
        if paths['local_communications']:
            paths['alt'] = {18: '병렬 경로와 직렬 블록의 연결', 19: '이산 랜덤변수의 값별 확률'}.get(n)
        if paths['local_chemical_engineering']:
            paths['alt'] = {5: '다공성 촉매 입자에서 A가 B로 바뀌는 일곱 단계',
                            14: '속도구배와 전단응력의 관계를 나타낸 그래프 A~D'}.get(n)
        if paths['local_electronics_2024']:
            paths['alt'] = {3: '비반전 증폭기의 5 kΩ 귀환과 1 kΩ 접지 저항, 출력단의 두 3 kΩ 분압기',
                            4: '베이스와 컬렉터로 들어가고 이미터로 나오는 세 전류',
                            6: '0.5 V를 받는 전압 팔로어 뒤에 1 kΩ 입력과 2 kΩ 귀환의 반전 증폭기',
                            7: '두 입력이 모두 양인 합산점과 순방향 A, 귀환 B',
                            8: '컬렉터와 접지 사이 병렬 R과 L, 접지와 베이스 사이 (가), 컬렉터와 베이스 사이 (나)',
                            9: 'A를 두 입력으로 받는 NOR와 B를 두 입력으로 받는 NAND의 출력을 NOR에 연결한 회로',
                            11: '10 V에서 200 kΩ을 거쳐 베이스, 1 kΩ을 거쳐 컬렉터로 연결되고 이미터는 접지된 회로',
                            12: '진폭 8 V 정현파와 다이오드 두 개, 1 kΩ 저항 세 개로 된 브리지의 중앙 저항 양단 출력',
                            14: '2초에 10 V, 6초에 −10 V인 삼각파와 12 μF 입력, 50 kΩ 귀환의 연산증폭기',
                            16: '2 mA 전류원과 3 V 전압원 사이의 부하 및 4, 6, 3 kΩ 저항망',
                            17: '왼쪽 20 V와 4, 1 Ω, 가운데 아래 방향 3 A, 오른쪽 3, 5, 2 Ω 직렬 가지',
                            19: '5 V와 접지 사이에 PMOS와 NMOS를 직렬로 연결하고 게이트를 공통 입력으로 사용',
                            20: '다이오드 뒤에 C와 R을 병렬로 연결한 회로와 주기 T, 리플 전압이 표시된 출력'}.get(n)
        if paths['local_electrical_2024']:
            paths['alt'] = {2: '3 A 전류원 양단에 10 Ω 두 개, 상단 5 Ω 뒤에 10 Ω 한 개와 직렬 5 Ω 두 개가 병렬인 회로',
                            5: '거리 d만큼 떨어진 두 평행도선 A와 B, A의 전류는 +z 방향',
                            6: '원환 자성체에 500회 감은 코일과 0.3 A 전류 방향',
                            7: '두 정현파의 영점 사이 각 θ와 가로축상의 구간 A',
                            8: '실수부 4, 허수부 3, 위상각 36.9°의 임피던스',
                            11: '왼쪽 3 A 전류원, 오른쪽 20 V 전압원, 각 10 Ω인 저항 세 개와 오른쪽 방향 전류 I',
                            14: '10 Ω과 j10 Ω의 병렬회로 및 R과 jX의 직렬 등가회로',
                            15: '길이 L, 간격 d인 평행판 사이가 진공인 경우와 오른쪽 절반을 유전체로 채운 경우',
                            16: '스위치가 a에서 b로 이동하는 R, 0.1 mH, 4 μF 직렬회로',
                            17: 'a단자에 R이 있고 삼각형의 두 변이 10 Ω, b와 c 사이가 30 Ω인 회로',
                            18: '12 V 전원, 20 Ω, 스위치 뒤에 40 Ω과 10 Ω 및 100 μF의 직렬 가지가 병렬인 회로',
                            20: '10 A와 3i₀ 전류원은 위쪽, 두 5 Ω 중 왼쪽 저항의 i₀는 아래쪽인 병렬회로'}.get(n)
        if paths['local_electrical']:
            paths['alt'] = {2: '전압원과 전류원이 있는 저항 회로', 3: '커패시터의 두 연결 방식',
                            5: '교류 전원과 부하', 6: '단자 a와 b 사이의 회로', 7: 'Y 결선된 3상 부하',
                            8: '직류 전원과 RLC 소자', 10: '커패시터 네 개의 연결',
                            11: 'Y 부하와 Δ 부하의 병렬 연결', 12: '원회로와 테브난 등가회로',
                            13: '두 코일과 극성 표시', 14: '이상 변압기의 권선과 저항',
                            16: '전류원과 병렬 RLC 회로', 17: '교류 전압과 부하 임피던스',
                            18: '노드 A와 B에 연결된 전류원과 저항', 19: '스위치 두 개가 있는 RLC 회로',
                            20: '스위치와 커패시터가 있는 회로'}.get(n)
        if folder == 'images/local/2025/machines/':
            paths['alt'] = '주권선과 보조권선이 있는 단상 유도전동기 회로'
        if folder == 'images/local/2025/design/':
            paths['alt'] = {9: '편심하중을 받는 네 리벳의 배치', 12: '입력축과 출력축 사이의 기어 배열'}.get(n)
        if folder == 'images/local/2025/structure/':
            paths['alt'] = {3: '강절점으로 연결된 골조', 5: '절점 C에 집중하중을 받는 트러스',
                            11: '철근 두 단의 위치와 단면 치수', 12: '등변분포하중을 받는 캔틸레버보',
                            16: '철근 인장시험의 응력과 변형률', 19: '등분포하중을 받는 두 보'}.get(n)
        if folder == 'images/national/2025/network/':
            paths['alt'] = {8: '세 시스템의 LAN 주소', 9: 'IPv4 헤더의 필드 위치',
                            11: 'Go-Back-N 송수신 순서'}.get(n)
        if paths['design_2024']:
            paths['alt'] = {6: '사각나사와 너트에 작용하는 회전력과 하중', 7: '앵글 양쪽의 용접 길이와 도심 거리',
                            11: '피벗 베어링의 안지름과 바깥지름', 17: '토션 바의 길이와 하중 작용점'}.get(n)
        if folder == 'images/national/2024/database/':
            paths['alt'] = {8: '직원과 프로젝트의 다대다 참여 관계와 근무 시간',
                            11: '검사점과 장애 시점에 따른 트랜잭션 일곱 개의 실행 구간',
                            15: '왼쪽 외부 조인 기호'}.get(n)
        if folder == 'images/national/2024/network/' and n == 20:
            paths['alt'] = 'A가 R1＝g^x mod p를 보내고, 공격자가 R3＝g^a mod p를 B에게 보낸다. B가 R2＝g^y mod p를 보내고, 공격자가 R4＝g^b mod p를 A에게 보낸다. 공격자의 두 키 KA와 KB는 물음표이다'
        if folder == 'images/national/2024/systemsecurity/' and n == 5:
            paths['alt'] = '사용자 패스워드와 (가)를 합쳐 (나)에 입력한 뒤 암호화된 패스워드를 (다)에 저장하는 흐름'
        if folder == 'images/national/2024/landscape/' and n == 11:
            paths['alt'] = '오른쪽 위로 뻗은 가지의 아래에 A, 그보다 바깥쪽 위에 B가 있다. 줄기와 가지가 만나는 위쪽 선이 ㉠, 아래쪽의 부푼 부분이 ㉡이다.'
        if folder == 'images/local/2024/cadastralsurvey/' and n == 17:
            paths['alt'] = '원점의 북·동 좌표축과 P점에서 도북 방향을 기준으로 왼쪽 진북 방향까지 표시한 각 θ'
        if folder == 'images/local/2024/forest/' and n == 9:
            paths['alt'] = '40·60·80년생 상층목 아래 작은 나무들이 여러 줄기로 모여 있고 하층 줄기에 가로선이 표시된 중림'
        if folder == 'images/local/2024/machines/':
            paths['alt'] = {13: '정격속도 왼쪽 (가)에서 최대토크가 일정하고 오른쪽 (나)에서는 감소하는 속도별 토크 곡선',
                            19: '돌극 회전자의 d축과 q축, 회전자계 방향과 d축 사이의 각 δ',
                            20: '왼쪽 위 S₁과 아래 S₄, 오른쪽 위 S₃과 아래 S₂의 두 중간점 사이에 부하가 연결된 풀브리지'}.get(n)
        if folder == 'images/national/2024/machines/':
            paths['alt'] = {12: '회전자 바깥에 자석 네 개를 붙인 Type 1과 철심 안에 자석 네 개를 넣은 Type 2. 두 그림 모두 위쪽 d축과 왼쪽 위 q축 표시',
                            13: '입력과 직렬인 L 뒤에 아래로 스위치 S, 오른쪽으로 다이오드 D가 연결되고 출력에는 C와 R이 병렬인 회로'}.get(n)
        if paths['wireless_2024']:
            paths['alt'] = {10: '600 MHz 송신기 방향과 30 m/s 수신기 이동 방향 사이의 각 θ',
                            18: '지연 1, 2, 4 μs에서 각각 −3, −3, −6 dB인 전력지연 프로파일'}.get(n)
        if paths['algo_2024']:
            paths['alt'] = {5: '루트 7, 자식 4와 8, 단말 1, 6, 8, 9인 이진트리', 11: '정점 A, B, C, D의 모든 쌍이 연결된 무방향 그래프'}.get(n)
        if paths['machine_2024'] and n == 7:
            paths['alt'] = '테이퍼 공작물의 두 지름과 길이, 심압대 편위량'
        if industrial_2024:
            paths['alt'] = {11: '고분자 (가)부터 (라)까지의 반복 단위', 13: '불포화 에스터와 말론산 에스터의 반응',
                            14: '벤젠과 염화 아세틸의 반응', 20: '2족과 13~15족 원소의 주기율표'}.get(n)
            if n == 8:
                # The HWP puts the first option on the last line of the description.
                last = q['promptBlocks'][-1]
                cut, = [i for i, t in enumerate(last) if t.get('text') == '①']
                assert ''.join(t['text'] for t in last[cut:]).strip() == '①\t페놀 수지(phenol resin)'
                q['options'].insert(0, dict(number=1, blocks=[last[cut:]]))
                del last[cut:]
        if paths['industrial_2025']:
            paths['alt'] = {10: '알켄의 수화 반응', 14: '고분자의 반복 단위',
                            18: '고분자 세 종류의 응력과 변형 곡선'}.get(n)
        if paths['chemistry_2024']:
            paths['alt'] = '전체 전하 x인 H–C(＝O)–CH＝CH–O의 루이스 구조. 왼쪽 산소에 비공유 전자쌍 두 쌍, 오른쪽 산소에 세 쌍.'
        elif paths['local_chemistry']:
            paths['alt'] = '결정 단위세포의 A, B, X 배치'
        elif paths['chemistry_2025']:
            paths['alt'] = {10: 'k, k₁, k₋₁, k₂, k₃', 18: 'A(g) ＋ 2B(g) → C(g)'}.get(n)
        if paths['local_structure_2024']:
            paths['alt'] = {
                6: '길이 6 m 단순보에 A에서 8 kN/m, B에서 4 kN/m인 하향 선형분포하중',
                11: '왼쪽이 고정된 길이 ℓ의 캔틸레버보 전 구간에 하향 등분포하중 ω',
                13: '좌측 하단 힌지, 우측 하단 고정인 2층 1경간 골조. 각 층에 왼쪽 아래에서 오른쪽 위로 양단 힌지 가새가 있다.',
                18: '왼쪽 A에서 시계방향 20 kN·m가 작용하는 단순보. AC는 6 m이고 CB는 4 m이다.',
            }.get(n)
        if paths['local_industrial_2024']:
            paths['alt'] = {
                8: '사이클로헥사논을 LDA 1당량, THF, −78 ℃ 조건에서 리튬 에놀레이트로 만든 뒤 CH₃I와 반응시켜 (가)를 얻는 과정',
                13: '중합 전 A－B 12개, 중합 후 A－B－A－B 4개와 A－B 4개',
            }.get(n)
        if paths['local_design_2024']:
            paths['alt'] = '유니버설 조인트로 연결되어 각도 α를 이루는 구동축과 종동축' if n == 20 else None
        if paths['chemical_2024']:
            paths['alt'] = {
                9: '기체 벌크의 yA에서 계면의 yA,i까지 감소하고 액체 쪽은 계면의 xA,i에서 벌크의 xA로 감소하는 몰분율 곡선',
                10: '간격 H인 두 평판 사이로 유체가 오른쪽으로 흐른다. 왼쪽 a와 오른쪽 b의 거리는 L이다.',
                13: '같은 높이의 두 수면에 힘이 아래로 작용한다. 왼쪽 지름은 40 cm, 오른쪽 지름은 20 cm이다.',
                20: '왼쪽 실내 20 ℃에서 유리 표면 T₁과 T₂를 거쳐 오른쪽 실외 −10 ℃까지 온도가 내려간다.',
            }.get(n)
        if paths['electrical_2024']:
            paths['alt'] = {
                1: '36 V 전원과 병렬인 R 및 12 Ω. 왼쪽 전원으로 8 A가 흐르고 오른쪽 전원에서 10 Ω을 거쳐 왼쪽으로 13 A가 흐른다.',
                2: '12 V 전원부터 위쪽에 12, 2, 3 Ω이 차례로 있고 각 저항 뒤에서 아래 공통선으로 6 Ω, 위쪽 방향 10 A 전류원, 부하가 연결된다.',
                3: '6 H 코일의 위쪽과 4 H 코일의 아래쪽에 점 표시, 상호 인덕턴스 2 H. T형 회로는 왼쪽 La, 오른쪽 Lb, 가운데 세로 Lc.',
                5: '아래쪽 N1 권선에 입력을 연결하고 N1과 위쪽 N2를 합친 양단에 부하를 연결한 단권변압기',
                7: '입력에서 R을 지나 병렬인 L과 C 양단의 전압을 출력으로 측정한다.',
                8: 'a와 c선에 각각 전력계 W1과 W2, b선에 전류계, a와 b 사이에 전압계를 연결한 전동기',
                10: '전원과 5 Ω을 거쳐 10 Ω 가변저항의 접점으로 전류가 들어가며 저항의 양 끝은 모두 전원 음극에 연결된다.',
                13: '4cos(2t) V 전원에 C와 직렬 RL 가지가 병렬로 연결되어 있고 R은 2 Ω, L은 1 H이다.',
                14: '위쪽 저항은 왼쪽부터 10, 8, 10 Ω, 아래쪽은 12, 10 Ω이고 세로 가지는 왼쪽부터 40, 40, 20 Ω인 사다리 회로',
                15: '스위치와 2 Ω 다음에 아래로 2 Ω, 오른쪽으로 1 Ω과 2 F 커패시터의 직렬 가지가 연결된다.',
                16: '100 V 전원에 5 Ω과 브리지가 직렬이다. 왼쪽 위아래는 12, 6 Ω, 오른쪽 위아래는 24, 120 Ω이며 중간 연결은 36 Ω이다.',
                18: '선간전압 Vbc는 크기 100√3 V, 각도 −90°이며 Y 부하의 각 상 임피던스는 크기 100 Ω, 각도 60°다.',
                19: '20cos(1000t) V 전원과 10 Ω 직렬 저항 뒤에 9 mH 인덕터와 90 Ω이 병렬로 연결된다.',
                20: '위쪽 방향 6u(t) A 전류원에 2 Ω, 2 H, 1/8 F가 병렬이며 커패시터 위쪽이 양극이다.',
            }.get(n)
        if paths['electrical_2025']:
            paths['alt'] = {3: '전원과 두 병렬 저항', 4: '세 임피던스의 Y결선', 6: '직렬 저항과 코일',
                            7: '전류원과 중앙 전압원이 있는 회로', 8: '점 표시가 다른 코일의 두 직렬접속',
                            9: '교류전원과 60 Ω 저항 및 인덕터', 10: '스위치와 병렬 RL 회로',
                            13: '독립전원과 전류 제어 전류원', 14: '세 축전기의 직병렬 연결',
                            15: '전압원과 전류원 및 단자 a, b', 17: '직렬 RLC 방전 회로',
                            18: '삼상 전원과 선로 및 델타 부하', 19: '직렬 저항과 병렬 RLC 부하',
                            20: '권수비 1 대 10 변압기와 부하저항'}.get(n)
        if paths['electronics_2024']:
            paths['alt'] = {
                8: '입력에서 출력으로 직렬 연결된 R1은 10 Ω이다. R2는 1 kΩ, 출력 분압 저항 R3과 R4는 각각 10 kΩ이고 트랜지스터가 출력과 접지 사이에 있다.',
                10: '18 V 전원에 6 Ω 저항이 직렬로 연결되고 그 뒤에 12 Ω과 부하가 병렬로 연결된다.',
                11: '1 Ω, 20 mH, 10 mF가 직렬이다. 전원 위쪽이 양극이고 전류는 시계 방향이다.',
                13: '베이스는 48 kΩ과 12 kΩ으로 분압하고 C로 접지한다. 이미터는 입력과 연결되고 접지까지 1 kΩ이다. 컬렉터 저항과 부하는 각각 10 kΩ이다.',
                14: '비반전 단자에 입력, 출력에서 반전 단자까지 99 kΩ, 반전 단자에서 접지까지 1 kΩ.',
                16: '10 V 전원, 스위치, 100 kΩ, 20 μF가 직렬이며 t가 0일 때 스위치를 닫는다.',
                20: 'A와 D를 NAND에 넣고 출력을 C의 보수와 NAND한 뒤 B와 NAND한다. 아래에서는 A와 D 각각의 보수를 NAND한다. 두 경로의 출력을 마지막 NAND에 넣는다.',
            }.get(n)
        if paths['electronics_2025']:
            paths['alt'] = {1: '베이스와 컬렉터의 전원이 분리된 회로', 2: 'A와 B를 입력으로 하는 논리회로',
                            4: '두 임피던스의 분압 회로', 6: '컬렉터에서 베이스로 이어지는 저항 회로',
                            7: '양의 귀환 비교기', 8: '다이오드 브리지', 9: '연산증폭기와 RC 회로',
                            11: '다이오드가 연결된 555 타이머', 12: '저항 5개의 브리지 회로',
                            13: '두 트랜지스터의 접속', 15: '두 입력의 연산증폭기', 16: 'CMOS 회로와 진리표',
                            18: 'D 플립플롭 4개와 시간별 입력 파형'}.get(n)
        if paths['machines_2025']:
            paths['alt'] = {6: '다이오드 두 개와 직렬 RL 부하', 7: '속도별 토크와 출력',
                            8: '삼상 구동회로와 역기전력 및 전류 파형', 10: '스위치와 인덕터가 있는 변환 회로',
                            19: '동기발전기의 전압 및 전류 페이서도'}.get(n)
        if folder == 'images/national/2025/design/':
            paths['alt'] = {11: '맞대기 용접부의 치수와 굽힘 모멘트', 16: '원판 A와 마찰차 B의 접촉 위치'}.get(n)
        if folder == 'images/national/2025/algorithms/':
            paths['alt'] = {5: '정렬 과정', 15: '최소 신장 트리 문제의 그래프', 19: '깊이 우선 탐색 그래프'}.get(n)
        if paths['structure_2024']:
            paths['alt'] = {4: '중앙에 집중하중을 받는 단순보와 직사각형 단면',
                            6: '수평력과 수직력이 작용하는 트러스의 절점과 길이',
                            17: '집중하중과 등분포하중을 받는 겔버보와 힌지 D'}.get(n)
        if folder == 'images/local/2023/structure/':
            paths['alt'] = {5: 'A는 힌지, F는 이동 지점인 육각 라멘. B에 오른쪽 20 kN, D는 F의 수직 위',
                            6: '왼쪽 고정단과 두 지점으로 지지된 연속보의 첫 경간 중앙에 집중하중 P',
                            7: '경간 l 전 구간에 등분포하중 ω를 받는 단순보의 중앙 처짐 δ',
                            10: '위 폭 230 mm, 아래 폭 480 mm, 높이 500 mm, 유효깊이 400 mm인 등변사다리꼴'}.get(n)
        if folder == 'images/local/2023/construction/':
            paths['alt'] = {5: '피벗 종축창의 평면도. 90°일 때와 그보다 덜 열었을 때의 양쪽 개방 거리를 각각 l/2, l′/2로 표시',
                            14: '지붕 평면의 (가), 입면의 기둥 높이 차 (나), 기둥 하단 수평 거리 (다), 처마 끝 높이 차 (라)'}.get(n)
        if folder == 'images/national/2024/construction/':
            paths['alt'] = {7: 'A사무소와 B사무소의 엘리베이터 대면거리 (가)와 (나)',
                            14: '처마의 네 부재를 가리키는 (가)~(라)'}.get(n)
        prompt = blocks(q['promptBlocks'], f'{n}.', dict(paths, alt=s.get('diagram', paths['alt'])),
                        styles, **flags)
        if folder == 'images/national/2024/construction/' and n == 18:
            # Binary HWP stores these cells as consecutive styled text runs.
            cells = [['구분', '양 옆에 거실이 있는 복도', '기타의 복도'],
                     ['유치원ㆍ초등학교 중학교ㆍ고등학교', '(가) 미터 이상', '1.8미터 이상'],
                     ['공동주택ㆍ오피스텔', '1.8미터 이상', '(나) 미터 이상']]
            assert ''.join(plain([prompt[1]]).split()) == ''.join(
                ''.join(''.join(row).split()) for row in cells)
            prompt[1] = [dict(type='table', caption='복도의 유효너비', rows=cells)]
        printed = (queue and n == 9) or (beam and n == 20)
        if (journals and n in (1, 10)) or (library_table and n == 8):
            options = entries
        elif printed:
            # All four circled labels are already printed inside the TIFFs.
            images = [t for line in prompt for t in line if t['type']=='image']
            assert not q['options'] and len(images) == 5
            start = 6 if beam else 2
            assert [t['path'] for t in images] == [paths[f'BinData/image{i}.tif'] for i in range(start, start+5)]
            for label, token in zip(['초기', *'①②③④'], images):
                token['alt'] = label+' 선형 큐'
                if beam:
                    token['alt'] = '단순보 하중 조건' if label == '초기' else label+' 전단력도와 휨모멘트도'
            options = [[[dict(type='text', text=m)]] for m in '①②③④']
        else:
            assert [o['number'] for o in q['options']] == [1,2,3,4]
            label = ' 출력 파형' if r['subjectId'] == 'electronics' else ' 반도체 기호'
            if folder == 'images/local/2023/structure/':
                label = ' 연속보 휨모멘트도'
            if folder == 'images/national/2025/statisticsintro/':
                label = ' 산점도'
            if local_industrial or industrial_2024 or paths['industrial_2025']:
                label = ' 구조식'
            if paths['chemistry_2024']:
                label = ' 루이스 구조'
            elif paths['chemistry_2025']:
                label = ' 속도상수 식' if n == 10 else ' 전체반응'
            if paths['electronics_2025']:
                label = ' 입출력 전달특성'
            if r['subjectId'] == 'database':
                label = ' 선행 그래프'
            if r['subjectId'] == 'algorithms':
                label = ' 최대 힙' if r['year'] == 2025 else ' 신장 트리'
            if folder == 'images/national/2025/construction/' and n == 4:
                label = ' 환기방식'
            options = [blocks(o['blocks'], mark, dict(paths, alt=mark+label),
                              styles, **flags) for o, mark in zip(q['options'], '①②③④')]
        if paths['local_industrial_2024'] and n == 8:
            for option, compound in zip(options, ('메톡시사이클로헥세인', '2-메틸사이클로헥사논',
                                              '3-메틸사이클로헥사논', '4-메틸사이클로헥사논')):
                token, = [t for row in option for t in row if t['type'] == 'image']
                token['alt'] = compound + ' 구조식'
        if paths['electronics_2024'] and n == 20:
            for option, formula in zip(options, ('BC + ABD + ¬A·¬D', 'B·¬C + ABD + ¬A·¬D',
                                                 'B·¬C + ABD + AD', '¬B·C + A·¬B·D + ¬A·¬D')):
                token, = [t for row in option for t in row if t['type'] == 'image']
                token['alt'] = formula
        if paths['statistics_2024'] and n in (8, 10, 11, 14, 15, 16):
            statistics_2024_table(n, prompt)
        if folder == 'images/national/2024/database/':
            database_2024(n, prompt, options)
        if folder == 'images/national/2024/tax/' and n in (7, 20):
            cells = [t['text'] for t in prompt[1] if t['text'].strip()]
            if n == 7:
                assert cells[2:5] == ['구  분', '제  품', '반제품'] and cells[20] == cells[23] == '○'
                tax_rows = [cells[i:i+3] for i in range(2, 20, 3)]
                prompt[1:] = [[dict(type='text', text=' '.join(cells[:2]))],
                              [dict(type='table', caption=cells[1], rows=tax_rows)],
                              [dict(type='text', text=' '.join(cells[20:23]))],
                              [dict(type='text', text=' '.join(cells[23:]))]]
            else:
                assert cells[:2] == ['구  분', '기준환율'] and len(cells) == 21
                tax_rows = [cells[:2]]
                for start, end in ((2, 7), (7, 11), (11, 16), (16, 21)):
                    assert cells[end-3:end-1] == ['USD 1', '＝']
                    tax_rows.append([''.join(cells[start:end-3]), ' '.join(cells[end-3:end])])
                prompt[1] = [dict(type='table', caption='수출 거래', rows=tax_rows)]
        if folder == 'images/national/2024/food/' and n == 5:
            beta, = [t for line in options[0] for t in line if t.get('text') == 'beta']
            beta.update(text='β', sourceScript='beta')
        if paths['safety_2024'] and n == 18:
            cells = [t['text'] for t in prompt[1] if t['text'].strip()]
            assert len(cells) == 8 and cells[2] == '(가)' and cells[5] == '(나)'
            prompt[1] = [dict(type='table', caption='착각 현상',
                              rows=[cells[:2], [cells[2], ''.join(cells[3:5])], [cells[5], ''.join(cells[6:])]])]
        if paths['algo_2024'] and n in (3, 9, 10, 14, 20):
            parts = [t['text'] for t in prompt[1] if t['text'].strip()]
            if n == 3:
                assert len(parts) == 15 and parts[4] == '무게' and parts[11] == '이익'
                weights = [parts[4]] + [parts[i]+' '+parts[i+1] for i in (5, 7, 9)]
                prompt[1] = [dict(type='table', caption='금속 분말', rows=[parts[:4], weights, parts[11:]])]
            elif n == 9:
                assert len(parts) == 14 and parts[7] == '빈도수'
                prompt[1] = [dict(type='table', caption='문자 빈도', rows=[parts[:7], parts[7:]])]
            else:
                if n == 20:
                    assert parts[2:5] == ['    if (n ', '≤ 1) ', 'return 0;']
                    parts[2:5] = [''.join(parts[2:5])]
                assert len(parts) == {10: 3, 14: 6, 20: 5}[n]
                prompt[1:] = [[dict(type='text', text=line)] for line in parts]
        if paths['algo_2024'] and n == 12:
            graphs = ['A→B,D  B→C,E,F  C→G  D→E  F→G', 'A→B,D  B→F  C→G  D→E  E→B  F→C,G',
                      'A→B,D  B→E,F  C→B,G  E→D  F→C,G', 'A→B  B→C,F  C→G  D→A  E→D  G→F']
            for mark, edges, option in zip('①②③④', graphs, options):
                token, = [t for line in option for t in line if t['type'] == 'image']
                token['alt'] = mark+' 방향 그래프 '+edges
        if folder == 'images/national/2024/economicsintro/':
            if n == 16:
                # The HWP places both denominators on separate baselines.
                assert ''.join(plain(options[3]).split()) == (
                    '생산의노동탄력성(생산량의변화율)노동량의변화율과'
                    '생산의자본탄력성(생산량의변화율)자본량의변화율은각각α와β이다.')
                options[3] = [[dict(type='text', text=(
                    '생산의 노동탄력성(생산량의 변화율 / 노동량의 변화율)과 '
                    '생산의 자본탄력성(생산량의 변화율 / 자본량의 변화율)은 각각 α와 β이다.'))]]
            if n == 18:
                assert ''.join(plain([prompt[1]]).split()) == '기업BHL기업AH(5,－1)(a,0)L(6,4)(10,0)'
                prompt[1] = [dict(type='table', caption='기업 A와 기업 B의 보수행렬',
                                  rows=[['기업 A ＼ 기업 B', 'H', 'L'],
                                        ['H', '(5, －1)', '(a, 0)'],
                                        ['L', '(6, 4)', '(10, 0)']])]
        if paths['local_electronics_2024'] and n in (12, 13, 18):
            labels = {
                12: ('최댓값 8 V 전파 파형', '최댓값 4 V 전파 파형', '최댓값 8 V 반파 파형', '최댓값 4 V 반파 파형'),
                13: ('A의 반전과 C, A와 B를 각각 AND한 뒤 OR', 'A와 B의 NAND, B와 C의 AND를 OR',
                     'A의 반전과 C의 OR, A와 B의 AND를 NAND', 'A와 B의 반전, A와 C를 각각 AND한 뒤 OR'),
                18: ('출력을 반전 입력에 직접 연결', '반전 입력에 5 kΩ, 출력에서 반전 입력으로 10 kΩ',
                     '비반전 입력에 신호, 반전 입력에 출력 분압 연결', '반전 입력에 신호, 비반전 입력에 출력 분압 연결')
            }
            for option, description in zip(options, labels[n]):
                figure, = [t for line in option for t in line if t['type'] == 'image']
                figure['alt'] = description
        if folder == 'images/local/2024/cadastralsurvey/' and n in (17, 20):
            key, symbol = ('theta', 'θ') if n == 17 else ('{bar{rmAB}}', 'A̅B̅')
            mark, = [t for line in prompt for t in line if t.get('text') == key]
            mark['text'] = symbol
        if folder == 'images/local/2024/cadastralcomputing/' and n == 17:
            for option in options:
                frac, = [t for line in option for t in line if t['type'] == 'table']
                assert frac['rows'] in ([['1'], ['10,000']], [['1'], ['20,000']])
                value = '1/' + frac['rows'][1][0]
                frac.clear()
                frac.update(type='text', text=value)
            for line in prompt:
                for t in line:
                    if 'm2이내' in t.get('text', ''):
                        t['text'] = t['text'].replace('m2이내', 'm² 이내')
        if folder == 'images/local/2024/cadastralcomputing/' and n == 18:
            # Each input layer is a nested grid. Preserve row and column positions.
            obj, = [t for line in q['promptBlocks'] for t in line if t.get('objectType') == 'tbl']
            grids = [[[''.join(c.itertext()) for c in tr.findall('./{*}tc')]
                      for tr in grid.findall('./{*}tr')]
                     for grid in ET.fromstring(obj['sourceXml']).iterfind('.//{*}tbl')]
            assert len(grids) == 2 and all(len(g) == 3 for g in grids)
            assert all(len(row) == 3 for g in grids for row in g)
            prompt[1:] = [[dict(type='table', caption='입력 레이어 '+str(i), rows=g)]
                          for i, g in enumerate(grids, 1)]
            for option in options:
                result, = [t for line in option for t in line if t['type'] == 'table']
                result['caption'] = '중첩 결과'
        if folder == 'images/local/2025/libraryreference/' and n == 2:
            for mark, code, choice in zip('①②③④', ['BY NC SA', 'BY NC ND', 'BY SA', 'BY ND'], options):
                icon, = [t for line in choice for t in line if t['type'] == 'image']
                icon['alt'] = mark+' CC '+code
        media = media_places(prompt, options)
        rows.append(civil.make_record(r, name, n, s, plain(prompt), list(map(plain, options)),
                                      prompt, options, media, pending))
        if printed:
            rows[-1]['original']['includesChoices'] = True
    if reviewed:
        reviewed.finish()
    return rows, figures


def build(path):
    r = read(path)
    validate(r)
    name = '국가직' if r['examType']=='national' else '지방직'
    r["solutions"] = [dict(s, formula="") for s in r["solutions"]]
    if r['format'] == 'hwpx':
        rows, assets = hwpx_paper(r, name)
    else:
        rows, assets = civil.build_pdf_paper({'pending': [], **r}, name)
    for row, s in zip(rows, r['solutions']):
        if r['subjectId'] in ('nursing', 'communitynursing'):
            row.update(examId=r['examId'], examName='지방직 8급')
        if r['subjectId'] in ('accounting', 'accountingprinciples', 'localtax'):
            # Keep the paper-wide assumptions available during single-question practice.
            notice = r['instructions']
            row['content']['prompt'].append([dict(type='text', text=notice)])
            row['text'] = row['text'].replace(row['prompt'], row['prompt'] + '\n' + notice, 1)
            row['prompt'] += '\n' + notice
        # Use the normal explanation and four notes, without civil design headings.
        row.pop('solution')
        if r['subjectId'] not in MATH_SUBJECTS:
            row['verification'].pop('equations')
        row['verification'].pop('fullPageVisualSelfChecked')
        row['verification']['sourceFormat'] = r['format']
        row['answerPage'] = r['answerPage']
        if 'acceptedAnswers' in s:
            row['acceptedAnswers'] = [v-1 for v in s['acceptedAnswers']]
        if 'references' in s:
            row['references'] = list(s['references'])
        if 'cases' in s:
            row['references'] = list(s['cases'])
        if 'reference' in s:
            row['references'] = [dict(url=s['reference'], label='검토 근거')]
        if r['subjectId'] == 'corrections' and s['number'] == 16:
            row['references'] = r['historySources']
        if 'legalEvidence' in s:
            row.setdefault('references', []).extend(dict(url=a['sourceUrl'], label=a['law']) for a in s['legalEvidence'])
    return rows, assets


def main(check, year, track='dev'):
    if track != 'dev' and year != 2026:
        raise ValueError('신규 직렬은 2026년만 지원합니다.')
    reviews = TRACKS[track]
    built = [build(path.replace('2026', str(year))) for path in reviews]
    questions = [q for rows, _ in built for q in rows]
    images = [a for _, assets in built for a in assets]
    catalog = read('mobile/content/catalog.json')
    additions = {
        'criminology': (('criminology',), '보호'),
        'criminalgeneral': (('criminalgeneral',), '철도경찰'),
        'landscapeplan': (('landscapeplan', 'landscape'), '조경'),
        'wireless': (('wireless', 'electronics'), '전송기술'),
        'database': (('database', 'algorithms'), '데이터'),
        'counseling': (('counseling',), '직업상담'),
        'laborintro': (('laborintro',), '고용노동'),
        'network': (('network', 'systemsecurity'), '정보보호'),
        'election': (('election',), '선거행정'),
        'statisticsintro': (('statisticsintro',), '통계'),
        'economics': (('economicsintro',), '통계'),
        'nursing': (('nursing',), '간호'),
        'cadastralsurvey': (('cadastralsurvey',), '지적'),
        'communications': (('communications',), '통신기술'),
        'cadastralcomputing': (('cadastralcomputing',), '지적'),
        'communitynursing': (('communitynursing',), '간호'),
        'chemical': (CHEMICAL_SUBJECTS, '일반화공'),
        'safety': (SAFETY_SUBJECTS, '방재안전'),
        'electronics': (('electronics',), '전자공학개론'),
    }
    if track == 'accountingprinciples':
        curriculum = catalog['curriculum']
        customs, = [t for t in curriculum['tracks'] if t['id'] == 'customs-9']
        customs.update(source='national', subjectIds=['korean', 'english', 'customs', 'accountingprinciples'])
        subject, = [s for s in curriculum['subjects'] if s['id'] == track]
        subject['description'] = '전문 과목'
    if track == 'criminal':
        tracks = catalog['curriculum']['tracks']
        if not any(t['id'] == 'narcotics-9' for t in tracks):
            tracks.append(dict(id='narcotics-9', grade='9급', name='마약수사', source='national',
                               subjectIds=['korean', 'english', 'criminal', 'procedure'], available=True))
    if track == 'localtax':
        curriculum = catalog['curriculum']
        tax, = [t for t in curriculum['tracks'] if t['id'] == 'tax-9']
        if 'localtax' not in tax['subjectIds']:
            tax['subjectIds'].append('localtax')
        subject, = [s for s in curriculum['subjects'] if s['id'] == 'localtax']
        subject['description'] = '전문 과목'
    if track in additions:
        subjects, name = additions[track]
        grade = 8 if track in ('nursing', 'communitynursing') else 9
        track_id = {'criminology': 'protection-9', 'criminalgeneral': 'railway-9', 'cadastralsurvey': 'cadastral-9', 'cadastralcomputing': 'cadastral-9', 'communitynursing': 'nursing-8', 'statisticsintro': 'statistics-9', 'economics': 'statistics-9', 'laborintro': 'labor-9', 'landscapeplan': 'landscape-9'}.get(track, f'{track}-{grade}')
        curriculum = catalog['curriculum']
        for subject in curriculum['subjects']:
            if subject['id'] in subjects and subject['description'] == '전문 과목 · 자료 준비 중':
                subject['description'] = '전문 과목'
        if not any(t['id'] == track_id for t in curriculum['tracks']):
            entry = dict(id=track_id, grade=f'{grade}급', name=name,
                         subjectIds=['korean', 'english', *subjects], available=True)
            if track in ('nursing', 'communitynursing'):
                entry.update(source='local', subjectIds=['korean', 'english', 'history', 'nursing', 'communitynursing'])
            if track in ('cadastralcomputing', 'cadastralsurvey'):
                entry.update(source='local', subjectIds=['korean', 'english', 'history', 'cadastralcomputing', 'cadastralsurvey'])
            if track == 'communications':
                entry.update(source='local', subjectIds=['korean', 'english', 'history', 'communications', 'electronics'])
            if track == 'criminology':
                entry.update(source='national', subjectIds=['korean', 'english', 'criminology', 'welfare'])
            if track == 'criminalgeneral':
                entry.update(source='national', subjectIds=['korean', 'english', 'procedureintro', 'criminalgeneral'])
            if track == 'counseling':
                entry.update(source='national', subjectIds=['korean', 'english', 'laborintro', 'counseling'])
            if track == 'laborintro':
                entry.update(source='national', subjectIds=['korean', 'english', 'law', 'laborintro'])
                if not any(t['id'] == 'counseling-9' for t in curriculum['tracks']):
                    curriculum['tracks'].append(dict(id='counseling-9', grade='9급', name='직업상담',
                        source='national', subjectIds=['korean', 'english', 'laborintro', 'counseling'], available=True))
            if track in ('network', 'database', 'wireless', 'landscapeplan'):
                entry.update(source='national')
            if track == 'election':
                entry.update(source='national', subjectIds=['korean', 'english', 'law', 'election'])
            if track in ('economics', 'statisticsintro'):
                entry.update(source='national', subjectIds=['korean', 'english', 'statisticsintro', 'economicsintro'])
            curriculum['tracks'].append(entry)
    units = catalog['curriculum']['units']
    for q in questions:
        if not any(u['subjectId'] == q['subjectId'] and u['label'] == q['unit'] for u in units):
            digest = hashlib.sha256((q['subjectId']+'-'+q['unit']).encode()).hexdigest()[:12]
            units.append(dict(id='unit-'+digest, subjectId=q['subjectId'], label=q['unit'], sourceLabels=[q['unit']]))
    outputs = {'catalog': catalog}
    bank = 'nine-2026' if track in BACKFILL else 'questions'
    for name, field, key, items in [(bank,'questions','id',questions), ('assets','images','path',images)]:
        doc = read('mobile/content/'+name+'.json')
        old = {a[key]: a for a in doc[field]}
        for item in items:
            if item[key] in old:
                if old[item[key]] != item:
                    raise ValueError('기존 항목 변경 감지 '+item[key])
            else:
                doc[field].append(item)
        outputs[name] = doc
    for name, doc in outputs.items():
        path = ROOT/f'mobile/content/{name}.json'
        if doc != read(path):
            if check:
                raise ValueError('재생성 필요 '+name)
            path.write_text(json.dumps(doc, ensure_ascii=False, indent=2)+'\n', encoding='utf8')
    print(f'{year} {track} {len(questions)}문항, 원본 그림 {len(images)}개 확인')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--year', type=int, default=2026)
    parser.add_argument('--track', choices=tuple(TRACKS), default='dev')
    args = parser.parse_args()
    main(args.check, args.year, args.track)
