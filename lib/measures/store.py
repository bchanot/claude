"""Local store of the measures: one private folder, one SQLite file.
Rows are kept per transcript file: a file read again replaces its own rows,
a transcript that disappears leaves its numbers in place."""
import json
import os
import secrets
import sqlite3
import time

import extract
import project_policy

TEXT = {
    'req': '''mid sess agent atype proj entry ver model reqmodel effort
        turneffort senteffort stop skill src speed
        advmodel''',
    'tool': '''tid sess agent atype name cmd2 denial decision dsrc dreason
        pathh outh skill''',
    'event': 'sess agent kind a b c d',
    'agent': 'agent sess atype effort model verdict advline',
    'report': 'agent sess at verdict eff', 'odd': 'ver what'}
TEXT = {k: set(v.split()) for k, v in TEXT.items()}
CLOCK = {'req': 'ts', 'tool': 'ts', 'event': 'ts', 'report': 't1'}
# the store's user_version; 0 is a new store, or one from before the mark
VERSION = 1


class StoreError(Exception):
    pass


def folder(path=None):
    """The private folder, created on first use, never inside a repository."""
    path = os.path.realpath(path or os.path.expanduser(
        '~/.local/share/claude-measures'))
    above = path
    while not os.path.isdir(above):
        above = os.path.dirname(above)
    if project_policy.git(above, 'rev-parse', '--git-dir'):
        raise StoreError('the measures folder is inside a git repository')
    os.makedirs(path, mode=0o700, exist_ok=True)
    st = os.stat(path)
    if st.st_uid != os.getuid() or st.st_mode & 0o077:
        raise StoreError('the measures folder must be yours alone: chmod 700')
    return path


def write_private(path, text):
    tmp = f'{path}.{os.getpid()}'
    with open(os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600),
              'w') as h:
        h.write(text)
    os.replace(tmp, path)


def last_read(d):
    """What the last reading cost, {} when none was written."""
    try:
        with open(os.path.join(d, 'last-read.json')) as h:
            got = json.load(h)
    except (OSError, ValueError):
        return {}
    return got if isinstance(got, dict) else {}


def write_read(d, got):
    """"since": the last success, else the first attempt of a failing run."""
    got['end'] = int(time.time())
    got['since'] = got['end'] if got['result'] == 'ok' \
        else last_read(d).get('since', got['end'])
    db = os.path.join(d, 'measures.sqlite')
    got['store'] = os.path.getsize(db) if os.path.exists(db) else 0
    write_private(os.path.join(d, 'last-read.json'), json.dumps(got))


def salt(d):
    p = os.path.join(d, 'salt')
    if not os.path.exists(p):
        write_private(p, secrets.token_hex(16))
    with open(p) as h:
        return h.read()


def create(c):
    for t, fields in extract.FIELDS.items():
        cols = ', '.join(f'"{f}" {"text" if f in TEXT[t] else "real"}'
                         for f in fields)
        c.execute(f'create table if not exists {t}_raw (file text, {cols})')
        c.execute(f'create index if not exists {t}_file on {t}_raw(file)')
        names = ', '.join(f'"{f}"' for f in fields)
        c.execute(f'create view if not exists {t} as '
                  f'select {names} from {t}_raw')
    c.execute('create table if not exists files '
              '(file text primary key, size int, mtime real, seen real)')


def connect(d, new=False):
    path = os.path.join(d, 'measures.sqlite')
    if not new and not os.path.exists(path):
        raise StoreError('nothing collected yet: measures.sh collect')
    old = os.umask(0o077)
    try:
        c = sqlite3.connect(path, timeout=30)
    finally:
        os.umask(old)
    mark_version(c)
    create(c)
    return c


def mark_version(c):
    """Another version is left exactly as it is."""
    found = c.execute('pragma user_version').fetchone()[0]
    if found not in (0, VERSION):
        c.close()
        raise StoreError(
            f'the store is of version {found}, this tool reads version '
            f'{VERSION}: update claude-config, or move measures.sqlite '
            'aside and run measures.sh collect')
    if not found:
        c.execute(f'pragma user_version = {VERSION}')


def replace(c, file, size, mtime, rows):
    """Rows of one transcript file, all or nothing."""
    with c:
        for t, fields in extract.FIELDS.items():
            c.execute(f'delete from {t}_raw where file=?', (file,))
            marks = ','.join('?' * (len(fields) + 1))
            c.executemany(f'insert into {t}_raw values ({marks})',
                          ([file, *r] for r in rows[t]))
        c.execute('insert or replace into files values (?,?,?,?)',
                  (file, size, mtime, time.time()))


class Projects:
    """Folder -> id. A personal project gets a stable hash. A client or an
    unlisted one gets a random id. The links are in projects.json only."""

    def __init__(self, d, ids, entries):
        self.path = os.path.join(d, 'projects.json')
        self.ids, self.entries, self.new = ids, entries, False
        self.map, self.roots = {}, {}
        if os.path.exists(self.path):
            with open(self.path) as h:
                self.map = json.load(h)

    def __call__(self, cwd):
        if cwd not in self.roots:
            base = cwd.split('/.claude/worktrees')[0]
            root = project_policy.project_root(base) or base
            e = project_policy.entry_for(self.entries, root)
            self.roots[cwd] = self.give(e['path'] if e else root)
        return self.roots[cwd]

    def give(self, path):
        """The id of a path by the list of today."""
        e = project_policy.entry_for(self.entries, path)
        old, mine = self.map.get(path, ''), 'p-' + self.ids(path)
        if e and e['class'] == 'personal':
            now = mine
        else:
            now = old if old.startswith('c-') else \
                'c-' + secrets.token_hex(6)
        self.new |= now != old
        self.map[path] = now
        return now

    def refresh(self, c):
        """A project that changed class changes id in the rows kept."""
        for path, old in list(self.map.items()):
            now = self.give(path)
            if now != old:
                with c:
                    c.execute('update req_raw set proj=? where proj=?',
                              (now, old))
        self.save()

    def personal(self):
        return {self.map[e['path']] for e in self.entries
                if e['class'] == 'personal' and e['path'] in self.map}

    def save(self):
        if self.new:
            write_private(self.path, json.dumps(self.map))


def months(c):
    """Months that hold rows, oldest first."""
    out = set()
    for t, col in CLOCK.items():
        out |= {m for m, in c.execute(
            f"select distinct strftime('%Y-%m',{col},'unixepoch') "
            f'from {t}_raw') if m}
    return sorted(out)


def drop_before(c, ts):
    """Left to the caller to commit, or to roll back."""
    for t, col in CLOCK.items():
        c.execute(f'delete from {t}_raw where {col} < ?', (ts,))
    for t in ('agent', 'odd'):
        c.execute(f'delete from {t}_raw where file not in '
                  '(select file from req_raw)')
