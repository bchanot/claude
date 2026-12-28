"""lib/commit_check.py and its place in the pre-commit hook, in throwaway
repositories. Private shapes are built at run time: this file must pass the
check it tests. The hook is always called as emitted, never through a commit
of this repository (its active hook is the one of the main checkout)."""
import gzip
import json
import os
import random
import shutil
import sqlite3
import subprocess
import tempfile
import time
import unittest

LIB = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UUID = '-'.join(['0a1b2c3d', '1111', '4222', '8333', '444455556666'])
AGENT = 'a' + '0123456789abcdef'
STAMP = '-'.join(['2026', '12', '03']) + 'T10:4' + '1:07'
MAIL = '@'.join(['jeanne.martin', 'orange.fr'])


class Case(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.home = os.path.realpath(self.tmp.name) + '/temoinhome'
        self.repo = self.home + '/repo'
        os.makedirs(self.home + '/.claude')
        os.symlink(LIB, self.home + '/.claude/lib')
        self.env = {'PATH': os.environ['PATH'], 'HOME': self.home,
                    'GIT_CONFIG_GLOBAL': '/dev/null',
                    'GIT_CONFIG_SYSTEM': '/dev/null'}
        self.sh('git', 'init', '-q', '-b', 'work', self.repo, cwd=self.home)
        self.sh('git', 'config', 'user.email', 't@t')
        self.sh('git', 'config', 'user.name', 't')
        self.policy({'path': '/srv/zebulon-site', 'class': 'client',
                     'names': ['Zebulon SA']})
        self.config()
        self.sh('git', 'commit', '-qm', 'root')

    def tearDown(self):
        self.tmp.cleanup()

    def sh(self, *args, cwd=None, ok=True):
        r = subprocess.run(args, cwd=cwd or self.repo, env=self.env,
                           capture_output=True, text=True)
        if ok:
            self.assertEqual(r.returncode, 0, r.stderr)
        return r

    def policy(self, *projects, mode=0o600):
        p = self.home + '/.claude/project-policy.json'
        with open(p, 'w') as h:
            json.dump({'version': 1, 'projects': list(projects)}, h)
        os.chmod(p, mode)

    def config(self, *allow):
        self.put('.commit-check.json',
                 json.dumps({'version': 1, 'allow': list(allow)}))

    def put(self, path, text):
        full = os.path.join(self.repo, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, 'w') as h:
            h.write(text)
        self.sh('git', 'add', '-f', '--', path)

    def check(self, path, line, code):
        """The line stands third: the report must name it."""
        self.sh('git', 'reset', '-q')
        self.put(path, f'one\ntwo\n{line}\nfour\n')
        r = self.sh('bash', f'{LIB}/commit-check.sh', 'staged', ok=False)
        self.assertEqual(r.returncode, code, (line[:80], r.stderr))
        return r.stderr


class Rules(Case):
    def test_blocked_everywhere(self):
        rec = '{"parent' + 'Uuid": null, "is' + 'Sidechain": false}'
        lines = {
            'transcript-record': rec,
            'session-id': f'"session' + f'Id": "{UUID}"',
            'transcript-path': '~/.claude/projects/' + '-srv-x/a',
            'agent-id': f'worktree agent-{AGENT}',
            'pasted-conversation': '<system-' + 'reminder id="x">',
            'email': f'contact {MAIL}',
            'phone': 'tel 06 12 ' + '34 56 78',
            'iban': 'FR76 3000 6000 ' + '0112 3456 7890 189',
            'private-name': 'the ZEBULON-SITE rework',
            'url-credentials': 'https://bob:' + 'pw' + '@host.fr/x'}
        for path in ('docs/a.md', '.claude/memory/a.md'):
            for rule, line in lines.items():
                said = self.check(path, line, 1)
                self.assertIn(f'{path}:3 ({rule})', said)
                self.assertNotIn(line, said)
        self.assertIn('private-name', self.check('a', 'for Zebulon SA.', 1))

    def test_every_form_of_a_session_id(self):
        for line in (f'session id {UUID}', f'session {UUID}',
                     f'CLAUDE_SESSION' + f'_ID={UUID}',
                     '{"session' + f'_id":"{UUID}"' + '}',
                     f'see {UUID}.jso' + 'nl', f'--resume {UUID}'):
            self.assertIn('(session-id)', self.check('a.md', line, 1), line)

    def test_a_transcript_printed_one_key_per_line(self):
        said = self.check('docs/a.md', '  "parent' + 'Uuid": null,\n'
                          '  "text": "x",\n  "is' + 'Sidechain": false', 1)
        self.assertIn('docs/a.md:5 (transcript-record)', said)

    def test_real_addresses_and_units(self):
        for line in ('JEANNE@ORANGE' + '.FR', 'anna@free' + '.fr',
                     'x@test' + 'client.fr'):
            self.assertIn('(email)', self.check('a.md', line, 1), line)
        for line in ('getty@tty1.service', 'a@db.test', 'x@example.org'):
            self.assertEqual(self.check('a.md', line, 0), '', line)

    def test_only_the_whole_host_is_excused(self):
        at = '@'
        url = 'https://bob:' + 'pw' + at
        for host in ('localhost.other.tld', 'example.other.tld',
                     'example.com.other.tld', '127.corp.fr',
                     '127.0.0.1.other.tld', 'db.test.corp.fr',
                     'x.localhost.corp.fr', 'db.local'):
            self.assertIn('(url-credentials)',
                          self.check('a.md', url + host + '/x', 1), host)
        for host in ('localhost', 'LOCALHOST:5432', '127.0.0.1:80',
                     'example.com/x', 'example.net.', 'db.example',
                     'a.test', 'x.invalid', 'app.localhost'):
            self.assertEqual(self.check('a.md', url + host, 0), '', host)
        for host in ('test.fr', 'example.fr', 'local.fr', 'mail.local.fr',
                     'x.invalid.io', 'p.q.r.s.test.com'):
            self.assertIn('(email)',
                          self.check('a.md', 'anna' + at + host, 1), host)
        for host in ('x.example', 'db.test', 'host.local', 'x.localhost',
                     'x.invalid', 'example.net'):
            self.assertEqual(self.check('a.md', 'anna' + at + host, 0), '',
                             host)

    def test_ordinary_marks_warn_under_claude_only(self):
        for line, rule in ((f'see {self.home}/x', 'home-path'),
                           (f'at {STAMP}', 'clock-time')):
            home = line.replace(self.home, '/home/temoinhome')
            self.assertIn(f'warning only, {rule} x1',
                          self.check('.claude/tasks/a.md', home, 0))
            self.check('lib/tests/a.test.sh', home, 0)
            self.assertIn(f'docs/a.md:3 ({rule})',
                          self.check('docs/a.md', home, 1))

    def test_usual_lines_pass_in_silence(self):
        for line in ('~/.claude/projects/<project>/x.jsonl',
                     'run ' + UUID, 'zebulon-sites', 'at 10:41',
                     'version 2026-12-03', 'git@host.fr:a/b.git',
                     'me@example.com', 'noreply@host.fr', '/home/user/x',
                     'react@18.2.0', '"session' + 'Id": "s1"',
                     'https://u:' + 'p' + '@host.invalid/r',
                     'commit 0612345678901234567890'):
            self.assertEqual(self.check('docs/a.md', line, 0), '', line)

    def test_range_counts_without_naming(self):
        self.put('docs/a.md', MAIL + '\n')
        self.sh('git', 'commit', '-qm', 'leak')
        r = self.sh('bash', f'{LIB}/commit-check.sh', 'range', 'HEAD~1..HEAD')
        self.assertIn('1 block email docs', r.stdout)
        self.assertIn('1 commits stopped', r.stdout)
        self.assertNotIn(MAIL, r.stdout)

    def test_data_files_are_blocked(self):
        for p in ('m.sqlite', 'x/s.jsonl', 'req.csv.gz'):
            self.assertIn(f'REFUSED {p} (data-file)', self.check(p, 'x', 1))

    def binary(self, path, data):
        self.sh('git', 'reset', '-q')
        with open(f'{self.repo}/{path}', 'wb') as h:
            h.write(data)
        self.sh('git', 'add', '-f', '--', path)
        return self.sh('bash', f'{LIB}/commit-check.sh', 'staged', ok=False)

    def test_real_binary_files(self):
        c = sqlite3.connect(self.home + '/real')
        c.execute('create table t (a)')
        c.commit()
        c.close()
        with open(self.home + '/real', 'rb') as h:
            r = self.binary('m.sqlite', h.read())
        self.assertEqual(r.returncode, 1)
        self.assertIn('m.sqlite (data-file)', r.stderr)
        r = self.binary('req.csv.gz', gzip.compress(b'x'))
        self.assertIn('req.csv.gz (data-file)', r.stderr)
        r = self.binary('odd.bin', b'\0\1')
        self.assertEqual(r.returncode, 0)
        self.assertIn('binary-text-lines-only x1', r.stderr)
        self.assertEqual(self.binary('a.png', b'\0\1').stderr, '')

    def test_lines_git_would_hide_are_read(self):
        leak = f'session id {UUID}'
        for attribute in ('-diff', 'binary'):
            self.sh('git', 'reset', '-q')
            self.put('.gitattributes', f'*.md {attribute}\n')
            self.sh('git', 'commit', '-qm', attribute)
            said = self.check('docs/a.md', leak, 1)
            self.assertIn('docs/a.md:3 (session-id)', said)
            self.assertNotIn('binary-text-lines-only', said)
            self.assertEqual(self.check('docs/a.md', 'fine', 0), '')
            self.assertEqual(self.binary('a.png', b'\0\1').stderr, '')
        r = self.binary('nul.txt', b'\0\n' + leak.encode() + b'\n')
        self.assertIn('nul.txt:2 (session-id)', r.stderr)
        self.assertIn('binary-text-lines-only x1', r.stderr)

    def test_noise_of_a_compressed_file_is_no_text(self):
        noise = random.Random(3).randbytes(4_000_000)
        r = self.binary('blob.zip', noise)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn('binary-text-lines-only x1', r.stderr)
        r = self.binary('blob.zip', noise + f'\n{MAIL}\r\n'.encode())
        self.assertIn('(email)', r.stderr)

    def test_a_coloured_line_hides_nothing(self):
        line = f'\x1b[31msession id {UUID}\x1b[0m'
        r = self.binary('nul.log', b'\0\n' + line.encode() + b'\xff\n')
        self.assertIn('nul.log:2 (session-id)', r.stderr)
        key = self.sh('bash', f'{LIB}/commit-check.sh', 'key',
                      'nul.log:2').stdout.strip()
        self.sh('git', 'reset', '-q')
        self.config({'rule': 'session-id', 'path': 'nul.log', 'key': key,
                     'why': 'dummy'})
        self.sh('git', 'commit', '-qm', 'allow')
        self.sh('git', 'add', '-f', 'nul.log')
        r = self.sh('bash', f'{LIB}/commit-check.sh', 'staged', ok=False)
        self.assertEqual(r.returncode, 0, r.stderr)

    def exempted(self, path, n, data):
        """Refused at line n, then let through by the key of that line."""
        self.assertIn(f'{path}:{n} (session-id)',
                      self.binary(path, data).stderr)
        key = self.sh('bash', f'{LIB}/commit-check.sh', 'key',
                      f'{path}:{n}').stdout.strip()
        self.sh('git', 'reset', '-q')
        self.config({'rule': 'session-id', 'path': path, 'key': key,
                     'why': 'dummy'})
        self.sh('git', 'commit', '-qm', 'allow')
        self.sh('git', 'add', '-f', '--', path)
        r = self.sh('bash', f'{LIB}/commit-check.sh', 'staged', ok=False)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_the_key_follows_git_on_what_is_binary(self):
        line = f'\x1b[31msession id {UUID}\x1b[0m\n'.encode()
        late = (b'x' * 79 + b'\n') * 101 + b'\0\n'
        self.exempted('late.log', 103, late + line)
        self.put('.gitattributes', '*.off -diff\n*.on diff\n')
        self.sh('git', 'commit', '-qm', 'attributes')
        self.exempted('late.off', 103, late + line)
        self.exempted('early.on', 2, b'\0\n' + line)

    def test_range_reads_hidden_lines_too(self):
        self.put('.gitattributes', '*.md -diff\n')
        self.put('docs/a.md', f'session id {UUID}\n')
        self.sh('git', 'commit', '-qm', 'hidden')
        r = self.sh('bash', f'{LIB}/commit-check.sh', 'range', 'HEAD~1..HEAD')
        self.assertIn('1 block session-id docs', r.stdout)

    def test_a_private_name_in_a_path(self):
        said = self.check('docs/zebulon-site.md', 'x', 1)
        self.assertIn('by its name (private-name)', said)
        self.assertNotIn('zebulon', said)

    def test_the_name_of_an_added_file(self):
        for path, rule in ((f'docs/{MAIL}.md', 'email'),
                           (f'session-{UUID}.md', 'session-id'),
                           (f'log/agent-{AGENT}.txt', 'agent-id')):
            said = self.check(path, 'x', 1)
            self.assertIn(f'a file, by its name ({rule})', said)
            self.assertNotIn(os.path.basename(path), said)
            said = self.check(path, f'tel 06 12 ' + '34 56 78', 1)
            self.assertIn('a file with a private name:3 (phone)', said)
        self.assertEqual(self.check('img/logo' + '@2x.png', 'x', 0), '')

    def test_scaled_image_names_are_no_address(self):
        for name in ('bg' + '@1.5x.png', 'i' + '@3x.pdf', 'i' + '@2x.avif',
                     'bg' + '@2x.min.png'):
            self.assertEqual(self.check(f'img/{name}', f'see {name}', 0), '',
                             name)
        self.assertIn('(email)', self.check(f'img/{MAIL}.png', 'x', 1))

    def test_an_underscore_separates(self):
        for line, rule in ((f'{MAIL}_notes', 'email'),
                           (f'agent-{AGENT}_x', 'agent-id'),
                           (f'run_{AGENT}', 'agent-id'),
                           (f'session_{UUID}', 'session-id')):
            self.assertIn(f'a.md:3 ({rule})', self.check('a.md', line, 1))
            said = self.check(f'docs/{line}.md', 'x', 1)
            self.assertIn(f'a file, by its name ({rule})', said)

    def test_a_submodule_is_not_ignored(self):
        self.sh('git', 'config', 'diff.ignoreSubmodules', 'all')
        tip = self.sh('git', 'rev-parse', 'HEAD').stdout.strip()
        self.sh('git', 'update-index', '--add', '--cacheinfo',
                f'160000,{tip},zebulon-site/mod')
        r = self.sh('bash', f'{LIB}/commit-check.sh', 'staged', ok=False)
        self.assertEqual(r.returncode, 1, r.stderr)
        self.assertIn('(private-name)', r.stderr)

    def test_an_old_file_name_is_not_judged_again(self):
        self.put(f'docs/{MAIL}.md', 'x\n')
        self.sh('git', 'commit', '-qm', 'old')
        self.put(f'docs/{MAIL}.md', 'y\n')
        r = self.sh('bash', f'{LIB}/commit-check.sh', 'staged', ok=False)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_an_empty_list_says_so(self):
        self.policy()
        self.assertIn('no client name is checked', self.check('a', 'x', 0))

    def test_a_client_without_a_protected_name_is_told(self):
        folder = self.home + '/bigcorp'
        for sub in ('web', 'api'):
            os.makedirs(f'{folder}/{sub}')
        self.policy({'path': folder, 'class': 'client'})
        said = self.check('a', 'x', 0)
        self.assertIn('WARNING client without a protected name: entry 1', said)
        self.assertNotIn('bigcorp', said)
        self.policy({'path': folder, 'class': 'client', 'names': ['Bigcorp']})
        self.assertEqual(self.check('a', 'x', 0), '')

    def test_iban_forms(self):
        for said in ('FR' + '7630006000011234567890189',
                     'DE' + '89370400440532013000',
                     'BE' + '68539007547034', 'NL' + '91ABNA0417164300',
                     'BE' + '68 5390 0754 7034 OK',
                     'AB12 CDEF GHIJ ' + 'FR' + '76 3000 6000 '
                     + '0112 3456 7890 189'):
            self.assertIn('(iban)', self.check('a.md', said, 1), said)
        for said in ('FR' + '7730006000011234567890189',
                     'BE' + '68539007547035', 'AB12 CDEF GHIJ KLMN'):
            self.assertEqual(self.check('a.md', said, 0), '', said)

    def test_a_path_with_a_private_name_is_masked(self):
        for path in ('docs/zebulon-site/a.md', 'zebulon-site/b.md'):
            said = self.check(path, MAIL, 1)
            self.assertIn('a file with a private name:3 (email)', said)
            self.assertNotIn('zebulon', said)
        self.sh('git', 'commit', '-qm', 'leak')
        r = self.sh('bash', f'{LIB}/commit-check.sh', 'range', 'HEAD~1..HEAD')
        self.assertIn('1 block email (private)', r.stdout)
        self.assertNotIn('zebulon', r.stdout)

    def test_long_lines_stay_fast(self):
        for unit in ('a-', 'a.', '://a:', '06 x', 'FR76 3000 x', '2026-12-'):
            begin = time.monotonic()
            self.check('docs/a.md', unit * (65536 // len(unit)), 0)
            self.assertLess(time.monotonic() - begin, 3, unit)

    def test_only_added_lines_count(self):
        self.sh('git', 'reset', '-q')
        self.put('a.md', f'{MAIL}\nb\n')
        self.sh('git', 'commit', '-qm', 'old')
        self.assertEqual(self.check('b.md', 'fine', 0), '')
        self.sh('git', 'reset', '-q')
        self.sh('git', 'rm', '-q', 'a.md')
        r = self.sh('bash', f'{LIB}/commit-check.sh', 'staged')
        self.assertEqual(r.stderr, '')

    def test_odd_paths_and_git_settings(self):
        self.sh('git', 'config', 'diff.noprefix', 'true')
        self.sh('git', 'config', 'diff.external', 'false')
        self.sh('git', 'config', 'color.diff', 'always')
        said = self.check('docs/é a.md', MAIL, 1)
        self.assertIn('docs/é a.md:3 (email)', said)
        self.sh('git', 'config', 'diff.interHunkContext', '9')
        self.sh('git', 'reset', '-q')
        self.put('b.md', 'a\nb\nc\nd\ne\n')
        self.sh('git', 'commit', '-qm', 'base')
        self.put('b.md', f'A\nb\nc\nd\n{MAIL}\n')
        r = self.sh('bash', f'{LIB}/commit-check.sh', 'staged', ok=False)
        self.assertIn('b.md:5 (email)', r.stderr)


class Allowing(Case):
    def entry(self, **kw):
        p = self.repo + '/docs/a.md'
        key = self.sh('bash', f'{LIB}/commit-check.sh', 'key',
                      f'{p}:3').stdout.strip()
        return {'rule': 'email', 'path': 'docs/a.md', 'key': key,
                'why': 'public address', **kw}

    def staged(self):
        return self.sh('bash', f'{LIB}/commit-check.sh', 'staged', ok=False)

class Exemption(Allowing):
    def test_one_line_one_file_one_rule(self):
        self.check('docs/a.md', MAIL, 1)
        self.config(self.entry())
        r = self.staged()  # with the line it would exempt: too early
        self.assertEqual(r.returncode, 2)
        self.assertIn('committed alone', r.stderr)
        self.sh('git', 'reset', '-q', 'docs')
        r = self.staged()
        self.assertEqual(r.returncode, 0)
        self.assertIn('NEW EXEMPTION email in docs/a.md', r.stderr)
        self.sh('git', 'commit', '-qm', 'allow')
        self.check('docs/a.md', MAIL, 0)
        self.check('docs/b.md', MAIL, 1)
        self.check('docs/a.md', MAIL + ' and more', 1)

    def test_a_data_file_can_be_exempted_whole(self):
        self.config({'rule': 'data-file', 'path': 'fix.jsonl', 'key': 'file',
                     'why': 'dummy fixture'})
        self.sh('git', 'commit', '-qm', 'allow')
        self.check('fix.jsonl', 'x', 0)
        self.assertIn('email', self.check('fix.jsonl', MAIL, 1))

    def test_an_exemption_needs_a_reason(self):
        self.check('docs/a.md', MAIL, 1)
        for bad in ({'why': ' '}, {'why': None}):
            self.config(self.entry(**bad))
            r = self.sh('bash', f'{LIB}/commit-check.sh', 'staged', ok=False)
            self.assertNotEqual(r.returncode, 0)


class WayBack(Allowing):
    """Switching the check off, or repairing its file, always works."""

    def broken(self):
        self.put('.commit-check.json', '{')
        self.sh('git', 'commit', '-qm', 'broken')

    def switch_off(self):
        self.sh('git', 'rm', '-q', '.commit-check.json')
        r = self.staged()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn('SWITCHED OFF', r.stderr)

    def test_off_with_a_list_that_cannot_be_read(self):
        self.policy(mode=0o644)
        self.switch_off()

    def test_off_with_a_broken_file(self):
        self.broken()
        self.switch_off()

    def test_off_is_still_a_commit_of_its_own(self):
        self.broken()
        self.put('a.md', 'x\n')
        self.sh('git', 'rm', '-q', '.commit-check.json')
        r = self.staged()
        self.assertEqual(r.returncode, 2)
        self.assertIn('committed alone', r.stderr)

    def test_a_broken_file_is_repaired(self):
        self.broken()
        self.put('a.md', 'x\n')
        self.assertEqual(self.staged().returncode, 2)  # still broken
        self.sh('git', 'reset', '-q', 'a.md')
        self.config()
        r = self.staged()
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_a_repair_grants_nothing_at_once(self):
        self.broken()
        self.put('docs/a.md', f'one\ntwo\n{MAIL}\n')
        self.config(self.entry())
        r = self.staged()
        self.assertEqual(r.returncode, 2)
        self.assertIn('committed alone', r.stderr)

    def test_an_announced_exemption_masks_a_private_name(self):
        self.config({'rule': 'email', 'path': 'zebulon-site.md', 'key': 'x',
                     'why': 'dummy'})
        said = self.staged().stderr
        self.assertIn('NEW EXEMPTION email in a file with a private name',
                      said)
        self.assertNotIn('zebulon', said)


class Hook(Case):
    def setUp(self):
        super().setUp()
        self.hook = self.sh('bash', f'{LIB}/gitflow.sh', 'emit-hook',
                            'pre-commit', '.').stdout
        self.path = self.home + '/hook'
        self.write_hook(self.hook)

    def write_hook(self, text):
        with open(self.path, 'w') as h:
            h.write(text)

    def run_hook(self, line):
        self.sh('git', 'reset', '-q')
        self.put('docs/a.md', line + '\n')
        return self.sh('sh', self.path, ok=False)

    def test_the_hook_calls_the_check(self):
        self.assertEqual(self.run_hook('fine').returncode, 0)
        r = self.run_hook(MAIL)
        self.assertEqual(r.returncode, 1)
        self.assertIn('docs/a.md:1 (email)', r.stderr)

    def test_the_first_commit_of_an_orphan_branch_is_checked(self):
        # the index is kept: a reset would empty it, the switch with it
        self.sh('git', 'checkout', '-q', '--orphan', 'fresh')
        self.put('docs/a.md', MAIL + '\n')
        r = self.sh('sh', self.path, ok=False)
        self.assertEqual(r.returncode, 1, r.stderr)
        self.assertIn('docs/a.md:1 (email)', r.stderr)
        self.put('docs/a.md', 'fine\n')
        r = self.sh('sh', self.path, ok=False)
        self.assertEqual(r.returncode, 0, r.stderr)

    def without_gitleaks(self):
        """A PATH that holds what the hook calls, gitleaks excepted."""
        d = self.home + '/bin'
        os.makedirs(d)
        for tool in ('git', 'sh', 'bash', 'python3', 'dirname', 'grep'):
            os.symlink(shutil.which(tool), f'{d}/{tool}')
        self.env['PATH'] = d

    def without_lib(self):
        os.unlink(self.home + '/.claude/lib')

    def assert_way_back(self, lose):
        lose()
        r = self.run_hook('fine')
        self.assertEqual(r.returncode, 1, r.stderr)
        self.sh('git', 'reset', '-q')
        self.sh('git', 'rm', '-q', '--cached', '.commit-check.json')
        r = self.sh('sh', self.path, ok=False)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn('SWITCHED OFF', r.stderr)

    def test_the_way_back_without_gitleaks(self):
        self.assert_way_back(self.without_gitleaks)

    def test_the_way_back_without_the_lib(self):
        self.assert_way_back(self.without_lib)

    def test_another_removal_passes_without_a_word(self):
        self.put('docs/old.md', 'x\n')
        self.sh('git', 'commit', '-qm', 'old')
        self.without_lib()
        self.sh('git', 'rm', '-q', 'docs/old.md')
        r = self.sh('sh', self.path, ok=False)
        self.assertEqual((r.returncode, r.stderr.count('SWITCHED')), (0, 0))

    def test_the_hook_does_not_ignore_a_submodule(self):
        self.sh('git', 'config', 'diff.ignoreSubmodules', 'all')
        tip = self.sh('git', 'rev-parse', 'HEAD').stdout.strip()
        self.sh('git', 'update-index', '--add', '--cacheinfo',
                f'160000,{tip},zebulon-site/mod')
        r = self.sh('sh', self.path, ok=False)
        self.assertEqual(r.returncode, 1, r.stderr)
        self.assertIn('(private-name)', r.stderr)

    def test_a_list_that_cannot_be_read_refuses(self):
        self.policy(mode=0o644)
        r = self.run_hook('fine')
        self.assertEqual(r.returncode, 1)
        self.assertIn('project-policy.sh init', r.stderr)

    def test_a_missing_check_refuses(self):
        os.unlink(self.home + '/.claude/lib')
        self.assertEqual(self.run_hook('fine').returncode, 1)

    def test_installing_and_refreshing_write_the_block(self):
        self.sh('bash', f'{LIB}/gitflow.sh', 'install-hook')
        with open(self.repo + '/.githooks/pre-commit') as h:
            self.assertEqual(h.read(), self.hook)
        r = self.sh('bash', f'{LIB}/gitflow.sh', 'reconcile-hooks')
        self.assertEqual(r.stdout, '')

    def test_init_keeps_the_check(self):
        self.sh('git', 'branch', 'main')
        self.sh('bash', f'{LIB}/gitflow.sh', 'init')
        with open(self.repo + '/.githooks/pre-commit') as h:
            self.assertEqual(h.read(), self.hook)
        other = self.home + '/other'
        self.sh('git', 'init', '-q', other, cwd=self.home)
        self.sh('git', 'config', 'user.email', 't@t', cwd=other)
        self.sh('git', 'config', 'user.name', 't', cwd=other)
        self.sh('bash', f'{LIB}/gitflow.sh', 'init', cwd=other)
        with open(other + '/.githooks/pre-commit') as h:
            self.assertNotIn('commit-check', h.read())

    def test_removing_the_switch_does_not_skip_the_check(self):
        self.sh('git', 'rm', '-q', '--cached', '.commit-check.json')
        os.unlink(self.repo + '/.commit-check.json')
        self.sh('git', 'config', 'gitflow.protect', 'false')
        r = self.sh('sh', self.path)
        self.assertIn('SWITCHED OFF', r.stderr)
        # the hook written now, the switch gone from the disk, still checks
        self.write_hook(self.sh('bash', f'{LIB}/gitflow.sh', 'emit-hook',
                                'pre-commit', '.').stdout)
        self.put('docs/a.md', MAIL + '\n')
        r = self.sh('sh', self.path, ok=False)
        self.assertEqual(r.returncode, 1)
        self.assertIn('committed alone', r.stderr)

    def test_other_repositories_keep_their_hook(self):
        other = self.home + '/other'
        self.sh('git', 'init', '-q', other, cwd=self.home)
        plain = self.sh('bash', f'{LIB}/gitflow.sh', 'emit-hook',
                        'pre-commit', '.', cwd=other).stdout
        self.assertNotIn('commit-check', plain)
        # the machine-wide hook, written from this repository: plain too
        self.assertEqual(plain, self.sh('bash', f'{LIB}/gitflow.sh',
                                        'emit-hook', 'pre-commit').stdout)
        self.assertIn('commit-check', self.hook)
        self.assertEqual(self.hook.replace(BLOCK, ''), plain)


with open(f'{LIB}/gitflow.sh') as src:
    BLOCK = src.read().split("<<'CHECK'\n", 1)[-1].split('\nCHECK\n', 1)[0]

if __name__ == '__main__':
    unittest.main()
