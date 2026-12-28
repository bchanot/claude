"""External providers: who may be called from which project.

usage: provider.sh check <provider> [--dir <folder>] [--file <path>]...
       provider.sh show [<folder>]
       provider.sh run <provider> [--dir <folder>] [--timeout <s>] -- <cmd...>
       provider.sh list | doctor
check: exit 0 allowed, 3 refused; the project of each --file counts too.
run: the same check, then the command with the keys of every other provider
removed, stopped after the time limit (600 s by default, exit 124).
show: what the project may do and why, exit 0.
Nothing here installs, activates or authorises: the user edits
~/.claude/project-policy.json by hand.
"""
import argparse
import functools
import json
import os
import pathlib
import re
import shutil
import signal
import string
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]
import gate  # noqa: E402
import project_policy  # noqa: E402
import rights  # noqa: E402
import shell  # noqa: E402

MAX_COMMAND = 200_000
WHY = ' `bash ~/.claude/lib/provider.sh show` says why.'
NEXT = {key: text + WHY for key, text in {
    'model': 'Go on as if this provider were not installed. To allow it, the '
             'user adds it to "providers" of this project in '
             '~/.claude/project-policy.json (docs/PROVIDERS.md).',
    'connector': 'To allow it, the user adds it to "connectors" of this '
                 'project in ~/.claude/project-policy.json.',
    'question': 'Ask again in general terms: no client name, no private '
                'code, no secret, no personal path, no internal address.',
    'denied': 'The user listed it in "deny" of this project in '
              '~/.claude/project-policy.json: go on as if this provider were '
              'not installed.',
    'unknown': 'A model goes in "providers" of this project, a connector in '
               '"connectors", in ~/.claude/project-policy.json: the user '
               'alone writes it. A claude.ai connector of that name follows '
               'the class of the project: allowed in a personal one unless '
               'denied, refused elsewhere.',
    'hooks': 'No hook would check its calls: the user repairs that file. Go '
             'on as if this provider were not installed.'}.items()}
UNREADABLE = ('a folder of this call to a provider cannot be read: write '
              'it literally, without a variable, or split a command that '
              'names many.')


MOST_FOLDERS = 60
# the hook is given 10 s, and a hook that runs out of them refuses nothing
BUDGET = 6


class Late(BaseException):
    """Out of time. No `except Exception` on the way may swallow it."""


def late(*_):
    raise Late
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


def folders(*more):
    """Session, current and named folders: the strictest one decides."""
    here = [os.environ.get('CLAUDE_PROJECT_DIR'), *more]
    return list(dict.fromkeys(d for d in here if d))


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


EDGES = string.whitespace + '"\''
# `*`, `?`, `[` or a brace list; not the brace of `${NAME}`
GLOB = re.compile(r'[*?\[]|(?<!\$)\{[^{}/]*,')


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


@functools.lru_cache(None)
def listed():
    try:
        return project_policy.load()
    except project_policy.PolicyError:
        return []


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


def refuse(reason):
    print(json.dumps({'hookSpecificOutput': {
        'hookEventName': 'PreToolUse', 'permissionDecision': 'deny',
        'permissionDecisionReason': 'provider-guard: ' + reason}}))
    return 0


def judge(calls, dirs, unread=False, rules=gate.Policy):
    policy = rules(dirs, unread=unread)
    for c in calls:
        if c.family is None:
            c.family = policy.family(gate.catalog(), c.provider)
        why = policy.allows(c)
        if why:
            return f'{why}. {NEXT[policy.step(c)]}'
    return ''


def judge_shell(command, cwd):
    if len(command) > MAX_COMMAND:
        return 'command too long to check: put the text in a file.'
    try:
        found = list(gate.readings(gate.catalog(), os.environ, command))
    except (shell.TooComplex, RecursionError):
        return 'command too nested to check: split it.'
    except gate.ManyValues:
        return ('too many values of one name to judge them all: write the '
                'call literally.')
    if any(f.edits_list for f in found):
        return 'the private project list is edited by the user only.'
    calls = [c for f in found for c in f.calls]
    return judge_named(calls, found, (cwd,)) if calls else ''


def judge_named(calls, found, here, rules=gate.Policy):
    """The calls, over the session folders and those each reading of the
    command names, read from the last of them. A question goes on with a
    folder unread, under the strictest reading of the list."""
    dirs, whole = [], True
    for reading in found:
        named, all_read = named_folders(reading, here[-1])
        dirs, whole = dirs + named, whole and all_read
    if not whole and any(c.family != 'question' for c in calls):
        return UNREADABLE
    return judge(calls, folders(*here, *dirs), not whole, rules)


def hook():
    """One timer over the whole check, whatever is running when it ends."""
    signal.signal(signal.SIGALRM, late)
    signal.setitimer(signal.ITIMER_REAL, BUDGET)
    try:
        why = judge_hook(json.load(sys.stdin))
    except Late:
        why = f'the check took more than {BUDGET} s: split the command.'
    signal.setitimer(signal.ITIMER_REAL, 0)
    return refuse(why) if why else 0


def judge_hook(d):
    given, cwd = d.get('tool_input') or {}, d.get('cwd') or os.getcwd()
    if d.get('tool_name') in ('Bash', 'Monitor'):
        why = judge_shell(given.get('command') or '', cwd)
    else:
        c = gate.find_tool(gate.catalog(), d.get('tool_name') or '', given)
        why = judge([c], folders(cwd)) if c else ''
    return why


def listed_twice(call, dirs):
    """A word for a name the catalogue ignores and both lists hold."""
    if call.family != 'model' \
            or gate.family_of(gate.catalog(), call.provider) \
            or not gate.Policy(dirs).listed(call.provider, 'connectors'):
        return ''
    return ' (as a model; also listed in connectors)'


def check(args):
    files = [handed(f) for f in args.file]
    call, dirs = gate.Call(args.provider, None), []
    if None in files:
        why = 'a file given with --file cannot be read'
    else:
        dirs = folders(os.getcwd(), args.dir, *sum(files, []))
        why = judge([call], dirs, rules=rights.Launched)
    said = f'refused: {why}' if why else 'allowed'
    print(said + listed_twice(call, dirs))
    return 3 if why else 0


def dropped(provider):
    """Names of the variables the command of this provider does not get."""
    return gate.dropped(gate.catalog(), provider, os.environ)


def clean_env(provider):
    gone = dropped(provider)
    return {k: v for k, v in os.environ.items() if k not in gone}


def judge_run(args):
    """The provider named, then what the command itself says: the name given
    is not taken on trust, nor are the folders it works in."""
    cat = gate.catalog()
    own = gate.Call(args.provider, None)
    here = (os.getcwd(), args.dir)
    why = judge([own], folders(*here), rules=rights.Launched)
    if why:
        return why
    found = gate.Finder(cat, clean_env(args.provider)).given(args.command)
    for c in found.calls:
        if c.provider != args.provider:
            return f'the command calls {c.provider}, not {args.provider}'
    return judge_named([own, *found.calls], [found], here, rights.Launched)


def run(args):
    why = judge_run(args)
    if why:
        print(f'provider: {why}', file=sys.stderr)
        return 3
    if not args.command:
        print(__doc__, file=sys.stderr)
        return 2
    gone = sorted(dropped(args.provider))
    if gone:
        print('provider: keys left out: ' + ', '.join(gone), file=sys.stderr)
    try:
        p = subprocess.Popen(args.command, cwd=args.dir,
                             env=clean_env(args.provider),
                             start_new_session=True)
    except OSError:
        print('provider: command not found', file=sys.stderr)
        return 127
    return wait(p, args.timeout)


def stop(p):
    try:
        os.killpg(p.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass


def wait(p, limit):
    signal.signal(signal.SIGTERM, lambda *_: (stop(p), sys.exit(143)))
    try:
        rc = p.wait(timeout=limit)
        return rc if rc >= 0 else 128 - rc
    except subprocess.TimeoutExpired:
        print(f'provider: stopped after {limit} s', file=sys.stderr)
        return 124
    except KeyboardInterrupt:
        return 130
    finally:
        stop(p)


def listing(args):
    cat = gate.catalog()
    for family, what in cat['families'].items():
        names = {r['provider'] for r in cat['programs'].values()
                 if r.get('family') == family}
        names |= {r['question']['provider'] for r in
                  cat['programs'].values() if 'question' in r
                  and family == 'question'}
        if family == 'model':
            names |= set(cat['hosts'].values())
        if family == 'question':
            names |= {'websearch', 'webfetch'}
        if family == 'connector':
            names |= set(cat['connectors'])
        print(f'{family}: {what}')
        print('  ' + (', '.join(sorted(names)) or
                      'claude.ai connectors, by their name'))
    return 0


def show(args):
    policy = rights.Launched(folders(os.getcwd(), args.folder))
    print('\n'.join(rights.lines(gate.catalog(), policy)))
    return 0


def gstack_setting(key):
    try:
        with open(os.path.expanduser('~/.gstack/config.yaml')) as h:
            m = re.search(rf'(?m)^{key}:\s*(\S+)', h.read())
    except OSError:
        return 'off'
    return m.group(1).strip('"\'') if m else 'off'


def doctor(args):
    keys = gate.catalog()['keys']
    present = sorted(k for k in keys if os.environ.get(k))
    print('provider keys visible to this session: '
          + (', '.join(present) or 'none') + ' (names only)')
    bad = 0
    for key, what in (('telemetry', 'gstack telemetry'),
                      ('artifacts_sync_mode', 'gstack external memory')):
        state = gstack_setting(key)
        bad |= state != 'off'
        print(f'{what}: {state}' + ('' if state == 'off'
                                    else ' (expected: off)'))
    if shutil.which('gbrain'):
        bad = True
        print('gbrain is installed: it can send code to an embedding '
              'service, see docs/PROVIDERS.md')
    off = doctor_project(rights.Launched(folders(os.getcwd())))
    return 1 if bad or present or off else 0


def doctor_project(policy):
    """Lines about the project; True when its hooks are switched off."""
    print(f'this project: {policy.kind()}')
    warning = project_policy.unnamed_warning(policy.entries)
    if warning:
        print(f'warning: {warning}')
    if policy.off:
        print(f'hooks: {policy.off}')
    return bool(policy.off)


def parse(argv):
    p = argparse.ArgumentParser(prog='provider.sh', usage=__doc__)
    sub = p.add_subparsers(dest='verb', required=True)
    for v in ('check', 'run'):
        s = sub.add_parser(v)
        s.add_argument('provider')
        s.add_argument('--dir', default=os.getcwd())
        if v == 'run':
            s.add_argument('--timeout', type=int, default=600)
        else:
            s.add_argument('--file', action='append', default=[])
    sub.add_parser('show').add_argument(
        'folder', nargs='?', default=os.getcwd())
    for v in ('list', 'doctor', 'hook'):
        sub.add_parser(v)
    cut = argv.index('--') if '--' in argv else len(argv)
    args = p.parse_args(argv[:cut])
    args.command = argv[cut + 1:]
    return args


def main(argv):
    if argv == ['hook']:
        return hook()
    args = parse(argv)
    return {'check': check, 'run': run, 'list': listing, 'show': show,
            'doctor': doctor}[args.verb](args)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
