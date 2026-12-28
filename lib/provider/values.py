"""The variables a command sets itself, to a plain literal, before it uses
them. Nothing else is evaluated: a value that holds another expansion is
forgotten."""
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
        for name in words[1:]:
            known.pop(name, None)
    elif words[:1] == ['for']:
        known.pop(''.join(words[1:2]), None)
    said = [w for w in words if w not in AHEAD and not w.startswith('-')]
    if said and all(map(ASSIGN.match, said)):
        for word in said:
            store(known, *word.split('=', 1))


def store(known, name, value):
    if name.endswith('+') or len(value) > LONGEST or UNREAD.search(value):
        known.pop(name.rstrip('+'), None)
    else:
        known[name] = value
