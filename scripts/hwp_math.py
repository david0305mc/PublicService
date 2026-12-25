"""Strict converter for the equation subset in the two 2026 civil papers.

Unknown commands and malformed groups fail closed. Keep the HWP source beside
the MathML tree; this is deliberately not a general HWP equation interpreter.
"""
import re

SYMBOLS = dict(nu='ν', pi='π', sigma='σ', tau='τ', rho='ρ', eta='η',
               beta='β', varepsilon='ε', phi='φ', LEQ='≤')


def convert(script):
    words = re.findall(r'[A-Za-z]+|\d+(?:\.\d+)?|[^\s`]', script)
    tokens = []
    for word in words:
        if word in ('rm', 'it', 'LEFT', 'RIGHT'):
            continue
        if word in SYMBOLS or word in ('over', 'sqrt', 'max', 'ck', 'cu'):
            tokens.append(word)
        elif re.fullmatch('[A-Za-z]+', word):
            if len(word) > 1 and any(c.islower() for c in word):
                # Known products such as Ad, qL, fck have separate script groups.
                if word not in ('Ad', 'qL', 'wL'):
                    raise ValueError('Unsupported HWP command: ' + word)
            tokens.extend(word)
        else:
            tokens.append(word)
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
        elif t in ('}', 'over', '_', '^'):
            raise ValueError('Unexpected operator: ' + script)
        elif t in SYMBOLS:
            value = ['mo' if t == 'LEQ' else 'mi', SYMBOLS[t]]
        elif re.fullmatch(r'\d+(?:\.\d+)?', t):
            value = ['mn', t]
        elif re.fullmatch('[A-Za-z]+', t):
            value = ['mi', t]
        elif t in '+-=<>():/.,':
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
    if tag in ('msub', 'msup'):
        return plain(children[0]) + ('_' if tag == 'msub' else '^') + '(' + plain(children[1]) + ')'
    return ''.join(plain(child) for child in children)
