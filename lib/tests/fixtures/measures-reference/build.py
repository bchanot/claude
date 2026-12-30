"""build.py <home>: dummy transcripts under <home>/.claude/projects/, the
reference data of lib/tests/measures_reference_test.py. No clock and no random:
the same bytes at each run. Every project, id and sentence is invented."""
import datetime
import json
import os
import sys

# Only what the programs behind expected.json price as this tool does: no fast
# mode, no unknown model, Fable for every advisor call, and Haiku for prompts
# above 100,000 tokens only.
OPUS, SONNET = 'claude-opus-5-6', 'claude-sonnet-5-6'
HAIKU, FABLE = 'claude-haiku-5-5', 'claude-fable-5-2'
ROUTE = 'mcp__model-router__route'
HOUR = 3600

# day of December 2026, project, verifier verdicts, plan verdict, security
# verdict, waits for the user in seconds (main, agent), and what else happens
SESSIONS = (
    (8, 'alpha', ('ECARTS(2)', 'CONFORME'), 'CONCERNS', 'BLOCK(1)',
     (40, 25), 'compact advisor question'),
    (10, 'beta', ('ECARTS(1)', 'ECARTS(1)', 'CONFORME'), 'FATAL', 'PASS',
     (5400, 70), 'refusal fable'),
    (11, 'alpha', ('CONFORME',), 'SOLID', 'PASS', (90, 4500), 'copied'),
    (14, 'gamma', ('ECARTS(3)',), 'CONCERNS', 'BLOCK(2)', (300, 45),
     'compact question long'),
    (15, 'beta', ('ECARTS(1)', 'CONFORME'), 'SOLID', 'PASS', (65, 20),
     'advisor'),
    (17, 'alpha', ('CONFORME',), 'CONCERNS', 'PASS', (20, 15), 'streamed'),
    (18, 'gamma', ('ECARTS(2)', 'CONFORME'), 'SOLID', 'PASS', (7200, 35),
     'refusal advisor'),
    (21, 'beta', ('CONFORME',), 'FATAL', 'BLOCK(1)', (30, 3900), ''),
    (22, 'alpha', ('CONFORME',), 'SOLID', 'PASS', (25, 12),
     'compact advisor'),
    (23, 'gamma', ('ECARTS(1)', 'CONFORME'), 'CONCERNS', 'PASS', (4000, 50),
     'question fable'),
    (26, 'beta', ('CONFORME',), 'SOLID', 'BLOCK(1)', (55, 3700),
     'refusal'),
    (27, 'alpha', ('CONFORME',), 'SOLID', 'PASS', (15, 10), 'long cut'),
)


def stamp(day, second):
    """`second` counts from 08:00 UTC on that day of December 2026."""
    start = datetime.datetime(2026, 12, day, 8)
    at = start + datetime.timedelta(seconds=second)
    return at.strftime('%Y-%m-%dT%H:%M:%S.000Z')


def usage(tokens):
    """tokens: input, cache read, 5 minute write, 1 hour write, output."""
    inp, read, short, long, out = tokens
    return {'input_tokens': inp, 'cache_read_input_tokens': read,
            'cache_creation': {'ephemeral_5m_input_tokens': short,
                               'ephemeral_1h_input_tokens': long},
            'output_tokens': out,
            'output_tokens_details': {'thinking_tokens': out // 4}}


def use(tid, name, given):
    return {'type': 'tool_use', 'id': tid, 'name': name, 'input': given}


def words(text):
    return {'type': 'text', 'text': text}


class Log:
    """One transcript file: the main one, or one of a sub-agent."""

    def __init__(self, day, project, sid, agent=''):
        self.day, self.sid, self.agent = day, sid, agent
        self.cwd = '/srv/demo-' + project
        self.records, self.count = [], 0

    def add(self, kind, second, **more):
        self.records.append(dict(
            type=kind, sessionId=self.sid, version='2.1.358',
            timestamp=stamp(self.day, second), cwd=self.cwd,
            entrypoint='cli', isSidechain=bool(self.agent), **more))

    def reply(self, second, tokens, *content, model=OPUS, **more):
        self.count += 1
        mid = f'msg-{self.sid}-{self.agent or "main"}-{self.count}'
        self.add('assistant', second, message=dict(
            id=mid, model=model, usage=usage(tokens), content=list(content),
            stop_reason='tool_use'), **more)

    def result(self, second, tid, text, **more):
        block = dict(type='tool_result', tool_use_id=tid, content=text,
                     is_error='toolDenialKind' in more)
        self.add('user', second, message={'content': [block]}, **more)

    def approved(self, second, tid, source='user'):
        self.result(second, tid, 'done', permissionDecision=dict(
            decision='accept', source=source, reasonType='other'))


def opening(log, spec):
    """The request, a routed phase and a command the configuration lets
    through."""
    day = spec[0]
    log.add('user', 0, origin={'kind': 'human'}, promptSource='typed',
            message={'content': f'dummy request of day {day}'})
    log.add('api-request', 5, id='req-' + log.sid, querySource='sdk',
            params={'output_config': {'effort': 'high'}})
    log.reply(10, (900, 20000 + 100 * day, 3000, 500, 200 + day),
              use(log.sid + '-route', ROUTE, {'phase': 'implement'}),
              effort='high', requestRef='req-' + log.sid,
              attributionSkill='feat')
    log.result(11, log.sid + '-route', 'routed (dummy)')
    log.reply(20, (50, 24000, 800, 0, 90),
              use(log.sid + '-auto', 'Bash', {'command': 'ls'}))
    log.approved(21, log.sid + '-auto', 'config')


def commands(log, spec):
    """Two commands and an edit the user approves; the waits overlap."""
    wait = spec[5][0]
    one, two, edit = (f'{log.sid}-{n}' for n in ('one', 'two', 'edit'))
    log.reply(100, (80, 30000, 1200, 100, 300 + wait % 97),
              use(one, 'Bash', {'command': 'make test'}),
              use(two, 'Bash', {'command': 'git status'}),
              use(edit, 'Edit', {'file_path': '/srv/demo/a'}))
    log.approved(100 + wait, one)
    log.approved(100 + wait // 2 + 5, two)
    log.approved(100 + wait, edit)


def questions(log, spec):
    if 'question' in spec[6]:
        tid = log.sid + '-ask'
        log.reply(9000, (40, 31000, 500, 0, 120),
                  use(tid, 'AskUserQuestion', {'questions': ['a or b?']}))
        log.result(9060, tid, 'a')
    if 'refusal' in spec[6]:
        tid = log.sid + '-no'
        log.reply(9100, (30, 32000, 400, 0, 150),
                  use(tid, 'Write', {'file_path': '/srv/demo/b'}))
        log.result(9140, tid, 'refused by the user',
                   toolDenialKind='user-rejected')


def advised(log):
    """One advisor call: billed in the usage, seen in the content."""
    call = dict(type='advisor_message', model=FABLE, input_tokens=40000,
                cache_read_input_tokens=1000,
                cache_creation_input_tokens=200, output_tokens=700)
    log.reply(9200, (60, 33000, 600, 0, 180),
              dict(type='server_tool_use', id=log.sid + '-adv',
                   name='advisor', input={}),
              dict(type='advisor_tool_result', tool_use_id=log.sid + '-adv',
                   content={'type': 'advisor_result'}),
              words('ADVISOR: changed, dummy remark'))
    log.records[-1]['message']['usage']['iterations'] = [call]


def extras(log, spec):
    marks, day = spec[6], spec[0]
    if 'advisor' in marks:
        advised(log)
    if 'compact' in marks:
        log.add('system', 9300, subtype='compact_boundary',
                compactMetadata=dict(trigger='auto', preTokens=150000 + day,
                                     postTokens=20000, durationMs=9000))
    if 'fable' in marks:
        log.reply(9400, (500, 41000, 900, 0, 400), words('ok'), model=FABLE)


def closing(log):
    log.reply(9900, (20, 35000 + 10 * log.day, 300, 0, 250),
              words('dummy summary of the work'))
    log.add('system', 9910, subtype='turn_duration', durationMs=60000,
            messageCount=8, pendingBackgroundAgentCount=0)


def main_log(spec, sid):
    log = Log(spec[0], spec[1], sid)
    for step in (opening, commands, questions, extras):
        step(log, spec)
    closing(log)
    return log


def worker(spec, sid, name, start):
    """A general-purpose agent whose command waits for the user."""
    log = Log(spec[0], spec[1], sid, name)
    model = HAIKU if 'long' in spec[6] else SONNET
    size = 120000 if 'long' in spec[6] else 9000 + 50 * spec[0]
    tid = f'{sid}-{name}-cmd'
    log.reply(start, (size, 4000, 2000, 0, 300),
              use(tid, 'Bash', {'command': 'pytest'}), model=model)
    log.approved(start + spec[5][1], tid)
    log.reply(start + spec[5][1] + 10, (100, size, 500, 0, 400),
              words('dummy work done'), model=model)
    return log


def judge(spec, place, verdict, start):
    """A sub-agent that hands a verdict back. place: (session, name)."""
    log = Log(spec[0], spec[1], *place)
    day = spec[0]
    log.reply(start, (7000 + 30 * day + start % 100, 2000, 1500, 0, 100),
              words('reading'), model=SONNET)
    said = f'Dummy report.\nMINOR: one remark\nVERDICT: {verdict}\n'
    log.reply(start + 60, (200, 9000 + 20 * day, 700, 0, 500),
              use(f'{place[0]}-{place[1]}-back', 'SubagentHandback',
                  {'message': said}), model=OPUS)
    return log


def agents(spec, sid):
    """(kind, log) of each sub-agent of one session."""
    out = [('plan-challenger', judge(spec, (sid, 'plan'), spec[3], 30)),
           ('general-purpose', worker(spec, sid, 'work', 200))]
    if spec[5][1] > HOUR or 'compact' in spec[6]:
        out.append(('general-purpose', worker(spec, sid, 'side', 215)))
    out += [('verifier', judge(spec, (sid, f'check{i}'), v, 10000 + 200 * i))
            for i, v in enumerate(spec[2])]
    out.append(('security-auditor',
                judge(spec, (sid, 'secu'), spec[4], 11000)))
    return out


def scratch():
    """A session under a temporary folder: left out of the figures."""
    log = Log(16, 'scratch', 'demo-session-temp')
    log.cwd = '/tmp/demo-scratch'
    tid = log.sid + '-cmd'
    log.reply(10, (5000, 60000, 1000, 0, 800),
              use(tid, 'Bash', {'command': 'make test'}))
    log.approved(5000, tid)
    log.reply(5100, (100, 61000, 200, 0, 90), words('dummy scratch'))
    return log


def compact(record):
    """One line with no space, as Claude Code writes its transcripts."""
    return json.dumps(record, sort_keys=True, separators=(',', ':'))


def write(path, records, tail=''):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w', encoding='utf-8', newline='\n') as h:
        h.writelines(compact(r) + '\n' for r in records)
        h.write(tail)


def write_session(root, spec, sid):
    folder = f'{root}/-srv-demo-{spec[1]}'
    log = main_log(spec, sid)
    if 'streamed' in spec[6]:
        early = json.loads(json.dumps(log.records[2]))
        early['message']['usage']['output_tokens'] = 3
        log.records.insert(2, early)
    # a reply cut in the middle of its line: nothing of it counts
    tail = compact({'type': 'assistant'})[:-4] if 'cut' in spec[6] else ''
    write(f'{folder}/{sid}.jsonl', log.records, tail)
    if 'copied' in spec[6]:
        write(f'{folder}/{sid}-resumed.jsonl', log.records[:6])
    for kind, agent in agents(spec, sid):
        base = f'{folder}/{sid}/subagents/agent-{agent.agent}'
        write(base + '.jsonl', agent.records)
        meta = dict(agentType=kind, spawnDepth=1, model='sonnet',
                    description='dummy task')
        with open(base + '.meta.json', 'w', encoding='utf-8') as h:
            h.write(compact(meta))


def build(home):
    root = os.path.join(home, '.claude', 'projects')
    for n, spec in enumerate(SESSIONS, 1):
        write_session(root, spec, f'demo-session-{n:02d}')
    write(f'{root}/-tmp-demo-scratch/demo-session-temp.jsonl',
          scratch().records)


if __name__ == '__main__':
    if len(sys.argv) != 2:
        sys.exit('usage: build.py <home>')
    build(sys.argv[1])
