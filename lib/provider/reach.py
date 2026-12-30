"""The folders a call counts for: what a command moves to, hands over or
names."""
import functools
import os
import pathlib
import re
import string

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
# hold no project: the system and the temporary folders, outside the home one
SYSTEM = ('/dev', '/proc', '/sys', '/usr', '/bin', '/sbin', '/lib', '/lib32',
          '/lib64', '/libx32', '/opt', '/tmp', '/var/tmp')
# where TMPDIR may also lie (macOS, a user's run folder): a repository's
# settings can point it at any folder
TEMPORARY = ('/var/folders/', '/private/var/folders/',
             f'/run/user/{os.getuid()}/')
# nor do caches and program folders, nor the one folder gstack's blocks name
HOLDS_NONE = ('~/.cache', '~/.nvm', '~/.local/bin', '~/.cargo/bin', '~/.bun',
              '~/.codex/logs')
# a value given to an option or a name: `-F file=@<path>`, `-i<path>`
VALUE = re.compile(r'(?:[^\s=@<]*[=@<]+|-\w)["\']?(?P<value>[^;]*)', re.S)
# named in a prompt to be left alone
LEFT_ALONE = ('~/.claude', '~/.agents')
EDGES = string.whitespace + '"\''
# `*`, `?`, `[` or a brace list; not the brace of `${NAME}`
GLOB = re.compile(r'[*?\[]|(?<!\$)\{[^{}/]*,')


def expanded(path):
    """`~` and `$HOME`, the only variables that can be read."""
    return os.path.expanduser(re.sub(r'^\$(HOME\b|\{HOME\})', '~', path))


def holding(full):
    """The folder a path is judged by: itself, its own, or the nearest one
    that exists. '' when nothing of it exists below the root."""
    folder = full if os.path.isdir(full) else os.path.dirname(full)
    while folder != '/' and not os.path.isdir(folder):
        folder = os.path.dirname(folder)
    return '' if folder == '/' and not os.path.lexists(full) else folder


def into(d, here, cwd):
    """Where a move to d leads; a folder to be made counts where it will."""
    both = (os.path.join(here, d), os.path.join(cwd, d))
    there = next((p for p in both if os.path.isdir(p)), None)
    return os.path.normpath(there or holding(both[0]) or here)


def moved_to(found, cwd):
    """(folders the command moves to, whether each could be read)."""
    out, here, last, whole = [], cwd, None, True
    for d in found.dirs:
        var = re.fullmatch(r'\$\{?(\w+)\}?', d)
        if d == shell.ROOT or var and var.group(1) in found.here:
            last, here = here, cwd
            continue
        d = expanded(d)
        if '$' in d or d == '-' and last is None:
            whole = False
            continue
        last, here = here, last if d == '-' else into(d, here, cwd)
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


def places(path, full, absent=False):
    """The folders a file counts for: where it is written and where it
    really is. The hook and `--file` share this. absent: a path that does
    not exist counts by its nearest folder that does."""
    real = os.path.realpath(full)
    seen = [(path, full)]
    if not (inside(path, full, OWN_TOOLS)
            and inside(real, real, installed())):
        seen.append((real, real))
    for written, f in seen:
        d = f if os.path.isdir(f) else os.path.dirname(f)
        if absent and not os.path.exists(f):
            d = holding(f)
            # nothing is there yet, and it would be where no project is
            d = '' if free(f) and not in_git(d) else d
        judged = os.path.isdir(d) and place(written, f, d)
        if judged:
            yield judged


def candidates(word):
    """The paths a word may hand over: after `=` or a leading `@`, or after
    its last `@` or `<` (`-sd@f`, `a=<f`). curl also takes a suffix after
    `;`, a list after `,` and quotes around a name."""
    if word == '=~':  # the operator of a test, no `=` before the home folder
        return set()
    found = set()
    for part in (word, *re.split('[;,]', word)):
        # `-C/path`, `-i~/x`: what is glued to a short option
        first = re.sub(r'^-\w(?=[@~/$.])', '', part.split('=')[-1]) \
            .lstrip('@')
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


def known(folder):
    """A repository, a listed folder or a private one."""
    return folder == UNLISTED or in_git(folder) or bool(project_of(folder))


def sentence(word, path, base):
    """Whether this path of a word comes from a text, not from a name: the
    path itself decides, when it is the word or the value given in it."""
    if not re.search(r'\s', word):
        return False
    if os.path.exists(os.path.join(base, expanded(word))):
        return False
    given = VALUE.fullmatch(word)
    if not given or expanded(given['value'].strip(EDGES)) != path:
        return True
    full = os.path.join(base, path)
    return not os.path.isdir(os.path.dirname(full))


def read_from(path, bases, absent):
    """(folders, full path, base) of a path for each base it says something
    from."""
    for base in bases:
        full = os.path.join(base, path)
        if told_by(path, full, base):
            yield list(places(path, full, absent)), full, base


def settled(readings):
    """Readings of one relative path: once one stays in a project, those
    that fall outside every one come from the wrong folder."""
    there = [r for r in readings if os.path.lexists(r[1])] or readings
    return any(said and all(known(d) or free(d) for d in said)
               for said, _, _ in there), there


def behind(word, bases, handed):
    """Folders behind a cited word. handed: -1 for where a `cd` goes, judged
    as a move; 0 for a word that hands nothing over, 1 for all but `/`, 2
    for all. A sentence names projects only: the paths a prompt cites are
    words of their own."""
    root_too = handed > 1 and not re.search(r'\s', word)
    for path in map(before_glob, map(expanded, candidates(word))):
        readings = list(read_from(path, bases, handed > 1))
        stays, there = settled(readings)
        for reading in readings:
            said, full, base = reading
            if handed < 0 or stays or reading not in there \
                    or sentence(word, path, base):
                said = filter(known, said)
            yield from (d for d in said if d != '/' or root_too)
            yield from held(full, root_too) if handed > 0 else []


def another_project(path, full, base):
    """A folder that holds content the project at hand does not: another
    project, or a folder outside every one that may hold anything."""
    real = os.path.realpath(full)
    if not os.path.isdir(full) or inside(path, full, OWN_TOOLS) or real in [
            os.path.realpath(os.path.expanduser(d)) for d in LEFT_ALONE]:
        return False
    if inside(path, full, PRIVATE):
        return True
    there = project_of(real)
    if there:
        return there != project_of(base)
    return real != '/' and not free(real)


def prompted(word, bases):
    """Whether a path named in a prompt counts: a file that exists, or a
    folder of another project."""
    path = expanded(word)
    return any(os.path.isfile(full) or another_project(path, full, base)
               for base in bases for full in [os.path.join(base, path)])


def cited_words(found, bases):
    """(word, how much of what it names is handed over). A `cd` only moves;
    a path named in a prompt counts as prompted() says."""
    seen = dict.fromkeys(found.moves, -1)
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


def free(folder):
    """A system, temporary, cache or program folder: it holds no project.
    The home folder and what it holds is never a temporary one."""
    real = os.path.realpath(folder) + '/'
    home = os.path.realpath(os.path.expanduser('~')) + '/'
    roots = [os.path.expanduser(p) for p in HOLDS_NONE]
    if not real.startswith(home):
        roots += SYSTEM
        tmp = os.path.realpath(os.environ.get('TMPDIR') or '/tmp') + '/'
        if tmp.startswith(TEMPORARY):
            roots.append(tmp)
    return real.startswith(tuple(
        os.path.realpath(p).rstrip('/') + '/' for p in roots))


@functools.lru_cache(None)
def belongs(folder):
    """A repository and a listed folder count wherever they are; so does any
    other folder, as unknown, unless it can hold no project."""
    if folder == UNLISTED or in_git(folder):
        return True
    return bool(project_policy.project_root(folder) or project_policy.
                entry_for(listed(), os.path.realpath(folder))
                ) or not free(folder)


def handed(path):
    """Folders a file given to a provider counts for, as named and where it
    really is; None when it cannot be read."""
    full = os.path.join(os.getcwd(), path)
    real = os.path.realpath(full)
    if not os.path.isfile(real) or not os.access(real, os.R_OK):
        return None
    return [d for d in dict.fromkeys(places(full, full)) if belongs(d)]
