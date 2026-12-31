"""Reproduce reviewed historical grade-nine papers without changing shared sources."""
import argparse
import hashlib
import json
import re
import runpy
import shutil
import tempfile
import zipfile
import xml.etree.ElementTree as ET
from pathlib import Path

from mobile_nine_audit import ROOT, key_rows, normalize, original, read, verified

dev = runpy.run_path(str(ROOT / 'scripts/prepare-mobile-dev-2026.py'))
DEST = ROOT / 'mobile/content/nine-history'


def require(valid, label):
    if not valid:
        raise ValueError(label)


def accounting_2024(q, subject):
    # The HWP stores the labels first and then all amounts, in a single paragraph.
    n = q['number']
    prompt = q['content']['prompt']
    if n == 13 or (subject == 'accountingprinciples' and n == 20):
        values = [t['text'].strip() for t in prompt[1] if t['text'].strip()]
        size = 7 if n == 13 else 6
        require(len(values) == 4 * size and values[:2*size:2] == ['○'] * size, '회계 항목 수')
        rows = []
        for i, name in enumerate(values[1:2*size:2]):
            pos = 2 * (size + i)
            a, b = values[pos:pos+2]
            require(a == '￦' or b == '%', '금액 또는 비율')
            rows.append(['○ ' + name, a + b])
        prompt[1] = [dict(type='table', caption='재무 자료', rows=rows)]
    elif subject == 'accounting' and n == 15:
        cells = [t['text'].strip() for t in prompt[1] if t['text'].strip()]
        require(cells[:4] == ['A', '제품', 'B', '제품'] and len(cells) == 17, '매출배합 표')
        rows = [['', 'A제품', 'B제품']]
        for i in (4, 9):
            require(cells[i+1:i+5:2] == ['￦', '￦'], '제품별 금액')
            rows.append([cells[i], cells[i+1]+cells[i+2], cells[i+3]+cells[i+4]])
        rows.append(cells[-3:])
        prompt[1] = [dict(type='table', caption='제품별 자료', rows=rows)]
    elif subject == 'accounting' and n == 18:
        # The first two columns are grouped under 세출. Repeat the merged
        # program name to keep each expense unambiguous on a narrow screen.
        costs, income = [[t['text'].strip() for t in line if t['text'].strip()] for line in prompt[1:]]
        require(costs[:9] == ['(단위:', '￦)', '세출', '재무계정과목', '금액', '비고',
                              '프로그램/', '단위사업', '목'] and len(costs) == 38, '세출 자료')
        require(income[:6] == ['세입(목)', '재무계정과목', '금액', '관련', '프로그램', '비고']
                and len(income) == 22, '세입 자료')
        program = costs[9] + ' ' + costs[10]
        require(program == income[9] + ' ' + income[10], '세입 관련 프로그램')
        expenses = [['프로그램/단위사업', costs[8], *costs[3:6]],
                    [program, *costs[11:15]], [program, *costs[15:19]], costs[19:24],
                    costs[24:29], [costs[24], *costs[29:33]], costs[33:]]
        revenue = [[*income[:3], '관련 프로그램', income[5]], [*income[6:9], program, income[11]],
                   income[12:17], income[17:]]
        prompt[1:] = [[dict(type='text', text='(단위: ￦)')],
                      [dict(type='table', caption='세출', rows=expenses)],
                      [dict(type='table', caption='세입', rows=revenue)]]
    elif (subject, n) in (('accountingprinciples', 16), ('accountingprinciples', 19),
                          ('accounting', 14), ('accounting', 20)):
        # Preserve the separate bullet points in single-question practice.
        items = dev['plain'](prompt[1:]).split('○')
        require(len(items) == (7 if subject == 'accounting' else 5) and not items[0], '회계 조건')
        prompt[1:] = [[dict(type='text', text='○ ' + item.strip())] for item in items[1:]]
    q['prompt'] = dev['plain'](prompt)
    q['text'] = q['prompt'] + '\n' + '\n'.join(m + o for m, o in zip('①②③④', q['options']))


def notice_terms(terms, r, source):
    """The portal record of this exam links to the notice board instead of a file."""
    record = terms['record']
    y, m, d = r['examDate'].split('-')
    require((terms['examType'], terms['year']) == (r['examType'], r['year'])
            and record['stdrDe'] == f'{m}/{d}/{y}' and record['dataNm'].endswith(f'_{y}{m}{d}')
            and record['insttNm'] == '인사혁신처'
            and terms['catalogUrl'] == r['catalogUrl'] == f"https://www.data.go.kr/data/{record['publicDataPk']}/fileData.do"
            and terms['termsNote'] == r['termsNote'] == '이용허락범위 제한 없음'
            # COEX07 is the code behind the page wording above; no third-party copyright is flagged.
            and (record['useScopeCode'], record['usePrmisnEnnc'], record['dataCpyrhtensureAt']) == ('COEX07', 'N', 'N')
            and terms['noticeUrl'] == r['sourceUrl'] == source['sourceUrl']
            and re.search(r'bbsId=(\w+)', record['dataUrl'])[1] == re.search(r'bbsId=(\w+)', source['sourceUrl'])[1]
            and source['archiveSha256'] in [a['sha256'] for a in terms['archives']], '이용 조건')
    return f"data/originals/browser/{source['archiveSha256']}.zip"


def ministry_terms(terms, r):
    """The ministry's open bundle must hold this very paper."""
    record = terms['record']
    require(terms['catalogUrl'] == r['catalogUrl'] == f"https://www.data.go.kr/data/{record['publicDataPk']}/fileData.do"
            and terms['termsNote'] == r['termsNote'] == '이용허락범위 제한 없음'
            and record['insttNm'] == '인사혁신처' and record['dataUrl'] == terms['post']['url']
            and (record['useScopeCode'], record['usePrmisnEnnc'], record['dataCpyrhtensureAt']) == ('COEX07', 'N', 'N'),
            '이용 조건')
    files = terms['files'].get(f"{r['examType']}-{r['year']}", [])
    require(r['sourceSha256'] in [f['sha256'] for f in files], '공개 원본 묶음')


def build(r, *, check=True):
    exam, year, subject = r['examType'], r['year'], r['subjectId']
    if exam == 'regional9':
        require(year in (2022, 2023, 2024, 2025) and not r['pending'], '지역인재 검토 범위')
        if year == 2022:
            terms = read('mobile/content/reviews/terms-ministry-originals.json')
            for part in ('sourceSha256', 'hwpSha256', 'answerSha256'):
                ministry_terms(terms, dict(r, sourceSha256=r[part]))
        first = runpy.run_path(str(ROOT / 'scripts/prepare-mobile-first.py'))
        return first['build'](r)
    require(exam in ('national', 'local') and 2020 <= year <= 2025, '시행처·연도')
    require(r['examId'] == f'{exam}-9-{year}', '시험 ID')
    base, = [p for p in read('mobile/assets/bank/index.json')['papers']
             if p.get('examId') == r['examId'] and p['subjectId'] == 'korean']
    for field in ('booklet', 'sourceUrl', 'answerSourceUrl', 'examDate', 'answerPublished'):
        require(base[field] == r[field], field)
    title, = [s['name'] for s in read('mobile/content/catalog.json')['curriculum']['subjects']
              if s['id'] == subject]
    require(normalize(title) == r['subjectName'], '과목명')
    source, = [s for s in read('data/expansion/sources.json')['entries']
               if (s['examType'], s['year'], s['path']) == (exam, year, r['sourceFile'])]
    require(original(source) == (r['subjectName'], r['booklet']), '원본 책형')
    require(r['format'] in ('hwpx', 'hwp') and source['path'].endswith('.'+r['format']), '원본 형식')
    require(source['sha256'] == r['sourceSha256'] and
            source.get('candidateFile', f"data/staging/{source['sha256']}/questions.json") == r['stagingFile'], '원장')
    if (exam, year) == ('national', 2023):
        archive_path = notice_terms(read('mobile/content/reviews/terms-national-2023.json'), r, source)
    elif year <= 2022:
        ministry_terms(read('mobile/content/reviews/terms-ministry-originals.json'), r)
        require(source['sourceUrl'] == r['sourceUrl'], '공고')
        archive_path = f"data/originals/browser/{source['archiveSha256']}.zip"
    else:
        require(source['termsNote'] == r['termsNote'] == '이용허락범위 제한 없음'
                and source['sourceUrl'] == r['catalogUrl'], '이용 조건')
        archive_path = f'data/originals/downloads/{exam}-{year}-data-portal.zip'
    raw = verified(source['path'], source['sha256'])
    archive = verified(archive_path, source['archiveSha256'])
    with zipfile.ZipFile(archive) as z:
        require(z.read(source['archiveMember']) == raw.read_bytes(), '공식 ZIP과 원본 불일치')
    filename = f'{exam}-{year}-answers.pdf'
    require(r['answerFile'] == 'public/exams/'+filename and
            r['answerSha256'] == read('data/exam-hashes.json')[filename], '최종정답 파일')
    key, = [values for name, book, page, values in key_rows(exam, year)
            if (name, book, page) == (r['subjectName'], r['booklet'], r['answerPage'])]
    # The final key can accept more than one choice.
    accepted = {int(n): tuple(v) for n, v in r.get('accepted', {}).items()}
    require(all(len(v) > 1 and v[0] == r['answers'][n-1] for n, v in accepted.items())
            and key == [accepted.get(n, (v,) if v else ()) for n, v in enumerate(r['answers'], 1)], '최종정답')
    require(not r['expertReviewed'] and not r['currentStandardReviewed'], '검토 구분')
    pending = {
        ('national', 2024, 'network'): [6, 9, 13, 20],
        ('national', 2024, 'systemsecurity'): [4, 16, 18, 20],
        # The final key says "정답 없음", so the question cannot be graded.
        ('national', 2022, 'electrical'): [8],
        # Rules cited by these questions could not be read in the version in force.
        ('national', 2021, 'structure'): [20],
        ('national', 2020, 'management'): [4, 7],
        ('national', 2020, 'landscape'): [14, 16],
        ('local', 2022, 'landscape'): [7],
        ('local', 2022, 'libraryorganization'): [5, 8, 9],
        ('local', 2022, 'structure'): [13, 17],
    }.get((exam, year, subject), [])
    require([p['number'] for p in r.get('pending', [])] == pending, '보류 번호')
    for item in r.get('pending', []):
        require(item['reason'].strip() and item['officialAnswer'] == r['answers'][item['number']-1], '보류 근거')
    require([s['number'] for s in r['solutions']] == [n for n in range(1, 21) if n not in pending], '번호')
    for s in r['solutions']:
        require(s['unit'].strip() and s['summary'].strip() and len(s['choiceNotes']) == 4
                and all(v.strip() for v in s['choiceNotes']), '해설')
    placements = [(a['sourceMember'], a['sha256'], t['number'], t['target'])
                  for a in read(r['stagingFile'])['imageCandidates'] for t in a['placements']]
    expected = {
        ('local', 2023, 'structure'): [
            ('BinData/BIN0007.tif', 'c7f93a3a8ecce755605bf48c7554a238d79d0f75bee0f7ec9f24d2a9911576dc', 5, 'prompt'),
            ('BinData/BIN0002.tif', 'e49c0587c4cbc6224cdb3d3efb1f40dee6047e22c14e744b25da7c8f2c10d796', 6, 'prompt'),
            ('BinData/BIN0005.tif', '6630a80808c1688e34559e45d8b5a8d603995cd6420b9ff7b54bfd6b14481f7f', 6, 'option'),
            ('BinData/BIN0006.tif', '6d3c66dcf64146d438b9d579e881bc6d77bdcaa6806543d8e4981de906264c72', 6, 'option'),
            ('BinData/BIN0003.tif', '26f0af7fd6f1e0727800d3794840b2589927d2d5ed367124250101122687bcbf', 6, 'option'),
            ('BinData/BIN0004.tif', '938d6990d42e7ef391af4682aedb00fa0708d4afb07af131997e1db42291e6fb', 6, 'option'),
            ('BinData/BIN0008.tif', 'fcfb5ab5d9227fc79a789b199350446d4c90b1005e31b9da0f8535cf67ff6cf0', 7, 'prompt'),
            ('BinData/BIN0001.tif', '8c1afc5a6d796401da588b8cfff536dfa50b28418b34bc9b6ed1d8bdf897cece', 10, 'prompt')],
        ('local', 2023, 'construction'): [
            ('BinData/BIN0002.tif', '7c5deb44c74e942250b8a13cf4ee1e4c5f38fc6d151a180d0811b789271b8a97', 5, 'prompt'),
            ('BinData/BIN0001.tif', '7dbed60786737cab7eba3f942143d050877baf35cb306db6d7e5f08670dd95c4', 14, 'prompt')],
        ('local', 2024, 'chemistry'): [
            ('BinData/image2.tif', '274b7aa6231868b2b561b4fb8b793f4a11c249cfa751e02d8067a896049fc730', 18, 'prompt')],
        ('local', 2024, 'cadastralsurvey'): [
            ('BinData/image2.tif', '2cdc7843d1ba6bd12563ec3777aba4b688a16feb990da4fb1a68403916e95e1b', 17, 'prompt')],
        ('local', 2024, 'forest'): [
            ('BinData/image2.tif', '068f36f062d90a7507a202458874d2f2cfa55f01fcdd14d3d19866f7b1f89c60', 9, 'prompt')],
        ('local', 2024, 'electronics'): [
            ('BinData/image2.tif', '4a47e5bde4c447b4d3c881ae3cadd5c36e205fb16c12b82800aac1e956e72678', 3, 'prompt'),
            ('BinData/image3.tif', '47bc78e81cb160c0a41c289ad89dbbaa439b8726df121f2c53ca1f647b4a0342', 4, 'prompt'),
            ('BinData/image4.tif', 'cd22861c8e1c89cc139e51a4af0b19038fb5fe812973caf3d3efc7510ecf56b5', 6, 'prompt'),
            ('BinData/image5.tif', 'f503950c762c78ea4e1f2f1483614ebcfe1e013547df2aa612f17e4cf4e6e650', 7, 'prompt'),
            ('BinData/image6.tif', 'd191bc075bbe357fc555d95e5c73aae69ae5010e1b61937ddd7aa9fec54007e3', 8, 'prompt'),
            ('BinData/image7.tif', 'adee3601c24a3650171aea9876089376b80e5fbcfce48ccdae7975f45b0ff933', 9, 'prompt'),
            ('BinData/image8.tif', '0ba82478ac64dee0ca405b48a42790ee92e088b81f778e7970bd82d60fdd892e', 11, 'prompt'),
            ('BinData/image9.tif', '8710d0626f1977e2857735b57520581fabb8e646455450b79cc23849cd199295', 12, 'prompt'),
            ('BinData/image10.tif', '5ac42f8794ab5d2c9590e6b380c320c51e20b5fc8a642e85226b033f0387e07a', 12, 'option'),
            ('BinData/image11.tif', '43bc76621f4e33622116e547b91937e9345d8ca4e3f766b4537cecb115cab80f', 12, 'option'),
            ('BinData/image12.tif', '0cbffd54aeb7e1986081609677d3433dcfeeb5eb12ac80700ae3e503d2cc07ce', 12, 'option'),
            ('BinData/image13.tif', 'f803ef3adeb9bb2276a102853a5f05843b0d29bc8f1bb401344fdd4998dfe43d', 12, 'option'),
            ('BinData/image14.tif', '9727a876d97022756ca4f604bea7d000e4369cdd9483859f27a805ccb2047373', 13, 'option'),
            ('BinData/image15.tif', '64ff4c065ef866429d561b19d7b3cbd01dd09f0d97435feb9484318c7450d2a0', 13, 'option'),
            ('BinData/image16.tif', '958834470406f3b3f0eda856f1e1a18c7460819f99ee82a063c11a0535c6f192', 13, 'option'),
            ('BinData/image17.tif', 'fbf0d69acaf11e1209d45693c2cf82844941a1f0f023b4bca834a97ce6736aca', 13, 'option'),
            ('BinData/image18.tif', 'bdf0792343ea6e25ee747e26da9b1518511718989b912e2ce21ce9796b0c2235', 14, 'prompt'),
            ('BinData/image19.tif', 'e5ac7391ad3a6645868318654a241c6304d0c72fceb8fab9d679b3788be2d76e', 16, 'prompt'),
            ('BinData/image20.tif', 'aa4aa1a273e0f89f18f85e408263f484b3db73cc6024f20a6fd10c284fe9fc71', 17, 'prompt'),
            ('BinData/image21.tif', 'be1780a892426bf43f449021e64aecf991f8690539e5283f3f798bbae466c30c', 18, 'option'),
            ('BinData/image22.tif', 'adfe68633db3024174352baa449aea9a32e3484e348c7f24bcbd1ed803baa7ba', 18, 'option'),
            ('BinData/image23.tif', '094038abce1bbd04cc41b12414cdb8a14de87e8cca8900c300e2c39a3b73c94e', 18, 'option'),
            ('BinData/image24.tif', '84a205e873f75a2dab663e04e438e66afc55c1771050b8b34f9532dda1cc9c96', 18, 'option'),
            ('BinData/image25.tif', 'd454de40e819b0173f85f24a5810a7542e214bf70fa8b5268645a3aa8381077e', 19, 'prompt'),
            ('BinData/image26.tif', 'dcf34a43f433107212a3249155e125290703d33a14387d20a9bcd79628520a63', 20, 'prompt')],
        ('local', 2024, 'electrical'): [
            ('BinData/image2.tif', '2ba737ed7ccda95b26ed4a3445183b1e1c44e796ae05223f0782376bf3434a3a', 2, 'prompt'),
            ('BinData/image3.tif', '92a3b1899a7cede25752e63e75999089990e4511c0db882f5881d32192e9b4e8', 5, 'prompt'),
            ('BinData/image4.tif', '00b752049d63bfc46bfa5f3efccbd693ce44a4a9df612b18666e512bb1467575', 6, 'prompt'),
            ('BinData/image5.tif', '21ffd87019c77ee07055f83c8958b046ad61b9c8ff467ed5196b3e2df098768a', 7, 'prompt'),
            ('BinData/image6.tif', 'a6ee8c9b8e83e0e3ed6d6c20b507303a09bfce98618efcb99765540f56e5ef6e', 8, 'prompt'),
            ('BinData/image7.tif', '9e5001904b8f86eabaf6ce83291088232f459651c219c9687446d1ed2afa6ca3', 11, 'prompt'),
            ('BinData/image8.tif', 'ed3c7a2b0624e7f5e465f4a5f25d6be28ec404c9cc998ece2137ef1888fba88e', 14, 'prompt'),
            ('BinData/image9.tif', 'a9b169633231c14bbe478ccf6c0914b635953b11dcd1354149ebc2e4f4143d03', 15, 'prompt'),
            ('BinData/image10.tif', 'c5a137ac8baa28f0bcfef896c01dfaf2adf047a6169f76c3332f7e1af8d000b9', 16, 'prompt'),
            ('BinData/image11.tif', 'b40b59e786f5ffc58dd4b78776dcaec9584bce287c84b18c811df57c1cd2e938', 17, 'prompt'),
            ('BinData/image12.tif', 'bd81d5e384cb777790915f19d561591232871988f809f494392c6ab3741aabd9', 18, 'prompt'),
            ('BinData/image13.tif', 'bb818687d20ff048f0067dee69a2a4c9f9cca41c2f7d7cf3c95d15f75754c195', 20, 'prompt')],
        ('local', 2024, 'machines'): [
            ('BinData/image2.tif', '83718d28750ee6ee062c5fb33bb85246ca55ea3377293f150d8855ddac98c903', 13, 'prompt'),
            ('BinData/image3.tif', 'f6a4e5dbeff9d1912fab205f862061703ac5324bbcac38b900860a846f3e0aca', 19, 'prompt'),
            ('BinData/image4.tif', '301ba14cb259f2711c43660416ab89c2b99332ae5c91e8c142447268d21efd08', 20, 'prompt')],
        ('local', 2024, 'design'): [
            ('BinData/image2.tif', '8cd095c43a9b60ff57a9bdf84758023894b0b5ec6ee76bb083227cfe4e612a57', 20, 'prompt')],
        ('local', 2024, 'industrialchemistry'): [
            ('BinData/image2.tif', 'e75ad3ee4168944eea3e599057f902732bc056450727dea8f43be64b958dd544', 8, 'prompt'),
            ('BinData/image3.tif', '133071f09b788f31425954eeb454032d204d7fba044746fed1569474f7406516', 8, 'option'),
            ('BinData/image4.tif', '806c9c4194ad8c46533e1588b6c8aff79cdeec4160d4009369e4bc71cab75990', 8, 'option'),
            ('BinData/image5.tif', '5df2aa2c1fdd380f20c172b8b8fb08cc4ae29cff6739bb5d46ef7f020347dfdb', 8, 'option'),
            ('BinData/image6.tif', 'c1fa6db3a4bb9203b5894ee4578f7808e5a8a96322e955e41da4305e752449a9', 8, 'option'),
            ('BinData/image7.tif', '5ae38ed7b81eb3c7fb3c55d34335474b3b70e06e9f4d26560a1ce4261925b49e', 13, 'prompt')],
        ('local', 2024, 'structure'): [
            ('BinData/image2.tif', 'b0f5f104ab4732188049b9b3c6ad3e8fc8d220b88016a6f9e87718f8c7d60320', 6, 'prompt'),
            ('BinData/image3.tif', 'b3f719a871e1e83f84167128e0b5e807edd4de48bcf3d0dc60175c37c57bc279', 11, 'prompt'),
            ('BinData/image4.tif', '69b9af0a5c2a11f887952519492b6ab4808d68f5218e3cea65aad63c146a4ae1', 13, 'prompt'),
            ('BinData/image5.tif', '41cba36a040a2fdd01a26ec7c38a21e8f88dccd4751481445713cc201b8f5361', 18, 'prompt')],
        ('local', 2024, 'construction'): [
            ('BinData/image2.tif', 'b5dd0e2d23177ede858ca3533a276f2f658bbc3afae275fdce99f1af8cbd892e', 7, 'prompt')],
        ('national', 2024, 'chemicalengineering'): [
            ('BinData/BIN0004.tif', 'eff900fe8400e355c3f4e9d74118c901d4c00a1c8990568597e4f4e7fb028871', 9, 'prompt'),
            ('BinData/BIN0003.tif', '54f2df6cb43a2795d6f5da3659f743c699ef69ba9376de42aa70448de04841d6', 10, 'prompt'),
            ('BinData/BIN0002.tif', '7bd51412070e0357c3abf17af9ea29570dac4d04e107cc2863b1cbb1cca91323', 13, 'prompt'),
            ('BinData/BIN0001.tif', 'de66386e4792989c0eb4620c41de870d3fb7f9ef1fda765c14f4c90f2e929164', 20, 'prompt')],
        ('national', 2024, 'landscape'): [
            ('BinData/BIN0001.tif', '65f61c74ac0b6768d5c484f7d6bcd6d32534c7e2e6d90fab5dcff6939c66f6bb', 11, 'prompt')],
        ('national', 2024, 'systemsecurity'): [
            ('BinData/BIN0001.tif', 'eef335afb390c0a2c7057fc4f0f31ff123fe9e8931ef9a9aa7a19755c45a1fc7', 5, 'prompt')],
        ('national', 2024, 'electronics'): [
            ('BinData/BIN0003.tif', 'afda82bc4ed3f8ee53f5d8d2dcb9d452cfeaeb990ec5d189e1b2304ef8189a6f', 8, 'prompt'),
            ('BinData/BIN0004.tif', '312f98cd28b40fff4e00b10a10b68d49bcb7c7b910a47d906caf23c41c6a44cf', 10, 'prompt'),
            ('BinData/BIN0005.tif', '17dbdf01ff2d4b9e0ed677a04913b0d2930d0faf8bc8b7f8f0232604965a40bf', 11, 'prompt'),
            ('BinData/BIN0001.tif', 'fa9163d1887a9895c838ab76f40e01b4319882b83950054484164e7734f8e489', 13, 'prompt'),
            ('BinData/BIN0006.tif', '6e70f83d206e5315a9d81ebb9e74bb564c35df8962f82a433f301f813e242652', 14, 'prompt'),
            ('BinData/BIN0002.tif', '7402b4f78cef2c97265d4927b7fe4031ae1d850db670dcab2c8314b153755fc5', 16, 'prompt'),
            ('BinData/BIN000B.tif', 'f1b303f4d53730a887957bee4276a3f4312f82725af33f4727296910413b7e1f', 20, 'prompt'),
            ('BinData/BIN0007.tif', '9a6b132e02d9383b5df914a8cc28905f65614d903f2a68f2205d7105aba6624e', 20, 'option'),
            ('BinData/BIN0008.tif', '60a5adb9243a72bab2a9b4955ff4f853093a42392a22922669ac54b032df42a6', 20, 'option'),
            ('BinData/BIN0009.tif', 'ecce51a56ec54a819138a6dff6c70be0d0610cffb30fa507b7f9de3596291936', 20, 'option'),
            ('BinData/BIN000A.tif', '5a82be92e3d2bc47713674bf5d469122738f08f7fd454b459cdc8f3db435374d', 20, 'option')],
        ('national', 2024, 'electrical'): [
            ('BinData/BIN0005.tif', 'cf8deea4838e86b0370279f2354a9a5dd48b2d38723a7b94368c2f1928aa7c70', 1, 'prompt'),
            ('BinData/BIN0006.tif', 'c099297bf3913e150f16efb778bc7443d7cdc5d456cf16c2d0ba28a84d864376', 2, 'prompt'),
            ('BinData/BIN0001.tif', '0bb866204f378f70fd6a3f0fe26b889162c163f5b7c169117b72ed3aca4331d7', 3, 'prompt'),
            ('BinData/BIN0008.tif', '697707845cdeb005759a35a6976077dbf3fd01a2ebbf111adff9073a2c41a21e', 5, 'prompt'),
            ('BinData/BIN0007.tif', 'b6864035cc8f9952018dcc48905d29780bc70b305c4be0194d8debe3ea591bf2', 7, 'prompt'),
            ('BinData/BIN0002.tif', '353f1bb87f3126a452119ea92157b5534c3cca771fab070d663d682b70a4db7c', 8, 'prompt'),
            ('BinData/BIN0003.tif', '083b37705c71ee59f9a930ad66e09a946baf6969a3735015ceef7bd309950b83', 10, 'prompt'),
            ('BinData/BIN0009.tif', '8a441eaa10d172dc6fc3d0715ddc2f2b68fb44a031cc605c21971d6ed143445a', 13, 'prompt'),
            ('BinData/BIN000A.tif', '17fac1c55c715abd85a0a1b087872373ee7c0322f8398166ab764102047d9c3b', 14, 'prompt'),
            ('BinData/BIN000B.tif', 'ac99da7cf5fe8343e74f2f86eca4195bd27163dcdd9b2af5e3bf54296d863185', 15, 'prompt'),
            ('BinData/BIN000C.tif', '45bf45148ee57417a9b09d6b0ac00e1e8f35d8f24992376c21d4615240f53063', 16, 'prompt'),
            ('BinData/BIN0004.tif', '23bc94af48273655cf038e77cb94353ec0fdbc23d24e54b18e276dc4fb5e9e1d', 18, 'prompt'),
            ('BinData/BIN000D.tif', 'bd1b4426ea1324a5e4e6c43e7e5a8aeea74ac8d9a0dc467b33c02344dcb9f7e5', 19, 'prompt'),
            ('BinData/BIN000E.tif', '02e50a4d2ad7b94d8a8e928bb354051a7ce3628463913fd37cf98594d459b58f', 20, 'prompt')],
        ('national', 2024, 'machines'): [
            ('BinData/BIN0001.tif', '0cb1cec42e486b45bb6d51fa39cd75043b63736379f1aa47bd248751f1dcdfd0', 12, 'prompt'),
            ('BinData/BIN0002.tif', '6d992ad0d6f327459118979b49750c1990a2a32ff5b368271f9ffbfc38e69c89', 13, 'prompt')],
        ('national', 2024, 'algorithms'): [
            ('BinData/BIN0001.tif', 'ed6042d192b91729edd475bdf7627bb068b0c489087173b00759dbadd409d4df', 5, 'prompt'),
            ('BinData/BIN0002.tif', 'f62d3b821f4c3c636b40e2700e381294c72ff5a22ccdd68c721033dc604bbf7d', 11, 'prompt'),
            ('BinData/BIN0003.tif', '77775addb90879e0c7d8bc8a6c55de7e9bf3863d8803053fb1e4e26b7872ddb4', 12, 'option'),
            ('BinData/BIN0004.tif', 'b7def2ea0787da1bf004c121729a0d18effd97940b7d0f16590d333fc9833047', 12, 'option'),
            ('BinData/BIN0005.tif', '27896d7c52e00e3b8449bf4d4e661f0a987682ab499baf7082119c72f82f2555', 12, 'option'),
            ('BinData/BIN0006.tif', '11ea9b2447616bafc014160c1f891c6aeaf426b8801231d2c7a84e0c78e817f9', 12, 'option')],
        ('national', 2024, 'wireless'): [
            ('BinData/BIN0001.tif', '5cb4986025030faa63bbe3de13e98792ed396e5fd3d6b0240e00714649509430', 10, 'prompt'),
            ('BinData/BIN0002.tif', 'e08aed42614c080df12225cb09bc07c6d42a05b7be9099ceb2ef897f9e45f969', 18, 'prompt')],
        ('national', 2024, 'database'): [
            ('BinData/BIN0006.tif', 'a64c3d7c7a38399a4f1951a64206582ff15adf811c0f88dedde8ea9f8a0c7867', 7, 'option'),
            ('BinData/BIN0007.tif', 'f531af49067e2d33202f26af119ed7283caa21baaad8b47a31529b9467913d8a', 7, 'option'),
            ('BinData/BIN0004.tif', '64c21dbf068d22ae858f51fdb0bd77cfc7e78aef34e987137ecbec2cfca39233', 7, 'option'),
            ('BinData/BIN0005.tif', '501511aa5c5f6706a310f0b3965d52a1031ab62d288a9b27553417c85b5ef9e2', 7, 'option'),
            ('BinData/BIN0002.tif', 'bf64bb90187e24ad57c72d6f291dbb974896b46c4f9353d4b275375000d970b4', 8, 'prompt'),
            ('BinData/BIN0001.tif', '81a4855cd6f165bf433265af84e4a66c407ba8d9f6d9f6ddbc4c7bbacabf34f3', 11, 'prompt'),
            ('BinData/BIN0003.tif', '358111ba2a2e84ae9ff45117ddb3c451e270352fc4fba9aa699a925b8992c08f', 15, 'prompt')],
        ('national', 2024, 'network'): [
            ('BinData/BIN0001.tif', '161995443214a5d6e1e9fc401ec3bdc4e72f99bd562d6b2463c67369b9d00efe', 20, 'prompt')],
        ('national', 2024, 'machine'): [
            ('BinData/BIN0001.tif', '6c153bedef1c255db582f74a825c981f9b1c1ac5bd1159af0bc329af06d7f75b', 7, 'prompt')],
        ('national', 2024, 'design'): [
            ('BinData/BIN0002.tif', '7aa07d0557dadbfc9c62a42d2f502ab2fe8a0c80267796850c6e8349fa9b3100', 6, 'prompt'),
            ('BinData/BIN0001.tif', '67af68ba502131d6733e3e0e1daf6260c394ad0e64497ba28bb5fc5c0917aec1', 7, 'prompt'),
            ('BinData/BIN0003.tif', '17fdb098101f0ba4cf0c8f717106c426c56773857ac3f10472c3a47abff56fad', 11, 'prompt'),
            ('BinData/BIN0004.tif', '4d03ac7ae9ba153f99670b146042b8da7ae8cb7c5d6c82a1941802be2cd9ed7e', 17, 'prompt')],
        ('national', 2024, 'industrialchemistry'): [
            ('BinData/BIN0001.tif', 'd6a37eb100a725c3623865498d740c1887e6cfbdfe75a587ce28b7f1c045f522', 11, 'prompt'),
            ('BinData/BIN0002.tif', '145ae191a0b10b26e1b73992100d7f6b9bc5ad03f0bb7e338516e5532d92b8d6', 13, 'prompt'),
            ('BinData/BIN0003.tif', '5b15e6c75ea93724955748d712b97f2411af4d9c4deac86a862776c546d65395', 14, 'prompt'),
            ('BinData/BIN0005.tif', '65fc27985dac78e9320e9d57f0f96928985da83cdac25eeb29ce64c88be443dc', 14, 'option'),
            ('BinData/BIN0006.tif', '7b05b391a7d1046d62bfeaff3abb87275ad1ce192100343e1978a763ffd5c5d1', 14, 'option'),
            ('BinData/BIN0007.tif', '8bec7f416ae03351e113a24dac9d6b35f65e00780dda3b03979ceb59e9264a45', 14, 'option'),
            ('BinData/BIN0008.tif', '47b8dfb900e4332824548b3227c31980e8fb3a023b3cac364e10b3f4de7f2c78', 14, 'option'),
            ('BinData/BIN0004.tif', '7611f97707dbe8ae8a4659a7dfa2f922504d92e1619c7ce8eb5140ba24d29a57', 20, 'prompt')],
        ('national', 2024, 'structure'): [
            ('BinData/BIN0003.tif', '6a200af6163eda4bebf2bdbb50edd983f16a1a46f1039008e0064a566b4716a6', 4, 'prompt'),
            ('BinData/BIN0001.tif', '577ecdc0ab48c0dd1865f956352e2b40eebb8da59c911f4c476b3438211f7f6c', 6, 'prompt'),
            ('BinData/BIN0002.tif', 'b4774706d4fe2a031b52fbd2b9fadba18137b62f02e78f16adedfd858100d2f1', 17, 'prompt')],
        ('national', 2024, 'construction'): [
            ('BinData/BIN0003.tif', '9777031e28ee071488b239e43600bd675f526043b26a5296ab59254f37590593', 7, 'prompt'),
            ('BinData/BIN0001.tif', '788320875a0eb299962ebd5fe146587cd98ced24090938322dc3c9a50b231a1a', 14, 'prompt')],
        ('local', 2025, 'chemicalengineering'): [
            ('BinData/image2.tif', '62219614e3f99bdb562f5d6ccec001c6f9e528504e547541fc92d2da720c3693', 5, 'prompt'),
            ('BinData/image3.tif', '14784738e023511d7a2c315f4fb06f9756f96e359dd9fdc56c29081f36070d30', 14, 'prompt')],
        ('local', 2025, 'chemistry'): [
            ('BinData/image2.tif', '1ef9f2fa807815cfde3b11bcf3537bf0c0e71f910bc045e8c81b1c93f184131f', 7, 'prompt')],
        ('local', 2025, 'communications'): [
            ('BinData/image2.tif', '905574f47f5797f85e7f5e5fcf384bf60debe4d7c2fdd285d2cd5d75d993fc29', 18, 'prompt'),
            ('BinData/image3.tif', 'a3d606acc2d05028b1e9bcb4b5ada4591d12babeb6ca59295902f6523c381e53', 18, 'prompt'),
            ('BinData/image4.tif', 'a029db4a5b48a2a501c3efbbb8b4318ee74e951ee8cd3793ef705b2a0445a7a6', 19, 'prompt')],
        ('local', 2025, 'cadastralsurvey'): [
            ('BinData/image2.tif', 'a04a843457e9c2e2c712fa29bd75c1e176aa253b38e174489a038f7e46c548ae', 18, 'prompt'),
            ('BinData/image3.tif', '93ed56cf7a78ab1456d54fb52d5993a34d91112c0fc1b8153dbd03c68d8261fb', 20, 'prompt')],
        ('local', 2025, 'electronics'): [
            ('BinData/image2.tif', 'bec5c764a0f68ba38bba9301e0f55d98358e7c600c980be20dfd84d05094b8b6', 6, 'prompt'),
            ('BinData/image3.tif', '609bb7aa5ec1d01dce352d37c49597b85fd0702ae5d512505991bd2eb09a4369', 10, 'prompt'),
            ('BinData/image4.tif', '75ccc626b4f61d3d09ac48efea5a840e090e7ebca84477783d226609344005b7', 13, 'prompt'),
            ('BinData/image5.tif', '8f83a3850482290c3327865cf8e73569f1d3d48fc1afd32b6da3f6544d436ce3', 15, 'prompt'),
            ('BinData/image6.tif', 'b246476a60d5df6d995dd475c7e9301719ffff151f6cd5daa4a924271c6c4bb1', 16, 'prompt'),
            ('BinData/image7.tif', '36f277f2977dabc88b87284dbf80f7b8f65923dca82f0d563d5e20620fe1961d', 18, 'prompt'),
            ('BinData/image8.tif', '5a1ae851b853e03589a2a1d2b34a362855393fab20012dbc11f33c89da5f5601', 19, 'prompt'),
            ('BinData/image9.tif', '1bbe10eda6ad72907a89c75db4d68e1108614a78bf066b132e3ecd46b36fc4c7', 20, 'prompt')],
        ('local', 2025, 'electrical'): [
            ('BinData/image2.tif', 'a139a872d600306cff75ad523a4413eac24df63c4d384e5985cd9508634f052e', 2, 'prompt'),
            ('BinData/image3.tif', '515007f820d20c03846512c805a28d450fc934610d4f074107c07027b1bbea42', 3, 'prompt'),
            ('BinData/image4.tif', 'e174d6156f02ab071b978afd39eafda65a1be9a2e779926b238bbed26742a840', 5, 'prompt'),
            ('BinData/image5.tif', 'd1365ea30265f80ab1e3d592f3a67d14c937e0ce985269d5ad22185ed0a99d5f', 6, 'prompt'),
            ('BinData/image6.tif', 'c5a256ea40688fce6d4130c75c189f2255c5c921333957d17dfd4479ec8de7cb', 7, 'prompt'),
            ('BinData/image7.tif', '17c3c57ba88c9326591c2af1851088fcc4c23ef9a16211c5308f4d90685c69d9', 8, 'prompt'),
            ('BinData/image8.tif', 'de212e3c1a611f18e389ad4b8c5131e8910b2ed8df77b12d8277ecb2473f536b', 10, 'prompt'),
            ('BinData/image9.tif', '16becdf6709ca17ce6094097e66cbb72e08a41ebcbf04523440919022497027d', 11, 'prompt'),
            ('BinData/image10.tif', '253faff7e162295eca8a04d150973b098d69654375effde24e5ac029fa240b60', 12, 'prompt'),
            ('BinData/image11.tif', 'e508d7fd0f186e0902071187be2a3c938527d04a5ec650eb7aa7e070a9cb94a0', 13, 'prompt'),
            ('BinData/image12.tif', '80f135ca50fe19b1d2ca1d3e700f321c184893ed72f46a52857a8a520b3aabd3', 14, 'prompt'),
            ('BinData/image13.tif', 'f07431735a8beb5837732b6b17ae7a73ac17ca4b86f1dc6c7104dd6660eda085', 16, 'prompt'),
            ('BinData/image14.tif', '86032d9a190f5b71dd350f1daf3aedfd7d5779e4402ef425818f00b3e61dc41b', 17, 'prompt'),
            ('BinData/image15.tif', '1d74a86cae92d5139c93a2e0829dfb7bdf69582fedb7cb5df00e03fe457f1872', 18, 'prompt'),
            ('BinData/image16.tif', 'fa1612d99af462ab79ea1abe9ada1e822b5b13211d0559098b394f70a7758a68', 19, 'prompt'),
            ('BinData/image17.tif', '96349bc5b7e83ce5097ea24b517334df8c7a19c32ffd3b78e59ebb2b9ec07a3e', 20, 'prompt')],
        ('local', 2025, 'machines'): [
            ('BinData/image2.tif', '6db37050b0ad0dbaaeb514f1b0046942e0635cc3a89b49a3ae034324ff1c395d', 10, 'prompt')],
        ('local', 2025, 'design'): [
            ('BinData/image2.tif', '94dacf372f44c9d2e746235a1743669028bee4395921da18f102872ed2330c76', 9, 'prompt'),
            ('BinData/image3.tif', '22a6791b07e812191a2a95373c88181a1a87c90f613af37e225fc8fcca903f07', 12, 'prompt')],
        ('local', 2025, 'industrialchemistry'): [
            ('BinData/image3.tif', 'a5227e6cf7ae201e8bdb456b86aea3c5ec1a87cd6cf1ada52365dd9d02944d4e', 17, 'option'),
            ('BinData/image4.tif', '47fdcdce0dac103d0af658bb54ab000a4cffbbefcc7df578f5bd89c6d325b8bf', 17, 'option'),
            ('BinData/image5.tif', '8a0fd892a888f2838255dcb5acb0abcc273bd02e43d855c6e4c8a9a76b631d1f', 17, 'option'),
            ('BinData/image6.tif', '45796cbc663fb3b39e48a022d717c84ae030684d6e6361d939ee0024a4a5f8c4', 17, 'option'),
            ('BinData/image9.tif', '5c04ebaa4b7a594d449978a1bba90a1bea0a84a960e3c374a833ea9330b007a3', 20, 'option'),
            ('BinData/image10.tif', '48a0bcce29211d70d279379747f1ba6e154f9e88f0de3a5d6f3d52b99e197de1', 20, 'option'),
            ('BinData/image11.tif', '07427245bd219e68c350a26c53d8f36845fa807a4d6850d9920ce7f956d63f90', 20, 'option'),
            ('BinData/image12.tif', '176a99c9901b25804b9d102720c9a4d4d1475c77132c62e7cd700484523971c3', 20, 'option')],
        ('local', 2025, 'structure'): [
            ('BinData/image2.tif', 'e8020dc42aa01a9ac8ba4a0b1bf6cb04e776e4212f08cd699cd04d1fab942247', 3, 'prompt'),
            ('BinData/image3.tif', 'b158142b5b69ba102da7fbdf647e9a7c856787cce793f045f5f83ff7acd31e01', 5, 'prompt'),
            ('BinData/image4.tif', 'ea829c8872c54699fd0c0597b3123d9ce79e24540dd4a034a9274f47ea9e46dc', 11, 'prompt'),
            ('BinData/image5.tif', 'fbcc85c83318a5f2d5892dd455ceac92129426889cd3dfee2b6c38f94c4d37ec', 12, 'prompt'),
            ('BinData/image6.tif', '4f1a4eb9dadc872c5b6ad86c1a9506c34405ea37fbd3b525afdec8a55910ee58', 16, 'prompt'),
            ('BinData/image7.tif', 'ba663c6c4ce11f6422d49abfb27c053d270ca636ddbc05f97024fbb5aaddb99a', 19, 'prompt')],
        ('national', 2025, 'network'): [
            ('BinData/image2.tif', 'd7927f37d12b5401cb92e25e26e0658b35b627e561704f37d37e763f6470c068', 8, 'prompt'),
            ('BinData/image3.tif', '754f6a352d39093e3166d254d4bd21a3394427a648468140cf3d0366b790c350', 9, 'prompt'),
            ('BinData/image4.tif', 'bc01b389f1a3d0e77b490bb9fef7ea42c6464874a8351d853139f899a2a50509', 11, 'prompt')],
        ('national', 2025, 'industrialchemistry'): [
            ('BinData/image2.tif', '04d4ae4083b3ddc7acc6c3a29f1429a906dcbd9853da8f0c440646569f19484b', 10, 'prompt'),
            ('BinData/image3.tif', '97072116593e88fcf7ed1fd3bd3c5706026f4d1b7a88c444c784e89820a6ddf2', 10, 'option'),
            ('BinData/image4.tif', '93c5df0b1e2b8b56cfa6d11e1938d0fe2e55edb522727c224f3b37fec889139b', 10, 'option'),
            ('BinData/image5.tif', 'ee67086d5cb369288ea0fd3d3994328431d2110aaa5d41e22776faa8a28a8515', 10, 'option'),
            ('BinData/image6.tif', '43ed0dd13406c791566f30f7acbd21831f1a9c7d3271602edd4c687a090142f2', 10, 'option'),
            ('BinData/image7.tif', '9856b4d4f2c91399994c91ffdb5c2885b65738a485a60d5e5793dffa74bd2a62', 12, 'option'),
            ('BinData/image8.tif', '88cb3fe66539f09f0bacaa704e153299beb0f5100616267fc9c6816978325c4c', 12, 'option'),
            ('BinData/image9.tif', 'b9f1bb2e21acf5199c20528e5470e5fdf1b98be99ba00c3fa131988a649d4a8a', 12, 'option'),
            ('BinData/image10.tif', 'afe377d8da15b2d65f25f1673b6fc0da8f948ba09225cd3f3b1ba1a3bf189ace', 12, 'option'),
            ('BinData/image11.tif', '6a183066b85ba83594fa20a5478318c8fef471988363d2b42c807b6e1b3512e0', 13, 'option'),
            ('BinData/image12.tif', 'fcb40a09ad5e4ab5af093309f73d4637f0b05b9c31a59658724978ccaf8be289', 13, 'option'),
            ('BinData/image13.tif', 'f22fd7b29344a0bbf59ed8a42696dfb65c4f3a300c47d94c115daac5fa636178', 13, 'option'),
            ('BinData/image14.tif', 'c5926b6b9fb5c25a17c8264876158e8f2de7457169baf199bfd71d5a2d7e93ea', 13, 'option'),
            ('BinData/image15.tif', '8a4044b744af3b0cbd9de1e35928b35a36eeaa429ff547563db88989735ee89a', 14, 'prompt'),
            ('BinData/image16.tif', '980d11fe5eb8400995c7d4c8f71cc737404b1d908ca4adebe28e2f500e6e0f19', 18, 'prompt')],
        ('national', 2025, 'structure'): [
            ('BinData/image2.tif', 'a26edc405315c3c6c5f9faa16cd65a639d5af1e1effe7fc0cfe4e081edbb98ed', 8, 'prompt'),
            ('BinData/image3.tif', '8ad8c27b9574d7c1c839aa85c0c4e3ae0bae3ef3daab7ed494a3f9887a0cbd37', 11, 'prompt'),
            ('BinData/image4.tif', '59e78835b2244f251b9d7e2c1de151e70ef9da20516be76f69cbb6455737c8aa', 15, 'prompt'),
            ('BinData/image5.tif', '44216b73e02f94e6b8dc28cfb8724321ca6f1e150cff98416da85fc24959bd24', 17, 'prompt'),
            ('BinData/image6.tif', 'e577b95232a2bfac96319aa8fe394d26932b3b9d900f7e7a87284ede183f4caa', 20, 'prompt'),
            ('BinData/image7.tif', '11b89ac7bbac35502d9535374bc3192723c23e2aa61517373a738094e8c5fa0a', 20, 'prompt'),
            ('BinData/image8.tif', 'b3cbf47ecc6a76f9f862713424cdf987e3cc625ae66247773a4ae284b18abff7', 20, 'prompt'),
            ('BinData/image9.tif', 'a7d34ff9a8424581c98f1002c3ee4e33e18b0cce8c3b733b2df30170a7df7d4c', 20, 'prompt'),
            ('BinData/image10.tif', '529446ec3725e2bd12160b2374a33a5ba18c31a5eaeb70cdd01210b8ef57ecf6', 20, 'prompt')],
        ('national', 2025, 'chemistry'): [
            ('BinData/image3.tif', '98311f94e44aaa7c44e1eddb1f77130eeb917b3f00c9791d3ae3ed2615e3bc53', 10, 'prompt'),
            ('BinData/image6.tif', '9612cdc51c16de5037b3e48270dbce27a3d74c666d725bd64d96383c39aff4de', 10, 'option'),
            ('BinData/image7.tif', '7e52538295f007ec61215cdfd57bdbe3b1ee4b0060f267c99b84b7ee6ccf2b33', 10, 'option'),
            ('BinData/image8.tif', '4ecb21df490540f82db0ba04939c0110de90e4586739b06c533f0a925c6aa2a1', 10, 'option'),
            ('BinData/image9.tif', '808c39461e691363be8e420002553842ce6b8e345d180a12d8597334f6978df4', 10, 'option'),
            ('BinData/image15.tif', '165c28de89b8416555795b969c601c3ae78e2216bd942918c68efe535697a8f7', 13, 'option'),
            ('BinData/image19.tif', '8ce4b381d2f0d0896672f8425718a0dcc5503ba63525afb23a27202e07546f17', 18, 'prompt')],
        ('national', 2025, 'statisticsintro'): [
            ('BinData/image2.tif', '50c118f472fd52f7fd7a9a2d3c14e3b6a94229f78ff723d7ce9f47873d4be7f1', 2, 'option'),
            ('BinData/image3.tif', '64c055f84f487c9ca428c97c68cd9db9eeb16f9b8fa47283060c4e38d8cb0b01', 2, 'option'),
            ('BinData/image4.tif', '3f02a6bc922b3a06fe4ea693991562ec24ceedd17f88be0da8a1ab6972cbc360', 2, 'option'),
            ('BinData/image5.tif', '3e4f944d694976b137292a65fd4258acdfb6ae02dc4f3bf2533a7a3b058dcba4', 2, 'option')],
        ('national', 2025, 'electrical'): [
            ('BinData/image2.tif', '0b1823791ba1a6854e8ec7450e6375cca63e0bbda893475ea7d2eef54d5424a0', 3, 'prompt'),
            ('BinData/image3.tif', 'ce4ffc5621f5f4dc75600b148fec40e933417e44ced6f37f6a22edc1f2d0434a', 4, 'prompt'),
            ('BinData/image4.tif', '99c7b39fac277827f7495a89f90e114adeb81c094947fc390ff1198b60251fc1', 6, 'prompt'),
            ('BinData/image5.tif', 'fbf3beb0497cf7c6d168774f53a5363adec71f44de101973e330416fef1cae00', 7, 'prompt'),
            ('BinData/image6.tif', '3793af550324185a85a296bd1154772329bc1948742dbb0655a2c14043ac201f', 8, 'prompt'),
            ('BinData/image7.tif', '7f31b84cc44bab283d6ef10df74288fd115d77ff99e39fc6f49d9e65ac1e24df', 9, 'prompt'),
            ('BinData/image8.tif', '4fcbb67ac022f1eccd599da8f0de96c562c966a3311229306abf59a3df9b7be3', 10, 'prompt'),
            ('BinData/image9.tif', 'a1cc652bea21ba879b838bcf3f1b08c2dc092e1bfa10dd64abdd3b7b8a714ce7', 13, 'prompt'),
            ('BinData/image10.tif', 'c7a50666cf5c705f24774ba14565e1f102a8bedf09ba259aae5e2d34ebfda1ca', 14, 'prompt'),
            ('BinData/image11.tif', 'f0e2b1e5d76957703609d108bffdfaaa48a4cb3b3cd37bb2488961bdcb1351ef', 15, 'prompt'),
            ('BinData/image12.tif', '6ef956a6fbc29620b4c261133d94c6cf70603a386d80b5be324259ea6a717e3c', 17, 'prompt'),
            ('BinData/image13.tif', '0679fdd74e68bda10dc8f7b87d3a8956f83e2bf1d487f04ea3b709b7734d494b', 18, 'prompt'),
            ('BinData/image14.tif', 'dd63b63e74265616c9eb0cb85f2f09a1cc144a8e71d6e5a768a7bd288e10979b', 19, 'prompt'),
            ('BinData/image15.tif', '3cad2b10128c57f0a05e48839da8d28e46eac26471813992ea39f47be7268b79', 20, 'prompt')],
        ('national', 2025, 'electronics'): [
            ('BinData/image2.tif', 'a37c862ff901b2bd98418cd1f6a53b632e02924b1ddb3e38e7fac04ab8716241', 1, 'prompt'),
            ('BinData/image3.tif', '28537c8a637d2b4bb6693c351529ccf91c7d99d55ee067511d640ab6bb052eda', 2, 'prompt'),
            ('BinData/image4.tif', '27216645a2cda7f51637be8e5d74ff1b41f18db8fd6722f8620044c4a2819c34', 4, 'prompt'),
            ('BinData/image5.tif', '7981e182091d8d54c0cf1043b1bb3128f2b3991ea8bc666d14f30e47bb6ce6c7', 6, 'prompt'),
            ('BinData/image6.tif', '0f134efc6ff12796cf5f4d5644fa985f06b013d2e69c79936941f9d1fba01043', 7, 'prompt'),
            ('BinData/image7.tif', '75b03a4fd7773e7c760d74456ddd19744f836f97611d778bd1fa7bd4f123577d', 7, 'option'),
            ('BinData/image8.tif', '3c2deca9b10484615af475045c200f5d67f18f90d498e49c40c05f47f1383862', 7, 'option'),
            ('BinData/image9.tif', '9f584355c77a7566d2409f03cdd9313df92f46e827487db6008198a3e428d722', 7, 'option'),
            ('BinData/image10.tif', 'bf5f1e015979db4e9b172a2e87bc9e0f5c0485f82b3086af5f409ec0b54c6373', 7, 'option'),
            ('BinData/image11.tif', '0e5d8d9b327a9953d2f2ac2f910d49a8dcc658dd48b0ca9dfb41b94347fc73fd', 8, 'prompt'),
            ('BinData/image12.tif', '08ddd3bb9d24e442ff5dbb4e15a4805aabacc5aba80559193560cde53bc34ae9', 9, 'prompt'),
            ('BinData/image13.tif', '1eca03ae260bcbb952756a79dfb50486acf6977ae7bc744460d049baeca31745', 11, 'prompt'),
            ('BinData/image14.tif', 'e6a06fd2db38fe550abbc51ae52a29fb338ca25c99607bc2af33e9bb4686115a', 12, 'prompt'),
            ('BinData/image15.tif', '6db441be95c2bcbd0b88e147d679cd358f473ee5793da65796dc58a4a2bb9759', 13, 'prompt'),
            ('BinData/image16.tif', '877b61e9e293cf00efd74ff610fcf85eda5da7f7ca10676f02531e39fc01e9a6', 15, 'prompt'),
            ('BinData/image17.tif', '559f090d2bfaecf341f72a1ceb2eebb2106d813b7f088434bd8271750f5e5aec', 16, 'prompt'),
            ('BinData/image18.tif', 'baadcf9c30d719c661f7ff4c2d1a08b8f3ad8d9cb5e804c24da2fa5980b5e726', 18, 'prompt')],
        ('national', 2025, 'machines'): [
            ('BinData/image2.tif', '8b3f65283c36e4d55ec8a4e422637cf4d58d55609e63b00a903bebc70601e1fa', 6, 'prompt'),
            ('BinData/image3.tif', '4609a31e5e1ae86120575d8cf03d8d442b7528d611c6a309eac8b0db7f5de067', 7, 'prompt'),
            ('BinData/image4.tif', '21c84570f637c66a3dbdd60a95ce46fe7e90a38ecdd46f30408bb2d4330afc52', 8, 'prompt'),
            ('BinData/image5.tif', '1aef00d3e0b408da94b8a4d9861395b2432319d235e497ccd638a413556842e0', 10, 'prompt'),
            ('BinData/image6.tif', '505a72228408127be5882e821bc25a70837427c965c9cb43e3185a6703b08129', 19, 'prompt')],
        ('national', 2025, 'wireless'): [
            ('BinData/image2.tif', 'de71b9cafeec891a0740ef17c103510bfef340ec19406f0320cfafd9078d76e6', 4, 'prompt')],
        ('national', 2025, 'chemicalengineering'): [
            ('BinData/image2.tif', '83d33c91e7c375e0607894cb4cb98bbf89b5a40a68eed5b175227605611c1ba5', 14, 'prompt')],
        ('national', 2025, 'design'): [
            ('BinData/image2.tif', '8b24dec8b48977d76582063a4eca5df9cce4f8ce6b519bf89de50d49054b7952', 11, 'prompt'),
            ('BinData/image3.tif', '41d1c59e31fb320bf65e109ae83e516f91976ac968e04682ff965aaef92b92f5', 16, 'prompt')],
        ('national', 2025, 'algorithms'): [
            ('BinData/image2.tif', '772a12fa13fb2117a56568e00ae13336b007841dddeeeb1691a45a8388974904', 5, 'prompt'),
            ('BinData/image3.tif', '711e3f5e945e51c46fbfa9847825cd237d1f7976e071c28cc9a836e6b9bb05c5', 15, 'prompt'),
            ('BinData/image5.tif', '0ca61b84160331d0f1e47209230ae49647975516ee3c045cdbc0d76b551f77b6', 16, 'option'),
            ('BinData/image6.tif', '824892da72e19a4e1f4773c40fbc20b19bc88fb8c0997ad8792a305bbd7c7021', 16, 'option'),
            ('BinData/image7.tif', 'c8d13b2d779fe4634a2bd4342dcff092b9a360c6214b6c84a7f179952c3d99aa', 16, 'option'),
            ('BinData/image8.tif', '1b8cedcd3200b7f2aed0dc5fa20a918a2b2b76d51613d6f98af65f35235b5148', 16, 'option'),
            ('BinData/image9.tif', '8a3f68fa8b09bb38355d5203762f2f1807519cd0abd53d95a8fc0fe99dfe9ed1', 19, 'prompt')],
        ('local', 2025, 'libraryreference'): [
            ('BinData/image2.tif', 'cf2823968dc93be736e7ffc0ccc622995c633e7c26e432ad51322ddf6dc898f8', 2, 'option'),
            ('BinData/image3.tif', '4a8ff30b1abb4816af66056f6d450773e1786dae8ad765a027159a738c4a3721', 2, 'option'),
            ('BinData/image4.tif', 'ffa18b4f1d3094a50bd7dc391547817458ad10541c55db825492c0f0c0e8ef6b', 2, 'option'),
            ('BinData/image5.tif', '2d423ebfa1ecfec410cf0386703080ad89940ab382c3b0471a62f2beea6baf67', 2, 'option')],
        ('national', 2025, 'construction'): [
            ('BinData/image2.tif', 'a5bda59302066930587af00ebf0c11240cd18b7ca48899bd9e19b5bbd0697c25', 4, 'option'),
            ('BinData/image3.tif', 'e5c85cb3922b2be9229c22d0221fa2d059d892696a044ff324594367984cce8e', 4, 'option'),
            ('BinData/image4.tif', '8c9e155c1e67933f78368982ca4ec2cab54e2c28c6cbad8ae5dc8a39e2085079', 4, 'option'),
            ('BinData/image5.tif', '78cf6440f253b6870904195dda6e365af6efef37c3c71025017379009d596199', 4, 'option')],
        ('national', 2025, 'database'): [
            ('BinData/image2.tif', '63fb56ab34486eda6f242a9cfe76831c4fee095b76b8ee2f6bc45fe44e11d29d', 14, 'prompt')],
        ('local', 2025, 'food'): [
            ('BinData/image2.tif', 'bb50061d17a9aa1981ea1c5c54555da04279f65ad079d4dc501667be8fc8df82', 8, 'prompt')],
    }.get((exam, year, subject), [])
    layout = r.get('layout')
    if layout:
        # Newer ledgers keep their figure list beside the rest of the review.
        require(not expected, '그림 목록 중복')
        expected = [tuple(item) for item in layout.get('figures', [])]
    # The extraction groups repeated pictures by file; the ledger lists them as printed.
    order = {item: i for i, item in reversed(list(enumerate(placements)))}
    require(placements == sorted(expected, key=lambda item: order.get(item, -1)), '그림 대조 필요')
    if (exam, year, subject) == ('national', 2025, 'algorithms'):
        # The initial heap is inside a nested table, absent from imageCandidates.
        expected.insert(2, ('BinData/image4.tif', '1b9283c14ca6a94319bc710b35463e485fb73a1d84e654fc2db0adcc929840ff', 16, 'prompt'))
    if (exam, year, subject) == ('national', 2025, 'wireless'):
        # Question 8 embeds the waveforms in a one-cell HWP table.
        expected.append(('BinData/image3.tif', 'b1321cd6abcc25ff4dea6313a02e06985119c7b2edd7291577071df954d3e1cb', 8, 'prompt'))
    if (exam, year, subject) == ('local', 2025, 'industrialchemistry'):
        expected.extend([
            ('BinData/image2.tif', 'eb168b379de032b784d5afb326073c54327739db0ac48a2a93de6c37ab82a60b', 11, 'prompt'),
            ('BinData/image7.tif', '2e9c3705e5da279b23dce25f808a2a0a4cf04fc6988e82930e02c0f436cf351a', 19, 'prompt'),
            ('BinData/image8.tif', 'dd2f119b785f15e52abe95dd69230e7d54f6c5ad68c74b0510cddc50bf9fba6e', 20, 'prompt')])
        expected.sort(key=lambda item: int(item[0][13:-4]))
    if (exam, year, subject) == ('national', 2025, 'chemistry'):
        # HWP tables also contain reaction steps and underlined chemical symbols.
        expected.extend([
            ('BinData/image2.tif', '4b346aa5c912aebf5be3eb09cfb1e79343f32109ebc4dd26baa9283405a5542c', 6, 'prompt'),
            ('BinData/image4.tif', 'c3caeb3eac1175f0c49af7edb7f7b179d1a536fa484570034d2182d6054b3b10', 10, 'prompt'),
            ('BinData/image5.tif', '523a65786f266e77d56d3f64e375f03d7a2230600ce69349dfe71db84b86d8ff', 10, 'prompt'),
            ('BinData/image10.tif', 'fb539bf287944b1ec4b38f1be77e02c50dccfaa12d281864b8b5d8f34ec53cec', 11, 'prompt'),
            ('BinData/image11.tif', 'fd7781a08d2342973046729ede8106c2d2419bc2e1289f202584d91560ab3b7b', 11, 'prompt'),
            ('BinData/image12.tif', '221a0391c2370adcb0989ec431e9324cf6559f6ecb5139baa852510cd56f3dc6', 11, 'prompt'),
            ('BinData/image13.tif', '93b1406d724cce99968f8629221dc007529b54657932b00b20008b9e62aec3d8', 13, 'prompt'),
            ('BinData/image14.tif', '75936bbf82534120d386ccb137648cdfc13a3ed7ebab51de3771bf30b049b143', 13, 'prompt'),
            ('BinData/image16.tif', 'a270eefcd7a95c89b9e2a8092e4a7cf87d2ce5c9af3b814066248bbd3affad8f', 14, 'prompt'),
            ('BinData/image17.tif', '1a84c3299d2147948b33626ab0f9f194cf1c9a745375b989aa42eec11847f0e5', 14, 'prompt'),
            ('BinData/image18.tif', '46289eecbbc300f7a26024307d391f95ecef74dbf43552de9d41ae8222cb2444', 17, 'prompt')])
        expected.sort(key=lambda item: int(item[0][13:-4]))
    fragments = (layout or {}).get('fragments', [])
    require(set(fragments) <= {g['number'] for g in (layout or {}).get('drawings', {}).get('regions', [])}, '그림 조각')
    expected = [entry for entry in expected if entry[2] not in [*pending, *fragments]]
    # Re-extract under an isolated root, never rewrite the shared staging area.
    with tempfile.TemporaryDirectory(dir=ROOT) as tmp:
        path = Path(tmp)/source['path']
        path.parent.mkdir(parents=True)
        shutil.copyfile(raw, path)
        rows, images = dev['hwpx_paper'](
            dict(r, solutions=[dict(s, formula='') for s in r['solutions']]),
            '국가직' if exam == 'national' else '지방직', extract_root=Path(tmp), check_images=check)
    # One source file can be printed more than once, as with a repeated voting mark.
    files = list(dict.fromkeys(item[:2] for item in expected))
    require(len(images) == len(files) and len(rows) == 20 - len(pending), '내용 확인 필요')
    require([(a['sourceMember'], a['sha256']) for a in images] == files, '원본 그림 순서')
    paths = {(a['sourceMember'], a['sha256']): a['path'] for a in images}
    require([(q['number'], m['target'], m['path']) for q in rows for m in q['media']] ==
            [(n, target, paths[member, sha]) for member, sha, n, target in expected], '그림 위치')
    instructions = None
    if year in (2024, 2025) and subject in ('accountingprinciples', 'accounting'):
        instructions = ('본 과목 풀이 시 기업의 보고기간(회계기간)은 매년 1월 1일부터 12월 31일까지이고 '
                        '기업은 계속해서 ｢한국채택국제회계기준｣을 적용해 오고 있다고 가정하며, '
                        '자료에서 제시하지 않은 사항(예: 법인세 효과 등)은 고려하지 않음')
    elif (exam, year, subject) == ('local', 2025, 'localtax'):
        instructions = ('본 과목 풀이 시 제주특별자치도 설치 및 국제자유도시 조성을 위한 특별법령과 '
                        '이에 근거한 위임 조례는 고려하지 않음')
    elif exam == 'national' and year == 2025 and subject in (
            'election', 'international', 'laborintro', 'criminal', 'criminalgeneral',
            'procedure', 'procedureintro', 'tax'):
        instructions = '지문의 내용에 대해 학설의 대립 등 다툼이 있는 경우 판례에 의함'
        if subject == 'tax':
            instructions = ('○본 과목 풀이 시 세부담 최소화를 가정하며, 주어진 자료 이외의 다른 사항은 고려하지 않음'
                            '○' + instructions)
    elif (exam, year, subject) == ('local', 2023, 'structure'):
        instructions = ('본 문제는 국토교통부에서 고시한 건설기준코드(구조설계기준: KDS 14 00 00, '
                        '건축구조기준: KDS 41 00 00, 지반설계기준: KDS 11 00 00)에 부합하도록 출제함')
    elif year == 2025 and subject == 'structure':
        instructions = ('본 문제는 국토교통부에서 고시한 건설기준코드(구조설계기준: KDS 14 00 00, '
                        '건축구조기준: KDS 41 00 00)에 부합하도록 출제함')
    elif (exam, year, subject) == ('local', 2024, 'structure'):
        instructions = ('본 문제는 국토교통부에서 고시한 건설기준코드(구조설계기준: KDS 14 00 00, '
                        '건축구조기준: KDS 41 00 00, 소규모건축구조기준: KDS 42 00 00, 지반설계기준: KDS 11 00 00)에 부합하도록 출제함')
    elif (exam, year, subject) == ('national', 2024, 'structure'):
        instructions = ('본 문제는 국토교통부에서 고시한 건설기준코드(구조설계기준: KDS 14 00 00, '
                        '건축구조기준: KDS 41 00 00, 소규모건축구조기준: KDS 42 00 00)에 부합하도록 출제함')
    elif exam == 'national' and year == 2024 and subject in (
            'election', 'laborintro', 'criminal', 'criminalgeneral', 'procedure', 'procedureintro'):
        instructions = '지문의 내용에 대해 학설의 대립 등 다툼이 있는 경우 판례에 의함'
    if layout and layout.get('instructions'):
        require(instructions is None, '공통 조건 중복')
        instructions = layout['instructions']
    if instructions and r['format'] == 'hwp':
        preamble = read(r['stagingFile'])['preamble']
        require(instructions in ''.join(t.get('text', '') for line in preamble for t in line), '과목 공통 조건')
    elif instructions:
        with zipfile.ZipFile(raw) as z:
            section = ET.fromstring(z.read('Contents/section0.xml'))
        require(instructions in ''.join(section.itertext()), '과목 공통 조건')
    for q in rows:
        if instructions:
            q['paperInstructions'] = instructions
        if (exam, year) == ('national', 2024) and subject in ('accountingprinciples', 'accounting'):
            accounting_2024(q, subject)
        option = q['content']['options'][2]
        # The HWPX uses a horizontal cell border as the fraction bar.
        if (exam, year, subject, q['number']) == ('local', 2025, 'machine', 15):
            fraction, = [t for line in option for t in line if t['type'] == 'table']
            require(fraction['rows'] == [['1'], ['10,000']], '15번 분수')
            fraction.clear()
            fraction.update(type='text', text='1/10,000')
        # HWPX equation script gamma followed by a spacing mark means γ.
        if (exam, year, subject, q['number']) == ('local', 2025, 'food', 19):
            gamma, = [t for line in option for t in line if t.get('text') == 'gamma']
            gamma['text'] = 'γ'
        if (exam, year, subject, q['number']) == ('national', 2025, 'construction', 15):
            word, = [t for line in option for t in line if '0.3미  터' in t.get('text', '')]
            word['text'] = word['text'].replace('0.3미  터', '0.3미터')
        if q['options'][2] != dev['plain'](option):
            q['options'][2] = dev['plain'](option)
            q['text'] = q['prompt'] + '\n' + '\n'.join(
                m + o for m, o in zip('①②③④', q['options']))
        q.pop('solution')
        q['verification'].pop('fullPageVisualSelfChecked')
        q['verification']['sourceFormat'] = r['format']
        q['answerPage'] = r['answerPage']
        q['licenseUrl'] = r['catalogUrl']
        if q['number'] in accepted:
            q['acceptedAnswers'] = [v - 1 for v in accepted[q['number']]]
    images = [*images, *add_drawings(r, rows, dev['plain'], dev['media_places'])]
    return rows, images


def add_drawings(r, rows, plain, media_places):
    """Add print crops for figures drawn inside the HWP, which its extraction cannot read."""
    d = r.get('layout', {}).get('drawings')
    if not d:
        return []
    entries = read('data/expansion/sources.json')['entries']
    stem = lambda s: Path(s['archiveMember']).stem
    pdf, = [s for s in entries if s['path'] == d['pdfFile']]
    hwp, = [s for s in entries if s['path'] == r['sourceFile']]
    require(pdf['sha256'] == d['pdfSha256'] and stem(pdf) == stem(hwp) and pdf['path'].endswith('.pdf')
            and all(pdf[k] == hwp[k] for k in ('examType', 'year', 'sourceUrl')), '그림 원본 PDF')
    verified(pdf['path'], pdf['sha256'])
    regions = d['regions']
    keys = [f"{g['number']}-{g['target']}" for g in regions]
    require(len(set(keys)) == len(keys) and (len(regions) <= r['layout'].get('native', 0) or r['layout'].get('fragments')), '도형 수')
    civil = runpy.run_path(str(ROOT/'scripts/prepare-mobile-civil-history.py'))
    paths, assets = civil['render_regions'](
        dict(r, drawingFile=pdf['path'], drawingSha=pdf['sha256'], pdfRenderScale=d['scale']),
        [dict(g, nativeXmlSha256=k) for g, k in zip(regions, keys)], 'drawingFile', 'drawingSha')
    for g, k in zip(regions, keys):
        q, = [q for q in rows if q['number'] == g['number']]
        image = dict(path=paths[k], alt=g['alt'])
        require(g['alt'].strip(), '도형 설명')
        if g['target'] == 'prompt':
            at = g.get('afterParagraph', 0)+1
            # "replaces" drops the paragraph whose words are printed again inside the crop.
            q['content']['prompt'][at:at + bool(g.get('replaces'))] = [[dict(type='image', **image)]]
            q['prompt'] = plain(q['content']['prompt'])
        else:
            # A structure drawn inside a choice: the crop replaces its printed words.
            q['content']['options'][g['target']-1] = [[dict(type='image', **image)]]
            q['options'][g['target']-1] = g['alt']
        q['text'] = q['prompt'] + '\n' + '\n'.join(m + o for m, o in zip('①②③④', q['options']))
        q['media'] = media_places(q['content']['prompt'], q['content']['options'])
    return assets


def write(path, data, check):
    text = json.dumps(data, ensure_ascii=False, indent=2)+'\n'
    if not path.exists() or text != path.read_text(encoding='utf8'):
        if check:
            raise ValueError(f'재생성 필요 {path}')
        path.parent.mkdir(exist_ok=True)
        path.write_text(text, encoding='utf8')


def main(check):
    catalog = read('mobile/content/catalog.json')
    units = catalog['curriculum']['units']
    known = {(u['subjectId'], u['label']) for u in units}
    assets = read('mobile/content/assets.json')
    existing = {a['path']: a for a in assets['images']}
    files = set()
    for review in sorted((ROOT/'mobile/content/reviews').glob('nine-*.json')):
        rows, images = build(read(review), check=check)
        for image in images:
            path = image['path']
            if path in existing:
                require(existing[path] == image, '그림 원장 불일치')
            else:
                assets['images'].append(image)
                existing[path] = image
        output = DEST/review.name[5:]
        require(output.name == '{examType}-{year}-{subjectId}.json'.format(**rows[0]), '파일명')
        files.add(output)
        for q in rows:
            pair = q['subjectId'], q['unit']
            if pair not in known:
                digest = hashlib.sha256('-'.join(pair).encode()).hexdigest()[:12]
                units.append(dict(id='unit-'+digest, subjectId=pair[0], label=pair[1], sourceLabels=[pair[1]]))
                known.add(pair)
        write(output, dict(schemaVersion=1, questions=rows), check)
    require(files == set(DEST.glob('*.json')), '검토 원장 없는 과거 시험지')
    write(ROOT/'mobile/content/assets.json', assets, check)
    write(ROOT/'mobile/content/catalog.json', catalog, check)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    main(parser.parse_args().check)
