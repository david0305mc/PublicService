"""Reconcile HWP paragraphs with PDF boundaries and keep unsafe regions as art."""
import re

from seven_layout import whitespace
from seven_originals import CHOICES, OBJECT, letters

DIGITS = str.maketrans('⁰¹²³⁴⁵⁶⁷⁸⁹₀₁₂₃₄₅₆₇₈₉', '01234567890123456789')
UNSAFE = re.compile('[\x00-\x08\x0b-\x1f\ue000-\uf8ff\ufffc\ufffd]')


def comparable(value):
    return letters(value.translate(DIGITS))


def spans(areas, columns):
    for col, (_, top, _, bottom) in areas:
        for x, y, text in columns[col]:
            if top < y*2 < bottom:
                yield col, x, y, text


def split_options(source, count):
    # A passage can itself quote a sequence of circled digits.
    indices = [m for m in re.finditer(r'[①-⑤]', source)
               if source[:m.start()].count('⟦') == source[:m.start()].count('⟧')]
    if ''.join(m[0] for m in indices) != CHOICES[:count]:
        return None, None
    options = [source[m.end():n].strip() for m, n in
               zip(indices, [m.start() for m in indices[1:]] + [len(source)])]
    return source[:indices[0].start()].strip(), options


def restrict(areas, col, cut, after):
    result = []
    for c, (left, top, right, bottom) in areas:
        if (c < col if after else c > col):
            continue
        if c == col:
            if after:
                top = max(top, cut)
            else:
                bottom = min(bottom, cut)
        if bottom-top >= 5:
            result.append((c, (left, top, right, bottom)))
    return result


def before_choice(areas, rows, frame, choices):
    # Use the last complete series in the question, not labels within a chart.
    candidates = [(col, y) for col, x, y, t in rows
                  if x < 50 and t.strip().startswith('①')]
    for col, y in reversed(candidates):
        tail = ''.join(t for c, _, v, t in rows if c > col or c == col and v >= y-3)
        if comparable(tail) != comparable(choices):
            continue
        _, (left, top, right, _) = next(b for b in areas if b[0] == col)
        baseline = round(2*y)
        im = frame(col//2)
        step = 28 if im.width > 1300 else 24
        if baseline-step <= top:
            return col, top
        try:
            cut = whitespace(im, left, right, max(top, baseline-46),
                             baseline-15, baseline-step)
        except ValueError:
            continue
        return col, cut
    return None


def after_prompt(areas, rows, frame, expected):
    # Confirm the entire first paragraph, then cut in a blank row underneath.
    col, (left, top, right, bottom) = areas[0]
    first = ''
    last = 0
    for c, _, y, t in rows:
        if c != col:
            break
        first += comparable(t)
        last = max(y, last)
        if first == expected:
            break
        if not expected.startswith(first):
            return None
    if first != expected:
        return None
    baseline = round(2*last)
    if baseline+18 >= bottom:
        return None
    im = frame(col//2)
    strip = im.crop((left, baseline+5, right, min(bottom, baseline+36)))
    match = re.search(b'\x00{4,}', bytes(strip.getprojection()[1]))
    if not match:
        return None
    return baseline+5+match.start()+2


def convert(n, source, count, all_areas, columns, frame):
    areas = all_areas[n]
    rows = list(spans(areas, columns))
    item = {'page': areas[0][0]//2+1}
    # The HWP paragraph before Q(n+1) may introduce a shared passage.
    if any(isinstance(k, tuple) and k[0] == n+1 for k in all_areas):
        source = re.split(r'\n(?:※|\[\d+\s*[～~∼])', source)[0]
    question, options = split_options(source, count)
    if options is None:
        return item, areas
    legacy = areas[0][1][2] - areas[0][1][0] < 600
    number = ('문' if legacy else '') + str(n)
    pdf = comparable(''.join(r[-1] for r in rows))
    if (not UNSAFE.search(source) and all(options)
            and pdf == number + comparable(source)):
        if question:
            item['stem'] = question
        item['options'] = options
        return item, []
    # Art may be confined to the prompt, the passage or the answers.
    if all(v and not UNSAFE.search(v) for v in options):
        labels = ''.join(c+t for c, t in zip(CHOICES, options))
        boundary = before_choice(areas, rows, frame, labels)
        if boundary:
            remaining = restrict(areas, *boundary, after=False)
            if remaining:
                item['options'] = options
                areas = remaining
    first = question.split('\n')[0]
    if first and not UNSAFE.search(first):
        end = after_prompt(areas, rows, frame, number + comparable(first))
        if end is not None:
            rest = restrict(areas, areas[0][0], end, after=True)
            if rest:
                item['stem'] = first
                areas = rest
    return item, areas


def validate(n, item, images, areas, columns):
    """Conserve the complete ordered reading, including material kept in art."""
    original = comparable(''.join(r[-1] for r in spans(areas[n], columns)))
    current = comparable(''.join(r[-1] for r in spans(images, columns)))
    if item.get('stem') or not images:
        legacy = areas[n][0][1][2] - areas[n][0][1][0] < 600
        current = ('문' if legacy else '') + str(n) + comparable(item.get('stem', '')) + current
    if 'options' in item:
        current += comparable(''.join(c+t for c, t in zip(CHOICES, item['options'])))
    if original != current:
        raise ValueError(f'PDF 읽기 순서 불일치 {n}번')
    if not images and 'stem' not in item and not any(
            isinstance(k, tuple) and k[0] <= n <= k[1] for k in areas):
        raise ValueError(f'공통 지문 누락 {n}번')
