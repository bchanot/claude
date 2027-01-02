"""lib/project_policy.py: what cannot be trusted is refused, a repository
cannot widen its own class."""
import contextlib
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

LIB = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, LIB)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import commit_shapes
import project_policy as pp
from private_names_table import CASES, NOT_OFFERED, OFFERED, declared


class Case(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.d = os.path.realpath(self.tmp.name)
        self.list = self.d + '/list.json'

    def tearDown(self):
        self.tmp.cleanup()

    def put(self, data, mode=0o600):
        with open(self.list, 'w') as h:
            h.write(data if isinstance(data, str) else json.dumps(data))
        os.chmod(self.list, mode)

    def projects(self, *entries):
        self.put({'version': 1, 'projects': list(entries)})
        return pp.load(self.list)

    def refused(self, why):
        with self.assertRaises(pp.PolicyError) as e:
            pp.load(self.list)
        self.assertIn(why, str(e.exception))
        self.assertNotIn('secretname', str(e.exception))

    def git(self, *args, cwd=None):
        subprocess.run(['git', '-c', 'user.name=t', '-c', 'user.email=t@t',
                        *args], cwd=cwd or self.d, check=True,
                       capture_output=True)


class Trust(Case):
    def test_untrusted_lists(self):
        self.refused('absent')
        self.refused('project-policy.sh init')
        self.put('{"version": 1,\n"projects": [}')
        self.refused('unparsable, line 2')
        for bad in ([], {'version': 2, 'projects': []}, {'version': 1}):
            self.put(bad)
            self.refused('version 1')
        ok = {'version': 1, 'projects': []}
        for mode in (0o644, 0o620, 0o602):
            self.put(ok, mode)
            self.refused('chmod 600')
        self.put(ok)
        self.assertEqual(pp.load(self.list), [])

    def test_bad_entries(self):
        good = {'path': '/srv/secretname', 'class': 'client'}
        for change, why in (({'class': 'trusted'}, 'class must'),
                            ({'path': 'secretname'}, 'absolute'),
                            ({'provider': ['x']}, 'unknown key'),
                            ({'names': 'secretname'}, 'names must'),
                            ({'names': ['ab']}, 'three characters'),
                            ({'public_names': 'yes'}, 'public_names')):
            self.put({'version': 1, 'projects': [{**good, **change}]})
            self.refused(why)
        self.put({'version': 1, 'projects': [good, good]})
        self.refused('twice')
        self.put({'version': 1, 'projects': ['secretname']})
        self.refused('unknown key')

    def test_a_repository_cannot_hold_the_list_whatever_git_says(self):
        self.git('init', '-q', self.d + '/repo')
        home = self.d + '/repo/fake'
        os.makedirs(home + '/.claude')
        p = home + '/.claude/project-policy.json'
        with open(p, 'w') as h:
            h.write('{"version": 1, "projects": []}')
        os.chmod(p, 0o600)
        with open(home + '/.gitconfig', 'w') as h:
            h.write('[broken')
        for more in ({}, {'PATH': '/nonexistent'}):
            r = subprocess.run(
                [sys.executable, '-I', LIB + '/project_policy.py', 'check'],
                env={'PATH': os.environ['PATH'], 'HOME': home, **more},
                capture_output=True, text=True)
            self.assertIn('inside a git repository', r.stdout, more)
        bare = self.d + '/bare.git'
        self.git('init', '-q', '--bare', bare)
        shutil.copy2(p, bare + '/list.json')
        with self.assertRaises(pp.PolicyError):
            pp.load(bare + '/list.json')

    def test_a_list_inside_a_repository_is_refused(self):
        self.put({'version': 1, 'projects': []})
        self.git('init', '-q')
        self.refused('inside a git repository')


class Lookup(Case):
    def test_personal_is_exact_client_covers_below(self):
        e = self.projects({'path': '/srv/mine', 'class': 'personal'},
                          {'path': '/srv/work', 'class': 'client'},
                          {'path': '/srv/work/own', 'class': 'personal'})
        kind = {r: (pp.entry_for(e, r) or {}).get('class') for r in (
            '/srv/mine', '/srv/mine/vendor', '/srv/mine2', '/srv/work/a/b',
            '/srv/workshop', '/srv/work/own', '/srv/work/own/sub', '')}
        self.assertEqual(kind, {
            '/srv/mine': 'personal', '/srv/mine/vendor': None,
            '/srv/mine2': None, '/srv/work/a/b': 'client',
            '/srv/workshop': None, '/srv/work/own': 'personal',
            '/srv/work/own/sub': 'client', '': None})

    def test_worktree_and_subfolder_give_the_main_checkout(self):
        main, wt = self.d + '/main', self.d + '/wt'
        os.makedirs(main + '/sub')
        self.git('init', '-q', main)
        self.git('commit', '-q', '--allow-empty', '-m', 'x', cwd=main)
        self.git('worktree', 'add', '-q', wt, cwd=main)
        for p in (main, main + '/sub', wt):
            self.assertEqual(pp.project_root(p), main)
        self.assertEqual(pp.project_root(self.d), '')
        self.assertEqual(pp.project_root(self.d + '/none'), '')

    def test_a_folder_cannot_pass_for_another_project(self):
        main = self.d + '/main'
        self.git('init', '-q', main)
        self.git('commit', '-q', '--allow-empty', '-m', 'x', cwd=main)
        self.git('worktree', 'add', '-q', self.d + '/wt', cwd=main)
        for k, target in enumerate((main + '/.git',
                                    main + '/.git/worktrees/wt')):
            fake = f'{self.d}/fake{k}'
            os.makedirs(fake)
            with open(fake + '/.git', 'w') as h:
                h.write(f'gitdir: {target}\n')
            self.assertEqual(pp.project_root(fake), fake)
        os.symlink(main, self.d + '/link')
        self.assertEqual(pp.project_root(self.d + '/link'), main)
        self.assertEqual(pp.project_root(''), '')

    def test_core_worktree_cannot_name_another_project(self):
        listed = self.d + '/listed'
        self.git('init', '-q', listed)
        for name, extra in (('plain', ()),
                            ('apart', ('--separate-git-dir',
                                       self.d + '/store'))):
            mine = f'{self.d}/{name}'
            self.git('init', '-q', *extra, mine)
            self.git('config', 'core.worktree', listed, cwd=mine)
            self.assertEqual(pp.project_root(mine), mine, name)
            e = self.projects({'path': listed, 'class': 'personal'})
            self.assertIsNone(pp.entry_for(e, pp.project_root(mine)), name)

    def test_core_worktree_of_the_listed_project_itself(self):
        listed, fake = self.d + '/listed', self.d + '/fake'
        self.git('init', '-q', listed)
        self.git('config', 'core.worktree', listed, cwd=listed)
        self.assertEqual(pp.project_root(listed), listed)
        os.makedirs(fake)
        with open(fake + '/.git', 'w') as h:
            h.write(f'gitdir: {listed}/.git\n')
        self.assertNotEqual(pp.project_root(fake), listed)

    def test_a_bare_repository_cannot_name_another_project(self):
        listed, bare = self.d + '/listed', self.d + '/client/data'
        self.git('init', '-q', listed)
        self.git('init', '-q', '--bare', bare)
        self.git('config', 'core.bare', 'false', cwd=bare)
        self.git('config', 'core.worktree', listed, cwd=bare)
        self.assertEqual(pp.project_root(bare), bare)

    def test_a_submodule_is_its_own_project(self):
        main, sub = self.d + '/main', self.d + '/lib'
        for r in (main, sub):
            self.git('init', '-q', r)
            self.git('commit', '-q', '--allow-empty', '-m', 'x', cwd=r)
        self.git('-c', 'protocol.file.allow=always', 'submodule', 'add',
                 '-q', sub, 'dep', cwd=main)
        os.makedirs(main + '/dep/deep')
        self.assertEqual(pp.project_root(main + '/dep/deep'), main + '/dep')

    def test_git_variables_cannot_move_the_project(self):
        a, b = self.d + '/a', self.d + '/b'
        self.git('init', '-q', a)
        self.git('init', '-q', b)
        os.environ['GIT_DIR'] = b + '/.git'
        try:
            self.assertEqual(pp.project_root(a), a)
        finally:
            del os.environ['GIT_DIR']

    def test_names_of_repositories_below_a_client_folder(self):
        for r in ('clients/acme-shop', 'clients/deep/zed', 'clients/own',
                  'clients/site'):
            self.git('init', '-q', f'{self.d}/{r}')
        os.makedirs(self.d + '/clients/not-a-repository')
        e = self.projects(
            {'path': self.d + '/clients', 'class': 'client'},
            {'path': self.d + '/clients/own', 'class': 'personal'},
            {'path': self.d + '/clients/deep/zed', 'class': 'client',
             'generic_folder': True, 'names': ['Zed Corp']})
        self.assertEqual(pp.private_names(e), ['Zed Corp', 'acme-shop'])

    def test_private_names(self):
        e = self.projects(
            {'path': '/srv/acme-site', 'class': 'client', 'names': ['Acme']},
            {'path': '/srv/mine', 'class': 'personal', 'names': ['Mine']})
        self.assertEqual(pp.private_names(e), ['Acme', 'Mine', 'acme-site'])
        self.assertEqual(pp.unnamed_warning(e), '')
        self.assertTrue(re.search(pp.names_pattern(e), 'about mine'))

    def test_a_name_is_found_in_its_usual_spellings(self):
        e = self.projects(
            {'path': '/srv/easy-read', 'class': 'client',
             'names': ['Acme Shop']},
            {'path': '/srv/all', 'class': 'client', 'names': ['Zed']})
        found = pp.names_pattern(e, roots=['/srv/all/a/b/c/deep-one'])
        for text, hit in (('acme-shop', True), ('AcmeShop', True),
                          ('ACME  shop', True), ('easy_read', True),
                          ('an easy read', False), ('deep-one', True),
                          ('acme', False), ('zedation', False)):
            self.assertEqual(bool(re.search(found, text)), hit, text)
        self.assertNotIn('deep', pp.names_pattern(e))
        for name, text in (('Boulangerie Dupré', 'boulangerie dupre'),
                           ('dupre', 'chez Dupré'), ('Façade', 'FACADE'),
                           ('Dupré', 'Dupre\u0301'),
                           ('Škoda Shop', 'škoda-shop'),
                           ('Škoda Shop', 'skoda-shop'),
                           ('Škoda Shop', 'S\u030ckoda shop'),
                           ('Łódź Dom', 'łódź-dom'),
                           ('İstanbul Shop', 'istanbul-shop'),
                           ('İstanbul Shop', 'İstanbul-shop'),
                           ('Ax\u030c Shop', 'ax-shop'),
                           ('한국 상점', '한국-상점'),
                           ('Й Дом', 'й-дом')):
            e = self.projects({'path': '/srv/web', 'class': 'client',
                               'names': [name]})
            self.assertTrue(re.search(pp.names_pattern(e), text), name)
        for name in ('two words', 'a--b--c', 'r&d-tool', '+plus+', '***'):
            e = self.projects({'path': '/srv/' + name, 'class': 'client'})
            self.assertTrue(re.search(pp.names_pattern(e), f'x {name} y'),
                            name)

    def client(self, names, **more):
        return self.projects({'path': '/srv/web', 'class': 'client',
                              'names': declared(names), **more})

    def test_the_table_of_names(self):
        for names, text, hit in CASES:
            found = pp.names_pattern(self.client(names))
            self.assertEqual(bool(re.search(found, text)), hit, (names, text))

    def test_the_variants_offered_are_those_not_protected(self):
        for names, wanted in OFFERED:
            e = self.client(names)
            self.assertEqual(pp.offered(e[0]), wanted, names)
            for variant in wanted:
                self.assertNotRegex(variant, pp.names_pattern(e))

    def test_glued_initials_are_read_in_a_camel_case_word(self):
        e = self.client('A.B.C.')
        found = re.compile(pp.names_pattern(e))
        self.assertIsNone(found.search('parseABCFile'))
        self.assertTrue(commit_shapes.named('parseABCFile', found))
        self.assertFalse(commit_shapes.named('parseAbcFile', found))

    def test_a_folder_in_capitals_counts_as_named_by_initials(self):
        for r in ('clients/ABC', 'clients/xyz'):
            os.makedirs(f'{self.d}/{r}')
        e = self.projects({'path': self.d + '/clients', 'class': 'client',
                           'names': ['A.B.C.', 'X.Y.Z.']})
        self.assertEqual(pp.lacking(e[0], set()), ['xyz'])

    def test_a_long_text_is_searched_in_linear_time(self):
        found = re.compile(pp.names_pattern(
            self.client(['A.B.C.', 'Jo et Fils'])))
        for unit in ('a ', 'a.', 'a. b. ', 'jo et ', 'joet', 'A', 'x '):
            text = unit * (65536 // len(unit))
            begin = time.monotonic()
            self.assertIsNone(found.search(text), unit)
            # one pass takes milliseconds, a square one many minutes
            self.assertLess(time.monotonic() - begin, 2, unit)

    def test_public_names_free_the_name_without_its_legal_form(self):
        e = self.client('SCI Les Trois Chênes', public_names=True)
        self.assertEqual(pp.names_pattern(
            e, pp.public_names(e, '/srv/web')), '')

    def test_public_names_free_one_project_only(self):
        for r in ('all/acme', 'all/other'):
            self.git('init', '-q', f'{self.d}/{r}')
        e = self.projects(
            {'path': self.d + '/all', 'class': 'client', 'names': ['Brand'],
             'public_names': True},
            {'path': '/srv/zed-shop', 'class': 'client', 'names': ['Zed']})
        free = pp.public_names(e, self.d + '/all/acme')
        found = pp.names_pattern(e, free)
        for text, hit in (('ACME and Brand', False), ('other', True),
                          ('Zed', True), ('zed-shop', True)):
            self.assertEqual(bool(re.search(found, text)), hit, text)
        self.assertEqual(pp.public_names(e, '/srv/zed-shop'), set())
        self.assertEqual(pp.public_names(e, '/srv/none'), set())

    def test_every_folder_down_to_a_repository_is_a_name(self):
        for r in ('clients/acmecorp/website', 'clients/betalab/betalab-shop',
                  'clients/2026/scripts', 'gamma/web', 'gamma/shop-theme'):
            self.git('init', '-q', f'{self.d}/{r}')
        e = self.projects(
            {'path': self.d + '/clients', 'class': 'client'},
            {'path': self.d + '/gamma', 'class': 'client'})
        self.assertEqual(pp.private_names(e), [
            'acmecorp', 'betalab', 'betalab-shop', 'gamma', 'shop-theme'])
        self.assertEqual(pp.unnamed(e), [])
        self.assertEqual(pp.lacking(e[0], set()), ['2026'])
        self.assertEqual(pp.lacking(e[1], set()), ['web'])
        deep = pp.names_pattern(e, roots=[self.d + '/clients/x/delta/y/web'])
        self.assertTrue(re.search(deep, 'notes for delta'))
        e[1]['public_names'] = True
        free = pp.public_names(e, self.d + '/gamma/web')
        self.assertNotRegex('gamma', pp.names_pattern(e, free))

    def test_a_technology_is_no_name_and_a_flag_drops_every_folder(self):
        for r in ('clients/acme/wordpress', 'clients/acme/nextjs',
                  'clients/acme/tracker'):
            self.git('init', '-q', f'{self.d}/{r}')
        one = {'path': self.d + '/clients', 'class': 'client'}
        self.assertEqual(pp.private_names(self.projects(one)),
                         ['acme', 'tracker'])
        flag = {**one, 'generic_folder': True, 'names': ['Acme']}
        e = self.projects(flag)
        self.assertEqual(pp.private_names(e), ['Acme'])
        self.assertEqual(pp.unnamed(e), [])
        self.assertEqual(pp.unnamed(self.projects(
            {**flag, 'names': []})), [1])
        self.assertEqual(pp.lacking(e[0], set()), [])

    def test_each_folder_without_a_protected_name_is_listed(self):
        for r in ('clients/acmecorp/shop/front/app', 'clients/betalab',
                  'clients/web', 'clients/own'):
            self.git('init', '-q', f'{self.d}/{r}')
        os.makedirs(self.d + '/clients/gammacorp/contracts')
        os.makedirs(self.d + '/clients/.cache')
        one = {'path': self.d + '/clients', 'class': 'client'}
        own = {'path': self.d + '/clients/own', 'class': 'personal'}
        listed = {self.d + '/clients', self.d + '/clients/own'}
        for change, left in (
                ({}, ['acmecorp', 'gammacorp', 'web']),
                ({'names': ['Beta']}, ['acmecorp', 'gammacorp', 'web']),
                ({'names': ['Acme Corp']}, ['gammacorp', 'web']),
                ({'names': ['Acme']}, ['acmecorp', 'gammacorp', 'web']),
                ({'names': ['Gammacorp'], 'generic_folder': True},
                 ['acmecorp', 'betalab', 'web'])):
            e = self.projects({**one, **change}, own)
            self.assertEqual(pp.lacking(e[0], listed), left, change)
            self.assertEqual(pp.unnamed(e), [])

    def test_a_client_folder_with_a_usual_name_is_listed(self):
        for r in ('clients/angular/tracker', 'clients/2026/acmecorp',
                  'freelance/angular', 'freelance/betalab'):
            self.git('init', '-q', f'{self.d}/{r}')
        for top, left in (('clients', ['2026', 'angular']),
                          ('freelance', ['angular'])):
            e = self.projects({'path': f'{self.d}/{top}', 'class': 'client'})
            self.assertEqual(pp.lacking(e[0], set()), left, top)

    def test_a_client_that_protects_no_name_is_told(self):
        for r in ('clients/web', 'clients/api'):
            self.git('init', '-q', f'{self.d}/{r}')
        e = self.projects(
            {'path': '/srv/mine', 'class': 'personal'},
            {'path': self.d + '/clients', 'class': 'client'})
        self.assertEqual(pp.unnamed(e), [2])
        self.assertIn('entry 2', pp.unnamed_warning(e))
        self.assertNotIn(self.d, pp.unnamed_warning(e))


class Measure(Case):
    """What `check --names` offers, against the text of a repository."""

    def write(self, name, text):
        with open(f'{self.d}/{name}', 'wb') as h:
            h.write(text.encode())

    def repository(self):
        repo = self.d + '/repo'
        self.git('init', '-q', repo)
        self.write('outside', 'Nortek\n')
        os.symlink(self.d + '/outside', repo + '/link.txt')
        for name, text in (('a.txt', 'chez nous\nChez Zed, chezMoi\nx\n'),
                           ('b.env', 'Nortek\n'), ('c.bin', 'Nortek\0'),
                           ('untracked', 'Nortek\n')):
            self.write('repo/' + name, text)
        self.git('add', '-f', 'a.txt', 'b.env', 'c.bin', 'link.txt',
                 cwd=repo)
        return repo

    def said(self, names, folder, shown=True):
        entries = self.projects({'path': self.d, 'class': 'client',
                                 'names': names})
        out = io.StringIO()
        with mock.patch.object(pp, 'own_folder', return_value=folder), \
                contextlib.redirect_stdout(out):
            pp.tell_clients(entries, shown)
        return out.getvalue()

    def test_tracked_text_only_is_counted(self):
        repo = self.repository()
        self.assertEqual(pp.held(['Chez', 'Nortek'], repo),
                         {'Chez': 2, 'Nortek': 0})
        self.assertIsNone(pp.held(['Chez'], self.d))

    def test_a_program_the_repository_names_does_not_run(self):
        repo, mark = self.repository(), self.d + '/ran'
        self.write('hook', f'#!/bin/sh\n: > "{mark}"\n')
        os.chmod(self.d + '/hook', 0o755)
        self.git('config', 'core.fsmonitor', self.d + '/hook', cwd=repo)
        self.assertEqual(pp.held(['Nortek'], repo), {'Nortek': 0})
        self.assertFalse(os.path.exists(mark))

    def test_an_odd_path_stops_the_measure_and_nothing_else(self):
        repo, odd = self.repository(), os.fsdecode(b'caf\xe9')
        self.write('repo/' + odd, 'x\n')
        self.git('add', odd, cwd=repo)
        self.assertIsNone(pp.held(['Nortek'], repo))
        # as before for every other caller of git(): an odd path is an
        # error, never « no repository »
        away = f'{self.d}/{odd}'
        self.git('init', '-q', away)
        os.mkdir(away + '/sub')
        with self.assertRaises(UnicodeDecodeError):
            pp.git(away + '/sub', 'rev-parse', '--git-dir')

    def test_a_form_ordinary_text_holds_is_set_apart(self):
        out = self.said(['Chez Marcel', 'Nortek Conseil'],
                        self.repository())
        self.assertIn('entry 1 does not protect: Nortek\n', out)
        self.assertIn("entry 1: not proposed: Chez (already in this "
                      "repository's texts, 2 lines)\n", out)
        out = self.said(['Chez Marcel'], self.d + '/repo')
        self.assertIn('entry 1 does not protect: nothing to propose\n', out)

    def test_a_name_not_offered_is_listed_apart_with_why(self):
        repo = self.repository()
        for name, form, why in NOT_OFFERED:
            out = self.said([name], repo)
            self.assertIn('entry 1 does not protect: nothing to propose\n',
                          out, name)
            self.assertIn(f'entry 1: not proposed: {form} ({why}, 0 lines)\n',
                          out, name)
        out = self.said(['SARL A & B'], self.d)
        self.assertIn('entry 1: not proposed: A & B (parts too short)\n', out)
        self.assertIn('could not be measured', out)
        self.assertNotIn('not proposed',
                         self.said(['SARL J.P.', 'J.P.'], repo))

    def test_without_a_repository_the_offer_says_so(self):
        out = self.said(['Chez Marcel'], self.d)
        self.assertIn('entry 1 does not protect: Chez\n', out)
        self.assertIn('could not be measured', out)

    def test_plain_check_reads_no_file(self):
        with mock.patch.object(pp, 'held') as held:
            out = self.said(['Chez Marcel'], self.d, shown=False)
        held.assert_not_called()
        self.assertIn('1 variant of its names', out)


class Cli(Case):
    def run_cli(self, *args):
        r = subprocess.run(['bash', f'{LIB}/project-policy.sh', *args],
                           env={'PATH': os.environ['PATH'], 'HOME': self.d},
                           cwd=self.d, capture_output=True, text=True)
        return r.returncode, r.stdout

    def test_init_then_class(self):
        self.assertEqual(self.run_cli('class')[0], 1)
        self.assertEqual(self.run_cli('init')[0], 0)
        p = self.d + '/.claude/project-policy.json'
        self.assertEqual(os.stat(p).st_mode & 0o777, 0o600)
        with open(p, 'w') as h:
            json.dump({'version': 1, 'projects': [
                {'path': self.d + '/r', 'class': 'personal'}]}, h)
        self.assertIn('left as it is', self.run_cli('init')[1])
        self.git('init', '-q', self.d + '/r')
        self.assertEqual(self.run_cli('class', self.d + '/r'),
                         (0, 'personal\n'))
        self.assertIn('not listed', self.run_cli('class')[1])
        self.assertEqual(self.run_cli('check'),
                         (0, 'usable: 1 personal, 0 client\n'))
        with open(p, 'w') as h:
            json.dump({'version': 1, 'projects': [
                {'path': self.d + '/web', 'class': 'client'}]}, h)
        rc, out = self.run_cli('check')
        self.assertEqual((rc, 'WARNING' in out), (1, True))
        self.assertIn('entry 1: this folder does not exist', out)
        self.assertIn('WARNING', self.run_cli('class', self.d + '/web')[1])
        # written in two pieces: no tracked line holds it, this one neither
        rare = 'zor' + 'bivu'
        client = rare.capitalize()
        os.makedirs(self.d + '/quokka')
        with open(p, 'w') as h:
            json.dump({'version': 1, 'projects': [
                {'path': self.d + '/quokka', 'class': 'client'}]}, h)
        self.assertNotIn('quokka', self.run_cli('check')[1])
        self.assertIn('entry 1 protects: quokka',
                      self.run_cli('check', '--names')[1])
        for r in ('quokka', 'docs'):
            os.makedirs(f'{self.d}/clients/{r}')
        with open(p, 'w') as h:
            json.dump({'version': 1, 'projects': [
                {'path': self.d + '/clients', 'class': 'client',
                 'names': ['Zed']}]}, h)
        rc, out = self.run_cli('check')
        self.assertEqual((rc, 'quokka' in out), (1, False))
        self.assertIn('WARNING entry 1: 1 folder without a protected', out)
        self.assertIn('note entry 1: 1 folder with a usual name', out)
        self.assertIn('entry 1 leaves out: docs, quokka',
                      self.run_cli('check', '--names')[1])
        self.assertNotIn('variant', out)
        for names, n in (([f'Garage {client}'], 1), ([client], 0),
                         ([f'Garage {client}', rare], 0)):
            with open(p, 'w') as h:
                json.dump({'version': 1, 'projects': [
                    {'path': self.d + '/web', 'class': 'client',
                     'names': names}]}, h)
            os.makedirs(self.d + '/web', exist_ok=True)
            rc, out = self.run_cli('check')
            self.assertEqual((rc, 'note entry 1: 1 variant of its names not '
                              'protected' in out), (0, bool(n)), names)
            self.assertNotIn(rare[1:], out)
            self.assertEqual(f'entry 1 does not protect: {client}' in
                             self.run_cli('check', '--names')[1], bool(n))

    def test_clients_under_a_folder_with_a_name_of_its_own_are_told(self):
        self.run_cli('init')
        for r in ('quokka/contracts', 'docs'):
            os.makedirs(f'{self.d}/freelance/{r}')
        self.git('init', '-q', self.d + '/freelance/zebulon/web/app')
        with open(self.d + '/.claude/project-policy.json', 'w') as h:
            json.dump({'version': 1, 'projects': [
                {'path': self.d + '/freelance', 'class': 'client'}]}, h)
        rc, out = self.run_cli('check')
        self.assertEqual((rc, 'WARNING' in out), (0, False))
        self.assertIn('note entry 1: 3 folders covered by the name of the '
                      'entry only', out)
        self.assertIn('entry 1 leaves out: docs, quokka, zebulon',
                      self.run_cli('check', '--names')[1])
        self.assertEqual(self.run_cli('grant')[0], 2)


if __name__ == '__main__':
    unittest.main()
