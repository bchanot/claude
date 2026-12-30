"""External providers: who may be called from which project.

Holds the PreToolUse hook, within a time budget, and the verbs of the
launcher. The folders a call counts for: reach.py. What a call reaches and
what is allowed: gate.py.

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
import json
import os
import re
import shutil
import signal
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]
import gate
import project_policy
import reach
import rights
import shell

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
    'list': 'The private list cannot be used: the user repairs it, `bash '
            '~/.claude/lib/project-policy.sh check` says what is wrong. Go '
            'on without this call.',
    'hooks': 'No hook would check its calls reliably: the user repairs that '
             'file. Go on as if this provider were not installed.'}.items()}
UNREADABLE = ('a folder of this call to a provider cannot be read: write '
              'it literally, without a variable, or split a command that '
              'names many.')


# the hook is given 10 s, and a hook that runs out of them refuses nothing
BUDGET = 6


class Late(BaseException):
    """Out of time. No `except Exception` on the way may swallow it."""


def late(*_):
    raise Late


def folders(*more):
    """Session, current and named folders: the strictest one decides."""
    here = [os.environ.get('CLAUDE_PROJECT_DIR'), *more]
    return list(dict.fromkeys(d for d in here if d))


def refuse(reason):
    print(json.dumps({'hookSpecificOutput': {
        'hookEventName': 'PreToolUse', 'permissionDecision': 'deny',
        'permissionDecisionReason': 'provider-guard: ' + reason}}))
    return 0


def judge(calls, dirs, unread=False, rules=gate.Policy, session=()):
    """session: the folders the agent works in, when the command names more."""
    policy = rules(dirs, unread=unread)
    for c in calls:
        if c.family is None:
            c.family = policy.family(gate.catalog(), c.provider)
        why = policy.allows(c)
        if why:
            if session and not rules(session, unread=unread).allows(c):
                why = why.replace('for this project',
                                  'for a folder or file of this command')
            return f'{why}. {NEXT[policy.step(c)]}'
    return ''


def judge_shell(command, cwd):
    if len(command) > MAX_COMMAND:
        return 'command too long to check: put the text in a file.'
    try:
        found = list(gate.readings(gate.catalog(), os.environ, command))
    except shell.ManyValues:
        return ('a variable takes too many values to check: split the '
                'command.')
    except (shell.TooComplex, RecursionError):
        return 'command too nested to check: split it.'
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
        named, all_read = reach.named_folders(reading, here[-1])
        dirs, whole = dirs + named, whole and all_read
    if not whole and any(c.family != 'question' for c in calls):
        return UNREADABLE
    session = folders(here[0])
    return judge(calls, folders(*here, *dirs), not whole, rules, session)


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
    files = [reach.handed(f) for f in args.file]
    call, dirs = gate.Call(args.provider, None), []
    if None in files:
        why = 'a file given with --file cannot be read'
    else:
        dirs = folders(os.getcwd(), args.dir, *sum(files, []))
        why = judge([call], dirs, rules=rights.Launched,
                    session=folders(os.getcwd()))
    said = f'refused: {why}' if why else 'allowed'
    print(said + listed_twice(call, dirs))
    return 3 if why else 0


def left_out(provider):
    """Names of the variables the command of this provider does not get."""
    return gate.dropped(gate.catalog(), provider, os.environ)


def user_path():
    """The PATH provider.sh was called with: ours is fixed."""
    return os.environ.get('PROVIDER_USER_PATH') \
        or os.environ.get('PATH', os.defpath)


def clean_env(provider):
    gone = left_out(provider) | {'PROVIDER_USER_PATH'}
    env = {k: v for k, v in os.environ.items() if k not in gone}
    return {**env, 'PATH': user_path()}


def judge_run(args):
    """The provider named, then what the command itself says: the name given
    is not taken on trust, nor are the folders it works in."""
    cat = gate.catalog()
    own = gate.Call(args.provider, None)
    here = (os.getcwd(), args.dir)
    why = judge([own], folders(*here), rules=rights.Launched,
                session=folders(here[0]))
    if why:
        return why
    found = gate.Finder(cat, clean_env(args.provider))
    # the launch is itself a call: what its command names counts, whether
    # or not the command is one the catalogue knows
    found.calls.append(
        gate.Call(args.provider, gate.family_of(cat, args.provider)))
    found.given(args.command)
    for c in found.calls:
        if c.provider != args.provider:
            return f'the command calls {c.provider}, not {args.provider}'
    return judge_named(found.calls, [found], here, rights.Launched)


def run(args):
    if not os.path.isdir(args.dir):
        print('provider: the folder given with --dir is missing',
              file=sys.stderr)
        return 2
    why = judge_run(args)
    if why:
        print(f'provider: {why}', file=sys.stderr)
        return 3
    if not args.command:
        print(__doc__, file=sys.stderr)
        return 2
    gone = sorted(left_out(args.provider))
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
    known = rights.catalogue_names(cat)
    for family, what in cat['families'].items():
        print(f'{family}: {what}')
        print('  ' + ', '.join(sorted(
            n for n in known if gate.family_of(cat, n) == family)))
    return 0


def show(args):
    policy = rights.Launched(folders(os.getcwd(), args.folder))
    print('\n'.join(rights.lines(gate.catalog(), policy)))
    return 0


def gstack_setting(key):
    """As gstack reads it: where it keeps it, the last line of a key."""
    home = os.environ.get('GSTACK_HOME') or os.path.expanduser('~/.gstack')
    try:
        with open(os.path.join(home, 'config.yaml')) as h:
            said = re.findall(rf'(?m)^{key}:\s*(\S+)', h.read())
    except OSError:
        return 'off'
    return said[-1].strip('"\'') if said else 'off'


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
    if shutil.which('gbrain', path=user_path()):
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
    ranks = rights.unknown_names(gate.catalog(), policy.entries)
    if ranks:
        print(f'warning: entry {ranks} of the private list names a provider '
              'or connector the catalogue does not know (a typo?)')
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
