"""lib/measures on dummy transcripts. Every witness phrase stands where a
private value would: none may reach the store, the report or the output."""
import fcntl
import json
import os
import shutil
import signal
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

    def env(self, **more):
        return {'PATH': os.environ['PATH'], 'HOME': self.home, **more}

    def run_cli(self, *args, code=0, **more):
        env = self.env(**more)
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


    def aged(self, path, seconds):
        os.utime(path, (time.time() - seconds,) * 2)


    def stamp(self, name, age):
        p = f'{self.store}/{name}'
        with open(p, 'w') as h:
            h.write(str(int(time.time() - age)))
        self.aged(p, age)

    def logged(self):
        """PATH with a `nice` that keeps what a detached reading says."""
        d = self.tmp.name + '/bin'
        os.makedirs(d, exist_ok=True)
        with open(d + '/nice', 'w') as h:
            h.write(f'#!/bin/sh\necho >>"{d}/started"\n'
                    f'"$@" >>"{d}/said"\necho >>"{d}/ended"\n')
        os.chmod(d + '/nice', 0o700)
        return {'PATH': d + ':' + os.environ['PATH']}

    def lines(self, name):
        try:
            with open(f'{self.tmp.name}/bin/{name}') as h:
                return h.read().splitlines()
        except FileNotFoundError:
            return []

    def settled(self, at_least):
        """(detached runs, readings they made), once all have ended."""
        time.sleep(1)
        end = time.time() + 20
        while time.time() < end and not (
                at_least <= len(self.lines('started'))
                == len(self.lines('ended'))):
            time.sleep(.1)
        return (len(self.lines('started')),
                sum('files read' in x for x in self.lines('said')))

    def stopped_for(self, days):
        with open(self.store + '/last-read.json') as h:
            d = json.load(h)
        d['since'] = int(time.time() - days * 86400)
        with open(self.store + '/last-read.json', 'w') as h:
            json.dump(d, h)

    def elapse(self, days):
        """Time passes: every date the store keeps goes back by that much."""
        for name in ('last-auto', 'auto-launched', 'stale-said',
                     'unread-since'):
            try:
                with open(f'{self.store}/{name}') as h:
                    at = int(h.read())
            except FileNotFoundError:
                continue
            with open(f'{self.store}/{name}', 'w') as h:
                h.write(str(at - days * 86400))
        d = self.last_read()
        d.update({k: d[k] - days * 86400 for k in ('since', 'end')})
        with open(self.store + '/last-read.json', 'w') as h:
            json.dump(d, h)

    def failing_for(self, days):
        """No reading has succeeded since an attempt made that long ago."""
        self.stamp('unread-since', days * 86400)

    def collected(self):
        self.write('-x/s1.jsonl', self.reply())
        self.run_cli('collect')

    def spoil_store(self):
        with open(self.store + '/measures.sqlite', 'w') as h:
            h.write('not a database' * 100)

    def last_read(self):
        with open(self.store + '/last-read.json') as h:
            return json.load(h)

    def said_by(self, *args, **more):
        """Output of a verb, whatever its exit."""
        r = subprocess.run(['bash', f'{LIB}/measures.sh', *args],
                           env=self.env(**more), capture_output=True,
                           text=True)
        return r.returncode, r.stdout + r.stderr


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
                       env=self.env(), check=True)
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
        subprocess.run(['git', 'init', '-q', p], env=self.env(), check=True)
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

    def test_share_writes_nothing_while_a_reading_runs(self):
        self.collected()
        self.policy({'path': self.repo, 'class': 'personal'})
        with open(self.store + '/projects.json') as h:
            before = h.read()
        with open(self.store + '/lock', 'w') as h:
            fcntl.flock(h, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.assertEqual(self.run_cli('report', '--share'),
                             'another reading is running, nothing done\n')
            # a program reads the JSON: nothing but JSON on stdout
            self.assertEqual(
                self.run_cli('report', '--share', '--json', code=1), '')
            self.assertEqual(self.said,
                             'another reading is running, nothing done\n')
        with open(self.store + '/projects.json') as h:
            self.assertEqual(h.read(), before)
        self.assertEqual(self.report('--share')['sessions'], 1)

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

    def test_a_numeric_field_keeps_numbers_only(self):
        said = 'temoin phrase'
        counts = ('input_tokens', 'cache_read_input_tokens', 'output_tokens')
        advice = {'type': 'advisor_message', 'model': 'claude-opus-5-6',
                  **{k: said for k in counts}}
        self.write(
            '-x/s1.jsonl',
            self.reply(usage={
                **{k: said for k in counts}, 'cache_creation': {
                    'ephemeral_5m_input_tokens': said,
                    'ephemeral_1h_input_tokens': said},
                'output_tokens_details': {'thinking_tokens': said},
                'iterations': [advice]}),
            self.rec('system', subtype='compact_boundary', compactMetadata={
                'trigger': 'auto', 'preTokens': said, 'postTokens': [said],
                'durationMs': {said: 1}}),
            self.rec('system', subtype='compact_boundary', compactMetadata={
                'preTokens': 5000, 'postTokens': True, 'durationMs': 1.5}),
            self.rec('system', subtype='turn_duration', durationMs=said,
                     messageCount=said, pendingBackgroundAgentCount=said))
        p = self.write('-x/s1/subagents/agent-a1.jsonl',
                       self.reply(isSidechain=True))
        with open(p[:-6] + '.meta.json', 'w') as h:
            json.dump({'spawnDepth': said}, h)
        out = self.run_cli('collect')
        self.assertNotIn('unreadable assistant', out)
        with open(self.store + '/measures.sqlite', 'rb') as h:
            self.assertNotIn(b'temoin phrase', h.read())
        self.assertEqual(self.db('select depth from agent'), [(0,)])
        self.assertEqual(
            self.db("select b, c, d from event where kind = 'compact' "
                    'and b is not null'), [('5000', None, '1.5')])
        self.run_cli('report')

    def test_a_store_of_another_version_is_left_as_it_is(self):
        self.collected()
        self.assertEqual(self.db('pragma user_version'), [(1,)])
        self.mark(7)
        for verb in (('collect',), ('report',), ('purge', '--apply')):
            self.run_cli(*verb, code=1)
            self.assertIn('measures: the store is of version 7, this tool '
                          'reads version 1: update claude-config, or move '
                          'measures.sqlite aside and run measures.sh '
                          'collect\n', self.said)
        self.assertEqual(self.db('pragma user_version'), [(7,)])
        self.assertEqual(self.db('select count(*) from req_raw'), [(1,)])

    def test_a_store_without_a_mark_is_read_and_marked(self):
        self.collected()
        self.mark(0)
        self.assertEqual(self.report()['requetes'], 1)
        self.assertEqual(self.db('pragma user_version'), [(1,)])

    def mark(self, version):
        c = sqlite3.connect(self.store + '/measures.sqlite')
        c.execute(f'pragma user_version = {version}')
        c.close()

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

    def test_an_idle_machine_is_no_stopped_reading(self):
        self.collected()
        self.elapse(3)
        self.assertEqual(self.run_cli('banner'), '')
        # the reading a new session starts has not ended yet
        path = self.logged()
        with open(self.tmp.name + '/bin/nice', 'w') as h:
            h.write('#!/bin/sh\nexit 0\n')
        self.run_cli('auto', **path)
        self.assertEqual(self.run_cli('banner'), '')

    def test_readings_that_fail_are_told_once_a_day(self):
        self.collected()
        self.spoil_store()
        self.run_cli('collect', code=1)
        self.assertEqual(self.run_cli('banner'), '')
        self.elapse(3)
        self.run_cli('collect', code=1)
        self.assertIn('no reading for 2 days', self.run_cli('banner'))
        self.assertEqual(self.run_cli('banner'), '')
        self.elapse(1)
        self.assertIn('no reading for 2 days', self.run_cli('banner'))

    def test_a_reading_that_fails_before_its_lock_is_told(self):
        self.collected()
        path = self.logged()
        with open(self.tmp.name + '/bin/nice', 'w') as h:
            h.write('#!/bin/sh\nexit 1\n')
        self.run_cli('auto', **path)
        self.assertEqual(self.run_cli('banner'), '')
        self.elapse(3)
        self.run_cli('auto', **path)
        self.assertIn('no reading for 2 days', self.run_cli('banner'))

    def test_a_success_ends_the_count(self):
        self.collected()
        self.failing_for(3)
        self.run_cli('collect')
        self.assertEqual(self.run_cli('banner'), '')

    def test_the_banner_prints_two_lines_at_most(self):
        old = self.write('-x/s1.jsonl', self.reply())
        self.run_cli('collect')
        self.failing_for(3)
        self.aged(old, 9 * 86400)
        self.assertEqual(self.run_cli('banner').count('\n'), 2)

    def test_auto_waits_for_a_first_collect(self):
        old = self.write('-x/s1.jsonl', self.reply())
        self.assertEqual(self.run_cli('auto'), '')
        self.assertFalse(os.path.exists(self.store))
        self.aged(old, 9 * 86400)
        self.run_cli('banner')
        self.assertEqual(self.run_cli('auto', **self.logged()), '')
        self.assertEqual(self.settled(0), (0, 0))
        for f in ('measures.sqlite', 'last-auto'):
            self.assertFalse(os.path.exists(f'{self.store}/{f}'), f)

    def test_ten_auto_at_once_give_one_reading(self):
        self.collected()
        env = self.env(**self.logged())
        runs = [subprocess.Popen(['bash', f'{LIB}/measures.sh', 'auto'],
                                 env=env) for _ in range(10)]
        self.assertEqual([r.wait() for r in runs], [0] * 10)
        self.assertEqual(self.settled(1)[1], 1)

    def test_a_failed_reading_is_not_retried_before_12_hours(self):
        self.collected()
        self.spoil_store()
        self.aged(self.store + '/measures.sqlite', 90000)
        path = self.logged()
        self.run_cli('auto', **path)
        self.assertEqual(self.settled(1), (1, 0))
        self.run_cli('auto', **path)
        self.assertEqual(self.settled(1), (1, 0))

    def started_twice(self):
        """Two session starts in a row: the detached runs they made."""
        path = self.logged()
        self.run_cli('auto', **path)
        self.settled(1)
        self.run_cli('auto', **path)
        return self.settled(1)[0]

    def test_a_lock_that_cannot_be_written_waits_its_twelve_hours(self):
        self.collected()
        os.chmod(self.store + '/lock', 0o400)
        self.assertEqual(self.started_twice(), 1)
        self.assertIn('next automatic reading: after ',
                      self.run_cli('status'))

    def test_a_stamp_that_cannot_be_written_waits_its_twelve_hours(self):
        self.collected()
        # a folder where the reading wants its stamp
        os.mkdir(self.store + '/last-auto')
        self.assertEqual(self.started_twice(), 1)

    def test_a_folder_that_takes_no_new_file_starts_nothing(self):
        self.collected()
        with open(self.store + '/last-error', 'w'):
            pass
        os.chmod(self.store, 0o500)
        try:
            self.assertEqual(self.run_cli('auto', **self.logged()), '')
            self.assertEqual(self.settled(0), (0, 0))
        finally:
            os.chmod(self.store, 0o700)

    def test_a_reading_with_nothing_new_is_not_repeated(self):
        self.collected()
        self.aged(self.store + '/measures.sqlite', 90000)
        path = self.logged()
        self.run_cli('auto', **path)
        self.assertEqual(self.settled(1), (1, 1))
        self.run_cli('auto', **path)
        self.assertEqual(self.settled(1), (1, 1))
        self.stamp('last-auto', 13 * 3600)
        self.stamp('auto-launched', 13 * 3600)
        self.run_cli('auto', **path)
        self.assertEqual(self.settled(2), (2, 2))

    def test_collect_auto_tests_the_stamp_again(self):
        self.collected()
        self.assertIn('files read', self.run_cli('collect', '--auto'))
        self.assertNotIn('files read', self.run_cli('collect', '--auto'))
        self.stamp('last-auto', 13 * 3600)
        self.assertIn('files read', self.run_cli('collect', '--auto'))

    def test_a_manual_collect_always_runs(self):
        self.collected()
        self.run_cli('collect', '--auto')
        self.assertIn('files read', self.run_cli('collect'))
        self.assertIn('files read', self.run_cli('collect'))

    def test_only_what_changed_is_read(self):
        files = [self.write(f'-x/s{n}.jsonl', self.reply())
                 for n in range(3)]
        def first():
            return self.run_cli('collect').splitlines()[0]
        self.assertEqual(first(), '3 files read, 0 unreadable')
        self.assertEqual(first(), '0 files read, 0 unreadable')
        os.utime(files[1], (NOW, NOW))
        self.assertEqual(first(), '1 files read, 0 unreadable')


class Cost(Case):
    def test_a_reading_keeps_its_cost(self):
        self.write('-x/s1.jsonl', self.reply())
        before = int(time.time())
        self.run_cli('collect')
        d = self.last_read()
        self.assertEqual(
            os.stat(self.store + '/last-read.json').st_mode & 0o777, 0o600)
        self.assertEqual(sorted(d), ['cpu', 'end', 'peak', 'read', 'result',
                                     'since', 'store', 'unreadable', 'wall'])
        self.assertEqual((d['result'], d['read'], d['unreadable']),
                         ('ok', 1, 0))
        self.assertTrue(before <= d['end'] <= time.time())
        self.assertEqual(d['since'], d['end'])
        self.assertEqual(d['store'], os.path.getsize(
            self.store + '/measures.sqlite'))
        self.assertGreater(d['wall'], 0)
        self.assertGreater(d['cpu'], 0)
        self.assertGreater(d['peak'], 5_000_000)

    def test_status_without_a_store(self):
        out = self.run_cli('status')
        self.assertIn('no store yet', out)
        self.assertIn('late transcripts: 0', out)

    def test_status_tells_the_last_reading_and_the_next(self):
        old = self.write('-x/s1.jsonl', self.reply())
        self.run_cli('collect')
        self.aged(old, 9 * 86400)
        out = self.run_cli('status')
        self.assertRegex(
            out, r'last reading: \d{4}-\d\d-\d\d \d\d:\d\d, ok')
        self.assertRegex(out, r'cost: [\d.]+ s wall, [\d.]+ s CPU, '
                              r'peak \d+ MB')
        self.assertIn('files: 1 read, 0 unreadable', out)
        self.assertIn('next automatic reading: next session start', out)
        self.assertIn('late transcripts: 1', out)
        self.assertNotIn('last error', out)
        self.run_cli('collect', '--auto')
        self.assertRegex(self.run_cli('status'),
                         r'next automatic reading: after \d{4}-')

    def test_status_tells_the_last_error_without_a_path(self):
        self.write('-x/s1.jsonl', self.reply())
        self.run_cli('collect')
        self.spoil_store()
        self.run_cli('collect', code=1)
        out = self.run_cli('status')
        self.assertIn('last error: DatabaseError', out)
        for private in (self.tmp.name, 'temoin'):
            self.assertNotIn(private, out)


class Interrupted(Case):
    """A pool reading stopped while one file never ends (a named pipe)."""
    DRIVER = '''import signal, sys
sys.path.insert(0, sys.argv[1])
import cli
if sys.argv[3:] == ['nohup']:
    signal.signal(signal.SIGHUP, signal.SIG_IGN)
else:  # under nohup the suite itself hands an ignored HUP down
    signal.signal(signal.SIGHUP, signal.SIG_DFL)
cli.POOL_AT, cli.LIMIT = 2, int(sys.argv[2])
sys.exit(cli.main(['collect']))
'''

    def start(self, limit, *more):
        for n in range(10):
            self.write(f'-x/s{n}.jsonl',
                       *(self.reply() for _ in range(3)))
        self.stuck = self.home + '/.claude/projects/' + '-x/stuck.jsonl'
        os.mkfifo(self.stuck)
        with open(self.tmp.name + '/said', 'w') as out:
            run = subprocess.Popen(
                ['python3', '-I', '-c', self.DRIVER, LIB + '/measures',
                 str(limit), *more], env=self.env(), stdout=out,
                stderr=out,
                start_new_session=True)
        self.addCleanup(self.stop_group, run)
        return run

    def stop_group(self, run):
        try:
            os.killpg(run.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        run.wait()

    def stored(self):
        try:
            return self.db('select count(*) from files')[0][0]
        except sqlite3.Error:
            return 0

    def members(self, run):
        """Processes of the reading's group."""
        out = subprocess.run(['ps', '-A', '-o', 'pgid='], check=True,
                             capture_output=True, text=True).stdout
        return out.split().count(str(run.pid))

    def midway(self, limit, *more):
        """A reading with rows stored and its workers at work."""
        run = self.start(limit, *more)
        end = time.time() + 30
        while self.stored() < 8 and time.time() < end:
            time.sleep(.1)
        self.assertEqual(self.stored(), 8)
        # the parent and the resource tracker are two without a worker
        self.assertGreater(self.members(run), 2, 'no worker')
        return run

    def assert_no_child(self, run, within=5):
        end = time.time() + within
        while time.time() < end:
            try:
                os.killpg(run.pid, 0)
            except ProcessLookupError:
                return
            time.sleep(.1)
        self.fail('a child process survived')

    def by_file(self):
        out = {f: [] for f, in self.db('select file from files')}
        for t in ('req', 'tool', 'event', 'agent', 'report', 'odd'):
            for row in self.db(f'select * from {t}_raw'):
                out[row[0]].append((t, repr(row)))
        return {f: sorted(v) for f, v in out.items()}

    def read_whole(self):
        """The same files read at once, in a second store, same ids."""
        other, mine = self.tmp.name + '/other', self.store
        os.mkdir(other, 0o700)
        for f in ('salt', 'projects.json'):
            shutil.copy(f'{mine}/{f}', other)
        self.run_cli('collect', CLAUDE_MEASURES_DIR=other)
        self.store = other
        rows, self.store = self.by_file(), mine
        return rows

    def assert_resumes(self, run, result):
        run.wait(timeout=30)
        self.assert_no_child(run)
        with open(self.store + '/lock', 'w') as h:
            fcntl.flock(h, fcntl.LOCK_EX | fcntl.LOCK_NB)
        half = self.by_file()
        with open(self.store + '/last-read.json') as h:
            self.assertEqual(json.load(h)['result'], result)
        os.unlink(self.stuck)
        self.write('-x/stuck.jsonl', self.reply())
        self.run_cli('collect')
        resumed, whole = self.by_file(), self.read_whole()
        self.assertEqual(len(whole), 11)
        self.assertEqual(resumed, whole)
        self.assertEqual(half, {f: whole[f] for f in half})

    # TERM inside the write of the fifth file, its rows already inserted
    MID_WRITE = '''import os, signal, sys, time
sys.path.insert(0, sys.argv[1])
import cli, store
real, seen = store.replace, []
def last():
    os.kill(os.getpid(), signal.SIGTERM)
    time.sleep(1)
    yield
def replace(c, file, size, mtime, rows):
    seen.append(file)
    if len(seen) == 5:
        rows = {**rows, 'odd': last()}
    real(c, file, size, mtime, rows)
store.replace = replace
sys.exit(cli.main(['collect']))
'''

    def test_term_in_the_middle_of_a_write(self):
        for n in range(8):
            self.write(f'-x/s{n}.jsonl', self.reply(), self.reply())
        r = subprocess.run(['python3', '-I', '-c', self.MID_WRITE,
                            LIB + '/measures'], env=self.env(),
                           capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        half = self.by_file()
        self.assertEqual(len(half), 4)
        self.run_cli('collect')
        whole = self.read_whole()
        self.assertEqual(self.by_file(), whole)
        self.assertEqual(half, {f: whole[f] for f in half})

    def test_term_during_a_pool_reading(self):
        run = self.midway(600)
        run.send_signal(signal.SIGTERM)
        self.assert_resumes(run, 'interrupted')

    def test_hup_stops_a_reading_as_term_does(self):
        run = self.midway(600)
        run.send_signal(signal.SIGHUP)
        self.assert_resumes(run, 'interrupted')

    def test_hup_ignored_by_nohup_stays_ignored(self):
        run = self.midway(600, 'nohup')
        run.send_signal(signal.SIGHUP)
        time.sleep(1)
        self.assertIsNone(run.poll())

    def test_the_time_limit_during_a_pool_reading(self):
        run = self.midway(8)
        self.assert_resumes(run, 'time limit')

    def test_workers_leave_when_the_parent_is_killed(self):
        run = self.midway(600)
        run.kill()
        run.wait()
        self.assert_no_child(run, 10)

    def test_a_killed_first_reading_is_told(self):
        run = self.midway(600)
        run.kill()
        run.wait()
        self.assertIn('unfinished', self.run_cli('status'))
        self.assertEqual(self.run_cli('banner'), '')
        self.elapse(3)
        self.assertIn('no reading for 2 days', self.run_cli('banner'))

    def test_a_killed_reading_keeps_the_last_success(self):
        self.write('-x/old.jsonl', self.reply())
        self.run_cli('collect')
        self.stopped_for(1)
        since = self.last_read()['since']
        run = self.start(600)
        end = time.time() + 30
        while self.stored() < 9 and time.time() < end:
            time.sleep(.1)
        run.kill()
        run.wait()
        d = self.last_read()
        self.assertEqual((d['result'], d['since']), ('unfinished', since))


class Failures(Case):
    """A failed reading says the class of its error and nothing else."""
    PRIVATE = ('Traceback', 'temoin', LIB)

    def assert_one_line(self, text, kind):
        self.assertEqual(text, f'measures: failed ({kind})\n')
        for word in (*self.PRIVATE, self.tmp.name):
            self.assertNotIn(word, text)

    def test_the_error_file_of_auto_holds_one_line(self):
        self.store = self.home + '/temoin-projet'
        here = {'CLAUDE_MEASURES_DIR': self.store}
        self.policy()
        self.write('-temoin-projet/s1.jsonl', self.reply(
            {'type': 'text', 'text': 'temoin phrase'}))
        self.run_cli('collect', **here)
        self.spoil_store()
        self.run_cli('auto', **here, **self.logged())
        self.settled(1)
        with open(self.store + '/last-error') as h:
            self.assert_one_line(h.read(), 'DatabaseError')

    def test_an_error_in_a_pool_worker_says_its_class_only(self):
        self.policy()
        for n in range(3):
            self.write(f'-temoin-projet/s{n}.jsonl', self.reply())
        with open(self.tmp.name + '/boom.py', 'w') as h:
            h.write("import sys\n"
                    "def read_one(job):\n"
                    "    print('temoin phrase', job[0], file=sys.stderr,\n"
                    "          flush=True)\n"
                    "    raise RuntimeError('temoin phrase ' + job[0])\n")
        drv = ('import sys; sys.path[:0] = sys.argv[1:3]; import cli, boom; '
               'cli.POOL_AT, cli.read_one = 2, boom.read_one; '
               'sys.exit(cli.main(["collect"]))')
        r = subprocess.run(
            ['python3', '-I', '-c', drv, LIB + '/measures', self.tmp.name],
            env=self.env(), capture_output=True, text=True, timeout=60)
        self.assertEqual((r.returncode, r.stdout), (1, ''))
        self.assert_one_line(r.stderr, 'RuntimeError')
        self.assertEqual(self.last_read()['result'], 'RuntimeError')

    def test_the_usage_names_the_internal_verb(self):
        self.assertRegex(self.run_cli('-h'),
                         r'measures.sh known .*internal')


class Session(Case):
    def test_git_variables_of_the_session_do_not_stop_a_reading(self):
        """A session may carry GIT_DIR: it says nothing of the store."""
        self.collected()
        other = self.tmp.name + '/session'
        subprocess.run(['git', 'init', '-q', other], env=self.env(),
                       check=True)
        self.stamp('last-auto', 86400)
        self.run_cli('auto', GIT_DIR=other + '/.git', **self.logged())
        self.assertEqual(self.settled(1), (1, 1))


class Stamps(Case):
    """A time later than now (clock set ahead once) counts as due."""

    def test_a_future_stamp_does_not_hold_a_reading(self):
        self.collected()
        self.stamp('last-auto', -86400)
        self.assertIn('next session start', self.run_cli('status'))
        self.run_cli('auto', **self.logged())
        self.assertEqual(self.settled(1), (1, 1))
        self.stamp('last-auto', -86400)
        self.assertIn('files read', self.run_cli('collect', '--auto'))

    def test_a_future_date_does_not_hush_the_banner(self):
        self.collected()
        self.failing_for(-3)
        self.assertIn('no reading for 2 days', self.run_cli('banner'))
        self.stamp('stale-said', -86400)
        self.assertIn('no reading for 2 days', self.run_cli('banner'))


class Folder(Case):
    """The shell writes and starts only in a folder that is the user's own."""

    def late(self, rel):
        self.aged(self.write(rel, self.reply()), 9 * 86400)

    def assert_left_alone(self):
        self.late('-x/s9.jsonl')
        self.failing_for(3)
        before = sorted(os.listdir(self.store))
        self.assertIn('1 session(s)', self.run_cli('banner'))
        self.assertEqual(self.run_cli('auto', **self.logged()), '')
        self.assertEqual(self.settled(0), (0, 0))
        self.assertEqual(sorted(os.listdir(self.store)), before)

    def test_a_folder_open_to_others_is_left_alone(self):
        self.collected()
        for mode in (0o750, 0o705, 0o770):
            os.chmod(self.store, mode)
            code, out = self.said_by('status')
            self.assertEqual(code, 0, out)
            self.assertIn('must be yours alone', out)
        os.chmod(self.store, 0o755)
        self.assert_left_alone()

    def test_a_folder_inside_a_repository_is_left_alone(self):
        self.collected()
        subprocess.run(['git', 'init', '-q', self.home + '/.local/share'],
                       env=self.env(), check=True)
        self.assert_left_alone()
        code, out = self.said_by('status')
        self.assertEqual(code, 0, out)
        self.assertIn('inside a git repository', out)

    def test_a_mark_that_cannot_be_moved_leaves_no_file(self):
        self.collected()
        self.late('-x/s9.jsonl')
        d = self.tmp.name + '/nomv'
        os.mkdir(d)
        with open(d + '/mv', 'w') as h:
            h.write('#!/bin/sh\nexit 1\n')
        os.chmod(d + '/mv', 0o700)
        self.run_cli('banner', PATH=d + ':' + os.environ['PATH'])
        self.assertEqual(
            [f for f in os.listdir(self.store) if 'late' in f], [])

    def test_an_unreadable_mark_shows_the_line(self):
        self.late('-x/s1.jsonl')
        self.run_cli('banner')
        os.chmod(self.store + '/late-known', 0)
        self.assertIn('1 session(s)', self.run_cli('banner'))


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

    def late(self, rel):
        self.aged(self.write(rel, self.reply()), 9 * 86400)

    def test_a_known_delay_is_said_once(self):
        self.late('-x/s1.jsonl')
        self.assertIn('1 session(s)', self.run_cli('banner'))
        self.assertEqual(self.run_cli('banner'), '')
        known = self.store + '/late-known'
        self.assertEqual(os.stat(self.store).st_mode & 0o777, 0o700)
        self.assertEqual(os.stat(known).st_mode & 0o777, 0o600)
        with open(known) as h:
            self.assertEqual(h.read().split(), ['s1.jsonl'])
        self.assertFalse(os.path.exists(self.store + '/measures.sqlite'))
        self.assertIn('unknown: 1 sessions', self.run_cli('overdue'))
        self.assertIn('late transcripts: 1', self.run_cli('status'))

    def test_a_new_late_session_is_said_again(self):
        self.late('-x/s1.jsonl')
        self.run_cli('banner')
        self.late('-y/s2.jsonl')
        self.assertIn('2 session(s)', self.run_cli('banner'))
        self.assertEqual(self.run_cli('banner'), '')

    def test_the_mark_starts_no_python_once_the_folder_is_there(self):
        self.late('-x/s1.jsonl')
        self.run_cli('banner')
        self.late('-y/s2.jsonl')
        d = self.tmp.name + '/nopy'
        os.mkdir(d)
        with open(d + '/python3', 'w') as h:
            h.write('#!/bin/sh\nexit 1\n')
        os.chmod(d + '/python3', 0o700)
        path = {'PATH': d + ':' + os.environ['PATH']}
        self.assertIn('2 session(s)', self.run_cli('banner', **path))
        self.assertEqual(self.run_cli('banner', **path), '')
        mode = os.stat(self.store + '/late-known').st_mode & 0o777
        self.assertEqual(mode, 0o600)

    def test_an_sdk_session_says_and_marks_nothing(self):
        self.late('-x/s1.jsonl')
        sdk = {'CLAUDE_CODE_ENTRYPOINT': 'sdk-cli'}
        self.assertEqual(self.run_cli('banner', **sdk), '')
        self.assertFalse(os.path.exists(self.store))
        cli = {'CLAUDE_CODE_ENTRYPOINT': 'cli'}
        self.assertIn('1 session(s)', self.run_cli('banner', **cli))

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

    def shrunk(self, *args):
        """purge with a size limit that nothing fits under."""
        drv = ('import sys; sys.path.insert(0, sys.argv[1]); import cli; '
               'cli.KEEP_BYTES = 1; sys.exit(cli.main(sys.argv[2:]))')
        r = subprocess.run(
            ['python3', '-I', '-c', drv, LIB + '/measures', 'purge', *args],
            env=self.env(), capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        return r.stdout

    def test_purge_names_the_months_the_size_limit_would_drop(self):
        months = [time.time() - n * 86400 for n in (80, 45, 0)]
        for n, t in enumerate(months):
            self.write(f'-x/s{n}.jsonl', self.reply(t=t))
        self.run_cli('collect')
        gone = [time.strftime('%Y-%m', time.gmtime(t)) for t in months[:2]]
        said = self.shrunk()
        self.assertIn(f'over the size limit: {", ".join(gone)} would be '
                      'dropped', said)
        self.assertEqual(self.report()['requetes'], 3)
        self.assertIn(f'over the size limit: {", ".join(gone)} dropped',
                      self.shrunk('--apply'))
        self.assertEqual(self.report()['requetes'], 1)

    def test_purge_gives_way_to_a_reading(self):
        self.write('-x/s1.jsonl', self.reply(t=time.time() - 400 * 86400))
        self.run_cli('collect')
        with open(self.store + '/lock', 'w') as h:
            fcntl.flock(h, fcntl.LOCK_EX | fcntl.LOCK_NB)
            for args in (('purge',), ('purge', '--apply')):
                self.assertEqual(self.run_cli(*args),
                                 'another reading is running, nothing done\n')
        self.assertEqual(self.report()['requetes'], 1)


class Published(Case):
    """Names written in clear are the ones the repository tracks."""

    def add(self, root, rel, tracked=True):
        p = f'{root}/{rel}'
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, 'w') as h:
            h.write('x')
        if tracked:
            self.git(root, 'add', '--', rel)

    def git(self, root, *args):
        subprocess.run(['git', '-C', root, *args], env=self.env(),
                       check=True)

    def test_only_tracked_and_vendored_names(self):
        root = self.tmp.name + '/config'
        os.mkdir(root)
        self.git(root, 'init', '-q')
        self.add(root, 'agents/mine.md')
        self.add(root, 'skills/feat/SKILL.md')
        self.add(root, 'skills/pack-x/skills/linked')
        self.add(root, 'agents/temoin-agent.md', False)
        self.add(root, 'skills/temoin-skill/SKILL.md', False)
        self.add(root, 'skills/pack-temoin/skills/hidden/SKILL.md', False)
        drv = ('import sys; sys.path[:0] = sys.argv[1:3]; import names; '
               'n = names.Names(sys.argv[3]); '
               'print(*(n.skill(x) for x in sys.argv[4:])); '
               'print(n.agent("mine"), n.agent("temoin-agent"))')
        asked = ['feat', 'pack-x:linked', 'writing-plans', 'graphify',
                 'temoin-skill', 'pack-temoin:hidden']
        out = subprocess.run(
            ['python3', '-I', '-c', drv, LIB + '/measures', LIB, root,
             *asked], env=self.env(), check=True, capture_output=True,
            text=True).stdout.split('\n')
        self.assertEqual(out[0].split(), [*asked[:4], 'autre', 'autre'])
        self.assertEqual(out[1].split(), ['mine', 'autre'])


if __name__ == '__main__':
    unittest.main(verbosity=1)
