"""Content check of a commit: private measure data must not be published.

usage: commit_check.py staged | range <a>..<b> | key <file>:<line>
Two levels. A blocking finding stops the commit, a warning never does. The
report names the file, the line and the rule, never the value. Exit: 0 clean
or warnings only, 1 blocking finding, 2 the check itself could not run.
"""
import collections
import contextlib
import functools
import hashlib
import json
import os
import pathlib
import re
import sqlite3
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import project_policy
from commit_shapes import (ALONE, BLOCK, TRANSCRIPT_KEYS, conversation_record,
                           named, plain, real_clock, real_iban, real_key,
                           real_mail, real_phone, real_session)

CONFIG = '.commit-check.json'
# a session that reads pathspecs literally would take the magic of ours for a
# part of the file name, and hide those lines
GIT_ENV = {**os.environ, 'GIT_LITERAL_PATHSPECS': '0'}
# account names that are nobody's; Shared is no account, settings is a route
# and linuxbrew a package folder
NOBODY = ('user|username|you|me|runner|node|ubuntu|vscode|app|circleci'
          '|Shared|settings|linuxbrew')
# the home of anybody: a path from the root, not a folder of that name under
# another one
ANYBODY = (r'(?<![\w.~)}>\]])(?<!\w-)/(?:home|Users)/'
           rf'(?!(?:{NOBODY})(?![\w-]|\.\w))\w')
SOFT = re.compile(r'^\.claude/|(^|/)tests?/|[._-]test\.\w+$')
DATA_FILE = re.compile(r'(?i)\.(sqlite3?|db|jsonl|csv\.gz|jsonl\.gz)$')
PICTURE = re.compile(r'(?i)\.(png|jpe?g|gif|webp|ico|pdf|woff2?|ttf|otf)$')
WHOLE = 'file'
# rules that judge the name of an added file too
IN_NAMES = ('email', 'session-id', 'agent-id', 'phone', 'iban',
            'known-session', 'anthropic-key')
# what breaks a line of a NUL file: controls, and bytes that are not UTF-8
UNREADABLE = re.compile(r'[\x00-\x08\x0a-\x0c\x0e-\x1f\x7f-\x9f\ud800-\udfff]+')
# between the runs of such a line, a byte no kept run can hold
RUNS, RUN = '\0', 16
# first bytes of a SQLite file, whatever its name
SQLITE = b'SQLite format 3\0'


class CheckError(Exception):
    """The check could not run: the commit is refused."""


def git_bytes(*args):
    r = subprocess.run(['git', '-c', 'core.quotePath=false', *args],
                       env=GIT_ENV, capture_output=True)
    if r.returncode:
        raise CheckError(f'git {args[0]} failed')
    return r.stdout


def git(*args):
    return git_bytes(*args).decode('utf-8', 'replace')


def readable_runs(raw):
    """A line of text as it is. Of another one, its printable runs long
    enough to mean something: noise of a compressed file reads as anything."""
    parts = UNREADABLE.split(raw.decode('utf-8', 'surrogateescape'))
    if len(parts) == 1:
        return parts[0]
    return RUNS.join(p for p in parts if len(p) >= RUN)


def texts_only(diff):
    """The same diff, each added line cut to its readable runs; line numbers
    stay."""
    hunk, out = False, []
    for line in diff.split(b'\n'):
        if line.startswith(b'diff --git '):
            hunk = False
        elif line.startswith(b'@@ '):
            hunk = True
        elif hunk and line.startswith(b'+'):
            line = b'+' + readable_runs(line[1:]).encode()
        out.append(line)
    return b'\n'.join(out).decode('utf-8', 'replace')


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
    return re.compile(rf'/(home|Users)/{re.escape(me)}\b|{ANYBODY}')


def listed(folder):
    """Names in a folder, none when it cannot be read."""
    try:
        with os.scandir(folder) as it:
            return [e.name for e in it]
    except OSError:
        return []


@functools.lru_cache(maxsize=None)
def transcript_ids():
    """Sessions of this machine, by the names of their transcripts: none is
    opened."""
    root = os.path.expanduser('~/.claude/projects')
    return {n[:-6].lower() for folder in listed(root)
            for n in listed(os.path.join(root, folder))
            if n.endswith('.jsonl')}


@functools.lru_cache(maxsize=None)
def measured():
    """(fingerprints, hash) of the sessions in the local measures store, read
    only; no store, or one that cannot be read, knows none."""
    d = os.environ.get('CLAUDE_MEASURES_DIR') \
        or os.path.expanduser('~/.local/share/claude-measures')
    try:
        sys.path.insert(0, os.path.join(os.path.dirname(
            os.path.abspath(__file__)), 'measures'))
        import extract
        with open(os.path.join(d, 'salt')) as h:
            mark = extract.hasher(h.read())
        uri = pathlib.Path(d, 'measures.sqlite').resolve().as_uri()
        with contextlib.closing(sqlite3.connect(
                uri + '?mode=ro', uri=True, timeout=1)) as c:
            rows = c.execute('select distinct sess from req_raw')
            return {s for s, in rows}, mark
    except (ImportError, OSError, ValueError, sqlite3.Error):
        return set(), str


def local_session(uuid):
    if uuid in transcript_ids():
        return True
    seen, mark = measured()
    return mark(uuid) in seen


def known_session(text):
    return any(local_session(m.group(0).lower())
               for m in BLOCK['known-session'].finditer(text))


# rules whose shape alone is not enough
JUDGES = {'email': real_mail, 'iban': real_iban, 'phone': real_phone,
          'session-id': real_session, 'known-session': known_session,
          'anthropic-key': real_key}


def holds(rule, text):
    return JUDGES.get(rule, BLOCK[rule].search)(text)


def blocking(text, names):
    for rule in BLOCK:
        if holds(rule, text):
            yield rule
    if named(text, names):
        yield 'private-name'


def ordinary(text, home):
    if home.search(text):
        yield 'home-path'
    if real_clock(text):
        yield 'clock-time'


def in_name(path):
    """Rules a file name breaks. An underscore separates the groups of a
    phone or of an IBAN there, and "/" or "+" is no sign of an encoded
    blob."""
    path = plain(path)
    spaced = path.replace('_', ' ')
    judges = {'iban': functools.partial(real_iban, encoded=False)}
    return [r for r in IN_NAMES
            if judges.get(r, functools.partial(holds, r))(
                spaced if r in ('phone', 'iban') else path)]


def file_findings(files, names):
    """(level, rule, path, 0): what the path alone tells. Of a file with a
    NUL byte only the lines of text are read: it is named, never taken for
    read whole."""
    for path, binary, new, sqlite in files:
        if sqlite or DATA_FILE.search(path):
            yield 'block', 'data-file', path, 0
        elif binary and not PICTURE.search(path):
            yield 'warn', 'binary-text-lines-only', path, 0
        if named(path, names):
            yield 'block', 'private-name', path, 0
        for rule in in_name(path) if new else ():
            yield 'block', rule, path, 0


def line_findings(diff, names):
    home, keys = home_rule(), collections.defaultdict(set)
    for path, n, text, hunk in added(diff):
        seen, line = keys[hunk], plain(text)
        fresh = set(TRANSCRIPT_KEYS.findall(text)) - seen
        if fresh and (fresh & ALONE or len(seen | fresh) > 1) \
                or conversation_record(line):
            yield 'block', 'transcript-record', path, n, text
        seen |= fresh
        runs = line.split(RUNS)
        for rule in dict.fromkeys(r for run in runs
                                  for r in blocking(run, names)):
            yield 'block', rule, path, n, text
        soft = 'warn' if SOFT.search(path) else 'block'
        for rule in dict.fromkeys(r for run in runs
                                  for r in ordinary(run, home)):
            yield soft, rule, path, n, text


def findings(files, diff, names, allow):
    """(level, rule, path, line) for each finding not exempted."""
    for level, rule, path, n in file_findings(files, names):
        # a name is never excused: the entry would hold it. Rename.
        if rule != 'data-file' or (rule, path, WHOLE) not in allow:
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


def private(path, names):
    """Whether a path carries what must not be printed."""
    return bool(named(path, names) or in_name(path))


def shown(path, names):
    return 'a file with a private name' if private(path, names) else path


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
        where = shown(path, names)
        if n:
            where += f':{n}'
        elif where != path:
            where = 'a file, by its name'
        how = ', rename it' if not n and rule != 'data-file' else ''
        print(f'commit check: REFUSED {where} ({rule}){how}', file=sys.stderr)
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


def refusal(error):
    """What to tell about an unusable list, its command named once: the
    message of an absent one names it already. One that is there is only to
    be checked: init would leave it as it is."""
    init = 'project-policy.sh init'
    said = str(error)
    if init in said:
        said = said.replace(init, f'`bash ~/.claude/lib/{init}`')
        return f'private project list: {said}, and lists their projects'
    return f'private project list: {said}. The user fixes it, then runs ' \
        '`bash ~/.claude/lib/project-policy.sh check`'


def names_or_fail():
    try:
        entries = project_policy.load()
    except project_policy.PolicyError as e:
        raise CheckError(refusal(e)) from e
    if not entries:
        print('commit check: the private project list is empty, no client '
              'name is checked', file=sys.stderr)
    missing = project_policy.unnamed_warning(entries)
    if missing:
        print(f'commit check: WARNING {missing}', file=sys.stderr)
    return names_rule(entries)


DIFF = ('--no-color', '--no-ext-diff', '--no-textconv', '--no-renames',
        '--ignore-submodules=none')
LINES = (*DIFF, '-U0', '--inter-hunk-context=0', '--src-prefix=a/',
         '--dst-prefix=b/')


def changed_files(text):
    """[(path, binary)] from --numstat -z, deleted files left out before."""
    rows = [r.lstrip('\n').split('\t', 2) for r in text.split('\0')]
    return [(r[2], r[0] == '-') for r in rows if len(r) == 3]


def read_change(base, rev=()):
    """([(path, has a NUL, added, SQLite)], diff) of the index, or of the
    commit in rev. A file git holds for binary (attribute, NUL byte) has its
    lines read too, pictures excepted: all of them, or those of text when it
    holds a NUL."""
    files = changed_files(git(*base, *DIFF, '--numstat', '-z', *rev))
    new = added_names(base, rev)
    at = ''.join(rev)
    hidden = {p for p, binary in files if binary and not PICTURE.search(p)}
    nul = {p for p in hidden if has_nul(f'{at}:{p}')}
    sqlite = {p for p, binary in files
              if binary and starts_with(f'{at}:{p}', SQLITE)}
    diff = git(*base, *LINES, *rev)
    if hidden - nul:
        diff += git(*base, *LINES, *as_text(rev, hidden - nul))
    if nul:
        diff += texts_only(git_bytes(*base, *LINES, *as_text(rev, nul)))
    return [(p, p in nul or binary and bool(PICTURE.search(p)), p in new,
             p in sqlite) for p, binary in files], diff


def added_names(base, rev):
    out = git(*base[:-1], '--diff-filter=A', *DIFF, '--name-only', '-z', *rev)
    return {p.lstrip('\n') for p in out.split('\0')}


def as_text(rev, paths):
    """Arguments that read these paths, and no other, as text."""
    return ('--text', *rev, '--',
            *(f':(top,literal){p}' for p in sorted(paths)))


def has_nul(blob):
    return '\0' in git('cat-file', 'blob', blob)


def starts_with(blob, mark):
    """Only the first bytes are read: a picture can be large."""
    with subprocess.Popen(['git', 'cat-file', 'blob', blob], env=GIT_ENV,
                          stdout=subprocess.PIPE) as p:
        head = p.stdout.read(len(mark))
        p.kill()
    return head == mark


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
            if private(path, names):
                top = '(private)'
            by[level, rule, top].add(rev)
    print(f'{total} commits, private names '
          + ('checked' if names else 'NOT checked'))
    for k in sorted(by):
        print(f'{len(by[k]):4d}', *k)
    stop = {r for k, v in by.items() if k[0] == 'block' for r in v}
    print(f'{len(stop)} commits stopped')
    return 0


def binary_to_git(path, data):
    """As git decides: the diff attribute, else a NUL in the first 8000
    bytes."""
    said = git('check-attr', '-z', 'diff', '--', path).split('\0')[2]
    return said == 'unset' or said != 'set' and b'\0' in data[:8000]


def lines_of(path):
    """(bytes, lines) of a file, none when it cannot be read."""
    try:
        with open(path, 'rb') as h:
            data = h.read()
    except OSError:
        return b'', []
    lines = data.split(b'\n')
    return data, lines[:-1] if data.endswith(b'\n') else lines


def key(where):
    path, _, n = where.rpartition(':')
    data, lines = lines_of(path)
    if not re.fullmatch('[0-9]{1,9}', n) or not 0 < int(n) <= len(lines):
        print('commit check: key wants <file>:<line>, a line of a file that '
              'can be read', file=sys.stderr)
        return 2
    line = lines[int(n) - 1]
    cut = b'\0' in data and binary_to_git(path, data)
    print(line_key(readable_runs(line) if cut
                   else line.decode('utf-8', 'replace')))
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
