"""Local measures of Claude Code sessions: numbers only, kept on this machine.

usage: measures.sh collect
       measures.sh report [--since YYYY-MM-DD] [--json] [--share]
                          [--by model|agent|skill|effort]
       measures.sh overdue [--days N] [--paths]
       measures.sh purge [--apply]
       measures.sh auto   (detached collect, session-start hook)
No verb deletes a transcript. purge lists what it would drop from the
measures (older than 12 months, or above 800 MB); --apply drops it.
"""
import argparse
import concurrent.futures
import fcntl
import glob
import json
import multiprocessing
import os
import signal
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]
import extract  # noqa: E402
import indicators  # noqa: E402
import names  # noqa: E402
import prices  # noqa: E402
import project_policy  # noqa: E402
import store  # noqa: E402

DAY = 86400
KEEP_DAYS, KEEP_BYTES = 366, 800 * 1000 * 1000


def transcripts():
    return os.path.expanduser('~/.claude/projects')


def entries():
    """Listed projects; an unusable list makes every project unknown."""
    try:
        return project_policy.load()
    except project_policy.PolicyError as e:
        print(f'measures: {e}: every project counts as a client',
              file=sys.stderr)
        return []


def changed(c, ids):
    seen = {f: (s, m) for f, s, m in c.execute(
        'select file, size, mtime from files')}
    out = []
    for p in glob.glob(transcripts() + '/**/*.jsonl', recursive=True):
        try:
            st = os.stat(p)
        except OSError:
            continue
        if seen.get(ids(p)) != (st.st_size, st.st_mtime):
            out.append((p, st.st_size, st.st_mtime))
    return sorted(out, key=lambda x: -x[1])


def read_one(job):
    """Rows of one file; the folder is turned into an id by the caller."""
    path, salt = job
    try:
        return path, extract.Reader(path, extract.hasher(salt), str,
                                    names.Names()).read()
    except OSError:
        return path, None


def read_all(jobs):
    """A pool only for a first reading: thousands of files."""
    if len(jobs) < 200:
        yield from map(read_one, jobs)
        return
    # this pool raises when a worker is killed, it never waits for it
    with concurrent.futures.ProcessPoolExecutor(
            min(8, os.cpu_count() or 1),
            multiprocessing.get_context('spawn')) as pool:
        yield from pool.map(read_one, jobs, chunksize=4)


def collect(d, args):
    """One reading at a time, thirty minutes at most."""
    signal.alarm(1800)
    with open(os.path.join(d, 'lock'), 'w') as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            print('another reading is running, nothing done')
            return 0
        return collect_locked(d)


def collect_locked(d):
    if not all(names.published()):
        raise store.StoreError('published names not found, nothing read')
    c, salt = store.connect(d, new=True), store.salt(d)
    ids = extract.hasher(salt)
    todo = changed(c, ids)
    where = store.Projects(d, ids, entries())
    where.refresh(c)
    info = {p: (s, m) for p, s, m in todo}
    at, lost = extract.FIELDS['req'].index('proj'), 0
    for path, rows in read_all([(p, salt) for p, _, _ in todo]):
        if rows is None:
            lost += 1
            continue
        for r in rows['req']:
            r[at] = where(r[at])
        where.save()
        store.replace(c, ids(path), *info[path], rows)
    print(f'{len(todo) - lost} files read, {lost} unreadable')
    return odd(c)


def odd(c):
    for ver, what, n in c.execute('select ver, what, count(*) from odd '
                                  'group by 1, 2 order by 3 desc limit 10'):
        print(f'unknown shape: {what} ({n}, version {ver or "?"})')
    return 0


def print_split(rows, by):
    print(f'{by:28s} requests      cost  share    output  thinking')
    for name, n, k, part, out, think in rows:
        print(f'{name or "-":28s} {n:8d} {k or 0:9.2f} {part or 0:6.1%} '
              f'{out:9.0f} {think:9.0f}')


def report(d, args):
    c = store.connect(d)
    if args.share:
        ids = extract.hasher(store.salt(d))
        where = store.Projects(d, ids, entries())
        where.refresh(c)
        indicators.only_personal(c, where.personal())
    indicators.prepare(c, prices.load())
    lo = extract.stamp(args.since + 'T00:00:00+00:00') if args.since else 0
    if lo is None:
        print('measures: --since wants YYYY-MM-DD', file=sys.stderr)
        return 2
    got = indicators.Window(c, lo).all()
    if args.by:
        print_split(indicators.split(c, args.by, lo), args.by)
    elif args.json:
        print(json.dumps(got, indent=1, sort_keys=True))
    else:
        for k in sorted(got):
            print(f'{k:42s} {got[k]}')
    last = c.execute('select max(seen) from files').fetchone()[0]
    if size(c) > .8 * KEEP_BYTES:
        print('measures: close to the size limit, see purge',
              file=sys.stderr)
    print('last reading: ' + (f'{(time.time() - last) / 3600:.0f} h ago'
                              if last else 'never'), file=sys.stderr)
    for model, speed, n in indicators.without_price(c):
        print(f'no price: {model or "?"} {speed or ""} ({n} requests, '
              'left out of the costs)', file=sys.stderr)
    return 0


def first_cwd(path):
    with open(path, errors='replace') as h:
        for _, line in zip(range(200), h):
            try:
                cwd = json.loads(line).get('cwd')
            except (ValueError, AttributeError):
                continue
            if cwd:
                return cwd.split('/.claude/worktrees')[0]
    return ''


def overdue(d, args):
    limit, now, listed = args.days * DAY, time.time(), entries()
    agents = 0
    found = {'client': [], 'personal': [], 'unknown': []}
    for p in glob.glob(transcripts() + '/**/*.jsonl', recursive=True):
        try:
            age = now - os.stat(p).st_mtime
            if '/subagents/' in p:
                agents += age > limit
                continue
            if age > limit:
                cwd = first_cwd(p)
                e = project_policy.entry_for(
                    listed, project_policy.project_root(cwd) or cwd)
                kind = e['class'] if e else 'unknown'
                found[kind].append((age, p))
        except OSError:
            continue
    for kind, rows in found.items():
        old = max(rows)[0] / DAY if rows else 0
        print(f'{kind}: {len(rows)} sessions older than {args.days} days'
              + (f', oldest {old:.0f} days' if rows else ''))
        for age, p in sorted(rows, reverse=True) if args.paths else ():
            print(f'  {age / DAY:.0f} d  {p}')
    print(f'agent files older than {args.days} days: {agents} (a session '
          'still in use keeps its own)')
    print('Nothing was deleted. The retention setting is a target: Claude '
          'Code sweeps only while an interactive session stays open.')
    return 0


def size(c):
    n, free, page = (c.execute(f'pragma {k}').fetchone()[0] for k in (
        'page_count', 'freelist_count', 'page_size'))
    return (n - free) * page


def purge(d, args):
    c = store.connect(d)
    old = time.time() - KEEP_DAYS * DAY
    n = sum(c.execute(f'select count(*) from {t}_raw where {col} < ?',
                      (old,)).fetchone()[0] for t, col in store.CLOCK.items())
    print(f'{n} rows older than 12 months; {size(c) / 1e6:.0f} MB used, '
          f'{KEEP_BYTES / 1e6:.0f} allowed')
    if not args.apply:
        print('Nothing dropped. Add --apply to drop them.')
        return 0
    store.drop_before(c, old)
    months = store.months(c)
    while size(c) > KEEP_BYTES and len(months) > 1:
        gone = months.pop(0)
        store.drop_before(c, extract.stamp(months[0] + '-01T00:00:00+00:00'))
        print(f'over the size limit: {gone} dropped')
    c.execute('vacuum')
    print(f'{size(c) / 1e6:.0f} MB used')
    return 0


def parse(argv):
    p = argparse.ArgumentParser(prog='measures.sh', usage=__doc__)
    sub = p.add_subparsers(dest='verb', required=True)
    sub.add_parser('collect')
    r = sub.add_parser('report')
    r.add_argument('--since')
    r.add_argument('--json', action='store_true')
    r.add_argument('--share', action='store_true')
    r.add_argument('--by', choices=sorted(indicators.SPLITS))
    o = sub.add_parser('overdue')
    o.add_argument('--days', type=int, default=7)
    o.add_argument('--paths', action='store_true')
    sub.add_parser('purge').add_argument('--apply', action='store_true')
    return p.parse_args(argv)


def main(argv):
    args = parse(argv)
    try:
        d = store.folder(os.environ.get('CLAUDE_MEASURES_DIR'))
        return {'collect': collect, 'report': report, 'overdue': overdue,
                'purge': purge}[args.verb](d, args)
    except store.StoreError as e:
        print(f'measures: {e}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
