"""Rebuild the text, formulas, tables and figures of a paper from its review ledger.

Older HWP papers flatten boxed text and tables into one paragraph and use many
equation spellings. Everything that needs a human reading of the printed page is
recorded in the ledger's "layout" object, then checked against the source:

  figures       every image member, hash and position, in extraction order
  equations     source script -> printed text, or "=script" for a stacked formula
  tables        printed rows replacing one paragraph; no character may be lost
  lines         printed line breaks of a boxed paragraph
  choices       printed heading and four choices that the source keeps in one table
  embedded      questions whose first choices were left at the end of the prompt
  replacements  small source repairs such as a fraction drawn with cell borders
  drawings      print crops of drawn figures, taken from the notice's PDF of the same paper
  fragments     questions whose pictures are only pieces of a drawn figure, dropped for a print crop
  native        number of drawn objects checked by eye because extraction skips them
  alts          image descriptions in reading order, by question number

Unknown equation commands and unused ledger entries are errors.
"""
import re
import unicodedata

from hwp_math import SYMBOLS, convert, printed_braces

WORDS = {'rarrow': '→', 'RARROW': '⇒', 'larrow': '←', 'EXARROW': '⇌', 'lrarrow': '↔', 'uarrow': '↑',
         'darrow': '↓', 'TIMES': '×', 'times': '×', 'DIV': '÷', 'div': '÷', 'LEQ': '≤', 'leq': '≤', 'le': '≤',
         'GEQ': '≥', 'geq': '≥', 'ge': '≥', 'TRIANGLE': 'Δ', 'triangle': 'Δ', 'DELTA': 'Δ', 'OMEGA': 'Ω',
         'SIGMA': 'Σ', 'PHI': 'Φ', 'GAMMA': 'Γ', 'THETA': 'Θ', 'PI': 'Π', 'LAMBDA': 'Λ', 'PSI': 'Ψ',
         'psi': 'ψ', 'chi': 'χ', 'kappa': 'κ', 'zeta': 'ζ', 'inf': '∞', 'INF': '∞', 'CDOT': '·', 'cdot': '·',
         'BULLET': '∙', 'DEG': '°', 'deg': '°', 'PRIME': '′', 'ANGLE': '∠', 'ohm': 'Ω', 'NEQ': '≠', 'neq': '≠',
         'APPROX': '≈', 'approx': '≈', 'SIM': '∼', 'sim': '∼', 'PROPTO': '∝', 'propto': '∝', 'LITER': 'ℓ',
         'liter': 'ℓ', 'ell': 'ℓ', 'CDOTS': '⋯', 'cdots': '⋯', 'LDOTS': '…', 'PLUSMINUS': '±', 'therefore': '∴',
         'partial': '∂', 'AST': '∗', 'OPLUS': '⊕', 'mho': '℧', 'LEFT': '', 'RIGHT': '', 'left': '', 'right': '',
         'rm': '', 'it': '', 'RM': '', 'IT': ''}
WORDS.update({k: v for k, v in SYMBOLS.items() if k not in WORDS and len(k) > 1 and k not in ('eq', 'Th', 'sum', 'vbar')})
# Layout commands have no faithful one-line reading; the ledger must supply one.
STACKED = {'over', 'atop', 'sqrt', 'root', 'sum', 'int', 'oint', 'prod', 'lim', 'cases', 'pile', 'lpile', 'cpile',
           'matrix', 'pmatrix', 'bmatrix', 'dmatrix', 'eqalign', 'rel', 'buildrel', 'under', 'scale', 'color',
           'bigg', 'box', 'from', 'to', 'binom', 'choose'}
ACCENTS = {'bar': '\u0305', 'hat': '\u0302', 'dot': '\u0307', 'vec': '\u20d7', 'ddot': '\u0308', 'tilde': '\u0303'}
PADDED = '=<>≤≥→⇌≠≈←↔⇒∝×÷'
SPLIT = r'(?<![A-Za-z])(rm|it)(?=[A-Za-z0-9])'


def without_pictures(q):
    """Drop picture pieces, such as one ring of a structure, that a print crop replaces."""
    found = []

    def words(blocks):
        found.extend(t for line in blocks for t in line if t['type'] == 'image')
        return [[t for t in line if t['type'] != 'image'] for line in blocks]
    q = dict(q, promptBlocks=words(q['promptBlocks']),
             options=[dict(o, blocks=words(o['blocks'])) for o in q['options']])
    if not found:
        raise ValueError(f"{q['number']}번 그림 조각 확인 필요")
    return q


def inline(script):
    """Convert a one-line HWP formula to styled text tokens, or fail."""
    # HWP reads the font commands even when the following letters are attached.
    source = re.sub(SPLIT, r'\1 ', script, flags=re.I)
    script = printed_braces(source)
    words = re.findall(r'"[^"]*"|[A-Za-z]+|\d+(?:[.,]\d+)*|->|<=|>=|!=|\s+|.', script)
    out, index = [], 0

    def put(text, level):
        if text:
            out.append([text, level])

    def unit(level):
        nonlocal index
        while index < len(words) and words[index].isspace():
            index += 1
        if index >= len(words):
            raise ValueError('수식 끝 오류: ' + script)
        word = words[index]
        index += 1
        if word == '{':
            while index < len(words) and words[index] != '}':
                step(level)
            if index >= len(words):
                raise ValueError('수식 괄호 확인 필요: ' + script)
            index += 1
        elif word in ('_', '^'):
            if level:
                raise ValueError('이중 첨자 확인 필요: ' + script)
            unit('sub' if word == '_' else 'sup')
        elif word in ACCENTS:
            start = len(out)
            unit(level)
            part = ''.join(t for t, _ in out[start:]).strip()
            if len(part) != 1:
                raise ValueError('수식 윗줄 확인 필요: ' + script)
            out[start:] = [[part + ACCENTS[word], level]]
        elif word.lower() in STACKED:
            raise ValueError('쌓인 수식 확인 필요: ' + script)
        elif word == '}':
            raise ValueError('수식 괄호 확인 필요: ' + script)
        elif word in ('`', '~'):
            put(' ', level)
        elif word == '->':
            put('→', level)
        elif word in ('<=', '>=', '!='):
            put({'<=': '≤', '>=': '≥', '!=': '≠'}[word], level)
        elif word.startswith('"'):
            put(word[1:-1], level)
        elif re.fullmatch('[A-Za-z]+', word):
            if word in WORDS:
                put(WORDS[word], level)
            elif word.lower() in {k.lower() for k in WORDS if len(k) > 3}:
                raise ValueError('수식 명령 확인 필요: ' + word)
            elif re.match('DELTA|OMEGA|SIGMA|LAMBDA|THETA|GAMMA', word):
                # HWP printed these as Greek letters only when it separated them itself.
                raise ValueError('붙은 그리스 문자 확인 필요: ' + word)
            else:
                put(word, level)
        elif word != "'":
            put({'-': '−', '－': '−', '＝': '=', '＋': '+', '⦃': '{', '⦄': '}'}.get(word, word), level)

    def step(level):
        nonlocal index
        if words[index].isspace():
            index += 1
        else:
            unit(level)

    while index < len(words):
        step(None)
    merged = []
    for text, level in out:
        if merged and merged[-1][1] == level:
            merged[-1][0] += text
        else:
            merged.append([text, level])
    tokens = []
    for i, (text, level) in enumerate(merged):
        if level is None:
            text = re.sub(f'\\s*([{PADDED}])\\s*', r' \1 ', text)
            text = re.sub(' +', ' ', text)
            text = text.lstrip() if i == 0 else text
            text = text.rstrip() if i == len(merged)-1 else text
        else:
            text = text.strip()
        if text:
            tokens.append(dict(type='text', text=text, **({level: True} if level else {})))
    if not tokens:
        raise ValueError('빈 수식: ' + source)
    tokens[0]['sourceScript'] = source
    return tokens


def markup(value, script):
    """Read reviewed text with _{sub}, ^{sup} and __{underline} marks."""
    tokens = []
    for mark, inner, text in re.findall(r'(__|_|\^)\{([^{}]*)\}|((?:(?!__\{|_\{|\^\{).)+)', value, re.S):
        style = {'__': 'underline', '_': 'sub', '^': 'sup'}.get(mark)
        tokens.append(dict(type='text', text=inner or text, **({style: True} if style else {})))
    tokens[0]['sourceScript'] = script
    return tokens


def label(tree):
    from hwp_math import plain
    value = plain(tree)
    return re.sub(r'_\((\w)\)', r'_\1', value)


def stacked(value, script):
    # Multi-letter indices (surr, max) are printed as words in these papers.
    tree = convert(value, words=True)
    return [dict(type='equation', sourceScript=script, math=tree, label=label(tree))]


def letters(text):
    """Characters for comparison, without layout spaces or index styling."""
    text = unicodedata.normalize('NFKC', text).replace('−', '-').replace('⁄', '/')
    return sorted(c for c in text if not c.isspace())


def join_numbered(questions, joined):
    """Put back a quoted paragraph such as "3. ..." that was read as the next question."""
    result = list(questions)
    for item in joined:
        i, = [i for i, q in enumerate(result) if q['number'] == item['number'] and not q['options']]
        part = result.pop(i+1)
        if part['number'] != item['heading']:
            raise ValueError(f"{item['number']}번 안의 번호 문단 확인 필요")
        result[i] = dict(result[i], promptBlocks=result[i]['promptBlocks'] + part['promptBlocks'],
                         options=part['options'])
    return result


def split_embedded(q):
    """Move the choices printed before the first extracted one out of the last prompt paragraph."""
    marks = '①②③④'[:4-len(q['options'])]
    *before, last = q['promptBlocks']
    spots = [i for i, t in enumerate(last) if t.get('text', '').strip()[:1] in tuple(marks)]
    if not marks or [last[i]['text'].strip()[0] for i in spots] != list(marks):
        raise ValueError(f"{q['number']}번 본문 속 선지 확인 필요")
    options = [dict(number=n, blocks=[last[a:b]]) for n, (a, b) in enumerate(zip(spots, spots[1:]+[None]), 1)]
    return dict(q, promptBlocks=before + [last[:spots[0]]], options=options + q['options'])


class Layout:
    def __init__(self, review, styles, paths):
        self.data = review['layout']
        unknown = set(self.data) - {'figures', 'equations', 'tables', 'lines', 'replacements', 'alts', 'instructions', 'native', 'choices', 'joined', 'embedded', 'drawings', 'fragments'}
        if unknown:
            raise ValueError(f'배치 항목 확인 필요 {unknown}')
        self.styles, self.paths = styles, paths
        self.equations = self.data.get('equations', {})
        self.used = set()

    def native(self, objects):
        if len(objects) != self.data.get('native', 0):
            raise ValueError(f'그리기 개체 확인 필요 {len(objects)}')

    def equation(self, script):
        if script in self.equations:
            self.used.add(script)
            value = self.equations[script]
            return stacked(value[1:], script) if value.startswith('=') else markup(value, script)
        if re.search(r'(?<![A-Za-z])(over|sqrt)(?![A-Za-z])', script):
            return stacked(script, script)
        return inline(script)

    def paragraphs(self, source, prefix):
        result = []
        for paragraph in source:
            line = []
            for t in paragraph:
                if t['type'] == 'text':
                    text = t['text'].replace('\t', '  ').replace('\U000f0854', '『').replace('\U000f0855', '』').replace('\U000f081b', '|')
                    # Hangul's private marks for a tall bracketed fraction: ( ) and two spacers.
                    text = text.replace('\U000f000c', '(').replace('\U000f000d', ')').replace('\U000f0018', '').replace('\U000f0019', '')
                    if re.search('[\ue000-\uf8ff\U000f0000-\U0010ffff]', text):
                        raise ValueError('전용 글자 확인 필요 ' + ascii(text))
                    line.append(dict(type='text', text=text, **self.styles[t['charStyle']]))
                elif t['type'] == 'equation':
                    line.extend(self.equation(t['sourceScript']))
                elif t['type'] == 'image':
                    line.append(dict(type='image', path=self.paths[t['sourceMember']], alt=''))
                else:
                    raise ValueError('미검토 원본 요소 ' + t['type'])
            result.append(line)
        # The number and its period can be separate runs.
        head = ''
        while head != prefix:
            if not result or not result[0]:
                raise ValueError('문항·선지 경계 오류 ' + prefix)
            token = result[0].pop(0)
            text = token.get('text', '').lstrip() if not head else token.get('text', '')
            if not text.strip():
                continue
            size = len(prefix) - len(head)
            if text[:size] != prefix[len(head):][:len(text)]:
                raise ValueError('문항·선지 경계 오류 ' + prefix)
            head += text[:size]
            if text[size:].strip():
                result[0].insert(0, dict(token, text=text[size:].lstrip()))
        return result

    def question(self, q, plain):
        n = q['number']
        if n in self.data.get('embedded', []):
            q = split_embedded(q)
        if n in self.data.get('fragments', []):
            q = without_pictures(q)
        # Papers up to 2022 print the number as "문 1.".
        first = ''.join(t.get('text', '') for t in q['promptBlocks'][0]).replace('\t', '  ')
        label = re.match(rf'\s*(문 +{n}\.)', first)
        prompt = self.paragraphs(q['promptBlocks'], label[1] if label else f'{n}.')
        tabled = self.items('choices', n)
        if [o['number'] for o in q['options']] != ([] if tabled else [1, 2, 3, 4]):
            raise ValueError(f'{n}번 선지 확인 필요')
        if tabled:
            options = self.tabled_choices(prompt, *tabled, plain)
        else:
            options = [self.paragraphs(o['blocks'], mark) for o, mark in zip(q['options'], '①②③④')]
        for item in self.items('replacements', n):
            group = prompt if item['target'] == 0 else options[item['target']-1]
            line = group[item['paragraph']]
            if letters(plain([line])) != letters(item['source']):
                raise ValueError(f'{n}번 보정 원문 확인 필요: {plain([line])!r}')
            images = [t for t in line if t['type'] == 'image']
            line[:] = markup(item['text'], None) + images
            line[0].pop('sourceScript')
        for i, line in enumerate(prompt):
            if i:
                self.bullets(line)
        for item in self.items('lines', n):
            prompt[item['paragraph']] = self.breaks(prompt[item['paragraph']], item['before'], n)
        for item in sorted(self.items('tables', n), key=lambda v: -v['paragraph']):
            target = prompt if item.get('target', 0) == 0 else options[item['target']-1]
            line = target[item['paragraph']]
            if any(t['type'] == 'image' for t in line):
                raise ValueError(f'{n}번 표의 그림 확인 필요')
            parts = [dict(type='text', text=v) if isinstance(v, str) else
                     dict(type='table', caption=v['caption'], rows=v['rows']) for v in item['parts']]
            shown = ''.join(p.get('text', '') + ''.join(''.join(row) for row in p.get('rows', [])) for p in parts)
            if letters(shown) != letters(plain([line]) + item.get('added', '')):
                raise ValueError(f'{n}번 표 원문 확인 필요: {plain([line])!r}')
            if any(len(row) != len(p['rows'][0]) for p in parts if 'rows' in p for row in p['rows']):
                raise ValueError(f'{n}번 표의 열 수 확인 필요')
            target[item['paragraph']:item['paragraph']+1] = [[p] for p in parts]
        images = [t for group in [prompt, *options] for line in group for t in line if t['type'] == 'image']
        alts = self.data.get('alts', {}).get(str(n), [])
        if len(alts) != len(images) or not all(a.strip() for a in alts):
            raise ValueError(f'{n}번 그림 설명 확인 필요')
        for token, alt in zip(images, alts):
            token['alt'] = alt
        return prompt, options

    @staticmethod
    def tabled_choices(prompt, item, plain):
        n = item['number']
        if item['paragraph'] != len(prompt)-1 or len(item['options']) != 4 or not all(o.strip() for o in item['options']):
            raise ValueError(f'{n}번 표 선지 확인 필요')
        lines = [markup(v, None) for v in item['heading']]
        options = [[markup(v, None)] for v in item['options']]
        for line in [*lines, *(o[0] for o in options)]:
            line[0].pop('sourceScript')
        shown = plain(lines) + ''.join(mark + plain(o) for mark, o in zip('①②③④', options))
        if letters(shown) != letters(plain([prompt[-1]])):
            raise ValueError(f'{n}번 표 선지 원문 확인 필요: {plain([prompt[-1]])!r}')
        prompt[-1:] = lines
        return options

    def items(self, name, number):
        return [item for item in self.data.get(name, []) if item['number'] == number]

    @staticmethod
    def bullets(line):
        """Boxed statements ㄱ, ㄴ, ㄷ and ○ items are printed on separate lines."""
        shown = False
        for t in line:
            if t['type'] != 'text':
                shown = True
                continue
            if not shown:
                t['text'] = t['text'].lstrip()
            head = '' if shown else t['text'][:1]
            rest = t['text'][len(head):]
            t['text'] = head + re.sub(r'(?:(?<=\s)|^)\s*([ㄴ-ㅎ]\.|○)', r'\n\1', rest)
            shown = shown or bool(t['text'])
        line[:] = [t for t in line if t['type'] != 'text' or t['text']]

    def breaks(self, line, before, n):
        """Start a new printed line at each listed marker, in order."""
        result, at = [], 0
        for t in line:
            if t['type'] != 'text':
                result.append(t)
                continue
            text, done = t['text'], ''
            while at < len(before):
                pos = text.find(before[at])
                if pos < 0:
                    break
                done += text[:pos].rstrip() + '\n' + before[at]
                text = text[pos+len(before[at]):]
                at += 1
            result.append(dict(t, text=done + text))
        if at != len(before):
            raise ValueError(f'{n}번 줄 구분 확인 필요: {before[at]}')
        return result

    def finish(self):
        unused = set(self.equations) - self.used
        if unused:
            raise ValueError(f'쓰지 않은 수식 검토 {unused}')
