"""The variables a command sets itself, to a plain literal, before it uses
them. Nothing else is evaluated, and which branch runs is not known: a name
set to nothing, to another expansion or to a second value is left unread."""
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
LONGEST = 300


def remember(known, words):
    """What a simple command, made of assignments only, sets; what `read`
    and `for` take over."""
    if words[:1] == ['read']:
        known.update(dict.fromkeys(words[1:]))
    elif words[:1] == ['for']:
        known[''.join(words[1:2])] = None
    said = [w for w in words if w not in AHEAD and not w.startswith('-')]
    if said and all(map(ASSIGN.match, said)):
        for word in said:
            store(known, *word.split('=', 1))


def store(known, name, value):
    """None: unread for the rest of the command."""
    plain = value and not name.endswith('+') and len(value) <= LONGEST \
        and not UNREAD.search(value)
    name = name.rstrip('+')
    known[name] = value if plain and known.get(name, value) == value \
        else None
