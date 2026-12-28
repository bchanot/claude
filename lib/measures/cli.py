"""Local measures of Claude Code sessions: numbers only, kept on this machine.

usage: measures.sh collect
       measures.sh status
       measures.sh report [--since YYYY-MM-DD] [--json] [--share]
                          [--by model|agent|skill|effort]
       measures.sh overdue [--days N] [--paths]
       measures.sh purge [--apply]
       measures.sh auto   (detached collect, session-start hook)
       measures.sh known  (internal: the banner's first mark, names on stdin)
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
import resource
import signal
import sys
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]
import extract
import indicators
import names
import prices
import project_policy
import store

DAY = 86400
# a pool from this many files on; seconds a reading may last
POOL_AT, LIMIT = 200, 1800
BETWEEN = DAY // 2  # from one automatic reading to the next
KEEP_DAYS, KEEP_BYTES = 366, 800 * 1000 * 1000


class Stopped(BaseException):
    """TERM or the time limit, wherever the reading stands."""


def disarm():
    signal.alarm(0)
    for sig in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(sig, signal.SIG_IGN)


def arm():
    """TERM, HUP and the time limit stop a reading. An HUP that nohup
    ignores stays ignored: the detached reading outlives its terminal."""
    for sig in (signal.SIGTERM, signal.SIGHUP, signal.SIGALRM):
        if sig != signal.SIGHUP or signal.getsignal(sig) != signal.SIG_IGN:
            signal.signal(sig, stop)
    signal.alarm(LIMIT)


def stop(signum, frame):
    """The pool workers go first: a parent that leaves them hangs them."""
    disarm()
    for p in multiprocessing.active_children():
        p.kill()
        p.join(5)
    raise Stopped('time limit' if signum == signal.SIGALRM else 'interrupted')


def failed(kind):
    """The class only: a message or a traceback could hold a path, or a
    line of a transcript."""
    print(f'measures: failed ({kind.__name__})', file=sys.stderr)


def hush_children():
    """Workers and the resource tracker inherit fd 2: theirs goes nowhere,
    ours keeps its way out. A thread that dies says its class only."""
    sys.stderr = os.fdopen(os.dup(2), 'w', buffering=1)
    null = os.open(os.devnull, os.O_WRONLY)
    os.dup2(null, 2)
    os.close(null)
    threading.excepthook = sys.unraisablehook = \
        lambda a: failed(a.exc_type)


def leave_with(parent):
    """A pool worker stops soon after it loses its parent (KILL)."""
    def watch():
        while os.getppid() == parent:
            time.sleep(1)
        os._exit(1)
    threading.Thread(target=watch, daemon=True).start()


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
    if len(jobs) < POOL_AT:
        yield from map(read_one, jobs)
        return
    # this pool raises when a worker is killed, it never waits for it
    with concurrent.futures.ProcessPoolExecutor(
            min(8, os.cpu_count() or 1),
            multiprocessing.get_context('spawn'),
            initializer=leave_with, initargs=(os.getpid(),)) as pool:
        yield from pool.map(read_one, jobs, chunksize=4)


def next_auto(d, stamp='last-auto'):
    """Time from which an automatic reading may start, 0 for now. A stamp
    later than now (clock set ahead once) holds nothing back."""
    try:
        with open(os.path.join(d, stamp)) as h:
            t = int(h.read())
    except (OSError, ValueError):
        return 0
    return t + BETWEEN if t <= time.time() < t + BETWEEN else 0


def taken(lock, out=None):
    """The one lock of what writes the store; a second caller gives way, and
    says so on out (stdout by default)."""
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        print('another reading is running, nothing done', file=out)
        return False
    return True


def collect(d, args):
    """One reading at a time, thirty minutes at most. --auto: the stamp is
    judged again under the lock, and written before anything is read."""
    hush_children()
    arm()
    with open(os.path.join(d, 'lock'), 'w') as lock:
        if not taken(lock):
            return 0
        if args.auto:
            if next_auto(d):
                print('no automatic reading due, nothing done')
                return 0
            store.write_private(os.path.join(d, 'last-auto'),
                                str(int(time.time())))
        return collect_locked(d)


def spent(start):
    """Wall and CPU seconds, peak memory of the largest process in bytes."""
    used = [resource.getrusage(w) for w in (resource.RUSAGE_SELF,
                                            resource.RUSAGE_CHILDREN)]
    unit = 1 if sys.platform == 'darwin' else 1024
    return {'wall': round(time.monotonic() - start, 3),
            'cpu': round(sum(u.ru_utime + u.ru_stime for u in used), 3),
            'peak': max(u.ru_maxrss for u in used) * unit}


def attempted(d):
    """The banner's mark, also set by measures.sh auto: the first attempt no
    success has followed."""
    mark = os.path.join(d, 'unread-since')
    if not os.path.exists(mark):
        store.write_private(mark, str(int(time.time())))
    return mark


def collect_locked(d):
    """The reading, and what it cost, however it ends. "unfinished" stays
    when nothing lets it write the end."""
    mark = attempted(d)
    store.write_read(d, {'result': 'unfinished'})
    start, got = time.monotonic(), {'read': 0, 'unreadable': 0}
    got['result'] = 'failed'
    try:
        read_changes(d, got)
        os.unlink(mark)
        got['result'] = 'ok'
    except Stopped as e:
        got['result'] = str(e)
        print(f'measures: reading stopped ({e})', file=sys.stderr)
        return 1
    except store.StoreError as e:
        got['result'] = str(e)
        raise
    except Exception as e:
        got['result'] = type(e).__name__  # a message could name a path
        raise
    finally:
        disarm()
        store.write_read(d, {**got, **spent(start)})
    return 0


def read_changes(d, got):
    if not all(names.published()):
        raise store.StoreError('published names not found, nothing read')
    c, salt = store.connect(d, new=True), store.salt(d)
    ids = extract.hasher(salt)
    todo = changed(c, ids)
    where = store.Projects(d, ids, entries())
    where.refresh(c)
    info = {p: (s, m) for p, s, m in todo}
    at = extract.FIELDS['req'].index('proj')
    for path, rows in read_all([(p, salt) for p, _, _ in todo]):
        if rows is None:
            got['unreadable'] += 1
            continue
        for r in rows['req']:
            r[at] = where(r[at])
        where.save()
        store.replace(c, ids(path), *info[path], rows)
        got['read'] += 1
    print(f"{got['read']} files read, {got['unreadable']} unreadable")
    odd(c)


def odd(c):
    for ver, what, n in c.execute('select ver, what, count(*) from odd '
                                  'group by 1, 2 order by 3 desc limit 10'):
        print(f'unknown shape: {what} ({n}, version {ver or "?"})')


def print_split(rows, by):
    print(f'{by:28s} requests      cost  share    output  thinking')
    for name, n, k, part, out, think in rows:
        print(f'{name or "-":28s} {n:8d} {k or 0:9.2f} {part or 0:6.1%} '
              f'{out:9.0f} {think:9.0f}')


def keep_personal(d, c, out=None):
    """By the list of today, which can rewrite ids: under the collect lock,
    as purge. False when a reading holds it."""
    with open(os.path.join(d, 'lock'), 'w') as lock:
        if not taken(lock, out):
            return False
        where = store.Projects(d, extract.hasher(store.salt(d)), entries())
        where.refresh(c)
    indicators.only_personal(c, where.personal())
    return True


def report(d, args):
    c = store.connect(d)
    # with --json a program reads stdout: no sentence there, and a failure
    if args.share and not keep_personal(d, c,
                                        sys.stderr if args.json else None):
        return int(args.json)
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


def late(days):
    """(age in seconds, path) of each transcript older than days."""
    now = time.time()
    for p in glob.glob(transcripts() + '/**/*.jsonl', recursive=True):
        try:
            age = now - os.stat(p).st_mtime
        except OSError:
            continue
        if age > days * DAY:
            yield age, p


def overdue(d, args):
    listed, agents = entries(), 0
    found = {'client': [], 'personal': [], 'unknown': []}
    for age, p in late(args.days):
        if '/subagents/' in p:
            agents += 1
            continue
        try:
            cwd = first_cwd(p)
        except OSError:
            continue
        e = project_policy.entry_for(
            listed, project_policy.project_root(cwd) or cwd)
        found[e['class'] if e else 'unknown'].append((age, p))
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


def clock(t):
    return time.strftime('%Y-%m-%d %H:%M', time.localtime(t))


def print_reading(got):
    if not got:
        print('last reading: not recorded')
        return
    print(f"last reading: {clock(got['end'])}, {got['result']}")
    if 'wall' in got:
        print_cost(got)
    if got['result'] not in ('ok', 'unfinished'):
        print(f"last error: {got['result']}")


def print_cost(got):
    print(f"cost: {got['wall']:.1f} s wall, {got['cpu']:.1f} s CPU, "
          f"peak {got['peak'] / 1e6:.0f} MB")
    print(f"files: {got['read']} read, {got['unreadable']} unreadable; "
          f"store {got['store'] / 1e6:.1f} MB")


def status(d, args):
    """The last reading and the next one. No path, no project name."""
    got = store.last_read(d)
    if got or os.path.exists(os.path.join(d, 'measures.sqlite')):
        print_reading(got)
        # a start that never read holds the next one back too
        due = max(next_auto(d), next_auto(d, 'auto-launched'))
        print('next automatic reading: '
              + (f'after {clock(due)}' if due else 'next session start'))
    else:
        print('no store yet: run measures.sh collect')
    return print_late()


def print_late():
    n = sum('/subagents/' not in p for _, p in late(7))
    print(f'late transcripts: {n} older than 7 days')
    return 0


def known(d, args):
    """For the banner: the late transcripts it has just told."""
    store.write_private(os.path.join(d, 'late-known'), sys.stdin.read())
    return 0


def size(c):
    n, free, page = (c.execute(f'pragma {k}').fetchone()[0] for k in (
        'page_count', 'freelist_count', 'page_size'))
    return (n - free) * page


def shrink(c, old):
    """Drops what is older than old, then whole months while the store is
    above the size limit; names those months. Nothing is committed."""
    store.drop_before(c, old)
    months, gone = store.months(c), []
    while size(c) > KEEP_BYTES and len(months) > 1:
        gone.append(months.pop(0))
        store.drop_before(c, extract.stamp(months[0] + '-01T00:00:00+00:00'))
    return gone


def purge(d, args):
    """Under the collect lock, the dry run too: it drops, then rolls back."""
    with open(os.path.join(d, 'lock'), 'w') as lock:
        return purge_locked(d, args) if taken(lock) else 0


def purge_locked(d, args):
    c = store.connect(d)
    old = time.time() - KEEP_DAYS * DAY
    n = sum(c.execute(f'select count(*) from {t}_raw where {col} < ?',
                      (old,)).fetchone()[0] for t, col in store.CLOCK.items())
    print(f'{n} rows older than 12 months; {size(c) / 1e6:.0f} MB used, '
          f'{KEEP_BYTES / 1e6:.0f} allowed')
    gone = shrink(c, old)
    if gone:
        print(f"over the size limit: {', '.join(gone)} "
              + ('dropped' if args.apply else 'would be dropped'))
    if not args.apply:
        c.rollback()
        print('Nothing dropped. Add --apply to drop them.')
        return 0
    c.commit()
    c.execute('vacuum')
    print(f'{size(c) / 1e6:.0f} MB used')
    return 0


def parse(argv):
    p = argparse.ArgumentParser(prog='measures.sh', usage=__doc__)
    sub = p.add_subparsers(dest='verb', required=True)
    sub.add_parser('collect').add_argument('--auto', action='store_true')
    sub.add_parser('status')
    sub.add_parser('known')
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


def run(args):
    """status also answers for a folder that nothing may be written in."""
    try:
        d = store.folder(os.environ.get('CLAUDE_MEASURES_DIR'))
    except store.StoreError as e:
        if args.verb != 'status':
            raise
        print(f'measures: {e}: nothing is read')
        return print_late()
    return {'collect': collect, 'report': report, 'overdue': overdue,
            'purge': purge, 'status': status,
            'known': known}[args.verb](d, args)


def main(argv):
    args = parse(argv)
    try:
        return run(args)
    except store.StoreError as e:
        print(f'measures: {e}', file=sys.stderr)
    except BaseException as e:
        failed(type(e))
    return 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
