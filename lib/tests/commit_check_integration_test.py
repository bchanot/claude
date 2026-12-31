"""Real commits in a full clone of this repository, at its current commit.
The clone loses its remote first: a hook of this project pushes after each
commit, and its origin would be the real repository. Nothing outside the
temporary folder is written, and each case proves the source did not move.
Private shapes are built at run time."""
import json
import math
import os
import shutil
import statistics
import subprocess
import tempfile
import time
import unittest
from unittest import mock

SRC = os.path.dirname(os.path.dirname(os.path.dirname(
    os.path.abspath(__file__))))
UUID = '-'.join(['0a1b2c3d', '1111', '4222', '8333', '444455556666'])
MAIL = '@'.join(['jeanne.martin', 'orange.fr'])
CLIENT = 'zebulon-site'


class Clone(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = os.path.realpath(self.tmp.name)
        self.home = self.root + '/temoinhome'
        self.repo = self.root + '/clone'
        os.makedirs(self.home + '/.claude')
        who = {f'GIT_{a}_{b}': 't@t' for a in ('AUTHOR', 'COMMITTER')
               for b in ('NAME', 'EMAIL')}
        self.env = {'PATH': os.environ['PATH'], 'HOME': self.home,
                    'GIT_CONFIG_GLOBAL': '/dev/null',
                    'GIT_CONFIG_SYSTEM': '/dev/null',
                    'GITFLOW_NO_PUSH': '1', **who}
        self.source = self.snapshot()
        self.clone()
        for d in ('lib', 'hooks'):
            os.symlink(f'{self.repo}/{d}', f'{self.home}/.claude/{d}')
        self.policy()

    def tearDown(self):
        self.assertEqual(self.snapshot(), self.source)
        self.tmp.cleanup()

    def sh(self, *args, cwd=None, ok=True):
        r = subprocess.run(args, cwd=cwd or self.repo, env=self.env,
                           capture_output=True, text=True)
        if ok:
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        r.said = r.stdout + r.stderr
        return r

    def git(self, *args, **more):
        return self.sh('git', *args, **more)

    def snapshot(self):
        """Branch tip and worktree status of the source. Neither every ref
        nor the stashes: other sessions work in the same repository."""
        return [self.git('--no-optional-locks', *a, cwd=SRC).stdout
                for a in (('rev-parse', 'HEAD'), ('status', '--porcelain'))]

    def copy(self, dest):
        """A full clone at the source's tip, without its remote."""
        tip = self.source[0].strip()
        self.git('clone', '-q', '--no-hardlinks', SRC, dest, cwd=SRC)
        self.git('remote', 'remove', 'origin', cwd=dest)
        self.assertEqual(self.git('remote', cwd=dest).stdout, '')
        for branch in ('develop', 'work'):
            self.git('checkout', '-q', '-B', branch, tip, cwd=dest)

    def clone(self):
        self.copy(self.repo)
        # a throwaway repository: what `gitflow init` does for one
        self.git('config', 'core.hooksPath', '.githooks')

    def policy(self):
        p = self.home + '/.claude/project-policy.json'
        entry = {'path': '/srv/' + CLIENT, 'class': 'client',
                 'names': ['Zebulon SA']}
        with open(p, 'w') as h:
            json.dump({'version': 1, 'projects': [entry]}, h)
        os.chmod(p, 0o600)

    def put(self, path, text, cwd=None):
        full = os.path.join(cwd or self.repo, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, 'w') as h:
            h.write(text)
        self.git('add', '-f', '--', path, cwd=cwd)

    def head(self):
        return self.git('rev-parse', 'HEAD').stdout

    def commit(self, *more, ok=True):
        return self.git('commit', '-qm', 'case', *more, ok=ok)

    def passes(self):
        before = self.head()
        said = self.commit().said
        self.assertNotEqual(self.head(), before)
        return said

    def refused(self):
        before = self.head()
        r = self.commit(ok=False)
        self.assertNotEqual(r.returncode, 0, r.said)
        self.assertEqual(self.head(), before)
        return r.said


class Commits(Clone):
    def test_ordinary_code_passes_on_a_working_branch_only(self):
        self.put('lib/dummy.sh', 'echo fine\n')
        self.assertNotIn('commit check', self.passes())
        self.git('checkout', '-q', 'develop')
        self.put('lib/dummy.sh', 'echo fine\n')
        self.assertIn("direct commit on 'develop'", self.refused())

    def test_private_data_is_refused(self):
        cases = (('docs/s.md', f'session id {UUID}\n', 'session-id', UUID),
                 ('docs/c.md', 'for Zebulon SA\n', 'private-name', 'Zebulon'),
                 ('m.sqlite', 'witness-row\n', 'data-file', 'witness-row'))
        for path, text, rule, value in cases:
            self.put(path, text)
            said = self.refused()
            self.assertIn(f'({rule})', said)
            self.assertNotIn(value, said)
            self.git('rm', '-qf', '--cached', path)

    def test_a_home_path_in_a_test_only_warns(self):
        self.put('lib/tests/x.test.sh', 'cd /home/temoinhome/x\n')
        self.assertIn('warning only, home-path x1', self.passes())

    def test_an_exemption_is_committed_alone_then_serves(self):
        self.put('docs/a.md', MAIL + '\n')
        self.assertIn('(email)', self.refused())
        key = self.sh('bash', 'lib/commit-check.sh', 'key',
                      'docs/a.md:1').stdout.strip()
        self.put('.commit-check.json', json.dumps({'version': 1, 'allow': [
            {'rule': 'email', 'path': 'docs/a.md', 'key': key,
             'why': 'dummy'}]}))
        self.assertIn('committed alone', self.refused())
        self.git('reset', '-q', 'docs/a.md')
        self.assertIn('NEW EXEMPTION email in docs/a.md', self.passes())
        self.git('add', 'docs/a.md')
        self.assertNotIn('REFUSED', self.passes())

    def test_switching_off_passes_and_is_announced(self):
        self.git('rm', '-q', '.commit-check.json')
        self.assertIn('SWITCHED OFF', self.passes())

    def test_switching_off_with_a_broken_list(self):
        with open(self.home + '/.claude/project-policy.json', 'w') as h:
            h.write('{')
        self.git('rm', '-q', '.commit-check.json')
        self.assertIn('SWITCHED OFF', self.passes())

    def test_no_list_no_commit(self):
        os.unlink(self.home + '/.claude/project-policy.json')
        self.put('docs/a.md', 'fine\n')
        said = self.refused()
        self.assertIn('list absent', said)
        self.assertIn('lib/project-policy.sh init', said)


class Around(Clone):
    def emitted(self, *root):
        return self.sh('bash', 'lib/gitflow.sh', 'emit-hook', 'pre-commit',
                       *root).stdout

    def test_the_committed_hook_is_the_emitted_one(self):
        with open(self.repo + '/.githooks/pre-commit') as h:
            self.assertEqual(h.read(), self.emitted('.'))

    def install_plain(self, repo):
        """The plain hook set in the repository's own .git/hooks, which git
        reads when no setting says otherwise."""
        hooks = repo + '/.git/hooks'
        shutil.copytree(self.repo + '/.githooks', hooks, dirs_exist_ok=True)
        with open(hooks + '/pre-commit', 'w') as h:
            h.write(self.emitted())
        os.chmod(hooks + '/pre-commit', 0o700)
        return hooks

    def test_another_repository_behaves_as_before(self):
        other = self.root + '/other'
        self.git('init', '-q', '-b', 'main', other, cwd=self.root)
        with open(self.install_plain(other) + '/pre-commit') as h:
            installed = h.read()
        self.assertEqual(installed, self.emitted())
        # the text is the same everywhere; without .commit-check.json the
        # check does nothing, as the silent commits below show
        self.assertIn('commit-check', installed)
        self.put('a.sh', 'echo root\n', cwd=other)
        self.git('commit', '-qm', 'root', cwd=other)
        self.git('checkout', '-q', '-b', 'develop', cwd=other)
        self.put('a.sh', 'echo code\n', cwd=other)
        r = self.git('commit', '-qm', 'x', cwd=other, ok=False)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("direct commit on 'develop'", r.said)
        self.git('checkout', '-q', '-b', 'work', cwd=other)
        self.assertEqual(self.git('commit', '-qm', 'x', cwd=other).said, '')
        self.put('a.md', f'{MAIL}\nfor Zebulon SA\n', cwd=other)
        self.assertEqual(self.git('commit', '-qm', 'y', cwd=other).said, '')

    def timed(self, repo, n):
        self.put('lib/dummy.sh', f'echo {n}\n', cwd=repo)
        begin = time.monotonic()
        self.git('commit', '-qm', f'c{n}', cwd=repo)
        return (time.monotonic() - begin) * 1000

    def peak_of_one_check(self):
        """Largest process of one check, in MB (ru_maxrss: kB on Linux)."""
        self.put('lib/dummy.sh', 'echo peak\n')
        probe = ('import resource, subprocess, sys; '
                 'subprocess.run(sys.argv[1:], check=True); print('
                 'resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss)')
        out = self.sh('python3', '-I', '-c', probe, 'bash',
                      'lib/commit-check.sh', 'staged').stdout
        unit = 1024 * 1024 if os.uname().sysname == 'Darwin' else 1024
        return int(out.split()[-1]) / unit

    def test_one_check_of_an_ordinary_commit(self):
        print(f'\none check, largest process: {self.peak_of_one_check():.0f}'
              ' MB')

    def test_the_timing_runs_on_demand_only(self):
        case = Around('test_the_cost_of_forty_commits')
        with mock.patch.dict(os.environ):
            os.environ.pop('COMMIT_CHECK_TIMING', None)
            result = case.run()
        self.assertEqual([why for _, why in result.skipped],
                         ['COMMIT_CHECK_TIMING'])

    def test_the_snapshot_reads_no_stash(self):
        asked, real = [], self.git
        with mock.patch.object(self, 'git', lambda *a, **k: (
                asked.extend(a), real(*a, **k))[1]):
            self.snapshot()
        self.assertIn('status', asked)
        self.assertNotIn('stash', asked)

    def test_the_cost_of_forty_commits(self):
        if os.environ.get('COMMIT_CHECK_TIMING') != '1':
            self.skipTest('COMMIT_CHECK_TIMING')
        plain = self.root + '/plain'
        self.copy(plain)
        self.install_plain(plain)
        times = {self.repo: [], plain: []}
        for n in range(40):
            for repo, spent in times.items():
                spent.append(self.timed(repo, n))
        print()
        for name, spent in zip(('with the check', 'plain hook'),
                               times.values()):
            spent.sort()
            p95 = spent[math.ceil(.95 * len(spent)) - 1]
            print(f'40 commits, {name}: median {statistics.median(spent):.0f}'
                  f' ms, p95 {p95:.0f} ms, worst {spent[-1]:.0f} ms')


if __name__ == '__main__':
    unittest.main()
