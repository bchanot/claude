"""Splits a shell command into simple commands. Not a full shell: nothing is
expanded, a variable stays as written, unless the reading is given the
literal values the command sets (values.py). Text inside
quotes, a heredoc written to a file or a comment is data; what $( ),
backticks and a program that runs its text (runs.py) hold is code and is
split in turn.

shortcut: push-guard.sh and extract-guard.sh keep their own awk splitters.
Limit: three readings of one command. Upgrade: move both to this module."""
import re

import joined
import runs
import values
from runs import SHELLS, after_options, c_flag
from values import ASSIGN

OPS = ';|&()\n'
KEYWORDS = {'if', 'then', 'elif', 'else', 'while', 'until', 'do', '!', '{',
            '}', 'time', 'fi', 'done'}
MAX_PARTS, MAX_DEPTH = 4000, 6


# the top of the project and nothing else: what follows could change it
TOPLEVEL = re.compile(r'\s*git rev-parse --show-toplevel(\s+2>\s*/dev/null)?'
                      r'(\s*\|\|\s*(pwd|echo \.))?\s*')
ROOT = '$(root)'
# what `$'...'` turns these escapes into: a path may follow one
ANSI = {'n': '\n', 't': '\t'}
HEREDOC = re.compile(r'<<-?\s*["\'\\]?(\w+)["\']?')
# a delimiter holding a quote or a backslash: its body is text. A backslash
# that ends a line continues it, and quotes nothing.
QUOTED = re.compile(r'(?:[ \t]|\\\n)*(?:[^\s;|&<>()\'"\\]|\\\n)*'
                    r'(?:[\'"]|\\(?!\n))')


class TooComplex(Exception):
    pass


class ManyValues(TooComplex):
    """A name takes more literal values than are judged."""


class Command:
    def __init__(self):
        self.words, self.writes, self.bodies = [], [], []
        self.reads, self.fed = [], []


class Splitter:
    def __init__(self, text, out, depth=0, silent=False, known=None):
        """silent: the words are data, only the code nested in them counts.
        known: the Values of a second reading, None for the first one."""
        if depth > MAX_DEPTH:
            raise TooComplex
        self.t, self.n, self.i = text, len(text), 0
        self.out, self.depth, self.silent = out, depth, silent
        self.cmd, self.word, self.pending = Command(), None, []
        self.target, self.open, self.runs = '', 0, False
        self.cases, self.label = 0, False
        self.known, self.feed = known, []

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
        elif c == '$' and self.variable(split=True):
            return
        elif c in '\'"' or two in ("$'", '$"'):
            self.quote(two)
        elif two == '$(' or c == '`':
            self.nested()
        elif c == '#' and self.word is None:
            self.comment()
        elif c in '<>' or two == '&>':
            self.redirect()
        elif c == '(' and self.word and ASSIGN.fullmatch(self.word):
            self.array()
        elif c in OPS:
            self.separator(c, two)
        elif c in ' \t\r':
            self.end_word()
            self.i += 1
        else:
            self.add(c)
            self.i += 1

    def comment(self):
        end = self.t.find('\n', self.i)
        self.i = self.n if end < 0 else end

    def array(self):
        """`x=(...)`: words that are data, what they run is not."""
        inside, self.i = self.balanced(self.i + 1)
        self.deeper(inside, silent=True).run()

    def separator(self, c, two):
        """A lone `|` feeds the next command with what this one says."""
        self.parenthesis(c)
        said = self.end_command()
        if said and c == '|' and two != '||':
            self.feed = said
        self.i += 2 if two == '||' else 1
        if c == '\n':
            self.heredocs()

    def deeper(self, text, **how):
        return Splitter(text, self.out, self.depth + 1, known=self.known,
                        **how)

    def variable(self, split):
        """`$NAME` set above to a literal; split: unquoted, in words."""
        m = values.REF.match(self.t, self.i) if self.known else None
        value = m and self.known.of(m.group(1) or m.group(2))
        if value is None:
            return False
        for k, part in enumerate(value.split() if split else [value]):
            if k:
                self.end_word()
            self.add(part)
        self.i = m.end()
        return True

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
        c.fed, self.feed = self.feed, []
        self.out.append(c)
        if len(self.out) > MAX_PARTS:
            raise TooComplex
        if self.known:
            self.known.remember(c.words)
        if not any(owner is c for _, owner, _ in self.pending):
            self.inner(c)
        return c.words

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
                said = self.t[self.i + 1:self.i + 2]
                self.add(ANSI.get(said, said) if two == "$'" else said)
                self.i += 2
            elif q == '"' and (c == '`' or self.t.startswith('$(', self.i)):
                self.nested()
            elif q == '"' and c == '$' and self.variable(split=False):
                continue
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
        self.deeper(inside).run()
        program = self.known and values.PROGRAM.fullmatch(inside)
        if program:
            self.known.used = True
            self.add(program.group(1))
        else:
            self.add(ROOT if TOPLEVEL.fullmatch(inside) else '$()')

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
        """Bodies follow the line that announced them, in order. A mark
        without its end is no heredoc: what follows is read as code."""
        waiting, self.pending = self.pending, []
        for k, (mark, owner, runs) in enumerate(waiting):
            found = self.body_end(mark)
            if found:
                owner.bodies.append(self.t[self.i:found[0]])
                if runs:
                    self.deeper(owner.bodies[-1]).expansions()
                self.i = found[1]
            if not any(o is owner for _, o, _ in waiting[k + 1:]):
                self.inner(owner)

    def body_end(self, mark):
        """(end of the body, where reading goes on), None without one. A
        mark followed by a blank ends nothing: the shell reads to the end."""
        line = rf'^\t*{re.escape(mark)}'
        m = re.compile(line + '$', re.M).search(self.t, self.i)
        if m:
            return m.start(), m.end() + 1
        if re.compile(line + r'[ \t]+$', re.M).search(self.t, self.i):
            return self.n, self.n
        return None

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
        """Code a program is given as text."""
        words = bare(c.words)
        if words:
            for t in runs.texts(words, c.bodies, bare(c.fed)):
                split_into(t, self.out, self.depth + 1, self.known)


WRAPPERS = {'env', 'command', 'exec', 'nohup', 'nice', 'time', 'timeout',
            'stdbuf', 'setsid', 'xargs', 'sudo', 'rtk', 'proxy', 'ionice',
            'caffeinate', 'builtin'}
RUNNERS = {'npx', 'bunx', 'uvx', 'dlx', 'x', 'run', 'exec'}
# options of a wrapper that take the next word
VALUES = {'xargs': 'IEdLnPs', 'sudo': 'ugpCh', 'nice': 'n', 'env': 'uC',
          'timeout': 'ks', 'stdbuf': 'ioe', 'ionice': 'cnp', 'exec': 'a'}
RUNNER_PARENTS = {'pnpm', 'yarn', 'npm', 'bun', 'pipx', 'uv', 'poetry'}
SCRIPTS = {('npm', 'run'), ('pnpm', 'run')}
# options of `uv run` and `uvx` that take the next word
UV_VALUED = {'-w', '-p', '--with', '--with-editable', '--with-requirements',
             '--python', '--from', '--project', '--directory', '--env-file',
             '--extra', '--group', '--package', '--index', '--index-url'}


def after_uv(words):
    k = 0
    while k < len(words) and words[k][:1] == '-':
        k += 2 if words[k] in UV_VALUED else 1
    return words[k:]


def after_substituted(words):
    """`env $(cat .env) <program>`: the variables stand before the program.
    Followed by an option, the $( ) is the program itself."""
    while words[:1] == ['$()'] and words[1:] and words[1][:1] != '-':
        words = words[1:]
    return words


class Rest:
    """The words from a position on: cutting the head copies nothing, so that
    a very long run of keywords or wrappers is read once. The readers of
    leading words (here and in runs.py) get it in place of a list: length,
    iteration, [k], [k:] (a Rest) and [j:k] (a plain list), forwards only.
    Compare a bounded slice: a Rest itself compares to nothing."""

    def __init__(self, words, at=0):
        self.words, self.at = words, at

    def __len__(self):
        return max(0, len(self.words) - self.at)

    def __iter__(self):
        return iter(self.words[self.at:])

    def __eq__(self, other):
        raise TypeError('compare a bounded slice of Rest')

    def __getitem__(self, k):
        first = k if not isinstance(k, slice) else k.start or 0
        if first < 0 or isinstance(k, slice) and (
                k.step is not None or (k.stop or 0) < 0):
            raise IndexError('Rest is read forwards')
        if not isinstance(k, slice):
            return self.words[self.at + k]
        if k.stop is None:
            return Rest(self.words, self.at + first)
        return self.words[self.at + first:self.at + k.stop]


def bare(words):
    """Words from the program on: keywords, assignments and wrappers off."""
    left = from_program(Rest(list(words)))
    return left[0:len(left)]


def from_program(words):
    while words:
        w = words[0].rsplit('/', 1)[-1]
        if w in KEYWORDS or ASSIGN.match(words[0]):
            words = words[1:]
        elif w == 'command' and words[1:2] and words[1] in ('-v', '-V'):
            return []
        elif w == 'uvx':
            words = after_uv(words[1:])
        elif w == 'uv' and words[1:2] == ['run']:
            words = after_uv(words[2:])
        elif w == 'uv' and words[1:3] == ['tool', 'run']:
            words = after_uv(words[3:])
        elif w in WRAPPERS or w in RUNNERS - {'x', 'run', 'exec'}:
            words = after_options(words[1:], VALUES.get(w, ''))
            words = after_substituted(words) if w == 'env' else words
        # after `npm run` and `pnpm run` comes the name of a script
        elif w in RUNNER_PARENTS and words[1:2] and words[1] in RUNNERS \
                and (w, words[1]) not in SCRIPTS:
            words = after_options(words[2:])
        elif w == 'function':
            words = words[2:]
        elif w == 'flock':
            words = runs.locked(words[1:])
        else:
            return words
    return words


def split_into(text, out, depth=0, known=None):
    return Splitter(joined.lines(text), out, depth, known=known).run()


def split(text, known=None):
    return split_into(text, [], known=known)
