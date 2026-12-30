"""The text a program is given to run: a shell, eval, watch, script, tmux,
screen. Also what stands in front of a command: options, a lock file."""
import itertools
import os
import re
import shlex

SHELLS = {'sh', 'bash', 'dash', 'zsh', 'ksh'}
# their words are read here: a session name is no program they start
TERMINALS = {'tmux', 'screen'}
FILLER = re.compile(r'-.*|\d+(\.\d+)?[smhd]?|[A-Za-z_]\w*=.*|\{\}|--',
                    re.S)
# tmux commands that start or type one -> their options that take a word
TMUX = {**dict.fromkeys(('new-session', 'new'), 'cnsetxyfF'),
        **dict.fromkeys(('new-window', 'neww'), 'cnetF'),
        **dict.fromkeys(('split-window', 'splitw'), 'ctelpF'),
        **dict.fromkeys(('send-keys', 'send'), 'tNc')}


def c_flag(words):
    """Place of the word that gives a program its text with -c, alone or in
    a group of letters; 0 when there is none."""
    return next((k for k, w in enumerate(words)
                 if k and re.fullmatch(r'-[a-z]*c[a-z]*', w)), 0)


def after_options(words, valued=''):
    k = 0
    while k < len(words) and FILLER.fullmatch(words[k]):
        w = words[k]
        k += 1 + (len(w) == 2 and w[0] == '-' and w[1] in valued)
    return words[k:]


def operands(words, valued):
    """Words after the options. valued: the letters that take a word, alone
    or last of a group."""
    k = 0
    while k < len(words) and len(words[k]) > 1 and words[k][0] == '-':
        if words[k] == '--':
            return words[k + 1:]
        at = next((j for j, x in enumerate(words[k]) if j and x in valued), 0)
        k += 2 if at and at == len(words[k]) - 1 else 1
    return words[k:]


def locked(words):
    """`flock [options] <file> <command...>`, or `<file> -c <text>`."""
    rest = after_options(words, 'wE')[1:]
    return ['sh', *rest] if rest[:1] == ['-c'] else rest


def script(words, bodies):
    """Any word may be the command, however given; macOS takes the words
    after the file as one command; the input is typed into a shell."""
    said = [re.sub(r'^-[a-zA-Z]*?c|^--[\w-]+=', '', w) for w in words]
    rest = operands(words, 'cFtTIOBEmo')[1:]
    return [*said, shlex.join(rest), *bodies]


def tmux(words):
    """`tmux new ... <command>`, `send-keys ... <keys>`, chained by `;`."""
    out = []
    for is_mark, part in itertools.groupby(words, ';'.__eq__):
        part = [] if is_mark else list(part)
        k = next((k for k, w in enumerate(part) if w in TMUX), None)
        if k is not None:
            out.append(' '.join(operands(part[k + 1:], TMUX[part[k]])))
    return out


def written(words):
    """What `echo` or `printf` writes, '' for another program."""
    name = os.path.basename(words[0]) if words else ''
    said = words[1:]
    if name == 'echo':
        text = ' '.join(itertools.dropwhile(
            lambda w: re.fullmatch('-[neE]+', w), said))
    elif name == 'printf' and said:
        text = '\n'.join(said[1:] if '%' in said[0] else said)
    else:
        return ''
    return text.replace('\\n', '\n')


def shell_texts(words, bodies, fed):
    """-c, else its input: a heredoc, or what is piped to it when no script
    is named."""
    k = c_flag(words)
    if k:
        return words[k + 1:k + 2]
    named = '-s' not in words and any(w[:1] != '-' for w in words[1:])
    return [*bodies, '' if named else written(fed)]


def texts(words, bodies, fed):
    """Commands held as text by this one. fed: the words of the command piped
    into it."""
    name = words[0].rsplit('/', 1)[-1]
    if name in SHELLS:
        return shell_texts(words, bodies, fed)
    if name == 'eval':
        return [' '.join(words[1:])]
    if name == 'watch':
        return [' '.join(after_options(words[1:], 'n'))]
    if name == 'script':
        return script(words[1:], bodies)
    if name == 'tmux':
        return tmux(words[1:])
    if name == 'screen':
        return [shlex.join(operands(words[1:], 'SscteThrx'))]
    return []
