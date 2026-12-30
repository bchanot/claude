"""Takes the continued lines out of a command before it is read, where the
shell does it: not between single quotes, not in a comment, not in a heredoc
whose delimiter is quoted."""
import re

GONE = '\\\n'
# `$(( ))` and `(( ))`: a `<<` there is a shift, not a heredoc
MATH = r'\(\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)\)'
# one piece of a command: a continued line, an escaped character, a quoted
# text, arithmetic, a comment, a heredoc mark, a newline, anything else
PIECE = re.compile(r'''
    (?P<math>\$?''' + MATH + r''') |
    (?P<gone>\\\n) | (?P<kept>\\.) | (?P<ansi>\$'(?:\\.|[^'\\])*'?)
  | (?P<single>'[^']*'?) | (?P<double>") | (?P<open>\$\() | (?P<paren>[()])
  | (?P<comment>(?<![^\s;|&()])\#[^\n]*) | (?P<mark>(?<!<)<<-?(?!<))
  | (?P<line>\n) | (?P<other>.)''', re.S | re.X)
# inside double quotes only these matter
QUOTED = re.compile(rf'(?P<math>\${MATH})|'
                    r'(?P<gone>\\\n)|(?P<kept>\\.)|(?P<double>")|'
                    r'(?P<open>\$\()|(?P<other>.)', re.S)
# the delimiter of a heredoc, its continued lines taken out
DELIMITER = re.compile(r'[ \t]*((?:[^\s;|&<>()\'"\\]|\\.|\'[^\']*\'|"[^"]*")+)')


class Reader:
    def __init__(self, text):
        self.t, self.i, self.out = text, 0, []
        # '"' inside double quotes, '(' inside a parenthesis
        self.stack, self.marks = [], []

    def run(self):
        while self.i < len(self.t):
            inside = self.stack[-1:] == ['"']
            m = (QUOTED if inside else PIECE).match(self.t, self.i)
            self.i = m.end()
            self.take(m.lastgroup, m.group(0))
        return ''.join(self.out)

    def take(self, kind, piece):
        if kind == 'gone':
            return
        self.out.append(piece)
        if kind == 'double':
            self.turn()
        elif kind == 'open' or piece == '(' and kind == 'paren':
            self.stack.append('(')
        elif kind == 'paren' and self.stack[-1:] == ['(']:
            self.stack.pop()
        elif kind == 'mark':
            self.announce()
        elif kind == 'line':
            self.bodies()

    def turn(self):
        if self.stack[-1:] == ['"']:
            self.stack.pop()
        else:
            self.stack.append('"')

    def announce(self):
        ahead = self.t[self.i:self.i + 300].replace(GONE, '')
        m = DELIMITER.match(ahead)
        if m:
            word = m.group(1)
            self.marks.append((re.sub(r'[\'"\\]', '', word),
                               bool(re.search(r'[\'"\\]', word))))

    def bodies(self):
        """The bodies announced on the line that just ended."""
        marks, self.marks = self.marks, []
        for mark, quoted in marks:
            end = re.compile(rf'^\t*{re.escape(mark)}(?=$|\))', re.M).search(
                self.t, self.i)
            if not end:  # a mark without its end: read on
                continue
            body = self.t[self.i:end.end()]
            self.out.append(body if quoted else unbroken(body))
            self.i = end.end()


def unbroken(body):
    """A bare heredoc: a continued line goes, an escaped backslash stays."""
    return re.sub(r'(\\\\)|\\\n', lambda m: m.group(1) or '', body)


def lines(text):
    return Reader(text).run() if GONE in text else text
