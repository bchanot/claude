"""lib/commit_check.py and its place in the pre-commit hook, in throwaway
repositories. Private shapes are built at run time: this file must pass the
check it tests. The hook is always called as emitted, never through a commit
of this repository (its active hook is the one of the main checkout)."""
import gzip
import hashlib
import json
import os
import random
import re
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import time
import unittest

import private_names_table

LIB = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, LIB)
import commit_shapes
UUID = '-'.join(['0a1b2c3d', '1111', '4222', '8333', '444455556666'])
AGENT = 'a' + '0123456789abcdef'
STAMP = '-'.join(['2026', '12', '03']) + 'T10:4' + '1:07'
MAIL = '@'.join(['jeanne.martin', 'orange.fr'])
PAIRS = ' '.join(['12', '34', '56', '78'])
UK = '+44 20 ' + '7946 0958'
# an Anthropic key in shape only, never one
PREFIX = 'sk-' + 'ant-'
KEY = PREFIX + 'api03-' + 'Ab1_cD2-eF3gH4iJ5kL6mN7oP8'
# (path, line, expected code) -> code seen, for the line the suite prints
CASES = {}


def tearDownModule():
    due = [seen for (_, _, code), seen in CASES.items() if code == 1]
    fine = [seen for (_, _, code), seen in CASES.items() if code == 0]
    print(f'\ncommit check cases: {len(due)} refusals expected, '
          f'{due.count(1)} refused; {len(fine)} ordinary contents, '
          f'{fine.count(0)} passed', flush=True)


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
        CASES[path, line, code] = r.returncode
        self.assertEqual(r.returncode, code, (line[:80], r.stderr))
        return r.stderr

    def binary(self, path, data):
        self.sh('git', 'reset', '-q')
        with open(f'{self.repo}/{path}', 'wb') as h:
            h.write(data)
        self.sh('git', 'add', '-f', '--', path)
        return self.sh('bash', f'{LIB}/commit-check.sh', 'staged', ok=False)

    def refused(self, rule, *lines, path='docs/a.md'):
        for line in lines:
            said = self.check(path, line, 1)
            self.assertIn(f'{path}:3 ({rule})', said, ascii(line))

    def free(self, *lines, path='docs/a.md'):
        for line in lines:
            self.assertEqual(self.check(path, line, 0), '', ascii(line))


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

    def test_a_phone_or_an_iban_in_a_file_name(self):
        for path, rule in (('tel_06_12_34_' + '56_78.txt', 'phone'),
                           ('docs/+336' + '12345678.md', 'phone'),
                           ('rib_FR' + '7630006000011234567890189_v2.pdf',
                            'iban')):
            said = self.check(path, 'x', 1)
            self.assertIn(f'a file, by its name ({rule}), rename it', said)
            self.assertNotIn(os.path.basename(path), said)

    def test_no_entry_excuses_a_name(self):
        path = 'tel_06_12_34_' + '56_78.txt'
        self.config({'rule': 'phone', 'path': path, 'key': 'file',
                     'why': 'dummy'})
        self.sh('git', 'commit', '-qm', 'allow')
        self.assertIn('(phone), rename it', self.check(path, 'x', 1))

    def test_a_clean_commit_says_nothing(self):
        self.put('a.md', 'fine\n')
        r = self.sh('bash', f'{LIB}/commit-check.sh', 'staged')
        self.assertEqual((r.stdout, r.stderr), ('', ''))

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
        folder = self.home + '/bigcorp/clients'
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

    def test_phone_forms(self):
        pairs = ' '.join(['12', '34', '56', '78'])
        for said in ('06-' + pairs.replace(' ', '-'),
                     '06\xa0' + pairs.replace(' ', '\xa0'),
                     '06\u202f' + pairs.replace(' ', '\u202f'),
                     '07' + '12345678', '0033 6 ' + pairs, '0033' + '612345678',
                     '+33 (0)6 ' + pairs, '+33-6-' + pairs.replace(' ', '-'),
                     '+44 20 ' + '7946 0958', '+1-555-' + '010-4477',
                     '+1 (555) ' + '010-4477', '+31 6 ' + '12345678',
                     '+32 2 ' + '123 45 67', 'tel:+' + '49 30 1234567.'):
            self.assertIn('(phone)', self.check('a.md', said, 1), ascii(said))

    def test_a_number_hides_none_beside_it(self):
        uk = '+44 20 ' + '7946 0958'
        for after in (' 06 12 ' + '34 56 78', ' 2026-12-28', ' 28-12-2026',
                      ' 10:30', ' +1 555 ' + '010 4477',
                      ' / 06.12.' + '34.56.78'):
            said = self.check('a.md', uk + after, 1)
            self.assertIn('a.md:3 (phone)', said, after)
        run = '+1 222 ' + ' '.join(['333', '444', '555', '666', '777'])
        for line in ('2026 then +1 555 ' + '010 4477',
                     run + ' and 06 12 ' + '34 56 78'):
            self.assertIn('(phone)', self.check('a.md', line, 1), line[:12])

    def test_a_foreign_number_is_counted_group_by_group(self):
        uk = '+44 20 ' + '7946 0958'
        for said in ('+55 11 ' + '2045-6789', uk + ' 1234567',
                     uk + ' 12345678 9012', '+1 222 ' + '333 444 555 666 777',
                     '+44 (0)20 ' + '7946 0958'):
            self.assertIn('(phone)', self.check('a.md', said, 1), said[:6])
        for said in ('+33 1 2', '+44 20 7946', '+1 234567890123456',
                     '+55 11 2045abc'):
            self.assertEqual(self.check('a.md', said, 0), '', said)

    def test_what_is_no_phone(self):
        for said in ('on 2026-12-03', 'from 01-02-2026', 'v1.06.12.34.56',
                     'version 06.12.34', '0.0612345678', 'id a0612345678',
                     'deadbeef0612345678', 'CMD_0612345678',
                     'order 0112345678', 'order 20260612345678',
                     '978-0-306-40615-7', 'took +100 ms', '+3 -4 +5',
                     'build +12 5 100', '06 12-34.56 78'):
            self.assertEqual(self.check('a.md', said, 0), '', said)

    def test_long_lines_stay_fast(self):
        for unit in ('a-', 'a.', '://a:', '06 x', 'FR76 3000 x', '2026-12-',
                     '+1 22 ', '00 33 ', UUID[:-1] + ' '):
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


class BlindTrial(Case):
    """Shapes that reach a file by accident."""

    def test_a_prefix_in_brackets(self):
        self.refused('phone', '(+33) 6 ' + PAIRS, '(0033) 6 ' + PAIRS,
                     '(+33)6' + '12345678', '(+44) 20 ' + '7946 0958')
        self.free('(+3) 4 5', '(+33) 1 2')

    def test_a_phone_after_a_word_and_a_dot(self):
        self.refused('phone', 'T\u00e9l.06 ' + PAIRS, 'Tel.06' + '12345678',
                     'tel.+33 6 ' + PAIRS, 'tel.' + UK,
                     'T\u00e9l.(+33) 6 ' + PAIRS)
        self.free('0.0612345678', '1.06 ' + PAIRS, 'v2.+33612345678',
                  '...0612345678')

    def test_slashes_and_dashes_between_groups(self):
        pairs = PAIRS.split()
        self.refused('phone', '/'.join(['06', *pairs]),
                     '\u2013'.join(['06', *pairs]),
                     '+33/6/' + '/'.join(pairs),
                     '+44 20/7946/' + '0958')
        self.free('01/02/2026', 'from 06/12/2026 to 08/12/2026',
                  '+5 then 12/12/2026', '+12 31/12/2026',
                  'pages 06\u201308',
                  '06/12-34/56/78')

    def test_odd_spaces_are_spaces(self):
        for gap in ('\xa0', '\u2007', '\u2009', '\u202f'):
            self.refused('iban', gap.join(['FR76', '3000', '6000', '0112',
                                           '3456', '7890', '189']))
        self.refused('email', 'mail\xa0' + MAIL)

    def test_iban_dashes_small_letters_and_the_word(self):
        parts = ['FR76', '3000', '6000', '0112', '3456', '7890', '189']
        iban = ''.join(parts)
        self.refused('iban', '-'.join(parts), iban.lower(),
                     ' '.join(parts).lower(), 'IBAN' + iban,
                     'iban' + iban.lower())
        self.free('-'.join(parts[:-1] + ['188']), iban.lower()[:-1] + '8',
                  'IBAN' + iban[:-1] + '8', UUID, 'ab12cdef-' + UUID[9:])
        said = self.check('rib-' + '-'.join(parts) + '.txt', 'x', 1)
        self.assertIn('by its name (iban)', said)

    def test_a_date_with_its_clock(self):
        dates = ('28/12/' + '2026', '3/1/' + '2026',
                 '28 d\u00e9cembre ' + '2026', '1er janvier ' + '2026',
                 '28 December ' + '2026', '5 ao\u00fbt ' + '2026')
        for date in dates:
            for between in (' ', ', ', ' \u00e0 ', ' at '):
                self.refused('clock-time', date + between + '14:32')
            self.refused('clock-time', date + ' \u00e0 ' + '14h32')
        said = dates[0] + ' 14:32'
        self.assertIn('warning only, clock-time x1',
                      self.check('lib/tests/a.test.sh', said, 0))
        self.free(*dates, 'at 14h32', '28/12 14:32', '28 others 2026 14:32',
                  '28/12/2026 10-30', '28/12/2026 then 14:32',
                  'v1/2/2026 14:3')

    def test_a_mail_with_an_encoded_at_or_an_accent(self):
        self.refused('email', MAIL.replace('@', '%40'),
                     MAIL.replace('@', '\\u0040'),
                     '@'.join(['jeanne', 'soci\u00e9t\u00e9-g\u00e9n.fr']),
                     '@'.join(['jeanne', 'exemple.r\u00e9seau']))
        self.free('registry/%40types/node', 'bg%402x.png',
                  'a\\u0040example.com')

    def test_the_word_after_the_id(self):
        self.refused('session-id', f'{UUID} session', f'{UUID} (transcript)',
                     f'`{UUID}`, la session', f'{UUID}: resume')
        nil = '-'.join(['0' * 8] + ['0' * 4] * 3 + ['0' * 12])
        ones = nil.replace('0', 'f')
        self.free(f'session {nil}', f'{nil} session', f'session_id: {ones}',
                  f'{nil}.jsonl', f'{UUID} was seen by the other session',
                  f'{UUID}\nsession')

    def test_one_key_of_a_record_is_enough(self):
        for key in ('leaf' + 'Uuid', 'toolUse' + 'Result'):
            self.refused('transcript-record', '{"' + key + '": "x"}',
                         '{\\"' + key + '\\": 1}')
        self.free('{"parent' + 'Uuid": null}', 'the leaf' + 'Uuid field')

    def test_tags(self):
        rem = 'system-' + 'reminder'
        self.refused('pasted-conversation', f'&lt;{rem} id="x"&gt;',
                     f'<{rem} kind="a" from="x">',
                     '<teammate-' + 'message teammate_id="a">',
                     '<chan' + 'nel source="s" chat_id="1">',
                     f'&lt;{rem} id=&quot;x&quot;&gt;')
        self.free('<channel>', '<channel-list id="1">', f'<{rem}> id=1',
                  '<teammate-message>', '<channel valid="1">')

    def test_a_sqlite_file_under_any_name(self):
        data = b'SQLite format 3\0' + bytes(84)
        for path in ('cache.bin', 'logo.png', 'notes'):
            r = self.binary(path, data)
            self.assertEqual(r.returncode, 1, r.stderr)
            self.assertIn(f'REFUSED {path} (data-file)', r.stderr)
        self.assertEqual(self.binary('a.png', b'SQLite\0').stderr, '')

    def test_a_name_in_camel_case(self):
        self.policy({'path': '/srv/web', 'class': 'client',
                     'names': ['Quokka Shop']})
        self.refused('private-name', 'class QuokkaShopController:',
                     'getQuokkaShop()', 'XMLQuokkaShop', 'quokkaShop = 1',
                     'QUOKKAShopView')
        self.free('class QuokkaShopping:', 'MyQuokkaria shop')
        said = self.check('src/QuokkaShopView.py', 'x', 1)
        self.assertIn('by its name (private-name)', said)

    def test_a_masked_password_passes(self):
        at, url = '@', 'https://bob:'
        for word in ('*' * 6, 'x' * 8, '\u2022' * 4, '\u2026', '$PASS',
                     '${PASS}', '<password>', 'USER', 'PASSWORD', 'PASS',
                     'HOST'):
            self.free(url + word + at + 'db.corp.fr/x')
        self.free('postgres://USER:PASSWORD' + at + 'HOST/db')
        for word in ('pw', 'xx1', '**a', 'PASSWORD1', 'MYPASS'):
            self.refused('url-credentials', url + word + at + 'db.corp.fr')
        self.refused('email', url + 'PASS' + at + 'x.fr then ' + MAIL)

    def test_a_mail_as_a_login_is_still_seen(self):
        for at in ('%40', '\\u0040', '@'):
            for word in ('****', '$PASS', 'PASSWORD'):
                url = 'scheme://' + MAIL.replace('@', at) + ':' + word
                self.refused('email', url + '@' + 'db.corp.fr')
        self.free('scheme://bob:****' + '@' + 'db.corp.fr')

    def test_a_password_without_a_user_name(self):
        url = 'redis://:' + 's3cretpw' + '@' + 'db.corp.fr:6379/0'
        self.refused('url-credentials', url)
        self.free('redis://:****' + '@' + 'db.corp.fr',
                  'redis://:pw' + '@' + 'localhost:6379')

    def test_a_phone_after_a_letter_and_a_hyphen(self):
        compact = '06' + '12345678'
        self.refused('phone', 'tel-06 ' + PAIRS, 'sms-' + compact + '.png',
                     'ref-' + compact, 'tel-+33 6 ' + PAIRS)
        self.free('v1-06 ' + PAIRS, '2-' + compact, 'ab--' + compact)
        for path in ('fiche-07.' + PAIRS.replace(' ', '.') + '.md',
                     'sms-' + compact + '.png'):
            said = self.check(path, 'x', 1)
            self.assertIn('by its name (phone)', said)

    def test_the_clock_of_a_log(self):
        day, at = '14', '16:22:09'
        lines = (f'Mon Dec {day} {at} 2026', f'Fri Dec  4 {at} 2026',
                 f'Mon, {day} Dec 2026 {at} +0100',
                 f'{day}/Oct/2026:03:12:57 +0200',
                 'December 3, 2026 at 2:00 AM', 'March 3, 2026 14:32 UTC',
                 'Jan. 3rd, 2026, 14:32', f'{day}.01.2027 09:00',
                 '12 janvier 2027 \u00e0 10h', '12 janvier 2027 \u00e0 14 h 32',
                 f'{day}/01/2027 14 h 32', '12 janvier 2027 \u00e0 14h32min',
                 '2026-12-03, 14:32', f'Dec 27 {at} host sshd[1]: x')
        self.refused('clock-time', *lines)
        self.assertIn('warning only, clock-time x1',
                      self.check('lib/tests/a.test.sh', lines[0], 0))
        self.free('December 3, 2026', '12 janvier 2027 \u00e0 10 heures',
                  f'{day}/01/2027 14 h', '14.01.2027', 'March 2026 14:32',
                  'Dec 27 release', 'kmar 3 ' + at, '2026-12-03, 14 items',
                  '12 janvier 2027, 10hosts')

    def test_reserved_numbers_of_fiction_pass(self):
        for head in ('01 99 00', '02 61 91', '03 53 01', '04 65 71',
                     '05 36 49', '06 39 98'):
            national = head + ' 12 34'
            self.free(national, national.replace(' ', ''),
                      '+33 ' + national[1:], '0033' + national[1:],
                      '+33 (0)' + national[1:])
        self.free('+1 415 ' + '555-0123', '+1 (212) ' + '555 0199',
                  '+1-415-' + '555-0100', 'tel-06 39 98 ' + '12 34')
        self.refused('phone', '06 39 97 ' + '12 34', '+1 415 ' + '555-0223',
                     '+1 415 ' + '556-0123',
                     '06 39 98 12 34 or 06 ' + PAIRS,
                     '+1 415 555-0123 or +1 415 ' + '556-0123')
        self.assertEqual(self.check('tel-0639' + '981234.md', 'x', 0), '')

    def test_a_hash_is_no_iban(self):
        rng = random.Random(5)
        for size in (32, 40):
            said = ''
            while not said:
                word = 'de' + str(rng.randrange(10, 99)) + ''.join(
                    rng.choices('0123456789abcdef', k=size - 4))
                if int(''.join(str(int(c, 36))
                               for c in word[4:] + word[:4])) % 97 == 1:
                    said = word
            self.free(said, said.upper(), f'md5 {said} file')

    def test_a_run_of_backslashes_stays_fast(self):
        line = '\\' * 200_000 + 'u0041 u0040'
        begin = time.monotonic()
        self.free(line)
        self.assertLess(time.monotonic() - begin, 3)

    def test_the_branch_key_of_a_record(self):
        branch, parent = 'git' + 'Branch', 'parent' + 'Uuid'
        self.refused('transcript-record',
                     '{"' + parent + '": null, "' + branch + '": "x"}')
        self.free('{"' + branch + '": "x"}')

    def test_reserved_addresses_pass(self):
        at, url = '@', 'https://bob:' + 'pw' + '@'
        for host in ('api.example.com', 'a.b.example.org', 'x.example.net',
                     'localhost.localdomain'):
            self.free(url + host + '/x', 'anna' + at + host)
        self.free('anna' + at + 'societe.tld')
        for host in ('api.example.com.corp.fr', 'notexample.com',
                     'localhost.localdomain.fr'):
            self.refused('email', 'anna' + at + host)
            self.refused('url-credentials', url + host)
        self.refused('email', 'anna' + at + 'corp.tlds')


class Gaps(Case):
    """What the final gates found passing, or stopped for nothing."""

    def test_a_session_with_literal_pathspecs_hides_no_line(self):
        self.put('.gitattributes', '*.md -diff\n')
        self.sh('git', 'commit', '-qm', 'attributes')
        self.env['GIT_LITERAL_PATHSPECS'] = '1'
        self.refused('session-id', f'session id {UUID}')
        r = self.binary('nul.txt', f'\0\nsession id {UUID}\n'.encode())
        self.assertIn('nul.txt:2 (session-id)', r.stderr)

    def test_a_password_with_odd_signs_is_seen(self):
        at, url = '@', 'https://bob:'
        for word in ('pa$word', 'pa{w', 'pa}w', 'p<w', 'p>w', "p'w", 'p"w',
                     '$PASS!', '${PASS}x', '<a>b', '{pass}'):
            self.refused('url-credentials', url + word + at + 'intranet/x')
        self.free(*(url + word + at + 'intranet/x' for word in (
            '$PASS', '${PASS}', '${PASS:-}', '<password>', '****')))

    def test_the_home_of_anybody(self):
        root, mac = '/home/', '/Users/'
        self.refused('home-path', 'cd ' + root + 'alice/x',
                     mac + 'Bob-M/Desktop', 'file://' + root + 'carol',
                     'HOME=' + root + 'dave', f'"{root}runner2/a"',
                     root + 'user.name/a', root + '\u00e9lise')
        self.assertIn('warning only, home-path x1', self.check(
            'lib/tests/a.test.sh', root + 'alice/x', 0))
        free = ('user', 'username', 'you', 'me', 'runner', 'node', 'ubuntu',
                'vscode', 'app', 'circleci', '<name>', '$USER', '${USER}',
                '\u2026', '...', '*')
        self.free(*(f'{root}{name}/x' for name in free),
                  f'as {root}me.', mac + 'Shared/x', 'src/home/index.ts',
                  '$WORK/home/.claude', '${tmp}/home/x', './home/a',
                  '~/home/a', '<dir>/home/a', '$(pwd)/home/a',
                  'https://host.invalid/home/page')

    def test_a_date_is_no_group_of_a_number(self):
        date = '2026-12-28'
        self.free('+1 ' + date, '+44 ' + date, f'+12 {date} and after')
        self.refused('phone', UK + ' ' + date, '+1 202 ' + '555 1234')

    def test_an_iban_inside_an_encoded_run_is_none(self):
        iban = 'FR' + '7630006000011234567890189'
        self.free('ab+' + iban, iban + '+cd', 'ab/' + iban, iban + '/cd',
                  iban + '=', iban + '==', 'Ab1' * 10 + 'IBAN' + iban)
        self.refused('iban', 'iban=' + iban, f'?iban={iban}&x=1',
                     'beneficiaryAccountIban=' + iban, f'"{iban}"',
                     'FR76 3000 6000 0112 ' + '3456 7890 189/2')
        for path in (f'rib/{iban}.txt', f'rib+{iban}.txt'):
            said = self.check(path, 'x', 1)
            self.assertIn('by its name (iban)', said, path)

    def test_key_wants_a_line_of_a_file(self):
        self.put('a.md', 'x\n')
        for where in ('a.md', 'none.md:1', 'a.md:2', 'a.md:9', 'a.md:0',
                      'a.md:-1', 'a.md:x', ':1', '.:1'):
            r = self.sh('bash', f'{LIB}/commit-check.sh', 'key', where,
                        ok=False)
            self.assertEqual((r.returncode, r.stdout, r.stderr.count('\n')),
                             (2, '', 1), (where, r.stderr))
            self.assertNotIn('Traceback', r.stderr, where)


    def test_a_french_short_month_with_a_clock(self):
        months = ('janv', 'f\u00e9vr', 'fevr', 'avr', 'juil', 'd\u00e9c')
        self.refused('clock-time', *(
            f'3 {month}{dot} 2026 14' + ':32'
            for month in months for dot in ('', '.')))
        self.free('3 janv. 2026', 'avr. 2026 14' + ':32')

    def test_a_moment_in_seconds(self):
        end, since = '17979' + '99999', '17979' + '90000'
        low, high = '15000' + '00000', '21000' + '00000'
        self.refused(
            'clock-time', '{"end": ' + end + ', "since": ' + since + '}',
            f'ts={end}', f'"mtime": {end}.25,', f"'startedAt': '{end}'",
            f'last_seen: {since}', '{\\"timestamp\\": ' + end + '}',
            f'created_at = {low}', f'"date":{high}')
        self.assertIn('warning only, clock-time x1', self.check(
            'lib/tests/a.test.sh', f'ts={end}', 0))
        self.free(f'"size": {end}', f'order {end}', f'"backend": {end}',
                  f'"format": {end}', f'"end": {end}1', f'"end": {end[:-1]}',
                  '"end": 14999' + '99999', '"end": 21000' + '00001',
                  f'"end": {end}.x', f'end of run {end}')

    def test_an_iban_beside_its_bic_is_seen(self):
        iban = 'FR' + '7630006000011234567890189'
        other = 'DE' + '89370400440532013000'
        self.refused('iban', iban + '/BNPAFRPP',
                     'IBAN/BIC : ' + iban + '/AGRIFRPPXXX',
                     f'{iban}/{other}', 'BNPAFRPP/' + iban,
                     iban + '+BNPAFRPP')

    def test_a_variable_as_user_name_hides_no_password(self):
        tail = 's3cretpw' + '@' + 'intranet/x'
        self.refused('url-credentials', *(
            f'https://{user}:{tail}'
            for user in ('$U', '${U}', '${U:-bob}', '<user>', 'a$b')))
        self.free('https://$U:$P' + '@' + 'intranet/x',
                  'https://${U}:<password>' + '@' + 'intranet/x')

    def test_an_iso_date_with_a_written_clock(self):
        day = '2026-12-' + '28'
        self.refused('clock-time', day + ' \u00e0 14h32', day + ' at 14h',
                     day + ', \u00e0 14' + ':32', day + ' at 14' + ':32')
        self.free(day + ' \u00e0 10 heures', day + ' 14 items', day,
                  day + ' 14h')

    def test_a_quote_and_a_comma_end_an_address(self):
        at = '@'
        for quote in ('"', "'"):
            for sign in (',', ':'):
                self.free(f'{quote}http://intranet:8080{quote}{sign}'
                          f'{quote}lodash{at}4.17.21{quote}')
        self.free('{"api":"http://localhost:8080","dep":"lodash'
                  + at + '4.17.21"}')
        # a quote without them is still a sign of the password
        self.refused('url-credentials',
                     'https://bob:p"w' + at + 'intranet/x')

    def test_the_common_rule_of_names(self):
        for names, said, found in private_names_table.CASES:
            self.policy({'path': '/srv/web', 'class': 'client',
                         'names': private_names_table.declared(names)})
            if found:
                self.refused('private-name', said)
            else:
                self.free(said)

    def test_a_record_cut_short(self):
        role = '"role":"%s","content":'
        user = role % 'user' + '"x"'
        records = [
            '{"type":"%s","message":{%s},"cwd":"/srv/x","git%s":"main"}'
            % ('user', user, 'Branch'),
            '{"type":"%s","message":{"id":"msg_x","type":"message",%s'
            '[{"type":"text","text":"x"}]},"request%s":"req_x"}'
            % ('assistant', role % 'assistant', 'Id'),
            '{"type":"%s","message":{%s[{"type":"tool_result",'
            '"content":"x"}]}}' % ('user', role % 'user'),
            '{"type": "%s", "message": {%s' % ('user', user[:-1])]
        for line in records:
            self.refused('transcript-record', line,
                         line.replace('"', '\\"'))
        self.free('{%s}' % user, '{"type":"message",%s[]}'
                  % (role % 'assistant'), '{"type": "user"}',
                  '{"type":"text","message":{%s}}' % user,
                  '{"type":"%s","message":"x"}' % 'user')

    def test_the_two_request_keys(self):
        ref, req = '"request' + 'Ref": "a"', '"request' + 'Id": "b"'
        self.refused('transcript-record', '{' + ref + ', ' + req + '}')
        self.free('{' + req + '}', '{' + ref + '}')

    def test_three_more_date_forms(self):
        at = ' 14' + ':32'
        self.refused(
            'clock-time', '2026/12/' + '28' + at + ':01',
            'Dec 28' + at, 'Dec  8 09' + ':05 notes.txt',
            '12/28/' + '2026, 2:32:07 PM', '12/28/' + '2026' + at,
            '3 juill. 2026' + at, '3 juill 2026' + at)
        self.free('2026/12/28', '12/28/2026', '13/28/2026' + at,
                  'Dec 28 25:00', 'Dec 28 1432', 'Dec 28 14:325')

    def test_a_bare_hour_is_a_clock_after_a_word_only(self):
        day = '2026-12-' + '28'
        self.refused('clock-time', '12 janvier 2027 \u00e0 10h',
                     day + ' at 9h', day + ', \u00e0 10 h', day + ' 14h32',
                     day + ' 14 h 32')
        self.free(f'- {day} 3h de travail', f'{day}, 2h',
                  f'## {day} 7 h restantes')

    def test_a_phone_in_a_field_of_an_export(self):
        number, other = '336' + '12345678', '337' + '12345678'
        self.refused('phone', number, other, *(
            f'a{sep}{number}{sep}b' for sep in ',;\t|'),
            f'"{number}"', f"'{other}',x", f'x;{number}')
        self.free(f'id {number}', f'a, {number}, b', number + '1',
                  number[:-1], '338' + '12345678', f'a,{number}.5,b',
                  'a,33' + '639981234,b')

    def test_a_mobile_written_four_three_three(self):
        self.refused('phone', '0636 236 ' + '847', '0736-236-' + '847')
        self.free('0636 236.847', '0536 236 847', '0639 981 234',
                  '0636 236 8470')

    def test_a_mail_with_an_accent_before_the_at(self):
        host = '@' + 'orange.fr'
        self.refused('email', '\u00e9mile.durand' + host, 'jos\u00e9' + host,
                     'jose\u0301' + host)
        self.free('\u00e9mile@example.com',
                  'jos\u00e9@users.noreply.github.com')

    def test_each_date_form_the_page_lists(self):
        at, iso = '14' + ':32', '2026-12-' + '28'
        dates = ('28/12/' + '2026', '28.12.' + '2026',
                 '28 d\u00e9cembre ' + '2026', '1er janvier ' + '2027',
                 '28 December ' + '2026', '3 juill. ' + '2026',
                 'December 28, ' + '2026', 'Dec 28th ' + '2026', iso)
        self.refused(
            'clock-time', *(f'{date} {at}' for date in dates),
            *(iso + between + at for between in ('T', '_', ', ', ',')),
            '2026/12/' + f'28 {at}:09', '12/28/' + f'2026, 2:32:07 PM',
            '28/Dec/' + f'2026:{at}:09', f'Dec 28 {at}', f'Dec 28 {at}:09',
            f'Mon Dec 28 {at}:09 2026', f'{iso} \u00e0 14h32',
            f'{iso} at 14 h 32', f'{iso} \u00e0 14h')

    def test_a_route_and_a_package_folder_are_no_home(self):
        root = '/home/'
        self.free(root + 'settings', f'href="{root}settings/a"',
                  root + 'linuxbrew/.linuxbrew/bin')
        self.refused('home-path', root + 'settingsbob/x')


class Keys(Case):
    """Anthropic keys, in this repository."""
    BODY = 'Ab1cD2eF3gH4iJ5kL6mN'  # 20 characters, the least

    def test_a_key_is_refused_in_every_folder(self):
        for path in ('docs/a.md', '.claude/memory/a.md', 'lib/tests/a.sh'):
            said = self.check(path, f'key = "{KEY}"', 1)
            self.assertIn(f'{path}:3 (anthropic-key)', said)
            self.assertNotIn(KEY, said)
        self.refused('anthropic-key', PREFIX + self.BODY, f'K={KEY}',
                     f'MY_{KEY}', f'{KEY}.', PREFIX + self.BODY + '-A',
                     f'{PREFIX}xxxx {KEY}')

    def test_a_real_key_is_no_placeholder_however_it_is_written(self):
        # a body that ends in a repeated pair, a JSON string, a query
        self.refused('anthropic-key', KEY + '-AA', f'{PREFIX}{self.BODY}-xx',
                     '"a\\n' + KEY + '"', 'k%3D' + KEY,
                     'ta' + PREFIX + self.BODY, '1' + PREFIX + self.BODY)

    def test_a_placeholder_or_a_shorter_run_passes(self):
        x = 'x' * 24
        self.free(PREFIX + x, f'{PREFIX}api03-{x}', PREFIX + '\u2026',
                  PREFIX + '<key>', f'{PREFIX}api03-<key>', PREFIX + '$KEY',
                  PREFIX + '${KEY}', PREFIX + self.BODY[:-1])

    def test_a_key_in_the_name_of_an_added_file(self):
        said = self.check(f'docs/{KEY}.md', 'x', 1)
        self.assertIn('a file, by its name (anthropic-key), rename it', said)
        self.assertNotIn(KEY, said)
        said = self.check(f'docs/{KEY}.md', MAIL, 1)
        self.assertIn('a file with a private name:3 (email)', said)
        self.assertNotIn(KEY, said)


PAGE = os.path.join(os.path.dirname(LIB), 'docs', 'MEASURES.md')
# the rules a notation of the page must show, all of the code
RULES = set(commit_shapes.BLOCK) | {
    'transcript-record', 'private-name', 'data-file', 'home-path',
    'clock-time'}
KNOWN = '-'.join(['7a7b7c7d', '3333', '4444', '8555', '666677778888'])
# what each <mark> of the page stands for, all invented
MARKS = {
    '<uuid>': UUID, '<16h>': '0123456789abcdef', '<nom>': 'temoin',
    '<client>': 'quokka', '<mot>': 'shop', '<Client>': 'Quokka',
    '<Mot>': 'Shop', '<hôte>': 'db.corp.fr', '<domaine>': 'orange',
    '<ext>': 'fr', '<secret>': 's3cretpw', '<clé>': KEY[len(PREFIX):],
    '<secondes>': '17979' + '99999', '<=>': '=', '<:>': ':'}
# the marks of a date and its clock, longest first
TIMES = {'AAAA': '2026', 'MM': '12', 'JJ': '28', 'hh': '14', 'mm': '32',
         'ss': '07', 'J': '3', 'M': '1', 'H': '9'}
TIME_MARK = 'AAAA|MM|JJ|hh|mm|ss|(?<![A-Za-z])[JMH](?![A-Za-gi-z])'


def notations():
    """(rule -> notations, month mark -> spellings) read from the page."""
    with open(PAGE, encoding='utf-8') as h:
        found = re.search(r'(?ms)^### Formes reconnues\n(.*?)(?=^##)',
                          h.read())
    section = found.group(1) if found else ''
    lists = {m: re.findall('`([^`]+)`', rest) for m, rest in re.findall(
        r'(?m)^- `(<mois>|<abr>)` : (.+(?:\n  .+)*)', section)}
    groups = {}
    for rule, cell in re.findall(r'(?m)^\| `([a-z-]+)` \|(.*)\|$', section):
        groups.setdefault(rule, []).extend(re.findall('`([^`]+)`', cell))
    return groups, lists


def digits(text):
    """N a digit, X a capital, x a small letter, KK the key of an IBAN."""
    number = iter('12345678' * 4)
    text = re.sub('N', lambda _: next(number), text)
    for mark, letters in (('X', 'FR'), ('x', 'fr')):
        pair = iter(letters * 9)
        text = re.sub(mark, lambda _: next(pair), text)
    if 'KK' in text:
        iban = re.sub('[ -]', '', text[text.index('KK') - 2:]).upper()
        said = ''.join(str(int(c, 36)) for c in iban[4:] + iban[:2] + '00')
        text = text.replace('KK', f'{98 - int(said) % 97:02d}')
    return text


def filled(rule, notation, lists):
    """Every text a notation stands for: one per month it names."""
    for mark, spellings in lists.items():
        if mark in notation:
            return [t for month in spellings for t in filled(
                rule, notation.replace(mark, month), lists)]
    marks = dict(MARKS)
    if rule == 'known-session':
        marks['<uuid>'] = KNOWN
    if set(re.findall('<[^<> ]*>', notation)) - set(marks):
        raise AssertionError(f'{rule}: cannot fill {notation}')
    if rule == 'clock-time':
        notation = re.sub(TIME_MARK, lambda m: TIMES[m[0]], notation)
    text = re.sub('<[^<> ]*>', lambda m: marks[m[0]], notation)
    return [digits(text) if rule in ('phone', 'iban') else text]


class Page(Case):
    """The forms the page lists are forms the code refuses."""

    def setUp(self):
        super().setUp()
        self.policy({'path': '/srv/web', 'class': 'client',
                     'names': ['Quokka Shop']})
        folder = self.home + '/.claude/projects/p1'
        os.makedirs(folder)
        with open(f'{folder}/{KNOWN}.jsonl', 'w') as h:
            h.write('never opened')

    def refused_together(self, rule, texts):
        self.sh('git', 'reset', '-q')
        self.put('docs/a.md', ''.join(t + '\n' for t in texts))
        r = self.sh('bash', f'{LIB}/commit-check.sh', 'staged', ok=False)
        self.assertEqual(r.returncode, 1, r.stderr)
        for n, text in enumerate(texts, 1):
            self.assertIn(f'docs/a.md:{n} ({rule})\n', r.stderr, ascii(text))

    def test_each_notation_of_the_page_is_refused(self):
        groups, lists = notations()
        self.assertEqual(set(groups), RULES)
        self.assertEqual(sorted(lists), ['<abr>', '<mois>'])
        for rule, items in sorted(groups.items()):
            self.assertTrue(items, rule)
            texts = [t for i in items for t in filled(rule, i, lists)]
            if rule == 'data-file':
                for path in texts:
                    self.assertIn(f'REFUSED {path} (data-file)',
                                  self.check(path, 'x', 1))
                continue
            # one record key counts once per hunk: a record stands alone
            step = 1 if rule == 'transcript-record' else 8
            for at in range(0, len(texts), step):
                self.refused_together(rule, texts[at:at + step])

    def test_the_page_passes_its_own_check(self):
        with open(PAGE, encoding='utf-8') as h:
            self.put('docs/MEASURES.md', h.read())
        r = self.sh('bash', f'{LIB}/commit-check.sh', 'staged', ok=False)
        self.assertEqual((r.returncode, r.stderr), (0, ''))


class Sessions(Case):
    """A bare id is refused only when this machine knows the session."""
    OTHER = '-'.join(['9f8e7d6c', '2222', '4333', '8444', '555566667777'])

    def transcript(self, folder='p1'):
        d = f'{self.home}/.claude/projects/{folder}'
        os.makedirs(d, exist_ok=True)
        with open(f'{d}/{UUID}.jsonl', 'w') as h:
            h.write('never opened')
        os.chmod(f'{d}/{UUID}.jsonl', 0)
        return d

    def measured(self, uuid):
        d = self.home + '/.local/share/claude-measures'
        os.makedirs(d, exist_ok=True)
        with open(d + '/salt', 'w') as h:
            h.write('pepper')
        c = sqlite3.connect(d + '/measures.sqlite')
        c.execute('create table req_raw (sess text)')
        mark = hashlib.sha256(('pepper' + uuid).encode()).hexdigest()[:14]
        c.execute('insert into req_raw values (?)', (mark,))
        c.commit()
        c.close()
        return d

    def test_a_session_of_this_machine_is_refused(self):
        self.transcript()
        for line in (f'run {UUID}', f'x_{UUID.upper()}_y', f'"{UUID}"'):
            said = self.check('docs/a.md', line, 1)
            self.assertIn('docs/a.md:3 (known-session)', said, line)
            self.assertNotIn(UUID, said.lower())
        said = self.check(f'notes-{UUID}.md', 'x', 1)
        self.assertIn('a file, by its name (known-session), rename it', said)
        self.assertNotIn(UUID, said)

    def test_any_other_id_passes(self):
        self.transcript()
        self.measured(UUID)
        for line in (f'run {self.OTHER}', 'id ' + '-'.join(['0' * 8] + [
                '0' * 4] * 3 + ['0' * 12])):
            self.assertEqual(self.check('docs/a.md', line, 0), '', line)

    def test_a_session_the_measures_have_seen(self):
        d = self.measured(UUID)
        said = self.check('docs/a.md', f'run {UUID}', 1)
        self.assertIn('(known-session)', said)
        before = sorted(os.listdir(d))
        self.assertEqual(before, ['measures.sqlite', 'salt'])

    def test_nothing_to_read_blocks_nothing(self):
        line = f'run {UUID}'
        self.assertEqual(self.check('docs/a.md', line, 0), '')
        d = self.measured(UUID)
        with open(d + '/measures.sqlite', 'w') as h:
            h.write('not a database' * 100)
        folder = self.transcript()
        os.chmod(folder, 0)
        try:
            self.assertEqual(self.check('docs/a.md', line, 0), '')
        finally:
            os.chmod(folder, 0o700)
        os.unlink(f'{folder}/{UUID}.jsonl')
        os.unlink(d + '/salt')
        self.assertEqual(self.check('docs/a.md', line, 0), '')

    def test_transcripts_are_listed_once_and_only_for_an_id(self):
        self.transcript()
        drv = f'''
import os, sys
sys.path.insert(0, {LIB!r})
import commit_check as c
seen, real = [], os.scandir
os.scandir = lambda p: (seen.append(str(p)), real(p))[1]
def judge(text):
    return list(c.blocking(text, None))
judge('no id here')
first = len(seen)
judge('{self.OTHER}')
judge('{UUID} {self.OTHER}')
print(first, sum(p.endswith('/projects') for p in seen), len(seen))
'''
        out = self.sh('python3', '-I', '-c', drv).stdout.split()
        self.assertEqual(out, ['0', '1', '2'])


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
        for tool in ('git', 'sh', 'bash', 'python3', 'dirname', 'grep',
                     'sed'):
            os.symlink(shutil.which(tool), f'{d}/{tool}')
        self.env['PATH'] = d

    def test_gitleaks_is_still_asked_first_and_still_required(self):
        self.without_gitleaks()
        r = self.run_hook(KEY)
        self.assertEqual(r.returncode, 1, r.stderr)
        self.assertIn('gitleaks is required', r.stderr)
        self.assertNotIn('anthropic-key', r.stderr)
        shim = self.home + '/bin/gitleaks'
        with open(shim, 'w') as h:
            h.write('#!/bin/sh\necho "$@" >>"$HOME/gitleaks.log"\n')
        os.chmod(shim, 0o700)
        self.assertEqual(self.run_hook('fine').returncode, 0)
        with open(self.home + '/gitleaks.log') as h:
            self.assertIn('git --staged --no-banner', h.read())
        self.assertIn('(anthropic-key)', self.run_hook(KEY).stderr)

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

    def test_the_hook_says_nothing_when_all_is_well(self):
        r = self.run_hook('fine')
        self.assertEqual((r.returncode, r.stdout, r.stderr), (0, '', ''))

    def test_gitleaks_refuses_a_token(self):
        self.assertIsNotNone(
            shutil.which('gitleaks'), 'gitleaks is not installed: the hook '
            'requires it here, and this case cannot run without it')
        pool = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789'
        token = 'gh' + 'p_' + ''.join(random.Random(7).choices(pool, k=36))
        r = self.run_hook(f'token = "{token}"')
        CASES['gitleaks', 'token', 1] = r.returncode
        self.assertEqual(r.returncode, 1, r.stderr)
        self.assertIn('gitleaks found a secret', r.stderr)
        self.assertNotIn(token, r.stderr)

    def test_an_absent_list_says_its_command_once(self):
        os.unlink(self.home + '/.claude/project-policy.json')
        said = self.run_hook('fine').stderr
        self.assertEqual(said.count('the user creates it'), 1, said)
        self.assertEqual(said.lower().count('creates it'), 1, said)
        self.assertIn('`bash ~/.claude/lib/project-policy.sh init`', said)

    def test_a_list_that_cannot_be_read_refuses(self):
        check = '`bash ~/.claude/lib/project-policy.sh check`'
        self.policy(mode=0o644)
        for spoil in ('rights', 'json'):
            if spoil == 'json':
                p = self.home + '/.claude/project-policy.json'
                with open(p, 'w') as h:
                    h.write('{')
                os.chmod(p, 0o600)
            r = self.run_hook('fine')
            self.assertEqual(r.returncode, 1, spoil)
            self.assertIn(check, r.stderr, spoil)
            self.assertNotIn('project-policy.sh init', r.stderr, spoil)

    def test_a_missing_check_refuses(self):
        os.unlink(self.home + '/.claude/lib')
        self.assertEqual(self.run_hook('fine').returncode, 1)

    def machine_hooks(self):
        """Throwaway machine-wide hooks, named by a global setting."""
        d = self.home + '/machine-hooks'
        self.sh('bash', '-c', 'source "$1"; _gitflow_write_hook "$2"', '-',
                f'{LIB}/gitflow.sh', d)
        conf = self.home + '/gitconfig'
        with open(conf, 'w') as h:
            h.write(f'[core]\n\thooksPath = {d}\n')
        self.env['GIT_CONFIG_GLOBAL'] = conf

    def assert_idle_without_switch(self, other):
        """The check's text is there and does nothing without its switch,
        on a machine with no gitleaks."""
        with open(other + '/.githooks/pre-commit') as h:
            self.assertIn('commit-check', h.read())
        self.sh('git', 'checkout', '-q', '-b', 'work', cwd=other)
        with open(other + '/a.md', 'w') as h:
            h.write(MAIL + '\n')
        self.sh('git', 'add', 'a.md', cwd=other)
        self.without_gitleaks()
        r = self.sh('sh', other + '/.githooks/pre-commit', cwd=other)
        self.assertNotIn('commit check', r.stderr)
        self.assertNotIn('BLOCKED', r.stderr)

    def test_installing_and_refreshing_write_the_block(self):
        self.machine_hooks()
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
        self.assert_idle_without_switch(other)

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
                        'pre-commit', cwd=other).stdout
        # one text everywhere, the machine-wide hook included
        self.assertEqual(plain, self.hook)
        os.makedirs(other + '/.githooks')
        with open(other + '/.githooks/pre-commit', 'w') as h:
            h.write(plain)
        self.sh('git', 'config', 'user.email', 't@t', cwd=other)
        self.sh('git', 'config', 'user.name', 't', cwd=other)
        self.sh('git', 'commit', '-q', '--allow-empty', '-m', 'root',
                cwd=other)
        self.assert_idle_without_switch(other)


if __name__ == '__main__':
    unittest.main()
