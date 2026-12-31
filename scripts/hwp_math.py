"""Strict converter for the reviewed equation subset in exam papers.

Unknown commands and malformed groups fail closed. Keep the HWP source beside
the MathML tree; this is deliberately not a general HWP equation interpreter.
"""
import re

SYMBOLS = dict(CDOTS='⋯', ell='ℓ', NABLA='∇', TRIANGLE='Δ', vbar='v̄', sum='∑', INF='∞', omega='ω', Th='Th', eq='eq', nu='ν', pi='π', sigma='σ', tau='τ', rho='ρ', eta='η',
               beta='β', epsilon='ε', varepsilon='ε', phi='φ', LEQ='≤', GEQ='≥', alpha='α',
               mu='μ', theta='θ', gamma='γ', lambda_='λ', SIMEQ='≃', APPROX='≈', TIMES='×', DELTA='Δ', delta='δ', upsilon='υ', xi='ξ', prime='′', SIM='∼', downarrow='↓', uparrow='↑')
SYMBOLS['lambda'] = SYMBOLS.pop('lambda_')
# The 2025 national source leaves this denominator group open. Its end-of-
# expression closing brace is recorded, never a replacement of any value.
SOURCE_REPAIRS = {'{rm2P} over {rmL': '{rm2P} over {rmL}', 'rm{under{``V _{A}``}':'rm{under{``V _{A}``}}'}
# 2023 national mechanics: the official PDF shows complete bold vectors and
# trig fractions. These literal HWP scripts omit one final closing brace.
# Only display grouping is completed; the stored original script is unchanged.
for _source in ('bold{rmM_A','rm bold{i','rm bold{j','rm bold{k',
                '{RM{M`sin theta } over {a}', '{rm{M`cos theta } over {a}',
                '{rm{M`sin theta } over {b}', '{rm{M`cos theta } over {b}'):
    SOURCE_REPAIRS[_source] = _source + '}'


def printed_braces(script):
    """LEFT { and RIGHT } print a brace; a bare { only groups an argument."""
    script = re.sub(r'(?i)(?<![a-z])left\s*\{', '⦃', script)
    script = re.sub(r'(?i)(?<![a-z])right\s*\}', '⦄', script)
    if script.count('⦃') != script.count('⦄'):
        raise ValueError('Unmatched printed brace: ' + script)
    return script


# Drawing commands that must never be printed as if they were words.
UNREAD = {'vec', 'bar', 'hat', 'dot', 'ddot', 'tilde', 'dyad', 'acute', 'grave', 'check', 'arch', 'cases', 'pile',
          'lpile', 'rpile', 'cpile', 'matrix', 'pmatrix', 'bmatrix', 'dmatrix', 'eqalign', 'rel', 'buildrel',
          'atop', 'root', 'from', 'to', 'underline', 'overline', 'scale', 'color', 'box', 'binom', 'choose'}


def convert(script, *, words=False):
    """Set words only for reviewed ledgers whose multi-letter names print as words."""
    named = words
    script = printed_braces(SOURCE_REPAIRS.get(script, script))
    # HWP equation revision 1.3 p.12: apostrophe is a quarter-space,
    # not a derivative/prime. Preserve the original script in learning records.
    script = script.replace("'", ' ')
    script = re.sub(r'(?<![A-Za-z])(rm|it)(?=[A-Za-z0-9])', r'\1 ', script, flags=re.I)
    script = re.sub(r'root\s*\{(\d+)\}\s*of', r'nroot {\1}', script)
    script = re.sub(r'root(?=\s*\d)', 'sqrt ', script)
    script = re.sub(r'(?<![A-Za-z])over\s+GJ', 'over {GJ}', script)
    words = re.findall(r'[A-Za-z]+|\d+(?:\.\d+)?|[^\s`]', script)
    tokens = []
    for word in words:
        if word.lower() in ('rm', 'it', 'left', 'right'):
            continue
        if word.lower() in ('over','sqrt','under','nroot','bold'):
            tokens.append(word.lower())
        elif word in SYMBOLS or word in ('max', 'min', 'ck', 'cu', 'xy', 'cr', 'ch', 'nv', 'st', 'pu', 'py', 'yt', 'hb', 'px', 'pj', 'db', 'cm', 'sin', 'cos', 'tan', 'cot', 'log'):
            tokens.append(word)
        elif re.fullmatch('[A-Za-z]+', word):
            if len(word) > 1 and any(c.islower() for c in word):
                # Known products such as Ad, qL, fck have separate script groups.
                if word in UNREAD:
                    raise ValueError('Unsupported HWP command: ' + word)
                if named and re.fullmatch('[A-Z]?[a-z]+', word):
                    tokens.append(word)
                    continue
                if word not in ('Ad', 'qL', 'wL', 'Pr', 'Pa', 'Kl', 'bh', 'nA'):
                    raise ValueError('Unsupported HWP command: ' + word)
            tokens.extend(word)
        else:
            tokens.append({'＝':'=', '＋':'+', '－':'-', 'ㆍ':'·'}.get(word,word))
    index = 0

    def row(children):
        return ['mrow', *children]

    def atom():
        nonlocal index
        if index >= len(tokens):
            raise ValueError('Missing operand: ' + script)
        t = tokens[index]
        index += 1
        if t == '{':
            value = sequence(True)
        elif t == 'sqrt':
            value = ['msqrt', atom()]
        elif t == 'nroot':
            degree=atom();value=['mroot',atom(),degree]
        elif t == 'under':
            value = ['munder', atom(), ['mo', '_']]
        elif t == 'bold':
            value = ['mbold', atom()]
        elif t in ('}', 'over', '_', '^'):
            raise ValueError('Unexpected operator: ' + script)
        elif t in SYMBOLS:
            value = ['mo' if t in ('CDOTS','LEQ','GEQ','SIMEQ','SIM','APPROX','TIMES','downarrow','uparrow','prime') else 'mi', SYMBOLS[t]]
        elif re.fullmatch(r'\d+(?:\.\d+)?', t):
            value = ['mn', t]
        elif re.fullmatch('[A-Za-z]+', t):
            value = ['mi', t]
        elif t in '⦃⦄':
            value = ['mo', '{' if t == '⦃' else '}']
        elif t in '+-=<>():/.,[]°·×÷∙|*':
            value = ['mo', t]
        else:
            raise ValueError('Unsupported HWP token: ' + t)
        # Postfixes attach to the preceding atom, not an entire product.
        while index < len(tokens) and tokens[index] in ('_', '^'):
            op = tokens[index]
            index += 1
            if index < len(tokens) and tokens[index] == '{':
                index += 1
                child = sequence(True)
            else:
                child = atom()
            value = ['msub' if op == '_' else 'msup', value, child]
        return value

    def sequence(group=False):
        nonlocal index
        children = []
        while index < len(tokens):
            if tokens[index] == '}':
                if not group:
                    raise ValueError('Unmatched closing brace')
                index += 1
                return row(children)
            if tokens[index] == 'over':
                if not children:
                    raise ValueError('Missing numerator')
                index += 1
                # These sources explicitly brace every fraction numerator.
                # A preceding relation/product stays outside that fraction.
                numerator = children.pop()
                if numerator[0] != 'mrow':
                    product = [numerator]
                    while children and children[-1][0] != 'mo':
                        product.insert(0, children.pop())
                    numerator = row(product)
                children.append(['mfrac', numerator, atom()])
            else:
                children.append(atom())
        if group:
            raise ValueError('Unclosed group')
        return row(children)

    tree = sequence()
    if not tree[1:]:
        raise ValueError('Empty formula')
    return tree


def plain(tree):
    tag, *children = tree
    if tag in ('mi', 'mn', 'mo'):
        return children[0]
    if tag == 'mfrac':
        return '(' + plain(children[0]) + ')/(' + plain(children[1]) + ')'
    if tag == 'msqrt':
        return '√(' + plain(children[0]) + ')'
    if tag == 'mroot':
        return 'root_'+plain(children[1])+'('+plain(children[0])+')'
    if tag == 'munder':
        return plain(children[0])
    if tag in ('msub', 'msup'):
        return plain(children[0]) + ('_' if tag == 'msub' else '^') + '(' + plain(children[1]) + ')'
    return ''.join(plain(child) for child in children)
