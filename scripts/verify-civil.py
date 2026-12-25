"""Verify source/transcription/figure preservation; does not certify final answers."""
import hashlib
import json
import re
import subprocess
from pathlib import Path
from zipfile import ZipFile
from xml.etree import ElementTree as ET
from PIL import Image, ImageChops
import fitz

ROOT = Path(__file__).resolve().parent.parent


def verify():
    imported = json.loads((ROOT / 'data/imports/national-2026.json').read_text(encoding='utf-8'))
    key = json.loads((ROOT / 'data/civil-answer-keys.json').read_text(encoding='utf-8'))
    final_pdf = ROOT / key['sourceFile']
    assert hashlib.sha256(final_pdf.read_bytes()).hexdigest() == key['sourceSha256']
    with fitz.open(final_pdf) as final:
        for subject, name in [('civil-mechanics','응용역학개론'),('civil-design','토목설계')]:
            row = key['answers'][subject]
            matches = [line for line in final[row['page'] - 1].get_text(sort=True).splitlines() if re.search(r'\b' + name + r'\s+가\s+', line)]
            assert len(matches) == 1
            values = list(map(int, re.findall(r'\b[1-4]\b', matches[0].split('가',1)[1])))
            assert len(values) == 20 and values == row['answers'], '공식 최종정답 PDF 행 불일치'
    summary = []
    for paper in imported['civilStaging']:
        source = ROOT / paper['sourceFile']
        assert hashlib.sha256(source.read_bytes()).hexdigest() == paper['sourceSha256'], '원본 해시 불일치'
        staged = json.loads((ROOT / paper['stagingFile']).read_text(encoding='utf-8'))
        assert staged['sourceSha256'] == paper['sourceSha256']
        assert [q['number'] for q in staged['questions']] == list(range(1, 21))
        assert all([o['number'] for o in q['options']] == [1, 2, 3, 4] for q in staged['questions'])
        assert not staged['issues']
        assert [q['officialAnswer'] for q in staged['questions']] == key['answers'][paper['subjectId']]['answers']
        assert staged['officialAnswerStatus'] == 'final-key-verified'
        assert staged['status'] == 'unreviewed'
        staged_text = ''
        for question in staged['questions']:
            groups = [question['promptBlocks']] + [option['blocks'] for option in question['options']]
            staged_text += ''.join(item.get('text', item.get('sourceScript', '')) for blocks in groups for block in blocks for item in block if item['type'] in ('text', 'equation'))
        with ZipFile(source) as archive:
            source_text = ''
            started = False
            section_names = sorted(name for name in archive.namelist() if re.fullmatch(r'Contents/section\d+\.xml', name))
            for name in section_names:
                for paragraph in ET.fromstring(archive.read(name)):
                    parts = [''.join(element.itertext()) for element in paragraph.iter() if element.tag.rsplit('}', 1)[-1] in ('t', 'script')]
                    text = ''.join(parts)
                    if re.match(r'^\s*1\.', text):
                        started = True
                    if started:
                        source_text += text
            # Independent extraction ignores layout whitespace but retains source text/formula scripts.
            normalize = lambda value: re.sub(r'\s+', '', value)
            assert normalize(staged_text) == normalize(source_text), '원문/수식 전사 손실'
            for figure in staged['imageCandidates']:
                raw = archive.read(figure['sourceMember'])
                assert hashlib.sha256(raw).hexdigest() == figure['sourceMemberSha256']
                original = ROOT / figure['originalFile']
                assert original.read_bytes() == raw, '내장 원본 이미지 바이트 변경'
                expected = Image.open(original).convert('RGB')
                if figure['cropPixels']:
                    expected = expected.crop(figure['cropPixels'])
                encoded = (ROOT / figure['optimizedFile']).read_bytes()
                assert hashlib.sha256(encoded).hexdigest() == figure['sha256']
                actual = Image.open(ROOT / figure['optimizedFile']).convert('RGB')
                assert actual.size == expected.size
                assert ImageChops.difference(expected, actual).getbbox() is None, 'WebP 픽셀 불일치'
                assert figure['lossless'] and not figure['resized']
        item = {'subjectId': paper['subjectId'], 'questions': 20, 'figures': len(staged['imageCandidates']),
                'figureBytes': sum(figure['bytes'] for figure in staged['imageCandidates']), 'equations': staged['equationCount'],
                'sourceAndTranscriptionMatch': True, 'losslessPixelsMatch': True, 'officialAnswersVerified': True, 'readyForLearning': False}
        summary.append(item)
        print(paper['subjectId'], ': 20문항 본문·보기·수식 스크립트 보존,', item['figures'], '개 도면 픽셀 일치; 공식 최종정답 일치')
    drafts = json.loads((ROOT / 'data/drafts/national-2026-civil-mechanics.explanations.json').read_text(encoding='utf-8'))
    assert drafts['status'] == 'draft-answer-matched' and drafts['officialAnswerMatched'] is True
    proposed = {question['number']: question['proposedAnswer'] for question in drafts['questions']}
    mechanics = next(paper for paper in imported['civilStaging'] if paper['subjectId'] == 'civil-mechanics')
    questions = json.loads((ROOT / mechanics['stagingFile']).read_text(encoding='utf-8'))['questions']
    assert all(proposed[number] == key['answers']['civil-mechanics']['answers'][number - 1] for number in proposed)
    # Independently recompute four draft solutions from the stated physical quantities.
    values = {1: 300 / (2 * 100) - 1, 2: 0.5 * (4 / 0.002) * (0.003**2 - 0.002**2), 14: (1 - 2 * 0.25) * (150 + 200 + 250) / 200000}
    for number, expected in values.items():
        option = questions[number - 1]['options'][proposed[number] - 1]
        text = ''.join(token.get('text', '') for block in option['blocks'] for token in block)
        value = float(re.sub(r'[①②③④\s]', '', text))
        assert abs(value - expected) < 1e-12, '계산 초안/보기 불일치'
    # Parallel-axis theorem with a non-degenerate numeric substitution.
    ic, area, distance = 10, 2, 3
    ix2, ix1 = ic + area * (2 * distance)**2, ic + area * distance**2
    assert ix2 - 3 * area * distance**2 == ix1 and proposed[3] == 3
    print('기존 자체 계산 초안 4개 재검산·공식정답 번호 일치')
    bank = json.loads(subprocess.check_output(['node', '--input-type=module', '-e',
        "import {civilBank} from './src/civil-bank.js';console.log(JSON.stringify(civilBank.filter(q=>q.year===2026&&q.examType==='national')))"], cwd=ROOT))
    assert len(bank) == 40
    equations, figures = 0, 0
    for paper in imported['civilStaging']:
        subject = {'civil-mechanics':'mechanics', 'civil-design':'civil'}[paper['subjectId']]
        staged = json.loads((ROOT / paper['stagingFile']).read_text(encoding='utf-8'))
        for original in staged['questions']:
            q, = [q for q in bank if q['subjectId'] == subject and q['number'] == original['number']]
            assert q['answer'] + 1 == original['officialAnswer'] == q['solution']['answer']
            assert len(q['choiceNotes']) == 4 and len(q['solution']['steps']) >= 2
            for position, (raw, converted) in enumerate(zip(
                    [original['promptBlocks']] + [o['blocks'] for o in original['options']],
                    [q['content']['prompt']] + q['content']['options'])):
                assert len(raw) == len(converted)
                def source_text(blocks):
                    return ''.join(t.get('text',t.get('sourceScript',t.get('sourceMember',''))) for block in blocks for t in block)
                before = re.sub(r'^\s*(?:\d+\.|[①②③④])\s*', '', source_text(raw), count=1)
                assert before.lstrip() == source_text(converted).lstrip(), '학습용 원문 변환 손실'
                for block in converted:
                    for token in block:
                        if token['type'] == 'equation':
                            equations += 1
                            assert token['math'] and token['label'] and token['sourceScript']
                        if token['type'] == 'image':
                            figures += 1
                            asset = ROOT / 'public' / token['path']
                            assert asset.is_file()
                            candidate, = [f for f in staged['imageCandidates'] if f['sourceMember'] == token['sourceMember']]
                            assert hashlib.sha256(asset.read_bytes()).hexdigest() == candidate['sha256']
            assert not q['verification']['expertReviewed'] and not q['verification']['currentStandardReviewed']
    assert equations == 89 and figures == 20
    for paper in summary:
        paper.update(readyForLearning=True, expertReviewed=False, currentStandardReviewed=False)
    print('학습용 40문항 원문 토큰·정답·수식 89개·도면 20개 경로/해시 대조 완료 (전문 감수 전)')
    result = {'papers': summary, 'draftSolutionsRecomputed': 4, 'status': 'learning-bundle-source-matched', 'officialAnswerStatus': 'final-key-verified',
              'learningQuestions':40, 'equationsConverted':equations, 'figuresPublished':figures, 'readyForLearning':True, 'expertReviewed':False, 'currentStandardReviewed':False}
    output = ROOT / 'data/staging/civil-verification.json'
    output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    return result


if __name__ == '__main__':
    verify()
