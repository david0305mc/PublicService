"""Read official HWP text, keeping a placeholder for each non-text object.

PDF and HWP names in the same official notice differ only by extension or
trailing spaces. Retain the PDF as the reference for layout and the HWP for
spacing. Never treat the disappearance of a formula or picture as empty text.
"""
import hashlib
import io
import re
import struct
import textwrap
import zlib

import olefile


OBJECT = '\ufffc'
CHOICES = '①②③④⑤'


def digest(data):
    return hashlib.sha256(data).hexdigest()


def records(raw):
    at = 0
    while at < len(raw):
        head, = struct.unpack_from('<I', raw, at)
        at += 4
        size = head >> 20
        if size == 4095:
            size, = struct.unpack_from('<I', raw, at)
            at += 4
        if size > len(raw) - at:
            raise ValueError('잘린 한글 파일')
        yield head & 1023, (head >> 10) & 1023, raw[at:at+size]
        at += size


def convert_control(match):
    char = match[0][0]
    if char == '\t':
        return ' '
    if char == '\x0b':  # table, drawing, equation, text box
        return OBJECT
    return ''


def read_stream(doc, path, flags):
    raw = doc.openstream(path).read()
    return records(zlib.decompress(raw, -15) if flags & 1 else raw)


def apply_styles(data, runs, shapes):
    # Offsets in PARA_CHAR_SHAPE count UTF-16 units, including control words.
    pieces = []
    ends = runs[1:] + [(len(data)//2, 0)]
    for (start, index), (end, _) in zip(runs, ends):
        value = data[2*start:2*end].decode('utf-16-le')
        attr, position = shapes[index]
        if attr & 0x18000:
            trans = '⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻⁽⁾' if attr & 0x8000 else '₀₁₂₃₄₅₆₇₈₉₊₋₍₎'
            if re.fullmatch('[0-9+()−－ -]+', value):
                value = value.replace('−', '-').replace('－', '-')
                value = value.translate(str.maketrans('0123456789+-()', trans))
            else:
                value += OBJECT
        if attr & 0xc or position:
            value += OBJECT
        pieces.append(value)
    return ''.join(pieces)


def hwp(data):
    with olefile.OleFileIO(io.BytesIO(data)) as doc:
        flags, = struct.unpack_from('<I', doc.openstream('FileHeader').read(), 36)
        if flags & 6:
            raise ValueError('보호 문서는 제외합니다.')
        shapes = [(struct.unpack_from('<I', b, 46)[0], any(b[35:42]))
                  for t, _, b in read_stream(doc, 'DocInfo', flags) if t == 21]
        for path in sorted(p for p in doc.listdir() if p[0] == 'BodyText'):
            data = None
            for tag, level, content in read_stream(doc, path, flags):
                if tag == 67:
                    data = content
                elif tag == 68 and data is not None:
                    text = apply_styles(data, list(struct.iter_unpack('<II', content)), shapes)
                    text = re.sub('[\x01-\x09\x0b\x0c\x0e-\x17].{7}',
                                  convert_control, text, flags=re.S)
                    yield level, text.replace('\x1f', ' ').replace('\x1e', ' ')
                    data = None
                elif tag == 77 and level == 2:
                    if struct.unpack_from('<HH', content, 4) == (1, 1):
                        yield 2, 'box'


def letters(text):
    return ''.join(re.findall('[가-힣A-Za-z0-9①-⑤]', text))


def paragraphs(lines):
    # One-cell text boxes may be reflowed. Never flatten grids or drawings.
    starts = [j for j, (level, _) in enumerate(lines) if level == 1]
    for first, end in zip(starts, starts[1:] + [len(lines)]):
        line = ' '.join(lines[first][1].split())
        children = lines[first+1:end]
        if (line == OBJECT and children[:1] == [(2, 'box')] and
                all(l == 3 and OBJECT not in s for l, s in children[1:])):
            box = '\n'.join(' '.join(t.split()) for _, t in children[1:] if t.strip())
            # Preserve meaningful indentation in Python examples.
            if re.search(r'(?m)^(def |class |while |for .*:$|if .*:$|elif |else:|print\()', box):
                box = textwrap.dedent('\n'.join(t.rstrip() for _, t in children[1:] if t.strip()))
            if box and not re.search(r'[{};]|_{3,}', box):
                line = '⟦' + box + '⟧'
        if line:
            yield line


def split(lines, count):
    """Split top-level text only. Nested text is kept with its PDF object."""
    questions = {}
    number = 0
    for line in paragraphs(lines):
        found = re.match(r'^\ufffc?(?:문\s*)?(\d{1,2})\.', line)
        if found and int(found[1]) == number + 1:
            number += 1
            questions[number] = [line[found.end():].strip()]
        elif number:
            questions[number].append(line)
    if number != count:
        return {}
    return {n: '\n'.join(value) for n, value in questions.items()}
