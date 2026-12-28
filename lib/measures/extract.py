"""Numbers of one Claude Code transcript. No text and no private name leaves:
ids are salted hashes, projects are ids, names go through names.py."""
import datetime
import hashlib
import json
import os
import re

import names as N

FIELDS = {
    'req': '''mid sess agent atype proj scratch entry ts ver model reqmodel
        effort turneffort senteffort inp cr cc5 cc1h out think advn advin
        advcr advcc advout stop skill side src speed
        advmodel''',
    'tool': '''tid sess agent atype side ts end name cmd2 insize outsize err
        denial decision dsrc dreason pathh outh skill''',
    'event': 'sess agent side ts kind a b c d',
    'agent': '''agent sess atype effort model depth builtin nreq verdict
        advline outsize''',
    'report': '''agent sess at verdict eff adv err calls advat t0 t1 prompted
        blocker major minor''',
    'odd': 'ver what'}
FIELDS = {k: v.split() for k, v in FIELDS.items()}
KNOWN = set('''user assistant system attachment api-request api-request-blob
api-request-route api-request-shape data-flow-records data-flow-incomplete
queue-operation last-prompt session-owner atis-latch mode bridge-session
ai-title permission-mode call-started frame-link file-history-snapshot
file-history-delta tools-used artifact-autoreact-ledger agent-name
derived-from cost-state custom-title worktree-state artifact-comment-monitor
continued-in declined-call summary progress pr-link tag'''.split())
ENTRY = {'cli', 'sdk-cli', 'sdk-ts', 'sdk-py', 'claude-desktop'}
ADVLINE = re.compile(r'ADVISOR:\s*\**\s*(changed|no change|not called|'
                     r'skipped)[^\n]{0,14}', re.I)
EFFECT = re.compile(r'ADVISOR\W{0,6}(changed|no change|not called|skipped)',
                    re.I)
LOOSE = re.compile(r'\b(CONFORME|ECARTS(?:\((\d+)\))?|PASS|BLOCK(?:\(\d+\))?|'
                   r'DEGRADED|BLOCKER|MAJOR|MINOR|SOUND|ERROR)\b')
STRICT = re.compile(r'VERDICT\W{0,8}([A-Z]+(?:_[A-Z]+)*'
                    r'(?:\s*\(\s*\d+[^)]{0,20}\))?)')
CD = re.compile(r'^\s*(cd [^;&]+[;&]+\s*)+')


def stamp(s):
    try:
        t = datetime.datetime.fromisoformat(s.replace('Z', '+00:00'))
        return round(t.timestamp(), 1)
    except (AttributeError, ValueError):
        return None


def number(x, other=0):
    """A count or a duration: a value of another type could hold text."""
    return x if type(x) in (int, float) else other


def blocks(c):
    return [b for b in c if isinstance(b, dict)] if isinstance(c, list) \
        else []


def text_of(c):
    if isinstance(c, str):
        return c
    return '\n'.join(b.get('text') or '' for b in blocks(c)
                     if b.get('type') == 'text')


def size_of(c):
    if isinstance(c, str):
        return len(c)
    if not isinstance(c, list):
        return len(json.dumps(c)) if c else 0
    return sum(len(b.get('text') or '') if b.get('type') == 'text'
               else len(json.dumps(b.get('content') or ''))
               for b in blocks(c) if b.get('type') in ('text', 'tool_result'))


def first_word(cmd):
    w = re.split(r'[\s;|&(]+', CD.sub('', cmd or '').strip())[0]
    return N.pick(os.path.basename(w), N.WORDS) or N.OTHER


class Reader:
    """One transcript file. ids: value -> hash; project: folder -> id."""

    def __init__(self, path, ids, project, names):
        self.path, self.H, self.project = path, ids, project
        self.names = names
        self.rows = {k: [] for k in FIELDS}
        self.side = int('/subagents/' in path)
        self.meta = self.read_meta() if self.side else {}
        self.at = names.agent(str(self.meta.get('agentType') or '')) \
            if self.side else ''
        self.agent = ids(os.path.basename(path)[:-6]) if self.side else ''
        self.sent, self.reqs, self.tools = {}, {}, {}
        self.seen = False
        self.sess = self.last = self.handback = self.prose = ''
        self.span, self.calls = [None, None], [0, 0, 0, None]

    def read_meta(self):
        try:
            with open(self.path[:-6] + '.meta.json') as h:
                d = json.load(h)
            return d if isinstance(d, dict) else {}
        except (OSError, ValueError):
            return {}

    def lines(self):
        with open(self.path, errors='replace') as h:
            for line in h:
                try:
                    d = json.loads(line)
                except ValueError:
                    continue
                if isinstance(d, dict):
                    yield d

    def read(self):
        for d in self.lines():
            kind = d.get('type')
            self.seen = True
            try:
                self.record(kind, d)
            except (AttributeError, KeyError, TypeError, ValueError):
                self.odd(d, f'unreadable {kind}')
        return self.close()

    def odd(self, d, what):
        what = what if re.fullmatch(r'[a-z -]{1,60}', what) else 'unnamed'
        self.rows['odd'].append([N.shape(d.get('version'), N.VERSION), what])

    def record(self, kind, d):
        s = self.H(d.get('sessionId'))
        self.sess = self.sess or s
        if kind == 'api-request':
            p = d.get('params') or {}
            self.sent[d.get('id')] = (
                (p.get('output_config') or {}).get('effort') or '',
                d.get('querySource') or '')
        elif kind in ('assistant', 'user', 'system', 'attachment'):
            getattr(self, kind)(d, s, stamp(d.get('timestamp')))
        elif kind not in KNOWN:
            self.odd(d, f'record {kind}')

    def assistant(self, d, s, ts):
        m = d['message']
        if not isinstance(m.get('usage'), dict):
            self.odd(d, 'assistant without usage')
        r = self.request(d, m, s, ts)
        old = self.reqs.get(m.get('id'))
        if old is None or r[18] >= old[18]:
            if old:
                r[7] = old[7]
            self.reqs[m.get('id')] = r
        self.span = [self.span[0] or d.get('timestamp'), d.get('timestamp')]
        for b in blocks(m.get('content')):
            self.block(d, b, s, ts)

    def request(self, d, m, s, ts):
        u, cwd = m.get('usage') or {}, d.get('cwd') or ''
        sent, src = self.sent.get(d.get('requestRef'), ('', ''))
        cc = u.get('cache_creation') or {}
        pick, nm = N.pick, self.names
        return [
            self.H(m.get('id')), s, self.agent, self.at, self.project(cwd),
            int('/.cache/' in cwd or '/tmp' in cwd),
            pick(d.get('entrypoint'), ENTRY),
            ts, N.shape(d.get('version'), N.VERSION),
            N.shape(m.get('model'), N.MODEL),
            N.shape(d.get('requestedModel'), N.MODEL),
            *(N.shape(x, N.ENUM) for x in (d.get('effort'),
                                           d.get('perTurnEffort'), sent)),
            number(u.get('input_tokens')),
            number(u.get('cache_read_input_tokens')),
            number(cc.get('ephemeral_5m_input_tokens')),
            number(cc.get('ephemeral_1h_input_tokens')),
            number(u.get('output_tokens')),
            number((u.get('output_tokens_details') or {})
                   .get('thinking_tokens')),
            *advisor_usage(u), N.shape(m.get('stop_reason'), N.ENUM),
            nm.skill(d.get('attributionSkill')),
            int(self.side or bool(d.get('isSidechain'))), nm.source(src),
            pick(u.get('speed'), {'standard', 'fast'}), advisor_model(u)]

    def block(self, d, b, s, ts):
        kind = b.get('type')
        if kind in ('tool_use', 'server_tool_use'):
            self.tools[b.get('id')] = self.tool(d, b, s, ts)
            self.count(kind, b)
        elif kind == 'advisor_tool_result':
            code = (b.get('content') or {}).get('error_code')
            self.calls[2] += bool(code)
            self.event(s, ts, 'advisor', N.shape(code, N.ENUM) or 'ok',
                       self.at, self.names.skill(d.get('attributionSkill')),
                       self.H(b.get('tool_use_id')))
        elif kind == 'text':
            t = b.get('text') or ''
            self.last = t or self.last
            self.prose = t if len(t) > 200 else self.prose
            for a in () if self.side else ADVLINE.finditer(t):
                self.event(s, ts, 'advline', a.group(1).lower(), '',
                           self.names.skill(d.get('attributionSkill')), '')

    def count(self, kind, b):
        if kind == 'server_tool_use':
            if b.get('name') == 'advisor':
                self.calls[1] += 1
                self.calls[3] = self.calls[0]
            return
        self.calls[0] += 1
        if b.get('name') == 'SubagentHandback':
            said = [v for v in (b.get('input') or {}).values()
                    if isinstance(v, str)]
            self.handback = max(said, key=len, default='') or self.handback

    def tool(self, d, b, s, ts):
        i, n = b.get('input') or {}, b.get('name') or ''
        spot = '|'.join([i.get('file_path') or '', str(i.get('offset') or ''),
                         str(i.get('limit') or '')])
        return [self.H(b.get('id')), s, self.agent, self.at, self.side, ts,
                None, self.names.tool(n), self.detail(n, i),
                len(json.dumps(i)), 0, 0, '', '', '', '',
                self.H(spot) if n == 'Read' else '', '',
                self.names.skill(d.get('attributionSkill'))]

    def detail(self, n, i):
        if n == 'Bash':
            return first_word(i.get('command'))
        if n == 'mcp__model-router__route':
            e = f"effort={i['effort']}" if i.get('effort') else 'clear'
            return N.pick(i.get('phase') or e, N.PHASES)
        if n in ('Agent', 'Task'):
            return self.names.agent(i.get('subagent_type')
                                    or 'general-purpose')
        return self.names.skill(i.get('skill')) if n == 'Skill' else ''

    def user(self, d, s, ts):
        c = d['message'].get('content')
        results = [b for b in blocks(c) if b.get('type') == 'tool_result']
        for b in results:
            r = self.tools.get(b.get('tool_use_id'))
            if r:
                self.result(d, b, r, ts)
        self.event(s, ts, 'user', self.origin(d, text_of(c), bool(results)),
                   N.shape(d.get('promptSource'), N.ENUM), size_of(c),
                   int(bool(results)))

    def result(self, d, b, r, ts):
        x, p = b.get('content'), d.get('permissionDecision') or {}
        r[6], r[10], r[11] = ts, size_of(x), int(bool(b.get('is_error')))
        r[12:16] = [N.shape(v, N.ENUM) for v in (
            d.get('toolDenialKind'), p.get('decision'), p.get('source'),
            p.get('reasonType'))]
        r[17] = self.H(text_of(x))
        if r[7] == 'mcp__model-router__route':
            ok = text_of(x).startswith('routed')
            r[8] += '|routed' if ok else '|other'

    def origin(self, d, text, res):
        o = (d.get('origin') or {}).get('kind') or ''
        tests = (
            ('result', res and not text.strip()),
            ('skillbody', 'Base directory for this skill' in text),
            ('compactsummary', d.get('isCompactSummary')),
            ('notif', '<task-notification' in text
             or o == 'task-notification'),
            ('human', o == 'human'), ('peer', o in ('peer', 'coordinator')),
            ('meta', d.get('isMeta')), ('brief', self.side))
        return next((k for k, hit in tests if hit), 'other')

    def system(self, d, s, ts):
        c = d.get('compactMetadata') or {}
        if d.get('subtype') == 'compact_boundary':
            self.event(s, ts, 'compact', N.shape(c.get('trigger'), N.ENUM),
                       *(number(c.get(k), None) for k in (
                           'preTokens', 'postTokens', 'durationMs')))
        elif d.get('subtype') == 'turn_duration':
            self.event(s, ts, 'turn', *(number(d.get(k), None) for k in (
                'durationMs', 'messageCount',
                'pendingBackgroundAgentCount')), '')

    def attachment(self, d, s, ts):
        a = d.get('attachment') or {}
        k = N.shape(a.get('type'), N.ENUM)
        if k != 'deferred_tools_record':
            self.event(s, ts, 'attach', k, len(json.dumps(a)),
                       self.names.hook(a.get('hookName')), '')

    def event(self, s, ts, kind, *abcd):
        self.rows['event'].append([s, self.agent, self.side, ts, kind, *abcd])

    def close(self):
        self.rows['req'] = list(self.reqs.values())
        self.rows['tool'] = list(self.tools.values())
        if self.side and self.seen:
            self.rows['agent'].append(self.agent_row())
            self.rows['report'].append(self.report_row())
        return self.rows

    def agent_row(self):
        a = ADVLINE.search(self.last)
        m = re.search(r'VERDICT\W{0,6}([A-Z_]+(?:\(\d+\))?)', self.last)
        loose = {N.verdict(x.group(0)) for x in LOOSE.finditer(self.last)}
        g = self.meta.get
        return [self.agent, self.sess, self.at, N.shape(g('effort'), N.ENUM),
                N.shape(g('model'), N.ENUM), number(g('spawnDepth')),
                int(bool(g('isBuiltIn'))), len(self.reqs),
                N.verdict(m.group(1)) if m else '/'.join(sorted(loose))[:60],
                a.group(1).lower() if a else '', len(self.last)]

    def report_row(self):
        x = self.handback or self.prose
        v, a = STRICT.search(x), EFFECT.findall(x)
        sev = [len(re.findall(rf'(?m)^\W*(?:\d+\W+)?(?:\[|\*\*)?{k}\b', x))
               for k in ('BLOCKER', 'MAJOR', 'MINOR')]
        calls, adv, err, advat = self.calls
        return [self.agent, self.sess, self.at,
                N.verdict(v.group(1)) if v else '',
                a[-1].lower() if a else '', adv, err, calls, advat,
                stamp(self.span[0]), stamp(self.span[1]),
                x.count('advisor-prompted'), *sev]


def advisor_calls(u):
    return [i for i in u.get('iterations') or []
            if i.get('type') == 'advisor_message']


def advisor_model(u):
    """The one that served; two in one message have no common price."""
    said = {N.shape(i.get('model'), N.MODEL) or N.OTHER
            for i in advisor_calls(u)}
    return said.pop() if len(said) == 1 else N.OTHER if said else ''


def advisor_usage(u):
    it = advisor_calls(u)
    return [len(it), *(sum(number(i.get(k)) for i in it) for k in (
        'input_tokens', 'cache_read_input_tokens',
        'cache_creation_input_tokens', 'output_tokens'))]


def hasher(salt):
    def h(x):
        return hashlib.sha256((salt + str(x)).encode()).hexdigest()[:14] \
            if x else ''
    return h
