"""Rebuild the four reviewed 2026 computer-track papers in the Flutter bank."""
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

from hwpx import extract_hwpx, inline_text
from mobile_subject_gaps import ROOT, read, verified, normalize

spec = importlib.util.spec_from_file_location('civil', ROOT/'scripts/prepare-mobile-civil-history.py')
civil = importlib.util.module_from_spec(spec)
spec.loader.exec_module(civil)

REVIEWS = [f'mobile/content/reviews/dev-2026-{exam}-{subject}.json'
           for exam in ('national', 'local') for subject in ('computer', 'security')]
NUMBERS = list(range(1, 21))


def validate(r):
    exam, subject = r['examType'], r['subjectId']
    expected = ('가', '2026-04-04', '2026-04-13') if exam == 'national' else ('D', '2026-06-20', '2026-06-29')
    if (r['booklet'], r['examDate'], r['answerPublished']) != expected or r['examId'] != exam+'-9-2026':
        raise ValueError('시험일 또는 책형 불일치')
    source, = [x for x in read('data/expansion/sources.json')['entries']
               if x['examType'] == exam and x['year'] == 2026 and x['subjectId'] == subject]
    if (source['path'], source['sha256'], source['subjectName']) != (r['sourceFile'], r['sourceSha256'], r['subjectName']):
        raise ValueError('시험 원본 불일치')
    verified(r['sourceFile'], r['sourceSha256'])
    filename = f'{exam}-2026-answers.pdf'
    if r['answerFile'] != 'public/exams/'+filename or r['answerSha256'] != read('data/exam-hashes.json')[filename]:
        raise ValueError('최종정답 출처 불일치')
    with fitz.open(verified(r['answerFile'], r['answerSha256'])) as doc:
        words = doc[r['answerPage']-1].get_text('words')
        label, = [w for w in words if w[4] == r['subjectName']]
        book, *key = [normalize(w[4]) for w in sorted(words) if w[0] > 170 and abs(w[1]-label[1]) < 4]
        if book != r['booklet'] or len(key) != 20 or list(map(int, key)) != r['answers']:
            raise ValueError('최종정답 행 불일치')
    if [s['number'] for s in r['solutions']] != NUMBERS:
        raise ValueError('원본 번호 누락')
    for s in r['solutions']:
        if len(s['choiceNotes']) != 4 or not all(v.strip() for v in [s['summary'], *s['choiceNotes']]):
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


def table(xml):
    root = ET.fromstring(xml)
    # Nested blanks in security #17 are part of their parent paragraph.
    def cell(c):
        return '\n'.join(''.join(inline_text(t) for t in p.iterfind('.//{*}t'))
                          for p in c.findall('./{*}subList/{*}p'))
    rows = [[cell(c) for c in row.findall('./{*}tc')] for row in root.findall('./{*}tr')]
    if len(rows) > 1:
        assert len(rows) == 5 and all(len(row) == 4 for row in rows)
        return dict(type='table', caption='릴레이션', rows=rows)
    assert len(rows[0]) in (1, 9)
    return dict(type='text', text='  '.join(rows[0]))


def blocks(source, prefix, image, styles):
    result = []
    for paragraph in source:
        line = []
        for t in paragraph:
            if t['type'] == 'text':
                line.append(dict(type='text', text=t['text'].replace('\t', '  '), **styles[t['charStyle']]))
            elif t['type'] == 'sourceObject' and t['objectType'] == 'tbl':
                line.append(table(t['sourceXml']))
            elif t['type'] == 'image' and image and image['sourceMember'] == t['sourceMember']:
                line.append(dict(type='image', path=image['path'], alt='블록 암호 복호화 원본 그림'))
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
            return '\n'.join(' '.join(row) for row in t['rows'])
        return t.get('text', t.get('alt'))
    return '\n'.join(''.join(map(text, line)).strip() for line in lines)


def national(r):
    draft = extract_hwpx(ROOT/r['sourceFile'], ROOT)
    verified(r['stagingFile'], r['stagingSha256'])
    assert draft == read(r['stagingFile']) and not draft['issues']
    assert [q['number'] for q in draft['questions']] == NUMBERS
    styles = {}
    for xml in draft['charStylesXml']:
        style = ET.fromstring(xml)
        marks = {}
        if style.find('./{*}subscript') is not None:
            marks['sub'] = True
        if any(u.get('type') != 'NONE' for u in style.findall('./{*}underline')):
            marks['underline'] = True
        styles[style.get('id')] = marks
    figures = []
    for a in draft['imageCandidates']:
        with zipfile.ZipFile(ROOT/r['sourceFile']) as z:
            raw = z.read(a['sourceMember'])
        assert hashlib.sha256(raw).hexdigest() == a['sourceMemberSha256']
        data = verified(a['optimizedFile'], a['sha256']).read_bytes()
        with Image.open(io.BytesIO(raw)) as original, Image.open(io.BytesIO(data)) as optimized:
            crop = original.crop(a['cropPixels'])
            assert crop.size == optimized.size and crop.convert('RGB').tobytes() == optimized.convert('RGB').tobytes()
        path = 'images/national/2026/security/'+a['sha256']+'.webp'
        dest = ROOT/'mobile/content'/path
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)
        figures.append(dict(path=path, sourceFile=r['sourceFile'], sourceSha256=r['sourceSha256'],
                            reviewedAt=r['checkedAt'], sourceCropPixels=a['cropPixels'],
                            **{k: a[k] for k in ('sha256','bytes','width','height','sourceMember',
                                                 'sourceMemberSha256','lossless','resized')}))
    rows = []
    for q, s in zip(draft['questions'], r['solutions']):
        n = q['number']
        prompt = blocks(q['promptBlocks'], f'{n}.', figures[0] if figures else None, styles)
        assert [o['number'] for o in q['options']] == [1,2,3,4]
        options = [blocks(o['blocks'], mark, None, styles) for o, mark in zip(q['options'], '①②③④')]
        media = [dict(path=t['path'], alt=t['alt'], target='prompt', optionIndex=None, afterParagraph=i)
                 for i, line in enumerate(prompt) for t in line if t['type'] == 'image']
        rows.append(civil.make_record(r, '국가직', n, s, plain(prompt), list(map(plain, options)),
                                      prompt, options, media, set()))
    return rows, figures


def build(path):
    r = read(path)
    validate(r)
    r["solutions"] = [dict(s, formula="") for s in r["solutions"]]
    if r['format'] == 'hwpx':
        rows, assets = national(r)
    else:
        rows, assets = civil.build_pdf_paper(dict(r, pending=[]), '지방직')
    for row, s in zip(rows, r['solutions']):
        # Use the normal explanation and four notes, without civil design headings.
        row.pop('solution')
        row['verification'].pop('equations')
        row['verification'].pop('fullPageVisualSelfChecked')
        row['verification']['sourceFormat'] = r['format']
        row['answerPage'] = r['answerPage']
        if 'reference' in s:
            row['references'] = [dict(url=s['reference'], label='검토 근거')]
        if 'legalEvidence' in s:
            row['references'] = [dict(url=a['sourceUrl'], label=a['law']) for a in s['legalEvidence']]
    return rows, assets


def main(check):
    built = [build(path) for path in REVIEWS]
    questions = [q for rows, _ in built for q in rows]
    images = [a for _, assets in built for a in assets]
    catalog = read('mobile/content/catalog.json')
    units = catalog['curriculum']['units']
    for q in questions:
        if not any(u['subjectId'] == q['subjectId'] and u['label'] == q['unit'] for u in units):
            digest = hashlib.sha256((q['subjectId']+'-'+q['unit']).encode()).hexdigest()[:12]
            units.append(dict(id='unit-'+digest, subjectId=q['subjectId'], label=q['unit'], sourceLabels=[q['unit']]))
    outputs = {'catalog': catalog}
    for name, field, key, items in [('questions','questions','id',questions), ('assets','images','path',images)]:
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
    print(f'2026 전산개발 {len(questions)}문항, 원본 그림 {len(images)}개 확인')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    main(parser.parse_args().check)
