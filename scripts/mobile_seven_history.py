"""Recheck the app-only grade seven answer sheets against archived official files."""
import hashlib
import json
import re
import zipfile
from pathlib import Path

import fitz
import olefile

ROOT = Path(__file__).resolve().parents[1]
ARCHIVES = ROOT / 'data/originals/downloads/seven-history'
SHEETS = ROOT / 'mobile/content/seven-sheets.json'


def original(sheet, field, suffix):
    digest = sheet[field + 'Sha256']
    path = ARCHIVES / (digest + suffix)
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError(f'{sheet["exam"]} {field} checksum')
    return path


def compact(value):
    return ''.join((value or '').split())


def canonical(value):
    return (compact(value).replace('·', '').replace('ㆍ', '')
            .replace('(한문포함)', '').replace('(친족상속법제외)', ''))


def paper_files(sheet):
    """Map each relevant PDF to its normalized title without changing booklet IDs."""
    titles = set()
    with zipfile.ZipFile(original(sheet, 'paper', '.zip')) as archive:
        for member in archive.infolist():
            name = member.filename
            if not member.flag_bits & 0x800:
                name = name.encode('cp437').decode('cp949')
            name = name.split('/')[-1]
            if not name.endswith('.pdf') or '고졸' in name:
                continue
            label = name[:-4]
            if sheet['agency'] == '서울특별시':
                if '7급' not in label:
                    continue
                label = re.split(r'[_\(]', label)[0]
            else:
                if sheet['agency'] == '7급 PSAT':
                    label = re.split('[│ ]', label)[-1]
                else:
                    label = re.sub(r'^\d{6} .*?7급 (?:2차 )?', '', label)
                book = sheet['booklet']
                label, count = re.subn(rf'(-{book}(?:\(7급\))?|\({book}\))$', '', compact(label))
                assert count == 1, name
            title = canonical(label)
            assert title not in titles, name
            titles.add(title)
            yield title, name, archive.read(member)


def papers(sheet):
    titles = set()
    for title, name, data in paper_files(sheet):
        titles.add(title)
        with fitz.open(stream=data, filetype='pdf') as doc:
            assert len(doc) and all(not p.rect.is_empty for p in doc), name
    return titles


def rows(page):
    for table in page.find_tables().tables:
        for cells in table.extract():
            yield [compact(c) for c in cells]


def glyphs(sheet, page):
    # Three final PDFs omit Unicode for answer digits. Derive a separate map
    # per file from complete matching rows of the official HWP text preview.
    if 'crossCheckSha256' not in sheet:
        return {}
    with olefile.OleFileIO(str(original(sheet, 'crossCheck', '.hwp'))) as hwp:
        text = hwp.openstream('PrvText').read().decode('utf-16le')
    preview = {}
    width = 28 if sheet['agency'] == '국가직 7급' else 23
    for line in text.splitlines():
        cells = re.findall('<(.*?)>', compact(line))
        if len(cells) == width and cells[0].isdigit():
            preview[cells[1]] = cells[2:]
    mapping = {}
    matched = 0
    for row in rows(page):
        if row[1] in preview:
            matched += 1
            assert len(row) == width
            for token, value in zip(row[2:], preview[row[1]]):
                if mapping.setdefault(token, value) != value:
                    raise ValueError('conflicting HWP and PDF cells')
    assert matched >= 9 and set('1234') <= set(mapping.values())
    return mapping


def official(sheet):
    with fitz.open(original(sheet, 'answer', '.pdf')) as doc:
        codes = glyphs(sheet, doc[0])
        for page in doc:
            if sheet['agency'] == '7급 PSAT':
                text = page.get_text()
                header = text.split('영역')[-1].split()
                pairs = re.findall(r'^(\d+)\n([1-5])$', text, re.M)
                answers = {int(i): v for i, v in pairs}
                assert len(answers) == len(pairs) == 25
                yield header[0], header[2][0], [answers[i] for i in range(1, 26)]
                continue
            if sheet['examDate'] == '2025-11-01' and sheet['agency'] == '지방직 7급' and page.number:
                continue  # page 2 is the high school recruitment key
            for row in rows(page):
                if sheet['agency'] == '서울특별시':
                    if '7급' in row[0]:
                        yield row[0].split('(')[0], row[1], row[2:22]
                elif row[0].isdigit():
                    book, *answers = [codes.get(c, c) for c in row[2:]]
                    yield row[1], book.replace('Ⓑ', 'B'), answers


def verify(sheet):
    expected = {}
    multiple = {}
    for subject, book, cells in official(sheet):
        assert book == sheet['booklet']
        key = canonical(subject)
        assert key not in expected
        for i, value in enumerate(cells, 1):
            if ',' in value:
                multiple.setdefault(key, {})[str(i)] = list(map(int, value.split(',')))
        expected[key] = ''.join('-' if v in ('정답없음', '없음') else '+' if ',' in v else v for v in cells)
    assert papers(sheet) == expected.keys(), sheet['exam']
    if sheet['examDate'] == '2025-09-20':
        for existing in ('행정학', '행정법'):
            del expected[existing]
    assert expected == {canonical(s): a for s, a in sheet['subjects'].items()}, sheet['exam']
    assert multiple == sheet.get('multiple', {})


if __name__ == '__main__':
    if not __debug__:
        raise RuntimeError('Run verification without -O')
    # Unmapped fonts in the three cross-checked PDFs otherwise log per cell.
    fitz.TOOLS.mupdf_display_errors(False)
    for entry in json.loads(SHEETS.read_text()):
        verify(entry)
        print(entry['exam'], len(entry['subjects']))
