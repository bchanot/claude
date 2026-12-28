"""Splits a shell command into simple commands. Not a full shell: nothing is
expanded, a variable stays as written. Text inside quotes, a heredoc written
to a file or a comment is data; what $( ), backticks, `sh -c` and a heredoc
fed to a shell hold is code and is split in turn.

shortcut: push-guard.sh and extract-guard.sh keep their own awk splitters.
Limit: three readings of one command. Upgrade: move both to this module."""
import re

OPS = ';|&()\n'
SHELLS = {'sh', 'bash', 'dash', 'zsh', 'ksh'}
KEYWORDS = {'if', 'then', 'elif', 'else', 'while', 'until', 'do', '!', '{',
            '}', 'time', 'fi', 'done'}
MAX_PARTS, MAX_DEPTH = 4000, 6


TOPLEVEL = re.compile(r'\s*git rev-parse --show-toplevel\b')
ROOT = '$(root)'
HEREDOC = re.compile(r'<<-?\s*["\'\\]?(\w+)["\']?')
# a delimiter holding a quote or a backslash: its body is text. A backslash
# that ends a line continues it, and quotes nothing.
QUOTED = re.compile(r'(?:[ \t]|\\\n)*(?:[^\s;|&<>()\'"\\]|\\\n)*'
                    r'(?:[\'"]|\\(?!\n))')


class TooComplex(Exception):
    pass


class Command:
    def __init__(self):
        self.words, self.writes, self.bodies = [], [], []
        self.reads = []


class Splitter:
    def __init__(self, text, out, depth=0, silent=False):
        """silent: the words are data, only the code nested in them counts."""
        if depth > MAX_DEPTH:
            raise TooComplex
        self.t, self.n, self.i = text, len(text), 0
        self.out, self.depth, self.silent = out, depth, silent
        self.cmd, self.word, self.pending = Command(), None, []
        self.target, self.open, self.runs = '', 0, False
        self.cases, self.label = 0, False

    def run(self):
        while self.i < self.n:
            self.step(self.t[self.i])
        self.end_command()
        return self.out

    def step(self, c):
        two = self.t[self.i:self.i + 2]
        if two == '\\\n':  # a continued line leaves nothing, not even a word
            self.i += 2
        elif c == '\\':
            self.add(self.t[self.i + 1:self.i + 2])
            self.i += 2
        elif c in '\'"' or two in ("$'", '$"'):
            self.quote(two)
        elif two == '$(' or c == '`':
            self.nested()
        elif c == '#' and self.word is None:
            end = self.t.find('\n', self.i)
            self.i = self.n if end < 0 else end
        elif c in '<>' or two == '&>':
            self.redirect()
        elif c == '(' and self.word and ASSIGN.fullmatch(self.word):
            inside, self.i = self.balanced(self.i + 1)
            Splitter(inside, self.out, self.depth + 1, True).run()
        elif c in OPS:
            self.parenthesis(c)
            self.end_command()
            self.i += 1
            if c == '\n':
                self.heredocs()
        elif c in ' \t\r':
            self.end_word()
            self.i += 1
        else:
            self.add(c)
            self.i += 1

    def parenthesis(self, c):
        """A `)` that closes nothing ends a case label, not a command."""
        if c == '(':
            self.open += 1
        elif c == ')' and self.open:
            self.open -= 1
        elif c == ')':
            self.end_word()
            words = self.cmd.words
            self.cases += words[:1] == ['case']
            if len(words) < 2 or words[0] == 'case' and 'in' in words[-2:]:
                self.cmd = Command()
            self.label = False
        elif c == ';' and self.t.startswith(';;', self.i) and self.cases:
            self.end_command()
            self.label = True

    def add(self, s):
        self.word = (self.word or '') + s

    def end_word(self):
        if self.word is None:
            return
        if self.target:
            if self.target == '<<':
                self.pending.append((self.word, self.cmd, self.runs))
            elif self.target.startswith('>'):
                self.cmd.writes.append(self.word)
            elif self.target == '<<<':
                self.cmd.bodies.append(self.word)
            elif self.target == '<':
                self.cmd.reads.append(self.word)
            self.target = ''
        else:
            self.cmd.words.append(self.word)
        self.word = None

    def end_command(self):
        self.end_word()
        c, self.cmd = self.cmd, Command()
        if c.words[:1] == ['esac']:
            self.cases, self.label = max(0, self.cases - 1), False
        if self.label and len(c.words) < 2 and not c.bodies:
            return
        self.label = False
        if c.words[:1] == ['case']:
            self.cases, self.label = self.cases + 1, True
        said = c.words or c.writes or c.bodies or c.reads
        if self.silent or not said:
            return
        self.out.append(c)
        if len(self.out) > MAX_PARTS:
            raise TooComplex
        if not any(owner is c for _, owner, _ in self.pending):
            self.inner(c)

    def quote(self, two):
        dollar = two in ("$'", '$"')
        q = two[1] if dollar else two[0]
        self.i += 2 if dollar else 1
        self.add('')
        while self.i < self.n and self.t[self.i] != q:
            c = self.t[self.i]
            if q == '"' and self.t.startswith('\\\n', self.i):
                self.i += 2  # continued line: nothing stays
            elif c == '\\' and (q == '"' or dollar):
                self.add(self.t[self.i + 1:self.i + 2])
                self.i += 2
            elif q == '"' and (c == '`' or self.t.startswith('$(', self.i)):
                self.nested()
            else:
                self.add(c)
                self.i += 1
        self.i += 1

    def nested(self):
        """$( ) or backticks: the inside is split on its own."""
        if self.t[self.i] == '`':
            end = self.t.find('`', self.i + 1)
            end = self.n if end < 0 else end
            inside, self.i = self.t[self.i + 1:end], end + 1
        else:
            inside, self.i = self.balanced(self.i + 2)
        Splitter(inside, self.out, self.depth + 1).run()
        self.add(ROOT if TOPLEVEL.match(inside) else '$()')

    def balanced(self, start):
        """Text up to the closing parenthesis. A heredoc body is skipped: an
        apostrophe in a commit message opens no quote."""
        depth, k, q, marks = 1, start, '', []
        while k < self.n:
            c = self.t[k]
            m = HEREDOC.match(self.t, k) if c == '<' and not q else None
            if m:
                marks.append(m.group(1))
                k = m.end()
                continue
            if c == '\n' and marks and not q:
                k, marks = self.after_bodies(k + 1, marks), []
                continue
            if c == '\\' and q != "'":
                k += 1
            elif q:
                q = '' if c == q else q
            elif c in '\'"':
                q = c
            elif c in '()':
                depth += 1 if c == '(' else -1
                if not depth:
                    return self.t[start:k], k + 1
            k += 1
        return self.t[start:], self.n

    def after_bodies(self, k, marks):
        for mark in marks:
            m = re.compile(rf'^\t*{re.escape(mark)}(?=$|\))', re.M).search(
                self.t, k)
            k = m.end() if m else self.n
        return k

    def redirect(self):
        m = re.compile(r'&>>?|<<<|<<-?|<>|>\||>>|[<>]&?').match(
            self.t, self.i)
        if self.word and self.word.isdigit():
            self.word = None
        self.end_word()
        self.i = m.end()
        op = m.group(0)
        if op.endswith('&'):
            fd = re.compile(r'[\d-]+').match(self.t, self.i)
            self.i = fd.end() if fd else self.i
            self.target = '' if fd else '>'
        elif self.t[self.i:self.i + 1] != '(':
            self.target = '<<' if op.startswith('<<') and op != '<<<' \
                else '>' if '>' in op else op
            self.runs = self.target == '<<' \
                and not QUOTED.match(self.t, self.i)

    def heredocs(self):
        """Bodies follow the line that announced them, in order."""
        waiting, self.pending = self.pending, []
        for k, (mark, owner, runs) in enumerate(waiting):
            m = re.compile(rf'^\t*{re.escape(mark)}$', re.M).search(
                self.t, self.i)
            end = m.start() if m else self.n
            owner.bodies.append(self.t[self.i:end])
            if runs:
                Splitter(owner.bodies[-1], self.out,
                         self.depth + 1).expansions()
            self.i = m.end() + 1 if m else self.n
            if not any(o is owner for _, o, _ in waiting[k + 1:]):
                self.inner(owner)

    def expansions(self):
        """A heredoc with a bare delimiter is read as text between double
        quotes: only what it runs counts."""
        while self.i < self.n:
            c = self.t[self.i]
            if c == '`' or self.t.startswith('$(', self.i):
                self.nested()
            else:
                self.i += 2 if c == '\\' else 1

    def inner(self, c):
        """Code a shell is given as text: -c, eval, a heredoc on stdin."""
        words = bare(c.words)
        if not words:
            return
        name = words[0].rsplit('/', 1)[-1]
        texts = []
        if name == 'eval':
            texts = [' '.join(words[1:])]
        elif name == 'watch':
            texts = [' '.join(after_options(words[1:], 'n'))]
        elif name == 'script':  # any word may be the command, however given
            texts = [re.sub(r'^-[a-zA-Z]*?c|^--[\w-]+=', '', w)
                     for w in words[1:]]
        elif name in SHELLS:
            k = c_flag(words)
            texts = words[k + 1:k + 2] if k else c.bodies
        for t in texts:
            Splitter(t, self.out, self.depth + 1).run()


WRAPPERS = {'env', 'command', 'exec', 'nohup', 'nice', 'time', 'timeout',
            'stdbuf', 'setsid', 'xargs', 'sudo', 'rtk', 'proxy', 'ionice',
            'caffeinate', 'builtin'}
RUNNERS = {'npx', 'bunx', 'uvx', 'dlx', 'x', 'run', 'exec'}
# options of a wrapper that take the next word
VALUES = {'xargs': 'IEdLnPs', 'sudo': 'ugpCh', 'nice': 'n', 'env': 'uC',
          'timeout': 'ks', 'stdbuf': 'ioe', 'ionice': 'cnp', 'exec': 'a'}
RUNNER_PARENTS = {'pnpm', 'yarn', 'npm', 'bun', 'pipx', 'uv'}
ASSIGN = re.compile(r'[A-Za-z_]\w*\+?=')
FILLER = re.compile(r'-.*|\d+(\.\d+)?[smhd]?|[A-Za-z_]\w*=.*|\{\}|--',
                    re.S)


def c_flag(words):
    """Place of the word that gives a program its text with -c, alone or in
    a group of letters; 0 when there is none."""
    return next((k for k, w in enumerate(words)
                 if k and re.fullmatch(r'-[a-z]*c[a-z]*', w)), 0)


def bare(words):
    """Words from the program on: keywords, assignments and wrappers off."""
    words = list(words)
    while words:
        w = words[0].rsplit('/', 1)[-1]
        if w in KEYWORDS or ASSIGN.match(words[0]):
            words.pop(0)
        elif w == 'command' and words[1:2] and words[1] in ('-v', '-V'):
            return []
        elif w in WRAPPERS or w in RUNNERS - {'x', 'run', 'exec'}:
            words = after_options(words[1:], VALUES.get(w, ''))
        elif w in RUNNER_PARENTS and words[1:2] and words[1] in RUNNERS:
            words = after_options(words[2:])
        else:
            return words
    return words


def after_options(words, valued=''):
    k = 0
    while k < len(words) and FILLER.fullmatch(words[k]):
        w = words[k]
        k += 1 + (len(w) == 2 and w[0] == '-' and w[1] in valued)
    return words[k:]


def split(text):
    return Splitter(text, []).run()
