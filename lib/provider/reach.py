"""The folders a call counts for: what a command moves to, hands over or
names."""
import functools
import os
import pathlib
import re
import string
import subprocess

import gate
import project_policy
import shell

MOST_FOLDERS = 60
# skills and tools a command runs: they are no project's content
OWN_TOOLS = tuple(map(os.path.expanduser, [
    *(f'~/.claude/{d}/' for d in ('skills', 'lib', 'hooks', 'agents',
                                  'commands', 'rules', 'templates',
                                  'plugins', 'mods')), '~/.nvm/']))
# transcripts, plans, history, measures: content that no list covers
PRIVATE = tuple(map(os.path.expanduser, (
    '~/.claude/', '~/.local/share/claude-measures/')))
# a folder that cannot exist: the policy knows it as no project
UNLISTED = '/dev/null/private'
EDGES = string.whitespace + '"\''
# `*`, `?`, `[` or a brace list; not the brace of `${NAME}`
GLOB = re.compile(r'[*?\[]|(?<!\$)\{[^{}/]*,')


def expanded(path):
    """`~` and `$HOME`, the only variables that can be read."""
    return os.path.expanduser(re.sub(r'^\$(HOME\b|\{HOME\})', '~', path))


def moved_to(found, cwd):
    """(folders the command moves to, whether each could be read)."""
    out, here, whole = [], cwd, True
    for d in found.dirs:
        var = re.fullmatch(r'\$\{?(\w+)\}?', d)
        if d == shell.ROOT or var and var.group(1) in found.here:
            here = cwd
            continue
        d = expanded(d)
        if '$' in d:
            whole = False
            continue
        here = next((p for p in (os.path.join(here, d), os.path.join(cwd, d))
                     if os.path.isdir(p)), os.path.join(cwd, d))
        out.append(os.path.normpath(here))
    return list(dict.fromkeys(out)), whole


def inside(path, full, places):
    """Whether a file is in one of these folders, as written or by its real
    place: `..` can leave them, a link of ~/.claude can lead elsewhere."""
    if '..' not in path.split('/') and (full + '/').startswith(places):
        return True
    real = os.path.realpath(full) + '/'
    return real.startswith(tuple(os.path.realpath(t) + '/' for t in places))


def place(path, full, folder):
    """The folder a file at `full`, written `path`, is judged by; '' for one
    of our tools. The hook and `--file` share this rule."""
    if inside(path, full, OWN_TOOLS):
        return ''
    if inside(path, full, PRIVATE):
        return UNLISTED
    return os.path.realpath(folder)


def installed():
    """Where the links of ~/.claude/skills lead by design (link.sh)."""
    skills = os.path.expanduser('~/.claude/skills')
    repo = os.path.dirname(os.path.realpath(skills))
    return (repo + '/skills-external/', repo + '/mods/',
            os.path.expanduser('~/.agents/skills/'))


def places(path, full):
    """The folders a file counts for: where it is written and where it
    really is. The hook and `--file` share this."""
    real = os.path.realpath(full)
    seen = [(path, full)]
    if not (inside(path, full, OWN_TOOLS)
            and inside(real, real, installed())):
        seen.append((real, real))
    for written, f in seen:
        d = f if os.path.isdir(f) else os.path.dirname(f)
        judged = os.path.isdir(d) and place(written, f, d)
        if judged:
            yield judged


def candidates(word):
    """The paths a word may hand over: after `=` or a leading `@`, or after
    its last `@` or `<` (`-sd@f`, `a=<f`). curl also takes a suffix after
    `;`, a list after `,` and quotes around a name."""
    found = set()
    for part in (word, *re.split('[;,]', word)):
        first = re.sub(r'^-\w(?=@)', '', part.split('=')[-1]).lstrip('@')
        found |= {first, re.split('[@<]', part)[-1]}
    return {p.strip(EDGES) for p in found} - {''}


@functools.lru_cache(None)
def listed():
    try:
        return project_policy.load()
    except project_policy.PolicyError:
        return []


@functools.lru_cache(None)
def project_of(folder):
    """The repository holding a folder, or its entry of the list outside
    every repository."""
    root = project_policy.project_root(folder)
    if root:
        return gate.client_inside(listed(), folder, root)
    entry = project_policy.entry_for(listed(), os.path.realpath(folder))
    return (entry or {}).get('path', '')


def told_by(path, full, base):
    """Whether a word says more than the folder it is read from: a path, `.`,
    `..`, a file, a link, or a folder of another project."""
    if '/' in path or path in ('.', '..') or os.path.islink(full):
        return True
    if os.path.isdir(full):
        return project_of(full) != project_of(base)
    return os.path.isfile(full)


def held(full, root_too):
    """Listed projects below a folder: who gets the folder gets them."""
    real = os.path.realpath(full)
    if not os.path.isdir(real) or real == '/' and not root_too:
        return []
    below = real.rstrip('/') + '/'
    return [e['path'] for e in listed()
            if e['path'].startswith(below) and os.path.isdir(e['path'])]


def before_glob(path):
    """A glob in a folder part names folders that are not known here: the
    folder before it is handed over. Prose that begins so is no path."""
    m = GLOB.search(path)
    if not m or '/' not in path[m.start():]:
        return path
    head = path[:path.rfind('/', 0, m.start()) + 1]
    return head or (path if re.search(r'\s', path) else './')


def behind(word, bases, handed):
    """Existing folders behind a cited word, read from each base. handed: 0
    for a word that hands nothing over, 1 for all but `/`, 2 for all."""
    root_too = handed > 1 and not re.search(r'\s', word)
    for path in map(before_glob, map(expanded, candidates(word))):
        for base in bases:
            full = os.path.join(base, path)
            if told_by(path, full, base):
                yield from places(path, full)
                yield from held(full, root_too) if handed else []


def another_project(path, full, base):
    """A folder that holds the content of another project than the one at
    hand. ~/.claude and its tools are named to be left alone."""
    if not os.path.isdir(full) or inside(path, full, OWN_TOOLS) \
            or os.path.realpath(full) == os.path.realpath(
                os.path.expanduser('~/.claude')):
        return False
    if inside(path, full, PRIVATE):
        return True
    there = project_of(os.path.realpath(full))
    return bool(there) and there != project_of(base)


def prompted(word, bases):
    """Whether a path named in a prompt counts: a file that exists, or a
    folder of another project."""
    path = expanded(word)
    return any(os.path.isfile(full) or another_project(path, full, base)
               for base in bases for full in [os.path.join(base, path)])


def cited_words(found, bases):
    """(word, how much of what it names is handed over). A `cd` only moves;
    a path named in a prompt counts as prompted() says."""
    seen = dict.fromkeys(found.moves, 0)
    seen.update({w: 0 for w in found.quoted if prompted(w, bases)})
    seen.update(dict.fromkeys(found.delimited, 1))
    seen.update(dict.fromkeys(found.paths, 2))
    return sorted(seen.items())


def named_folders(found, cwd):
    """(folders a command names, whether all of them were read). Reading
    stops at the limit of folders handed to git."""
    out, whole = moved_to(found, cwd)
    if len(out) > MOST_FOLDERS:
        return out[:MOST_FOLDERS], False
    seen, bases = set(out), list(dict.fromkeys([cwd, *out]))
    for word, handed in cited_words(found, bases):
        for d in behind(word, bases, handed):
            if d in seen:
                continue
            if len(seen) >= MOST_FOLDERS:
                return out, False
            seen.add(d)
            if belongs(d):
                out.append(d)
    return out, whole


def in_git(folder):
    """A .git entry here or above, or a folder inside one."""
    p = pathlib.Path(folder)
    return '.git' in p.parts or any(
        os.path.lexists(d / '.git') for d in (p, *p.parents))


def proven_outside(folder):
    """git said, in its own words, that no repository holds the folder. Any
    other failure proves nothing."""
    env = {k: v for k, v in os.environ.items() if not k.startswith('GIT_')}
    try:
        r = subprocess.run(['git', '-C', folder, 'rev-parse', '--git-dir'],
                           env={**env, 'LC_ALL': 'C'}, capture_output=True,
                           text=True, timeout=5)
    except (OSError, subprocess.SubprocessError, ValueError):
        return False
    return r.returncode != 0 and 'not a git repository' in r.stderr


@functools.lru_cache(None)
def belongs(folder):
    """A path outside every repository and every listed folder (a temporary
    file) tells nothing."""
    if folder == UNLISTED or in_git(folder):
        return True
    return bool(project_policy.project_root(folder) or project_policy.
                entry_for(listed(), os.path.realpath(folder))
                ) or not proven_outside(folder)


def handed(path):
    """Folders a file given to a provider counts for, as named and where it
    really is; None when it cannot be read."""
    full = os.path.join(os.getcwd(), path)
    real = os.path.realpath(full)
    if not os.path.isfile(real) or not os.access(real, os.R_OK):
        return None
    return [d for d in dict.fromkeys(places(full, full)) if belongs(d)]
