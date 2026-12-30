"""lib/measures on dummy transcripts. Every witness phrase stands where a
private value would: none may reach the store, the report or the output."""
import fcntl
import json
import os
import sqlite3
import subprocess
import tempfile
import time
import unittest

LIB = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WITNESS = ['temoin-projet', 'temoin-branche', 'temoin-skill', 'temoin-agent',
           'temoin_serveur', 'temoin-commande', 'temoin phrase',
           'temoin-fichier', 'TEMOIN_VERDICT', 'temoin-modele',
           'temoin-paquet', 'temoin-conseil']
NOW = 1_798_000_000  # 2026-12-23


def iso(t):
    return time.strftime('%Y-%m-%dT%H:%M:%S.000Z', time.gmtime(t))


class Case(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.home = os.path.join(self.tmp.name, 'home')
        # not a temporary folder: sessions run there are left out
        self.repo = '/srv/temoin-projet'
        self.store = os.path.join(self.home, '.local/share/claude-measures')
        os.makedirs(self.home)
        self.n = 0

    def tearDown(self):
        self.tmp.cleanup()

    def run_cli(self, *args, code=0):
        env = {'PATH': os.environ['PATH'], 'HOME': self.home}
        r = subprocess.run(['bash', f'{LIB}/measures.sh', *args], env=env,
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, code, r.stdout + r.stderr)
        self.said = r.stdout + r.stderr
        return r.stdout

    def report(self, *args):
        return json.loads(self.run_cli('report', '--json', *args))

    def db(self, q):
        c = sqlite3.connect(self.store + '/measures.sqlite')
        try:
            return c.execute(q).fetchall()
        finally:
            c.close()

    def policy(self, *projects):
        p = os.path.join(self.home, '.claude/project-policy.json')
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, 'w') as h:
            json.dump({'version': 1, 'projects': list(projects)}, h)
        os.chmod(p, 0o600)

    def rec(self, kind, t=NOW, **kw):
        return {'type': kind, 'sessionId': 's1', 'timestamp': iso(t),
                'version': '2.1.358', 'cwd': self.repo,
                'gitBranch': 'temoin-branche', **kw}

    def reply(self, *content, t=NOW, mid=None, model='claude-opus-5-6',
              usage=None, **kw):
        self.n += 1
        u = {'input_tokens': 100, 'cache_read_input_tokens': 1000,
             'cache_creation': {'ephemeral_5m_input_tokens': 10,
                                'ephemeral_1h_input_tokens': 20},
             'output_tokens': 50, **(usage or {})}
        return self.rec('assistant', t, message={
            'id': mid or f'm{self.n}', 'model': model, 'usage': u,
            'content': list(content)}, **kw)

    def use(self, name, i, tid='t1'):
        return {'type': 'tool_use', 'id': tid, 'name': name, 'input': i}

    def write(self, rel, *records):
        p = os.path.join(self.home, '.claude/projects', rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, 'w') as h:
            h.writelines(json.dumps(r) + '\n' for r in records)
        return p

    def rich(self):
        """One main transcript and one agent, witnesses everywhere."""
        text = {'type': 'text', 'text': 'temoin phrase ' * 20
                + 'VERDICT: TEMOIN_VERDICT(3) ADVISOR: changed temoin phrase'}
        self.write(
            '-x/s1.jsonl',
            self.rec('user', message={'content': 'temoin phrase'},
                     origin={'kind': 'human'}),
            self.reply(text, self.use('Bash', {
                'command': 'temoin-commande --x'}), attributionSkill='feat'),
            self.rec('user', message={'content': [{
                'type': 'tool_result', 'tool_use_id': 't1',
                'content': 'temoin phrase'}]}),
            self.reply(self.use('mcp__temoin_serveur__go', {'a': 1}, 't2'),
                       self.use('Skill', {'skill': 'temoin-skill'}, 't3'),
                       self.use('Agent', {'subagent_type': 'temoin-agent'},
                                't4'),
                       self.use('Read', {'file_path': '/temoin-fichier'},
                                't5'), requestedModel='temoin-modele',
                       attributionSkill='temoin-skill'),
            self.reply(attributionSkill='temoin-paquet:feat', usage={
                'iterations': [{'type': 'advisor_message', 'input_tokens': 1,
                                'model': 'temoin-conseil'}]}),
            self.rec('attachment', attachment={
                'type': 'hook_success', 'content': 'temoin phrase',
                'hookName': 'PreToolUse:mcp__temoin_serveur__go'}))
        p = self.write('-x/s1/subagents/agent-a1.jsonl',
                       self.reply(text, isSidechain=True))
        with open(p[:-6] + '.meta.json', 'w') as h:
            json.dump({'agentType': 'temoin-agent',
                       'description': 'temoin phrase'}, h)


class Privacy(Case):
    def assert_clean(self, blob, where):
        for w in WITNESS:
            self.assertNotIn(w.encode().lower(), blob.lower(),
                             f'{w} in {where}')

    def test_no_witness_leaves(self):
        self.rich()
        self.run_cli('collect')
        self.assert_clean(self.said.encode(), 'output')
        for f in ('measures.sqlite', 'salt'):
            with open(f'{self.store}/{f}', 'rb') as h:
                self.assert_clean(h.read(), f)
        self.run_cli('report')
        self.assert_clean(self.said.encode(), 'report')
        self.run_cli('overdue', '--days', '1')
        self.assert_clean(self.said.encode(), 'overdue')
        # the reader did look: rows are there, known names are kept
        self.assertEqual(self.db('select count(*) from tool')[0][0], 5)
        self.assertEqual(self.db("select distinct skill from req where "
                                 "skill<>'' order by 1"),
                         [('autre',), ('feat',)])
        self.assertIn(('Read',), self.db('select name from tool'))

    def test_files_are_private(self):
        self.rich()
        self.run_cli('collect')
        self.assertEqual(os.stat(self.store).st_mode & 0o777, 0o700)
        for f in ('measures.sqlite', 'salt', 'projects.json'):
            mode = os.stat(f'{self.store}/{f}').st_mode & 0o777
            self.assertEqual(mode, 0o600, f)

    def test_store_inside_a_repository_is_refused(self):
        os.makedirs(self.home + '/.local/share')
        subprocess.run(['git', 'init', '-q', self.home + '/.local/share'],
                       check=True)
        self.run_cli('collect', code=1)
        self.assertIn('inside a git repository', self.said)
        self.assertFalse(os.path.exists(self.store))


class Projects(Case):
    def ids(self):
        return {r[0] for r in self.db('select distinct proj from req')}

    def test_unlisted_and_client_get_a_random_id(self):
        self.write('-x/s1.jsonl', self.reply())
        self.run_cli('collect')
        first = self.ids().pop()
        self.assertRegex(first, r'^c-[0-9a-f]{12}$')
        self.policy({'path': self.repo, 'class': 'client'})
        self.write('-x/s2.jsonl', self.reply(t=NOW + 5))
        self.run_cli('collect')
        self.assertEqual(self.ids(), {first})
        with open(self.store + '/projects.json') as h:
            self.assertEqual(list(json.load(h).values()), [first])

    def real_repo(self, name):
        """A real folder: a temporary one, so only its id is judged."""
        p = f'{self.home}/{name}'
        os.makedirs(p + '/lib/deep')
        subprocess.run(['git', 'init', '-q', p], check=True)
        return p

    def test_a_subfolder_belongs_to_its_repository(self):
        mine = self.real_repo('mine')
        self.policy({'path': mine, 'class': 'personal'})
        rows = [self.reply() for _ in range(3)]
        for r, d in zip(rows, ('', '/lib', '/lib/deep')):
            r['cwd'] = mine + d
        self.write('-m/s1.jsonl', *rows)
        self.run_cli('collect')
        self.assertEqual([i[:2] for i in self.ids()], ['p-'])

    def test_a_project_that_changes_class(self):
        mine = '/srv/mine'
        a = self.reply()
        a['cwd'] = mine
        self.write('-m/s1.jsonl', a)
        self.run_cli('collect')
        self.assertEqual(self.report('--share')['sessions'], 0)
        self.policy({'path': mine, 'class': 'personal'})
        self.assertEqual(self.report('--share')['sessions'], 1)
        self.policy({'path': mine, 'class': 'client'})
        self.assertEqual(self.report('--share')['sessions'], 0)
        self.assertEqual([i[:2] for i in self.ids()], ['c-'])

    def test_personal_and_share(self):
        mine = '/srv/mine'
        self.policy({'path': mine, 'class': 'personal'})
        a, b = self.reply(), self.reply()
        a.update(cwd=mine, sessionId='s2')
        self.write('-m/s2.jsonl', a)
        self.write('-x/s1.jsonl', b)
        self.run_cli('collect')
        self.assertEqual(sorted(i[:2] for i in self.ids()), ['c-', 'p-'])
        self.assertEqual(self.report()['sessions'], 2)
        self.assertEqual(self.report('--share')['sessions'], 1)

    def test_a_session_that_touched_a_client_is_never_shared(self):
        mine = '/srv/mine'
        self.policy({'path': mine, 'class': 'personal'})
        a, b = self.reply(), self.reply()
        a['cwd'] = mine
        self.write('-m/s1.jsonl', a, b)
        self.run_cli('collect')
        self.assertEqual(self.report('--share')['sessions'], 0)


class Numbers(Case):
    def test_cost_and_context(self):
        self.write('-x/s1.jsonl', self.reply())
        self.run_cli('collect')
        r = self.report()
        want = (100 * 4 + 10 * 5 + 20 * 8 + 1000 * .2 + 50 * 20) / 1e6
        self.assertAlmostEqual(r['cout_notionnel'], want, 6)
        self.assertEqual(r['contexte_moyen_principal'], 1130)

    def test_one_message_in_two_files_counts_once(self):
        a = self.reply(mid='m')
        self.write('-x/s1.jsonl', a)
        self.write('-x/s2.jsonl', {**a, 'sessionId': 's2'})
        self.run_cli('collect')
        self.assertEqual(self.db('select count(*) from req')[0][0], 2)
        self.assertEqual(self.report()['requetes'], 1)

    def test_unknown_model_has_no_price(self):
        self.write('-x/s1.jsonl', self.reply(model='claude-opus-9'),
                   self.reply())
        self.run_cli('collect')
        r = self.report()
        self.assertEqual(r['requetes_sans_prix'], 1)
        self.assertIn('no price: claude-opus-9', self.said)
        self.assertLess(r['cout_notionnel'], .002)

    def test_the_advisor_has_the_price_of_its_model(self):
        def u(model):
            return {'input_tokens': 0, 'output_tokens': 0,
                    'cache_read_input_tokens': 0, 'cache_creation': {},
                    'iterations': [{'type': 'advisor_message', 'model': model,
                                    'input_tokens': 1000000}]}
        self.write('-x/s1.jsonl', self.reply(usage=u('claude-opus-5-6')))
        self.run_cli('collect')
        self.assertAlmostEqual(self.report()['cout_notionnel'], 4, 6)
        self.write('-x/s2.jsonl', self.reply(usage=u('claude-new-1')))
        self.run_cli('collect')
        r = self.report()
        self.assertAlmostEqual(r['cout_notionnel'], 4, 6)
        self.assertEqual(r['requetes_sans_prix'], 1)

    def test_haiku_long_prompt_and_fast_mode(self):
        u = {'input_tokens': 200000, 'output_tokens': 0,
             'cache_read_input_tokens': 0, 'cache_creation': {}}
        self.write('-x/s1.jsonl', self.reply(
            model='claude-haiku-5-5', usage=u), self.reply(
            model='claude-opus-5-6', usage={**u, 'speed': 'fast'}))
        self.run_cli('collect')
        self.assertAlmostEqual(self.report()['cout_notionnel'],
                               .2 * .5 + .2 * 8, 6)

    def test_split_by_effort_and_model(self):
        self.write('-x/s1.jsonl', self.reply(effort='high'),
                   self.reply(model='claude-sonnet-5-6'))
        self.run_cli('collect')
        out = self.run_cli('report', '--by', 'effort')
        self.assertRegex(out, r'(?m)^high +1 ')
        self.assertRegex(out, r'(?m)^inconnu +1 ')
        self.assertIn('claude-sonnet-5-6',
                      self.run_cli('report', '--by', 'model'))

    def test_reading_again_changes_nothing(self):
        self.rich()
        self.run_cli('collect')
        before = self.report()
        self.assertIn('0 files read', self.run_cli('collect'))
        p = self.home + '/.claude/projects/' + '-x/s1.jsonl'
        os.utime(p, (NOW, NOW))
        self.assertIn('1 files read', self.run_cli('collect'))
        self.assertEqual(self.report(), before)
        os.unlink(p)
        self.run_cli('collect')
        self.assertEqual(self.report(), before)

    def test_unknown_shape_is_reported(self):
        self.write('-x/s1.jsonl', self.rec('new-kind'), self.reply(),
                   self.rec('Temoin Phrase!'))
        out = self.run_cli('collect')
        self.assertIn('unknown shape: record new-kind (1, version 2.1.358)',
                      out)
        self.assertIn('unknown shape: unnamed', out)
        self.assertEqual(self.report()['requetes'], 1)

    def test_broken_lines_do_not_stop_the_reading(self):
        p = self.write('-x/s1.jsonl', self.reply())
        with open(p, 'a') as h:
            h.write('{"type":"assist\n[1]\nnull\n')
            h.write(json.dumps(self.rec('assistant', message=None)) + '\n')
        out = self.run_cli('collect')
        self.assertEqual(self.report()['requetes'], 1)
        self.assertIn('unreadable assistant', out)


class Auto(Case):
    def test_nothing_but_collect_creates_the_store(self):
        self.run_cli('report', code=1)
        self.assertIn('nothing collected yet', self.said)
        self.run_cli('purge', code=1)
        self.assertFalse(os.path.exists(self.store + '/measures.sqlite'))

    def test_a_second_reading_gives_way(self):
        self.write('-x/s1.jsonl', self.reply())
        self.run_cli('collect')
        with open(self.store + '/lock', 'w') as h:
            fcntl.flock(h, fcntl.LOCK_EX)
            self.assertIn('nothing done', self.run_cli('collect'))

    def test_the_banner_tells_when_the_readings_stopped(self):
        self.write('-x/s1.jsonl', self.reply())
        self.run_cli('collect')
        self.assertEqual(self.run_cli('banner'), '')
        os.utime(self.store + '/measures.sqlite',
                 (time.time() - 3 * 86400,) * 2)
        self.assertIn('no reading for 2 days', self.run_cli('banner'))

    def test_auto_waits_for_a_first_collect(self):
        self.write('-x/s1.jsonl', self.reply())
        self.assertEqual(self.run_cli('auto'), '')
        self.assertFalse(os.path.exists(self.store))

    def test_auto_reads_again_when_the_store_is_old(self):
        self.write('-x/s1.jsonl', self.reply())
        self.run_cli('collect')
        self.write('-x/s2.jsonl', self.reply())
        self.run_cli('auto')
        time.sleep(.5)
        self.assertEqual(self.report()['requetes'], 1)
        db = self.store + '/measures.sqlite'
        os.utime(db, (time.time() - 90000,) * 2)
        self.assertEqual(self.run_cli('auto'), '')
        for _ in range(100):
            if self.report()['requetes'] == 2:
                return
            time.sleep(.1)
        self.fail('the detached collect never landed')


class Retention(Case):
    def test_overdue_lists_and_deletes_nothing(self):
        old = self.write('-x/s1.jsonl', self.reply())
        new = self.write('-x/s2.jsonl', self.reply())
        os.utime(old, (time.time() - 9 * 86400,) * 2)
        out = self.run_cli('overdue')
        self.assertIn('unknown: 1 sessions older than 7 days, oldest 9', out)
        self.assertNotIn(old, out)
        self.assertIn(old, self.run_cli('overdue', '--paths'))
        self.assertTrue(os.path.exists(old) and os.path.exists(new))

    def test_old_agent_files_of_a_session_in_use_are_counted(self):
        self.write('-x/s1.jsonl', self.reply())
        a = self.write('-x/s1/subagents/agent-a1.jsonl', self.reply())
        os.utime(a, (time.time() - 20 * 86400,) * 2)
        out = self.run_cli('overdue')
        self.assertIn('unknown: 0 sessions', out)
        self.assertIn('agent files older than 7 days: 1', out)

    def test_the_banner_speaks_only_when_something_is_late(self):
        old = self.write('-x/s1.jsonl', self.reply())
        self.assertEqual(self.run_cli('banner'), '')
        os.utime(old, (time.time() - 9 * 86400,) * 2)
        out = self.run_cli('banner')
        self.assertIn('1 session(s) older than 7 days', out)
        self.assertEqual(out.count('\n'), 1)
        self.assertNotIn('s1', out)

    def test_purge_lists_then_applies(self):
        now = time.time()
        self.write('-x/s1.jsonl', self.reply(t=now - 400 * 86400))
        self.write('-x/s2.jsonl', self.reply(t=now))
        keep = self.store + '/mine.txt'
        self.run_cli('collect')
        with open(keep, 'w') as h:
            h.write('x')
        self.assertIn('1 rows older', self.run_cli('purge'))
        self.assertEqual(self.report()['requetes'], 2)
        self.run_cli('purge', '--apply')
        self.assertEqual(self.report()['requetes'], 1)
        self.assertTrue(os.path.exists(keep))
        self.assertTrue(os.path.exists(
            self.home + '/.claude/projects/' + '-x/s1.jsonl'))


if __name__ == '__main__':
    unittest.main(verbosity=1)
