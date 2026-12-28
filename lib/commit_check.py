"""Content check of a commit: private measure data must not be published.

usage: commit_check.py staged | range <a>..<b> | key <file>:<line>
Two levels. A blocking finding stops the commit, a warning never does. The
report names the file, the line and the rule, never the value. Exit: 0 clean
or warnings only, 1 blocking finding, 2 the check itself could not run.
"""
import collections
import hashlib
import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import project_policy  # noqa: E402

CONFIG = '.commit-check.json'
# whole hosts that reach nobody: reserved names, this machine
RESERVED = (r'(localhost|127(\.\d{1,3}){3}|example\.(com|org|net)'
            r'|([\w-]+\.)+(example|test|invalid|localhost))')
IBAN = r'[A-Z]{2}\d{2}(?: ?[A-Z0-9]{4}){2,7}(?: ?[A-Z0-9]{1,3})?\b'
HEX = '[0-9a-f]'
UUID = f'{HEX}{{8}}-{HEX}{{4}}-{HEX}{{4}}-{HEX}{{4}}-{HEX}{{12}}'
TRANSCRIPT_KEYS = re.compile(
    r'\\?"(parentUuid|isSidechain|toolUseResult|requestRef|promptId|'
    r'attributionSkill|sessionId|leafUuid|logicalParentUuid)\\?"\s*:')
BLOCK = {
    'transcript-path': re.compile(r'\.claude/projects/-[A-Za-z0-9]'),
    'session-id': re.compile(rf'(?i)(session|transcript|resume)[\w-]{{0,6}}'
                             rf'\W.{{0,12}}{UUID}|{UUID}\.jsonl'),
    'agent-id': re.compile(rf'\b(agent-)?a{HEX}{{16}}\b'),
    'pasted-conversation': re.compile(
        r'<(system-reminder|pasted_content|task-notification|'
        r'cross-session-message|agent-message)\s+(id|from)='),
    'url-credentials': re.compile(
        r'://[^/\s:@"\'<>{}$]{1,99}:[^/\s@"\'<>{}$]{1,200}@'
        rf'(?!(?i:{RESERVED})(?!\.?[\w-]))'),
    # labels up to the depth of a real host: a cut one would look reserved
    'email': re.compile(r'(?i)\b[a-z0-9._%+-]{1,64}@'
                        r'([a-z0-9-]{1,63}\.){1,40}[a-z]{2,24}\b'),
    'phone': re.compile(r'(?<![\w.+-])((\+33|0)[ .]?[1-9]([ .]\d\d){4}|'
                        r'\+33[1-9]\d{8})(?!\w)'),
    # every start is tried: a false candidate must not swallow the next one
    'iban': re.compile(rf'\b(?=({IBAN}))'),
}
CLOCK = re.compile(r'\b20\d\d-\d\d-\d\d[T _]\d\d:\d\d')
# not an address of a person: reserved domains, machines, systemd units
SAFE_MAIL = re.compile(
    r'(?i)^(git|no-?reply)@|@users\.noreply\.|'
    rf'@({RESERVED}|([\w-]+\.)+local)$|'
    r'\.(service|timer|socket|mount|target|path|slice|scope)$')
SOFT = re.compile(r'^\.claude/|(^|/)tests?/|[._-]test\.\w+$')
DATA_FILE = re.compile(r'(?i)\.(sqlite3?|db|jsonl|csv\.gz|jsonl\.gz)$')
PICTURE = re.compile(r'(?i)\.(png|jpe?g|gif|webp|ico|pdf|woff2?|ttf|otf)$')
WHOLE = 'file'


class CheckError(Exception):
    """The check could not run: the commit is refused."""


def git(*args):
    r = subprocess.run(['git', '-c', 'core.quotePath=false', *args],
                       capture_output=True)
    if r.returncode:
        raise CheckError(f'git {args[0]} failed')
    return r.stdout.decode('utf-8', 'replace')


def added(diff):
    """(path, line number, text, hunk) of each added line, -U0 diff."""
    path, n, hunk, count = '', 0, False, 0
    for raw in diff.split('\n'):
        if raw.startswith('diff --git '):
            hunk = False
        elif not hunk and raw.startswith('+++ '):
            path = raw[6:].split('\t')[0] if raw != '+++ /dev/null' else ''
        elif raw.startswith('@@ '):
            hunk, count = True, count + 1
            n = int(re.search(r'\+(\d+)', raw).group(1))
        elif hunk and raw.startswith('+'):
            yield path, n, raw[1:], count
            n += 1


def line_key(text):
    return hashlib.sha256(text.strip().encode()).hexdigest()[:16]


def names_rule(entries):
    pattern = project_policy.names_pattern(entries)
    return re.compile(pattern) if pattern else None


def home_rule():
    me = os.path.basename(os.path.expanduser('~').rstrip('/'))
    return re.compile(rf'/(home|Users)/{re.escape(me)}\b')


def real_mail(text):
    return any(not SAFE_MAIL.search(x.group(0))
               for x in BLOCK['email'].finditer(text))


def mod97(said):
    digits = ''.join(str(int(c, 36)) for c in said[4:] + said[:4])
    return int(digits) % 97 == 1


def real_iban(text):
    """Words read after the number are cut off before the mod-97 check."""
    for m in BLOCK['iban'].finditer(text):
        parts = m.group(1).split(' ')
        heads = (''.join(parts[:k]) for k in range(len(parts), 0, -1))
        if any(len(h) >= 15 and mod97(h) for h in heads):
            return True
    return False


# rules whose shape alone is not enough
JUDGES = {'email': real_mail, 'iban': real_iban}


def blocking(text, names):
    for rule, rx in BLOCK.items():
        if JUDGES.get(rule, rx.search)(text):
            yield rule
    if names and names.search(text):
        yield 'private-name'


def ordinary(text, home):
    if home.search(text):
        yield 'home-path'
    if CLOCK.search(text):
        yield 'clock-time'


def file_findings(files, names):
    """(level, rule, path, 0): what the path alone tells. A file git holds
    for binary shows no line: it is named, never taken for read."""
    for path, binary in files:
        if DATA_FILE.search(path):
            yield 'block', 'data-file', path, 0
        elif binary and not PICTURE.search(path):
            yield 'warn', 'binary-not-read', path, 0
        if names and names.search(path):
            yield 'block', 'private-name', path, 0


def line_findings(diff, names):
    home, keys = home_rule(), collections.defaultdict(set)
    for path, n, text, hunk in added(diff):
        seen = keys[hunk]
        fresh = set(TRANSCRIPT_KEYS.findall(text)) - seen
        if fresh and len(seen | fresh) > 1:
            yield 'block', 'transcript-record', path, n, text
        seen |= fresh
        for rule in blocking(text, names):
            yield 'block', rule, path, n, text
        soft = 'warn' if SOFT.search(path) else 'block'
        for rule in ordinary(text, home):
            yield soft, rule, path, n, text


def findings(files, diff, names, allow):
    """(level, rule, path, line) for each finding not exempted."""
    for level, rule, path, n in file_findings(files, names):
        if (rule, path, WHOLE) not in allow:
            yield level, rule, path, n
    for level, rule, path, n, text in line_findings(diff, names):
        if (rule, path, line_key(text)) not in allow:
            yield level, rule, path, n


def allowed(text):
    if not text:
        return set()
    try:
        return {(a['rule'], a['path'], a['key'])
                for a in json.loads(text)['allow'] if a['why'].strip()}
    except (ValueError, KeyError, TypeError, AttributeError):
        raise CheckError(f'{CONFIG} is malformed') from None


def config_at(where):
    try:
        return git('show', f'{where}:{CONFIG}')
    except CheckError:
        return ''


def shown(path, names):
    """A path is not printed when it carries a private name."""
    return 'a file with a private name' if names and names.search(path) \
        else path


def committed(old):
    """A malformed file at HEAD grants nothing, and can be repaired."""
    try:
        return allowed(old)
    except CheckError:
        return set()


def switched_off():
    print('commit check: SWITCHED OFF by this commit', file=sys.stderr)


def removals_only():
    """Nothing added: no list and no readable file is needed, the way back
    always works."""
    if config_at('HEAD') and not config_at(''):
        switched_off()
    return 0


def exemptions(files, names):
    """The ones already committed. New ones, or the removal of the switch,
    come in a commit of their own: they are seen before they serve."""
    old, new = config_at('HEAD'), config_at('')
    has, had = allowed(new), committed(old)
    gone = bool(old) and not new
    if (had != has or gone) and len(files) + gone > 1:
        raise CheckError(f'a change of {CONFIG} is committed alone, with the '
                         "user's agreement")
    for rule, path, _ in sorted(has - had):
        print(f'commit check: NEW EXEMPTION {rule} in {shown(path, names)}',
              file=sys.stderr)
    if gone:
        switched_off()
    return had


def show(found, names):
    blocks = [f for f in found if f[0] == 'block']
    for _, rule, path, n in blocks[:20]:
        where = shown(path, names) + (f':{n}' if n else '')
        if not n and rule == 'private-name':
            where = 'a file, by its name'
        print(f'commit check: REFUSED {where} ({rule})', file=sys.stderr)
    if len(blocks) > 20:
        print(f'commit check: {len(blocks) - 20} more', file=sys.stderr)
    soft = collections.Counter(f[1] for f in found if f[0] == 'warn')
    if soft:
        what = ', '.join(f'{r} x{n}' for r, n in sorted(soft.items()))
        print(f'commit check: warning only, {what}', file=sys.stderr)
    if blocks:
        print('commit check: remove or anonymise it. A legitimate one needs '
              "the user's agreement, then an entry of its own commit in "
              f'{CONFIG} (docs/MEASURES.md).', file=sys.stderr)
    return 1 if blocks else 0


def names_or_fail():
    try:
        entries = project_policy.load()
    except project_policy.PolicyError as e:
        raise CheckError(f'private project list: {e}. The user creates it '
                         'with `bash ~/.claude/lib/project-policy.sh init` '
                         'and lists their projects') from e
    if not entries:
        print('commit check: the private project list is empty, no client '
              'name is checked', file=sys.stderr)
    missing = project_policy.unnamed_warning(entries)
    if missing:
        print(f'commit check: WARNING {missing}', file=sys.stderr)
    return names_rule(entries)


DIFF = ('--no-color', '--no-ext-diff', '--no-textconv', '--no-renames')
LINES = (*DIFF, '-U0', '--src-prefix=a/', '--dst-prefix=b/')


def changed_files(text):
    """[(path, binary)] from --numstat -z, deleted files left out before."""
    rows = [r.lstrip('\n').split('\t', 2) for r in text.split('\0')]
    return [(r[2], r[0] == '-') for r in rows if len(r) == 3]


def read_change(base, rev=()):
    """(files, diff) of the index, or of the commit in rev. A file git holds
    for binary (attribute, NUL byte) has its lines read too, pictures
    excepted; it stays binary only when nothing could be a text there."""
    files = changed_files(git(*base, *DIFF, '--numstat', '-z', *rev))
    diff = git(*base, *LINES, *rev)
    hidden = {p for p, binary in files if binary and not PICTURE.search(p)}
    if hidden:
        paths = [f':(top,literal){p}' for p in sorted(hidden)]
        diff += git(*base, *LINES, '--text', *rev, '--', *paths)
    at = ''.join(rev)
    return [(p, binary and (p not in hidden or has_nul(f'{at}:{p}')))
            for p, binary in files], diff


def has_nul(blob):
    return '\0' in git('cat-file', 'blob', blob)


def staged():
    base = ('diff', '--cached', '--diff-filter=d')
    files, diff = read_change(base)
    if not files:
        return removals_only()
    names = names_or_fail()
    allow = exemptions(files, names)
    return show(list(findings(files, diff, names, allow)), names)


def history(span):
    """Counts only: how many commits each rule would stop or warn."""
    try:
        names = names_rule(project_policy.load())
    except project_policy.PolicyError:
        names = None
    total, by = 0, collections.defaultdict(set)
    for rev in git('rev-list', '--no-merges', span).split():
        total += 1
        base = ('show', '--format=', '--diff-filter=d')
        files, diff = read_change(base, (rev,))
        for level, rule, path, _ in findings(files, diff, names, set()):
            top = path.split('/')[0]
            if names and names.search(path):
                top = '(private)'
            by[level, rule, top].add(rev)
    print(f'{total} commits, private names '
          + ('checked' if names else 'NOT checked'))
    for k in sorted(by):
        print(f'{len(by[k]):4d}', *k)
    stop = {r for k, v in by.items() if k[0] == 'block' for r in v}
    print(f'{len(stop)} commits stopped')
    return 0


def key(where):
    path, _, n = where.rpartition(':')
    with open(path, encoding='utf-8', errors='replace') as h:
        print(line_key(h.read().split('\n')[int(n) - 1]))
    return 0


def main(argv):
    verbs = {'range': history, 'key': key}
    try:
        if argv == ['staged']:
            return staged()
        if len(argv) == 2 and argv[0] in verbs:
            return verbs[argv[0]](argv[1])
    except CheckError as e:
        print(f'commit check: REFUSED, {e}', file=sys.stderr)
        return 2
    print(__doc__.split('\n')[2], file=sys.stderr)
    return 2


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
