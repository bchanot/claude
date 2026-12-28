"""The literal values a command gives its own variables, for a second reading
of it. The first reading is the command as written; this one only adds what
it shows. Which branch runs is not known: every value of a name is judged."""
import re

ASSIGN = re.compile(r'[A-Za-z_]\w*\+?=')
REF = re.compile(r'\$(?:([A-Za-z_]\w*)|\{([A-Za-z_]\w*)\})')
# `$(command -v codex)` and `$(which codex)` are read as codex
PROGRAM = re.compile(r'\s*(?:command\s+-v|which)\s+([\w./~-]+)\s*')
# an expansion left in a value; $HOME is read as the path it is
UNREAD = re.compile(r'`|\$(?!HOME\b|\{HOME\})')
# words that may stand before an assignment
AHEAD = {'export', 'declare', 'local', 'readonly', 'typeset', 'then', 'do',
         'else', '{'}
LONGEST, MOST = 300, 10
# `ROOT=$(git rev-parse --show-toplevel)` and nothing after: the project
ROOT_OF = re.compile(
    r'(?<!\w)([A-Za-z_]\w{0,60})=["\']?\$\(git rev-parse --show-toplevel'
    r'(?: 2>/dev/null)?\)["\']?(?=[\s;&|)]|$)')
# the other ways a name gets a value: these, `for` and `printf -v`
SETTERS = {'read', 'unset', 'getopts', 'mapfile', 'readarray'}


def sets(words, name):
    """Whether this simple command gives the name a value."""
    head, rest = ''.join(words[:1]), words[1:]
    if head == 'for':
        return rest[:1] == [name]
    if head == 'printf':
        return '-v' + name in rest or ('-v', name) in zip(rest, rest[1:])
    return head in SETTERS and any(
        w == name or w.startswith(name + '[') for w in rest)


def roots(text, commands):
    """Names whose one value in the whole text is the top of the project.
    commands: the words of each command of the text, from its program on,
    so that a setter counts in command position only."""
    found = ROOT_OF.findall(text)
    return {name for name in set(found)
            if found.count(name) == len(re.findall(
                rf'(?<![\w$]){name}\+?=', text))
            and not any(sets(words, name) for words in commands)}


def worth(text):
    """Whether a second reading could show anything more."""
    return ('$' in text or '`' in text) and bool(
        re.search(r'\w=|\bwhich\b|command\s+-v', text))


class Values:
    """One reading: the choice-th value of each name."""

    def __init__(self, choice):
        self.choice, self.seen = choice, {}
        # the longest list a name was read from, whether anything was put in
        self.most, self.used = 1, False
        # values no reading puts in, of the names that were used
        self.unjudged = set()

    def remember(self, words):
        """What a simple command made of assignments only sets."""
        said = [w for w in words if w not in AHEAD and not w.startswith('-')]
        if not said or not all(map(ASSIGN.match, said)):
            return
        for name, value in (w.split('=', 1) for w in said):
            plain = value and not name.endswith('+') \
                and len(value) <= LONGEST and not UNREAD.search(value)
            if plain and value not in self.seen.setdefault(name, []):
                self.seen[name].append(value)

    def of(self, name):
        """The value to put in for a name, None when it has none."""
        found = self.seen.get(name)
        if not found:
            return None
        self.most, self.used = max(self.most, len(found)), True
        self.unjudged.update(found[MOST - 1:-1])
        # MOST readings at most: the first values, and the latest one
        if self.choice >= MOST - 1:
            return found[-1]
        return found[min(self.choice, len(found) - 1)]
