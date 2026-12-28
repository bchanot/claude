"""External providers: who may be called from which project.

usage: provider.sh check <provider> [--dir <folder>]
       provider.sh run <provider> [--dir <folder>] [--timeout <s>] -- <cmd...>
       provider.sh list | doctor
check: exit 0 allowed, 3 refused. run: the same check, then the command with
the keys of every other provider removed, stopped after the time limit (600 s
by default, exit 124). Nothing here installs, activates or authorises: the
user edits ~/.claude/project-policy.json by hand.
"""
import argparse
import functools
import json
import os
import re
import shutil
import signal
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]
import gate  # noqa: E402
import project_policy  # noqa: E402
import shell  # noqa: E402

MAX_COMMAND = 200_000
NEXT = {
    'model': 'Go on as if this provider were not installed. To allow it, the '
             'user adds it to "providers" of this project in '
             '~/.claude/project-policy.json (docs/PROVIDERS.md).',
    'connector': 'To allow it, the user adds it to "connectors" of this '
                 'project in ~/.claude/project-policy.json.',
    'question': 'Ask again in general terms: no client name, no private '
                'code, no secret, no personal path, no internal address.',
    'denied': 'The user listed it in "deny" of this project in '
              '~/.claude/project-policy.json: go on as if this provider were '
              'not installed.'}
UNREADABLE = ('a folder of this call to a provider cannot be read: write '
              'it literally, without a variable.')


MOST_FOLDERS = 60
MOST_LOOKS = 500_000  # paths x folders: past it the hook would time out
# skills and tools a command runs: they are no project's content
OWN_TOOLS = tuple(map(os.path.expanduser, ('~/.claude/', '~/.nvm/')))


def folders(*more):
    """Session, current and named folders: the strictest one decides."""
    here = [os.environ.get('CLAUDE_PROJECT_DIR'), *more]
    return list(dict.fromkeys(d for d in here if d))


def expanded(path):
    """`~` and `$HOME`, the only variables that can be read."""
    return os.path.expanduser(re.sub(r'^\$(HOME\b|\{HOME\})', '~', path))


def moved_to(found, cwd, lax):
    """Folders the command moves to. None when one cannot be read, unless
    lax: it is then left out."""
    out, here = [], cwd
    for d in found.dirs:
        var = re.fullmatch(r'\$\{?(\w+)\}?', d)
        if d == shell.ROOT or var and var.group(1) in found.here:
            here = cwd
            continue
        d = expanded(d)
        if '$' in d:
            if lax:
                continue
            return None
        here = next((p for p in (os.path.join(here, d), os.path.join(cwd, d))
                     if os.path.isdir(p)), os.path.join(cwd, d))
        out.append(os.path.normpath(here))
    return out


def behind(word, bases):
    """Repository folders behind a cited path, read from each base."""
    path = re.sub(r'^-\w(?=@)', '', word.split('=')[-1]).lstrip('@')
    for base in bases:
        p = os.path.join(base, expanded(path))
        if p.startswith(OWN_TOOLS):
            continue
        d = p if os.path.isdir(p) else os.path.dirname(p)
        if os.path.isdir(d) and belongs(d):
            yield d


def named_folders(found, cwd, lax=False):
    """Folders a command names. None when they cannot all be read."""
    out = moved_to(found, cwd, lax)
    if out is None:
        return None
    bases, words = list(dict.fromkeys([cwd, *out])), set(found.paths)
    if len(bases) * len(words) > MOST_LOOKS:
        return out if lax else None
    for word in sorted(words):
        out += [d for d in dict.fromkeys(behind(word, bases)) if d not in out]
        if len(out) > MOST_FOLDERS:
            return out if lax else None
    return out


@functools.lru_cache(None)
def belongs(folder):
    """A path outside every repository (a temporary file) tells nothing."""
    return bool(project_policy.project_root(folder))


def refuse(reason):
    print(json.dumps({'hookSpecificOutput': {
        'hookEventName': 'PreToolUse', 'permissionDecision': 'deny',
        'permissionDecisionReason': 'provider-guard: ' + reason}}))
    return 0


def judge(calls, dirs):
    policy = gate.Policy(dirs)
    for c in calls:
        why = policy.allows(c)
        if why:
            after = 'denied' if policy.denied(c) else c.family
            return f'{why}. {NEXT[after]}'
    return ''


def judge_shell(command, cwd):
    if len(command) > MAX_COMMAND:
        return 'command too long to check: put the text in a file.'
    try:
        found = gate.Finder(gate.catalog(), os.environ).read(command)
    except (shell.TooComplex, RecursionError):
        return 'command too nested to check: split it.'
    if found.edits_list:
        return 'the private project list is edited by the user only.'
    if not found.calls:
        return ''
    # a question goes anyway: an unreadable folder does not stop it
    lax = all(c.family == 'question' for c in found.calls)
    dirs = named_folders(found, cwd, lax)
    if dirs is None:
        return UNREADABLE
    return judge(found.calls, folders(cwd, *dirs))


def hook():
    d = json.load(sys.stdin)
    given, cwd = d.get('tool_input') or {}, d.get('cwd') or os.getcwd()
    if d.get('tool_name') in ('Bash', 'Monitor'):
        why = judge_shell(given.get('command') or '', cwd)
    else:
        c = gate.find_tool(gate.catalog(), d.get('tool_name') or '', given)
        why = judge([c], folders(cwd)) if c else ''
    return refuse(why) if why else 0


def check(args):
    family = gate.family_of(gate.catalog(), args.provider)
    why = judge([gate.Call(args.provider, family)],
                folders(os.getcwd(), args.dir))
    print(f'refused: {why}' if why else 'allowed')
    return 3 if why else 0


def clean_env(provider):
    keys = gate.catalog()['keys']
    return {k: v for k, v in os.environ.items()
            if provider in owners(keys, k, provider)}


def owners(keys, name, default):
    """A key may serve several providers; an unknown variable stays."""
    said = keys.get(name, default)
    return said if isinstance(said, list) else [said]


def judge_run(args):
    """The provider named, then what the command itself says: the name given
    is not taken on trust, nor are the folders it works in."""
    cat = gate.catalog()
    own = gate.Call(args.provider, gate.family_of(cat, args.provider))
    here = (os.getcwd(), args.dir)
    why = judge([own], folders(*here))
    if why:
        return why
    found = gate.Finder(cat, clean_env(args.provider)).given(args.command)
    for c in found.calls:
        if c.provider != args.provider:
            return f'the command calls {c.provider}, not {args.provider}'
    dirs = named_folders(found, args.dir, own.family == 'question')
    if dirs is None:
        return UNREADABLE
    return judge([own, *found.calls], folders(*here, *dirs))


def run(args):
    why = judge_run(args)
    if why:
        print(f'provider: {why}', file=sys.stderr)
        return 3
    if not args.command:
        print(__doc__, file=sys.stderr)
        return 2
    keys = gate.catalog()['keys']
    gone = sorted(k for k in os.environ if args.provider
                  not in owners(keys, k, args.provider))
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


def show(args):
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
        print(f'{family}: {what}')
        print('  ' + (', '.join(sorted(names)) or
                      'claude.ai connectors, by their name'))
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
    print(f'this project: {gate.Policy(folders(os.getcwd())).kind()}')
    return 1 if bad or present else 0


def parse(argv):
    p = argparse.ArgumentParser(prog='provider.sh', usage=__doc__)
    sub = p.add_subparsers(dest='verb', required=True)
    for v in ('check', 'run'):
        s = sub.add_parser(v)
        s.add_argument('provider')
        s.add_argument('--dir', default=os.getcwd())
        if v == 'run':
            s.add_argument('--timeout', type=int, default=600)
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
    return {'check': check, 'run': run, 'list': show,
            'doctor': doctor}[args.verb](args)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
