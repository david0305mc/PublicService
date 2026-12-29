"""Reproduce reviewed 2026 grade-seven papers from the public archive and confirmed answer sheet."""
import argparse
import hashlib
import importlib.util
import json
import re
import zipfile
from pathlib import Path

import fitz
from mobile_subject_gaps import ROOT, normalize, read, verified

spec = importlib.util.spec_from_file_location('civil', ROOT/'scripts/prepare-mobile-civil-history.py')
civil = importlib.util.module_from_spec(spec)
spec.loader.exec_module(civil)
NATIONAL = 'national7'
LOCAL = {
    'economics': ('경제학원론', 2),
    'korean': ('국어(한문 포함)', 3),
    'labor': ('노동법', 4),
    'physics': ('물리학개론', 5),
    'biointro': ('생물학개론', 6),
    'regional': ('지방자치론', 7),
    'developmentlocal': ('지역개발론', 8),
    'publiclaw': ('행정법', 9),
    'publicadmin': ('행정학', 10),
    'constitution': ('헌법', 11),
    'chemintro': ('화학개론', 12),
}
TECH_TRACKS = {
    'personnel-7': ('인사조직', ['constitution', 'publiclaw', 'publicadmin', 'personnel']),
    'protection-7': ('보호', ['constitution', 'procedure', 'psychology', 'penology']),
    'education-7': ('교육행정', ['constitution', 'publiclaw', 'pedagogy', 'publicadmin']),
    'election-7': ('선거행정', ['constitution', 'publiclaw', 'publicadmin', 'election']),
    'disaster-7': ('방재안전', ['disaster', 'safety', 'urban', 'disasterlaw']),
    'forestry-7': ('산림자원', ['biointro', 'silviculture', 'forestry', 'landscape']),
    'agriculture-7': ('일반농업', ['biointro', 'cultivation', 'foodcrops', 'soilscience']),
    'environment-7': ('일반환경', ['chemintro', 'enveng', 'envplan', 'ecology']),
    'chemical-7': ('화공', ['chemintro', 'chemthermo', 'transport', 'reactions']),
    'civilengineering-7': ('일반토목', ['physics', 'mechanicsfull', 'hydraulics', 'soilmechanics']),
    'architecture-7': ('건축', ['physics', 'archplan', 'archstructure', 'archwork']),
    'data-7': ('데이터', ['database', 'algorithms', 'artificialintelligence', 'security']),
    'development-7': ('전산개발', ['structures', 'database', 'software', 'security']),
    'transmission-7': ('전송기술', ['physics', 'communications', 'electromagnetism', 'electroniccircuits']),
    'mechanical-7': ('일반기계', ['physics', 'machining', 'design', 'control']),
}
TECH_SUBJECTS = {
    'machining': '기계공작법',
    'control': '자동제어',
    'electroniccircuits': '전자회로',
    'structures': '자료구조론',
    'software': '소프트웨어공학',
    'artificialintelligence': '인공지능',
    'archplan': '건축계획학',
    'archstructure': '건축구조학',
    'archwork': '건축시공학',
    'mechanicsfull': '응용역학',
    'hydraulics': '수리수문학',
    'soilmechanics': '토질역학',
    'chemintro': '화학개론',
    'chemthermo': '화공열역학',
    'transport': '전달현상',
    'reactions': '반응공학',
    'enveng': '환경공학',
    'envplan': '환경계획',
    'ecology': '생태학',
    'biointro': '생물학개론',
    'cultivation': '재배학',
    'foodcrops': '식용작물학',
    'soilscience': '토양학',
    'silviculture': '조림학',
    'forestry': '임업경영학',
    'urban': '도시계획',
    'disasterlaw': '방재관계법규',
    'pedagogy': '교육학',
    'psychology': '심리학',
    'penology': '형사정책',
    'personnel': '인사ㆍ조직론',
}
PAPERS = {
    'penology': ('형사정책', 56),
    'procedure': ('형사소송법', 55),
    'criminal': ('형법', 54),
    'publicadmin': ('행정학', 52),
    'publiclaw': ('행정법', 51),
    'personnel': ('인사ㆍ조직론', 34),
    'psychology': ('심리학', 29),
    'pedagogy': ('교육학', 8),
    'election': ('공직선거법', 6),
    'disasterlaw': ('방재관계법규', 22),
    'urban': ('도시계획', 16),
    'safety': ('안전관리론', 30),
    'disaster': ('재난관리론', 38),
    'landscape': ('조경학', 45),
    'forestry': ('임업경영학', 35),
    'silviculture': ('조림학', 46),
    'soilscience': ('토양학', 47),
    'foodcrops': ('식용작물학', 28),
    'cultivation': ('재배학', 39),
    'biointro': ('생물학개론', 23),
    'ecology': ('생태학', 24),
    'envplan': ('환경계획', 59),
    'enveng': ('환경공학', 60),
    'reactions': ('반응공학', 21),
    'transport': ('전달현상', 42),
    'chemthermo': ('화공열역학', 57),
    'chemintro': ('화학개론', 58),
    'soilmechanics': ('토질역학', 48),
    'hydraulics': ('수리수문학', 27),
    'mechanicsfull': ('응용역학', 32),
    'archwork': ('건축시공학', 3),
    'archstructure': ('건축구조학', 2),
    'archplan': ('건축계획학', 1),
    'artificialintelligence': ('인공지능', 33),
    'algorithms': ('알고리즘', 31),
    'security': ('정보보호론', 44),
    'software': ('소프트웨어공학', 26),
    'database': ('데이터베이스론', 15),
    'structures': ('자료구조론', 37),
    'electroniccircuits': ('전자회로', 43),
    'communications': ('통신이론', 50),
    'control': ('자동제어', 36),
    'design': ('기계설계', 13),
    'machining': ('기계공작법', 12),
    'machines': ('전기기기', 40),
    'circuits': ('회로이론', 62),
    'electromagnetism': ('전기자기학', 41),
    'physics': ('물리학개론', 18),
    'correctionfull': ('교정학', 9),
    'trade': ('무역학', 17),
    'customsfull': ('관세법', 7),
    'taxfull': ('세법', 25),
    'accounting': ('회계학', 61),
    'civilprocedure': ('민사소송법', 20),
    'civillaw': ('민법(친족상속법 제외)', 19),
    'politics': ('국제정치학', 11),
    'internationalfull': ('국제법', 10),
    'statistics': ('통계학', 49),
    'business': ('경영학', 4),
    'labor': ('노동법', 14),
    'economics': ('경제학', 5),
    'constitution': ('헌법', 53),
}
ARCHIVE = '1c3b3c900955197d37ccc25c6cfd04df88147c24beac570bbaf3809906bc0292'
SHEET = '6b9c1a05480423b69d16656ad9132f10569372cc524ef7064d69287fd50519c6'
LOCAL_ARCHIVE = '07cb92be9072709f98de63984ca447a997495ced03dcc65ddc144152242a4c41'
LOCAL_SHEET = 'd6d4afe678bfd27acd4c97ff205e78a7e6190b7c0a67ec14b3308611e9804745'
NOTICE = 'https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId='


def final_answers(r, serial):
    local = r['examType'] == 'local7'
    count = 20 if local else 25
    date, exam, decision, number = (('2026-11-09', '2026년 10월 31일', '6026', 1) if local else
                                    ('2026-09-30', '2026년 9월 19일', '6024', 2))
    digest = LOCAL_SHEET if local else SHEET
    notice = verified(r['decisionFile'], r['decisionSha256']).read_text()
    metadata = json.loads(verified(r['attachmentsFile'], r['attachmentsSha256']).read_text())
    if (date not in notice or '정답가안을 최종정답으로 확정' not in notice
            or exam not in re.sub(r"<[^>]+>", "", notice) or r['answerSourceUrl'] != NOTICE+decision
            or r['answerAttachment'] != number):
        raise ValueError('최종정답 확정 공고 불일치')
    pdf, = [a for a in metadata if a['fileExtnNm'] == 'pdf' and '최종정답' in a['strgFileNm']]
    sheet = verified(r['answerFile'], digest)
    if (pdf['atchFileSn'] != r['answerAttachment'] or r['answerSha256'] != digest or pdf['atchFileSz'] != sheet.stat().st_size
            or pdf['atchFileId'] not in notice or pdf['regYmd'] != date.replace('-', '')):
        raise ValueError('정답표 첨부 정보 불일치')
    with fitz.open(sheet) as doc:
        page = doc[r['answerPage']-1]
        words = page.get_text('words')
        label, = [w for w in words if w[0] < 55 and w[4] == str(serial)]
        cells = [w[4] for w in words if abs(w[1]-label[1]) < 2]
        names = [w[4] for w in words if 55 <= w[0] < 130 and abs(w[1]-label[1]) < 14]
        if (normalize(''.join(names)) != normalize(r['subjectName'])
                or len(cells) < count+2 or cells[-count-1] != ('Ⓐ' if local else r['booklet'])
                or list(map(int, cells[-count:])) != r['answers']):
            raise ValueError(f'정답표 과목·책형·{count}개 정답 불일치')


def validate(r):
    local = r['examType'] == 'local7'
    papers = LOCAL if local else PAPERS
    if r['subjectId'] not in papers:
        raise ValueError('시행처와 과목 불일치')
    subject, serial = papers[r['subjectId']]
    if local and r['subjectId'] in ('biointro', 'chemintro', 'physics', 'economics', 'labor', 'developmentlocal'):
        ref = r['localTrackSource']
        verified(ref['rawFile'], ref['sha256'])
        if (ref['label'], ref['date'], ref['asOf']) != ('지방공무원 임용령 제46조', '2026-06-30', r['examDate']):
            raise ValueError('지방공무원 시험과목 근거 불일치')
    if local and r['subjectId'] in ('economics', 'developmentlocal'):
        ref = r['trackSource']
        verified(ref['rawFile'], ref['sha256'])
        if (ref['sha256'] != '774d0dc9c7cefd1ee2771731bcc7d3f1a962c09ed0658d2b3a10b1d73c789c33'
                or ref['asOf'] != r['examDate'] or ref['date'] > r['examDate']):
            raise ValueError('일반행정 선택과목 근거 불일치')
    if (local and r['subjectId'] in ('biointro', 'chemintro', 'physics', 'labor')) or (not local and r['subjectId'] in ('statistics', 'accounting', 'trade', 'physics', 'machining', 'communications', 'publiclaw', 'personnel', 'psychology', 'pedagogy', 'election', 'disaster', 'silviculture', 'biointro', 'enveng', 'chemintro', 'mechanicsfull', 'archplan', 'algorithms', 'structures')):
        ref = r['trackSource']
        verified(ref['rawFile'], ref['sha256'])
        expected_digest = (
            'b8d5a8e9fe192bc85460f1bb4bb6da2cfb2197f6b9f0e580794a7bd1d9430a89'
            if r['subjectId'] == 'election'
            else 'eec9bdf6c72a9d0f70c6e35b49e9a833e3c807aeb9a2f12b31fdc57331b8af7a'
        )
        if ref['date'] > r['examDate'] or ref['sha256'] != expected_digest:
            raise ValueError('직렬 시험과목표 불일치')
    count = 20 if local else 25
    archive = LOCAL_ARCHIVE if local else ARCHIVE
    title = '2026년도지방공무원7급등공개경쟁임용필기시험' if local else '2026년도국가공무원7급공개경쟁채용제2차시험'
    expected = (('local7', '2026-10-31', '2026-11-09', 'A', NOTICE+'6025', 'local-7-2026') if local else
                (NATIONAL, '2026-09-19', '2026-09-30', '나', NOTICE+'6020', 'national-7-2026'))
    if ((r['subjectName'], r['year'], r['examType'], r['examDate'], r['answerPublished'],
         r['booklet'], r['sourceUrl'], r['examId']) != (subject, 2026, *expected)):
        raise ValueError('7급 시험정보 불일치')
    final_answers(r, serial)
    source = verified(r['sourceFile'], r['sourceSha256'])
    with zipfile.ZipFile(verified(r['archiveFile'], archive)) as z:
        member, = [m for m in z.namelist() if m.encode('cp437').decode('cp949') ==
                   (f'261031 지방 7급 {subject}-A.pdf' if local else f'260919 국가 7급 2차 {subject}-나.pdf')]
        if z.read(member) != source.read_bytes() or r['archiveSha256'] != archive:
            raise ValueError('공공데이터포털 원본 불일치')
        if local and r['subjectId'] == 'economics':
            same = r['samePaper']
            if (same['subjectName'], same['serial']) != ('경제학', 1):
                raise ValueError('중복 시험지 표제 오류')
            final_answers(dict(r, subjectName=same['subjectName']), same['serial'])
            other = verified(same['sourceFile'], same['sourceSha256'])
            member, = [m for m in z.namelist() if m.encode('cp437').decode('cp949') ==
                       '261031 지방 7급 경제학-A.pdf']
            if z.read(member) != other.read_bytes():
                raise ValueError('경제학 원본 불일치')
            with fitz.open(source) as first, fitz.open(other) as second:
                if len(first) != len(second):
                    raise ValueError('경제학 시험지 쪽수 불일치')
                for i, (a, b) in enumerate(zip(first, second)):
                    headings = 2 if i == 0 else 1
                    if normalize(a.get_text()).replace('경제학원론', '경제학', headings) != normalize(b.get_text()):
                        raise ValueError('경제학·경제학원론 문항 불일치')
    pending = {p['number'] for p in r['pending']}
    if any(p['officialAnswer'] != r['answers'][p['number']-1] or not p['reason'] for p in r['pending']):
        raise ValueError('보류 근거 불일치')
    for item in r['pending']:
        for ref in item.get('evidence', []):
            if ref['date'] > r['examDate'] or ref['asOf'] != r['examDate']:
                raise ValueError('시험일 이후 보류 근거')
            verified(ref['rawFile'], ref['sha256'])
    numbers = [n for n in range(1, count+1) if n not in pending]
    for field in ('solutions', 'regions'):
        if [a['number'] for a in r[field]] != numbers:
            raise ValueError('7급 원본 번호 불일치')
    with fitz.open(source) as doc:
        header = normalize(doc[0].get_text())
        if (title+normalize(subject) not in header
                or normalize(r['instructions']) not in header):
            raise ValueError('표제 또는 지시문 불일치')
        for a, region in zip(r['solutions'], r['regions']):
            x, y, right, bottom = [v/r['pdfRenderScale'] for v in region['pixels']]
            text = doc[region['page']-1].get_text(clip=fitz.Rect(x, y, right, bottom)).strip()
            if 'continuation' in region:
                box = fitz.Rect(*[v/r['pdfRenderScale'] for v in region['continuation']])
                text += '\n' + doc[region['page']-1].get_text(clip=box).strip()
            if (not text.startswith(str(a['number'])+'.') or any(mark not in text for mark in '①②③④')
                    or hashlib.sha256(text.encode()).hexdigest() != a['indexSha256']):
                raise ValueError('문항 영역 불일치')
            if (len(a['choiceNotes']) != 4 or len(a['options']) != 4
                    or not all(v.strip() for v in [*a['choiceNotes'], *a['options'], a['summary'], a['prompt']])):
                raise ValueError('선지 또는 해설 누락')
            if r['subjectId'] in ('constitution', 'labor', 'internationalfull', 'civillaw', 'civilprocedure', 'taxfull', 'customsfull') and not a['evidence']:
                raise ValueError('법령·판례 검토 근거 누락')
            if (r['subjectId'] == 'correctionfull' and a['number'] in {*range(4, 11), *range(16, 26)}
                    and not a['evidence']):
                raise ValueError('교정학 법령·결정례 누락')
            if r['subjectId'] == 'developmentlocal' and a['number'] in (2, 10, 11, 12, 15, 17, 18, 20) and not a['evidence']:
                raise ValueError('지역개발론 법령 누락')
            if r['subjectId'] == 'accounting' and a['number'] in (4, 5, 19) and not a['evidence']:
                raise ValueError('정부회계 근거 누락')
            if (r['subjectId'] == 'regional' and a['number'] not in (5, 6, 7, 9, 17, 20)
                    and not a['evidence']):
                raise ValueError('지방자치론 법령 누락')
            for ref in a['evidence']:
                if ref['date'] > r['examDate'] or ref['asOf'] != r['examDate']:
                    raise ValueError('시험일 이후 근거')
                verified(ref['rawFile'], ref['sha256'])
    return pending


def build(subject, local=False):
    local = local or subject not in PAPERS
    source, label, count = ('local7', '지방직', 20) if local else (NATIONAL, '국가직', 25)
    r = read(f'mobile/content/reviews/{subject}-2026-{source}-{subject}.json')
    if r['subjectId'] != subject or r['examType'] != source:
        raise ValueError('과목 ID 불일치')
    pending = validate(r)
    images, assets = civil.render_regions(r, r['regions'], 'sourceFile', 'sourceSha256')
    rows = []
    for s in r['solutions']:
        n = s['number']
        alt = f"2026년 {label} 7급 {r['subjectName']} {n}번 문제와 선지 원본"
        token = dict(type='image', path=images[n], alt=alt)
        blocks = [[token]]
        if r['instructions']:
            blocks.insert(0, [dict(type='text', text=r['instructions'])])
        prompt = '\n'.join(filter(None, [r['instructions'], s['prompt']]))
        media = [dict(path=images[n], alt=alt, target='prompt', optionIndex=None, afterParagraph=len(blocks)-1)]
        row = civil.make_record(r, label, n, dict(s, formula=''), prompt, s['options'], blocks,
                                [[[dict(type='text', text=v)]] for v in s['options']], media, pending)
        row.pop('solution')
        row.update(examId=r['examId'], examName=label+' 7급', answerPage=r['answerPage'],
                   references=[dict(label=e['label'], url=e['url']) for e in s['evidence']])
        row['original']['includesChoices'] = True
        row['verification'].update(sourceFormat='pdf', publishedQuestionCount=count-len(pending),
                                   originalQuestionCount=count, equations='preserved-in-original-pdf-crop',
                                   answerBasis='official-final-pdf', answerAttachment=r['answerAttachment'])
        rows.append(row)
    return rows, assets


def include_tech_track(curriculum, track_id, local=False):
    name, ids = TECH_TRACKS[track_id]
    for code in ids:
        title = TECH_SUBJECTS.get(code)
        matches = [s for s in curriculum['subjects'] if s['id'] == code or s['name'] == title]
        if not matches and title:
            curriculum['subjects'].append(dict(id=code, name=title, short=title[:2], icon='book',
                                               description='전문 과목', tint='#eaf5ef', color='#187767'))
        elif len(matches) != 1 or matches[0]['id'] != code or (title and matches[0]['name'] != title):
            raise ValueError(code+' 과목 불일치')
    expected = dict(id=track_id, grade='국가직 7급', name=name, source=NATIONAL, subjectIds=ids)
    if local:
        track_id = track_id.removesuffix('-7')+'-local7'
        expected.update(id=track_id, grade='지방직 7급', source='local7', subjectIds=['korean', *ids])
    existing = [t for t in curriculum['tracks'] if t['id'] == track_id]
    if not existing:
        curriculum['tracks'].append(expected)
    elif existing != [expected]:
        raise ValueError(name+' 직렬 과목 불일치')


def main(subject, check, local=False):
    rows, assets = build(subject, local)
    catalog = read('mobile/content/catalog.json')
    if local and subject == 'labor':
        tracks = catalog['curriculum']['tracks']
        expected = dict(id='labor-local7', grade='지방직 7급', name='고용노동', source='local7',
                        subjectIds=['korean', 'constitution', 'labor', 'publiclaw', 'economics'])
        found = [t for t in tracks if t['id'] == expected['id']]
        if not found:
            tracks.append(expected)
        elif found != [expected]:
            raise ValueError('고용노동 과목 불일치')
    if local and subject == 'developmentlocal':
        subjects = catalog['curriculum']['subjects']
        expected = dict(id=subject, name='지역개발론', short='개발', icon='book',
                        description='전문 과목', tint='#eaf5ef', color='#187767')
        found = [s for s in subjects if s['id'] == subject or s['name'] == expected['name']]
        if not found:
            subjects.append(expected)
        elif found != [expected]:
            raise ValueError('지역개발론 과목 불일치')
    if local and subject in ('economics', 'developmentlocal'):
        tracks = catalog['curriculum']['tracks']
        expected = dict(id=subject+'-local7', grade='지방직 7급', name=f'일반행정({LOCAL[subject][0]})',
                        source='local7', subjectIds=['korean', 'constitution', 'publiclaw', 'publicadmin', subject])
        found = [t for t in tracks if t['id'] == expected['id']]
        if not found:
            tracks.append(expected)
        elif found != [expected]:
            raise ValueError('일반행정 선택과목 불일치')
    if subject == 'structures':
        include_tech_track(catalog['curriculum'], 'development-7')
    if subject == 'algorithms':
        include_tech_track(catalog['curriculum'], 'data-7')
    if subject == 'archplan':
        include_tech_track(catalog['curriculum'], 'architecture-7')
    if subject == 'mechanicsfull':
        include_tech_track(catalog['curriculum'], 'civilengineering-7')
    if subject == 'chemintro':
        include_tech_track(catalog['curriculum'], 'chemical-7', local)
        if local:
            include_tech_track(catalog['curriculum'], 'environment-7', True)
    if subject == 'enveng':
        include_tech_track(catalog['curriculum'], 'environment-7')
    if subject == 'biointro':
        include_tech_track(catalog['curriculum'], 'agriculture-7', local)
        if local:
            include_tech_track(catalog['curriculum'], 'forestry-7', True)
    if subject == 'silviculture':
        include_tech_track(catalog['curriculum'], 'forestry-7')
    if subject == 'disaster':
        include_tech_track(catalog['curriculum'], 'disaster-7')
    if subject == 'election':
        include_tech_track(catalog['curriculum'], 'election-7')
    if subject == 'pedagogy':
        include_tech_track(catalog['curriculum'], 'education-7')
    if subject == 'psychology':
        include_tech_track(catalog['curriculum'], 'protection-7')
    if subject == 'personnel':
        include_tech_track(catalog['curriculum'], 'personnel-7')
    if subject == 'communications':
        include_tech_track(catalog['curriculum'], 'transmission-7')
    if subject == 'machining':
        include_tech_track(catalog['curriculum'], 'mechanical-7')
    if subject == 'physics':
        curriculum = catalog['curriculum']
        for code, name in [('electromagnetism', '전기자기학'), ('circuits', '회로이론')]:
            matches = [s for s in curriculum['subjects'] if s['id'] == code or s['name'] == name]
            expected = dict(id=code, name=name, short=name[:2], icon='book',
                            description='전문 과목', tint='#eaf5ef', color='#187767')
            if not matches:
                curriculum['subjects'].append(expected)
            elif matches != [expected]:
                raise ValueError(name+' 과목 불일치')
        expected = dict(id='electric-7', grade='국가직 7급', name='전기', source=NATIONAL,
                        subjectIds=['physics', 'electromagnetism', 'circuits', 'machines'])
        if local:
            expected.update(id='electric-local7', grade='지방직 7급', source='local7')
            expected['subjectIds'].insert(0, 'korean')
        existing = [t for t in curriculum['tracks'] if t['id'] == expected['id']]
        if not existing:
            curriculum['tracks'].append(expected)
        elif existing != [expected]:
            raise ValueError('전기 직렬 과목 불일치')
    if not local and subject == 'publiclaw':
        correction, = [t for t in catalog['curriculum']['tracks'] if t['id'] == 'correction-7']
        ids = correction['subjectIds']
        if ids == ['constitution', 'correctionfull', 'criminal', 'procedure']:
            ids[:] = ['constitution', 'correctionfull', 'procedure', 'publiclaw']
        if ids != ['constitution', 'correctionfull', 'procedure', 'publiclaw'] or correction['source'] != NATIONAL:
            raise ValueError('교정 직렬 과목 불일치')
    if subject == 'trade':
        subjects = catalog['curriculum']['subjects']
        expected = dict(id='trade', name='무역학', short='무역', icon='book',
                        description='전문 과목', tint='#eaf5ef', color='#187767')
        existing = [s for s in subjects if s['id'] == 'trade']
        if not existing:
            subjects.append(expected)
        elif existing != [expected]:
            raise ValueError('무역학 과목 불일치')
        customs, = [t for t in catalog['curriculum']['tracks'] if t['id'] == 'customs-7']
        ids = customs['subjectIds']
        if ids == ['constitution', 'publiclaw', 'customsfull', 'internationalfull']:
            ids[-1] = 'trade'
        if ids != ['constitution', 'publiclaw', 'customsfull', 'trade']:
            raise ValueError('관세 직렬 과목 불일치')
    if subject == 'accounting':
        tracks = {t['id']: t for t in catalog['curriculum']['tracks']}
        finance = tracks['finance-7']['subjectIds']
        if finance == ['constitution', 'publiclaw', 'economics', 'finance']:
            finance[-1] = 'accounting'
        for key in ('finance-7', 'audit-7', 'tax-7'):
            if tracks[key]['subjectIds'].count('accounting') != 1 or tracks[key]['source'] != NATIONAL:
                raise ValueError('재경·감사·세무 회계학 편성 불일치')
    if subject == 'statistics':
        tracks = catalog['curriculum']['tracks']
        expected = dict(id='statistics-7', grade='국가직 7급', name='통계', source=NATIONAL,
                        subjectIds=['constitution', 'publiclaw', 'statistics', 'economics'])
        existing = [t for t in tracks if t['id'] == expected['id']]
        if not existing:
            tracks.append(expected)
        elif existing != [expected]:
            raise ValueError('통계 직렬 과목 불일치')
    units = catalog['curriculum']['units']
    for q in rows:
        if not any(u['subjectId'] == subject and u['label'] == q['unit'] for u in units):
            digest = hashlib.sha256((subject+'-'+q['unit']).encode()).hexdigest()[:12]
            units.append(dict(id='unit-'+digest, subjectId=subject, label=q['unit'], sourceLabels=[q['unit']]))
    outputs = {'catalog': catalog}
    for name, field, key, additions in [('questions', 'questions', 'id', rows), ('assets', 'images', 'path', assets)]:
        doc = read('mobile/content/'+name+'.json')
        existing = {item[key]: item for item in doc[field]}
        for item in additions:
            if item[key] not in existing:
                doc[field].append(item)
            elif item != existing[item[key]]:
                raise ValueError('기존 항목 변경 감지 '+item[key])
        outputs[name] = doc
    for name, doc in outputs.items():
        path = ROOT/f'mobile/content/{name}.json'
        if doc != read(path):
            if check:
                raise ValueError('재생성 필요 '+name)
            path.write_text(json.dumps(doc, ensure_ascii=False, indent=2)+'\n')
    print(subject, len(rows), '문항', len(assets), '이미지 대조 완료')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--subject', choices=sorted(set(PAPERS) | set(LOCAL)), required=True)
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--local', action='store_true', help='지방직 7급 원본 선택')
    args = parser.parse_args()
    main(args.subject, args.check, args.local)
