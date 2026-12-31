"""Decides whether a call may leave for another provider.

Two questions, apart: what does this call reach (find_calls, find_tool), and
does the project allow it (Policy). Text that only names a provider is not a
call. What cannot be read once a provider is recognised is refused."""
import functools
import json
import os
import re
import urllib.parse

import given
import outgoing
import project_policy
import questions
import runs
import shell
import values

HERE = os.path.dirname(os.path.abspath(__file__))
HARMLESS = {'--version', '-V', '-v', '--help', '-h', 'help', 'version'}
# subcommands that send no content, whatever follows them
ACCOUNT = {'completion', 'login', 'logout', 'whoami'}
# `PYTHONPATH=a:b` names each folder of its list
PATH_LIST = re.compile(r'[A-Za-z_]*PATH\+?=')
# what runs a script of a tool: `bun run <path>`
SCRIPT_RUNNERS = {'bun', 'deno', 'node', 'tsx'}
# what follows a program given to an unknown one, when it is used as one;
# the subcommands of the catalogue come on top
USES = {'exec', 'e', 'review', 'resume', 'run', 'chat', '-p', '-m', '-i',
        '--model', '--prompt', '--message', '--print', '--yes', '--full-auto',
        '--yolo', '--sandbox', '--search'}
# `-C` means something else for these; for every other program it is a folder
NO_C_FOLDER = {'grep', 'egrep', 'fgrep', 'rg', 'ag', 'diff', 'ps', 'ls',
               'curl'}
NO_C_GIT = {'diff', 'log', 'show', 'blame'}
# git's own options that take the next word, before the subcommand
GIT_VALUED = {'-C', '-c', '--git-dir', '--work-tree', '--namespace',
              '--exec-path', '--config-env'}
FOLDER_FLAGS = {'--cd', '--add-dir', '--include-directories'}
FETCHERS = {'curl', 'wget', 'http', 'https', 'xh', 'httpie'}
INTERPRETERS = re.compile(r'(python[\d.]*|node|bun|deno|ruby|perl|php)$')
# the only programs that may name the private list; default deny
READERS = set('''cat grep rg jq ls stat head tail wc diff test [ [[ echo
printf realpath readlink sha256sum md5sum cmp'''.split())
GIT_READS = set('diff log show status grep blame add commit'.split())
# these may name the list in their message, nowhere else
GIT_MESSAGES = {'merge', 'tag'}
GIT_ACTIONS = ('--output', '--ext-diff', '--open-files-in-pager',
               '--textconv')
GH_PROSE = {'pr', 'issue', 'release'}
# an option, `@` or `<` before a path
PREFIX = re.compile(r'^(-{0,2}[\w-]+=|-\w(?=[@</~$.]))?[@<]*')
DELIMITING = {'cut', 'tr', 'sed', 'awk', 'sort', 'paste', 'column'}
ACTIONS = ('-delete', '-exec', '-ok', '-fprint', '-fls')
# their arguments are text or names, never a program they start
PLAIN = set('''[ [[ apt awk basename brew cat cd cmp cp command diff
dirname du echo false file gh git grep hash head jq kill less ls make man
md5sum mkdir mv pgrep pip pip3 pkill printf pytest read readlink realpath
rg rm sed sha256sum shellcheck sort stat tail tee test touch true type uv wc
which'''.split())
# labels of a host that any site carries: no name is read there in capitals
SHARED = project_policy.GENERIC | {'cdn', 'dev', 'mail'}
# second level of a country's suffix, as in `example.co.uk`
SECOND = set('ac asso co com edu gob gouv gov mil ne net nom or org tm'.split())
# the private list, its name whole or cut by a brace or a glob after the dot
LIST = re.compile(r'project-policy\.(json|[\w.-]*[{*?\[])')
LAUNCHERS = {'deepseek-delegate.sh': 'deepseek', 'provider.sh': ''}
# -m alone or last of a group of python's flags, and its options with a value
MODULE_FLAG = re.compile(r'-[bBdEhiIOPqsSuvVx]*m(.*)', re.S)
PYTHON_VALUED = ('-W', '-X', '--check-hash-based-pycs')
AWS_VALUED = {'--region', '--profile', '--output', '--endpoint-url', '--query',
              '--ca-bundle', '--color', '--cli-read-timeout',
              '--cli-connect-timeout', '--cli-binary-format'}


def catalog():
    with open(os.path.join(HERE, 'catalog.json'), encoding='utf-8') as h:
        return json.load(h)


class Call:
    def __init__(self, provider, family, text='', also=''):
        """also: a second text of a question, read like the first one."""
        self.provider, self.family = provider, family
        self.text, self.also = text, also


def cited(c, called=()):
    """Words of a command that may name a file. called: the words from the
    program on, when that program is a call, its own path being no
    content."""
    skip = len(c.words) - len(called) if called else -1
    named = [w for k, w in enumerate(c.words) if k != skip]
    return [p for w in named + c.reads for p in listed_paths(w)
            if len(p) < 400]


def listed_paths(word):
    m = PATH_LIST.match(word)
    return word[m.end():].split(':') if m else [word]


def script_of(words, programs):
    """`bun [run] <path of a tool of gstack>` is that tool."""
    if os.path.basename(words[0]) not in SCRIPT_RUNNERS:
        return words
    k = next((k for k, w in enumerate(words)
              if k and w != 'run' and not w.startswith('-')), 0)
    name = os.path.basename(words[k]).removesuffix('.ts')
    tool = k and name in programs and name.startswith('gstack-')
    return [name, *words[k + 1:]] if tool else words


def harmless(words, fed):
    """Whether what follows the program sends nothing. fed: something is
    piped or redirected into it."""
    return len(words) > 1 and (words[1] in ACCOUNT and not fed
                               or len(words) == 2 and words[1] in HARMLESS)


def c_ends(words, prog):
    """The place from which `-C` is no folder for this program."""
    if prog in NO_C_FOLDER:
        return 0
    if prog != 'git':
        return len(words)
    k = 1
    while k < len(words) and words[k].startswith('-'):
        k += 2 if words[k] in GIT_VALUED else 1
    return k if ''.join(words[k:k + 1]) in NO_C_GIT else len(words)


def folders_given(words):
    """The folders these words move to, or hand to the program."""
    prog = os.path.basename(words[0])
    if prog in ('cd', 'pushd') and len(words) > 1:
        yield words[-1]
    ends = c_ends(words, prog)
    for k, w in enumerate(words):
        if w in FOLDER_FLAGS or w == '-C' and k < ends:
            yield from words[k + 1:k + 2]
        elif w.startswith('-C') and len(w) > 2 and k < ends and prog != 'git':
            yield w[2:]


def takes_prose(words):
    """`gh pr|issue|release`, and our memory.sh, run directly or as the first
    word after a shell."""
    prog, rest = os.path.basename(words[0]), words[1:]
    while prog == 'gh' and rest and rest[0].startswith(('-R', '--repo')):
        rest = rest[2 if rest[0] in ('-R', '--repo') else 1:]
    first = ''.join(rest[:1])
    if prog in shell.SHELLS:
        return os.path.basename(first) == 'memory.sh'
    return prog == 'memory.sh' or prog == 'gh' and first in GH_PROSE


def names_list(word, prose):
    """Whether a word holding the list's name may be a path to it. In prose
    a sentence is not: white space, and no path at its start."""
    if not LIST.search(word):
        return False
    said = PREFIX.sub('', word)
    return not prose or not re.search(r'\s', said) \
        or said.startswith(('/', '~', '$', '.'))


def git_acts(word, sub):
    """An option of a subcommand that writes a file or starts a program; git
    takes any beginning of a long one."""
    name = word.split('=')[0]
    if sub in ('log', 'diff', 'show') and re.match('-[SG]', name):
        return False  # what is searched for is glued to it
    if not name.startswith('--'):
        return bool(re.match(r'-[a-zA-Z0-9]*[oO]', name))
    return len(name) > 2 and any(o.startswith(name) for o in GIT_ACTIONS)


def only_message(words):
    """Whether every word holding the list's name is the text of -m."""
    return all(re.match(r'--message=|-[a-z]*m', w)
               or re.fullmatch(r'--message|-[a-z]*m', words[k - 1])
               for k, w in enumerate(words) if LIST.search(w))


def git_reads(words, front):
    """`git [-C <dir>] <read>`, and no more: no other option before the
    subcommand, no variable set in front, nothing that writes or runs."""
    rest = words[1:]
    while rest[:1] == ['-C']:
        rest = rest[2:]
    sub = ''.join(rest[:1])
    reads = sub in GIT_READS or sub in GIT_MESSAGES and only_message(rest)
    return not any(map(shell.ASSIGN.match, front)) \
        and reads and not any(git_acts(w, sub) for w in rest)


def in_c_text(words):
    """`<shell> -c <text>`, the list named in the text alone, which is judged
    by its own commands."""
    return shell.c_flag(words) == 1 and not any(
        LIST.search(w) for j, w in enumerate(words) if j not in (0, 2))


def only_reads(prog, words, front):
    """Whether a command that names the private list only reads it. front:
    the words before the program."""
    if prog == 'find':
        return not any(w.startswith(ACTIONS) for w in words[1:])
    if prog == 'git':
        return git_reads(words, front)
    if prog in shell.SHELLS:
        return in_c_text(words)
    return prog in READERS


def owners(keys, name, default):
    """A key may serve several providers; an unknown variable stays."""
    said = keys.get(name, default)
    return said if isinstance(said, list) else [said]


def dropped(cat, provider, names):
    """Of the variables named, those the launcher keeps from the command of
    this provider: the keys of others, and AWS_* unless it is bedrock."""
    return {k for k in names
            if provider != 'bedrock' and k.startswith('AWS_')
            or provider not in owners(cat['keys'], k, provider)}


def own_module(words):
    """(place, attached module) of the interpreter's own -m: among its
    options, before its first operand. (0, '') when it has none."""
    k = 1
    while k < len(words) and words[k][:1] == '-' \
            and words[k] not in ('-', '--'):
        m = MODULE_FLAG.fullmatch(words[k])
        if m:
            return k, m.group(1)
        k += 2 if words[k] in PYTHON_VALUED else 1
    return 0, ''


def as_module(words, programs):
    """`python -m graphify ...` and `-mgraphify` are graphify; the same for
    every program of the catalogue."""
    k, module = own_module(words)
    if k:
        rest = words[k + 1:]
        name = (module or ''.join(rest[:1])).split('.')[0]
        if name == 'graphify' or name in programs:
            return [name, *(rest if module else rest[1:])]
    return words


def named_program(word):
    """The program a word handed to a wrapper names; another relative path
    names none (`pytest tests/llm`)."""
    plain = '/' not in word or 'bin/' in word \
        or word.startswith(('/', '~', '$', './', '../'))
    return os.path.basename(word) if plain else ''


def client_inside(entries, folder, root):
    """A client folder listed inside a repository wins over it."""
    here = os.path.realpath(folder) + '/'
    below = [e['path'] for e in entries if e['class'] == 'client'
             and e['path'].startswith(root.rstrip('/') + '/')
             and here.startswith(e['path'] + '/')]
    return max(below, key=len, default=root)


def operation(words, services):
    """What is asked of one of these services of `aws`, '' for nothing: the
    first word after it, global options and their values apart."""
    k = next((k for k, w in enumerate(words) if w in services), len(words))
    rest = words[k + 1:]
    while rest and rest[0].startswith('-'):
        rest = rest[2 if rest[0] in AWS_VALUED else 1:]
    return ''.join(rest[:1])


def graphify_command(words, known):
    """The command word of graphify: the first known one, so that an option
    and its value do not hide it; else the first that can be it."""
    maybe = []
    for k, w in enumerate(words[1:], 1):
        if w.startswith('-') or words[k - 1] == '--backend':
            continue
        maybe.append(w)
        before = words[k - 1]
        if not before.startswith('-') or '=' in before:
            break
    return next((w for w in maybe if w in known), ''.join(maybe[:1]))


class Finder:
    """Calls of a shell command. env: names of the variables visible to it."""

    def __init__(self, cat, env):
        self.cat, self.env = cat, set(env)
        # of the command being read: fed by a pipe, variables from a file
        self.fed, self.loaded = False, False
        self.calls, self.dirs, self.edits_list = [], [], False
        self.paths, self.here, self.design = [], set(), False
        # words of a `cd`, paths a text names, words of a program that
        # takes `/` for a delimiter
        self.moves, self.said, self.delimited = [], [], []
        self.given_on = given.Given(
            [(host_pattern(h), p) for h, p in cat['hosts'].items()])

    def read(self, text, known=None):
        commands = shell.split(text, known)
        return self.judge(commands, text) \
            if known is None or known.used else self

    def judge(self, commands, text):
        self.here = values.roots(
            text, [shell.bare(c.words) for c in commands])
        self.design = self.cat['programs']['design']['path'] in text
        for c in commands:
            self.one(c)
        return self

    @property
    def quoted(self):
        """What the texts of the reading name, once it calls a model, or a
        name whose family is not known: a prompt may be written by any
        command of it."""
        model = any(c.family in ('model', None) for c in self.calls)
        return self.said if model else []

    def one(self, c):
        # '' stands for the program: every other word may be a text
        self.said += outgoing.named_files(['', *c.words], c.bodies)
        words = shell.bare(c.words)
        names = {w.split('=')[0] for w in c.words if shell.ASSIGN.match(w)}
        if any(map(LIST.search, c.writes)):
            self.edits_list = True
        self.addresses(c, words)
        if not words:
            self.paths += cited(c)
            return
        prog = os.path.basename(words[0])
        self.fed = bool(c.fed or c.reads or c.bodies)
        self.loaded = given.from_file(c.words)
        if INTERPRETERS.match(prog) and any(map(LIST.search, c.bodies)):
            self.edits_list = True
        prose = takes_prose(words)
        front = c.words[:len(c.words) - len(words)]
        if any(names_list(w, prose) for w in words[1:]) \
                and not only_reads(prog, words, front):
            self.edits_list = True
        self.launcher(words)
        if prog == 'find':
            self.paths += cited(c)
            return self.find(words)
        self.direct(c, prog, words, names)
        if words[0] == '$()' and '-c' in words:
            prog = 'python3'  # "$(cat .graphify_python) -c": an interpreter
        self.carried(prog, words, c)

    def addresses(self, c, words):
        """A provider's address given by an assignment counts as a call."""
        front = c.words[:len(c.words) - len(words)] if words else c.words
        for p in self.given_on.read(front, words):
            self.calls.append(Call(p, 'model', ''))

    def carried(self, prog, words, c):
        """The address a request leaving with this command goes to."""
        if prog in FETCHERS or INTERPRETERS.match(prog):
            # curl can take its address from what is piped to it
            piped = [runs.written(shell.bare(c.fed))] \
                if prog == 'curl' else []
            self.network(prog, words, c.bodies + piped)

    def direct(self, c, prog, words, names):
        """The call of the command itself, then the paths it names."""
        run = self.started(prog, words)
        self.dirs += folders_given(run)
        before = len(self.calls)
        self.program(prog, run, names)
        named = cited(c, run if len(self.calls) > before else ())
        if prog in ('cd', 'pushd'):
            self.moves += named
        elif prog in DELIMITING:
            self.delimited += named
        else:
            self.paths += named

    def find(self, words):
        """Each command that -exec starts, up to its `;` or `+`."""
        begin = None
        for k, w in enumerate([*words, ';']):
            if w in ('-exec', '-execdir', '-ok', '-okdir', ';', '+'):
                if begin is not None:
                    self.given(words[begin:k])
                begin = k + 1 if w.startswith('-') else None

    def started(self, prog, words):
        """What an unknown program is given to start: a shell function such
        as `_with_timeout 330 codex exec` hides nothing."""
        if self.loaded and prog in given.LOADERS:
            k = next((k for k, w in enumerate(words)
                      if os.path.basename(w) == 'graphify'), 0)
            if k:
                return words[k:]
        if prog in PLAIN or prog in self.cat['programs'] or prog == 'graphify' \
                or INTERPRETERS.match(prog) or prog in shell.SHELLS \
                or prog in runs.TERMINALS:
            return words
        rest = shell.after_options(words[1:])
        inner = named_program(rest[0]) if rest else ''
        return rest if inner in self.cat['programs'] and inner != 'design' \
            and self.used(rest) else words

    def used(self, words):
        """Whether what follows a program's name shows that it is run: a
        subcommand or an option of a use, a prompt, or something fed."""
        rules = self.cat['programs'].values()
        subcommands = {w for r in rules for w in r.get('calls', [])}
        return self.fed \
            or bool((USES | subcommands).intersection(words[1:])) \
            or any(re.search(r'\s', w) for w in words[1:])

    def launcher(self, words):
        """Our own launchers check too, but only see their own folder."""
        for k, w in enumerate(words[:2]):
            name = os.path.basename(w)
            if name in LAUNCHERS and words[k + 1:k + 2] == ['run']:
                p = LAUNCHERS[name] or ''.join(words[k + 2:k + 3])
                self.calls.append(Call(p, family_of(self.cat, p)))
                if '--' in words:
                    self.launched(name, p, words[words.index('--') + 1:])

    def launched(self, name, provider, words):
        """The command after `--`, with the variables it will be given."""
        outer = self.env
        if name == 'provider.sh':
            self.env = outer - dropped(self.cat, provider, outer)
        self.given(words)
        self.env = outer

    def given(self, words):
        """A command held as a list of words: what `run` starts."""
        c = shell.Command()
        c.words = list(words)
        out = [c]
        shell.Splitter('', out).inner(c)
        path = self.cat['programs']['design']['path']
        self.design = self.design or any(path in w for w in words)
        for c in out:
            self.one(c)
        return self

    def program(self, prog, words, names):
        if INTERPRETERS.match(prog) or words[0].startswith('$'):
            words = as_module(words, self.cat['programs'])
        words = script_of(words, self.cat['programs'])
        prog = os.path.basename(words[0]) or prog
        package = re.sub(r'(?<=.)@[^/@]*$', '', words[0])
        prog = self.cat['packages'].get(package, prog)
        if prog.removesuffix('.ts') in self.cat['programs']:
            prog = prog.removesuffix('.ts')
        if self.design and re.fullmatch(r'\$\{?_?D\}?', words[0]):
            prog = 'design'
        elif prog == 'design' and \
                self.cat['programs']['design']['path'] not in words[0]:
            return
        if prog == 'graphify':
            return self.graphify(words, names)
        rule = self.cat['programs'].get(prog)
        if rule and 'same' in rule:
            rule = self.cat['programs'][rule['same']]
        if rule:
            self.apply(rule, words)

    def apply(self, rule, words):
        text = '\n'.join(words[1:])
        # a model name holds no white space, a prompt does
        if 'only' in rule and not any(
                re.search(rule['only'], w) for w in words[1:]
                if not re.search(r'\s', w)):
            return
        if 'services' in rule:
            asked = operation(words, rule['services'])
            if asked and '--help' not in words \
                    and not re.fullmatch(rule['reads'], asked):
                self.calls.append(
                    Call(rule['provider'], rule['family'], text))
            return
        said = [w for w in words[1:] if not w.startswith('-')]
        if 'calls' in rule:
            return self.subcommand(rule, said, text)
        if ''.join(said[:1]) not in rule.get('open', []) \
                and '--help' not in words \
                and not harmless(words, self.fed) \
                and ''.join(words[1:2]) not in rule.get('free_first', []):
            self.calls.append(Call(rule['provider'], rule['family'], text))

    def subcommand(self, rule, said, text):
        """Any known call word of the program counts: an option and its value
        may stand before it."""
        q = rule.get('question', {})
        known = {*rule['calls'], *q.get('calls', [])}
        k = next((k for k, w in enumerate(said) if w in known), None)
        if k is None:
            return
        if said[k] in q.get('calls', []):
            self.calls.append(Call(q['provider'], 'question', text))
        elif ' '.join(said[k:k + 2]) not in rule.get('open', []):
            self.calls.append(Call(rule['provider'], rule['family'], text))

    def graphify(self, words, names):
        rule = self.cat['graphify']
        word = graphify_command(words, {*rule['free'], *rule['calls']})
        if word in rule['free'] and not (
                word == 'prs' and '--triage' in words):
            return
        m = re.search(r'--backend[= ](\S+)', ' '.join(words))
        # any other first word is a path, which graphify takes as extract
        if m or (word and '--code-only' not in words):
            self.backend(m, names)

    def backend(self, named, names=()):
        """graphify's own rule: the backend named, else what the environment
        opens. An unknown backend counts as a provider."""
        rule = self.cat['graphify']
        if named:
            found = {named.group(1).strip('"\'')}
        # that file may set any of the keys
        elif self.given_on.sourced or self.loaded:
            found = {*rule['by_key'], 'bedrock'}
        else:
            found = self.opened(self.env | self.given_on.names | set(names))
        for p in sorted(found - set(rule['own'])):
            self.calls.append(Call(p, 'model', ''))

    def opened(self, seen):
        """Every backend a visible key opens, and bedrock with any AWS
        setting: which one graphify takes is not guessed."""
        rule, keys = self.cat['graphify'], self.cat['keys']
        found = set()
        for k in seen & set(keys):
            who = [keys[k]] if isinstance(keys[k], str) else keys[k]
            found |= set(who) & set(rule['by_key'])
        if seen & set(rule['aws']):
            found.add('bedrock')
        return found

    def network(self, prog, words, bodies):
        """A provider's host, or its library in code given as text."""
        texts = words[1:] + bodies
        for host, p in self.cat['hosts'].items():
            if any(map(host_pattern(host).search, texts)):
                self.calls.append(Call(p, 'model', ''))
        if prog in FETCHERS:
            return
        code = '\n'.join(texts)
        if 'graphify.llm' in code:
            self.backend(re.search(r'backend\s*=\s*["\'](\w+)', code))
        for lib, p in self.cat['libraries'].items():
            if outgoing.required(words, lib) or outgoing.imports(code, lib) \
                    and not outgoing.only_asks(code, lib):
                self.calls.append(Call(p, 'model', ''))


def host_pattern(host):
    """Regex of a host of the catalogue: any case, a port before its path;
    `*` stands for a region."""
    path = re.escape(host).replace('/', r'(?::\d+)?/+') \
        .replace(r'\*', r'[\w-]+')
    # docs.ollama.com is a website; elsewhere a tenant may choose the label
    site = r'(?<!(?<![\w.-])docs\.)' if host.startswith('ollama.com') else ''
    return re.compile(rf'(?i)(?<!\w){site}{path}(?![\w-])')


def readings(cat, env, text):
    """The command as written, then with the values it sets put in, one
    reading for each value: these only add to the first."""
    yield Finder(cat, env).read(text)
    choice, most = 0, 1 if values.worth(text) else 0
    while choice < most:
        known = values.Values(choice)
        yield Finder(cat, env).read(text, known)
        choice, most = choice + 1, known.most
        if most > values.MOST:
            raise shell.ManyValues


def strings(value):
    """Every text of a tool input, one per line: JSON would glue `\\n`."""
    if isinstance(value, dict):
        value = list(value.values())
    if isinstance(value, list):
        return '\n'.join(strings(v) for v in value)
    return str(value)


def find_tool(cat, name, given):
    """Call behind a tool other than Bash, or None."""
    if name == 'WebSearch':
        domains = [given.get(k) or [] for k in (
            'allowed_domains', 'blocked_domains')]
        return Call('websearch', 'question', str(given.get('query', '')),
                    strings(domains).strip())
    if name == 'WebFetch':
        return Call('webfetch', 'question', str(given.get('url', '')),
                    str(given.get('prompt', '')))
    parts = name.split('__')
    if parts[0] != 'mcp' or len(parts) < 3:
        return None
    account = parts[1].startswith('claude_ai_')
    server = re.sub(r'^claude_ai_', '', parts[1]).lower()
    # signing in to an account connector sends no content
    if account and parts[2] in ('authenticate', 'complete_authentication'):
        return None
    text = strings(given)
    for rx, (provider, family) in cat['servers'].items():
        m = re.fullmatch(rx, server)
        if m:
            who = provider or m.groupdict().get('who') or server
            return None if family == 'open' else Call(who, family, text)
    if not account:
        return None
    return Call(server.replace('_', '-'), 'connector', text)


UNSURE = re.compile(r'[\\@\s\x00-\x1f\x7f-\x9f]')


def host_of(url):
    """Host a page is read from, '' when the address names none or two
    readers of it could differ."""
    authority = re.match(r'[^/?#]*//([^/?#]*)', url)
    if not authority or UNSURE.search(authority.group(1)):
        return ''
    try:
        return urllib.parse.urlsplit(url).hostname or ''
    except ValueError:
        return ''


def own_labels(host):
    """Labels of a host that may be the site's own name, in capitals: not its
    suffix, not a label any site carries."""
    *labels, last = host.rstrip('.').split('.')
    if labels and len(last) == 2 and labels[-1] in SECOND:
        labels.pop()
    return [name.upper() for name in labels if name not in SHARED]


def models(cat):
    """Every model or generator the catalogue can name."""
    names = {r.get('provider') for r in cat['programs'].values()}
    names |= {*cat['hosts'].values(), *cat['libraries'].values()}
    for key in cat['keys']:
        names |= set(owners(cat['keys'], key, ''))
    return names | {*cat['graphify']['by_key'], 'bedrock'}


def family_of(cat, provider):
    """Family of a name by the catalogue, None when it is not there."""
    if provider in ('websearch', 'webfetch'):
        return 'question'
    for r in cat['programs'].values():
        if r.get('provider') == provider:
            return r['family']
        if r.get('question', {}).get('provider') == provider:
            return 'question'
    if provider in cat['connectors']:
        return 'connector'
    return 'model' if provider in models(cat) else None


def dashed(name):
    """`_` and `-` are one in the names of the list."""
    return name.replace('_', '-')


def named(entry, key, name):
    return dashed(name) in map(dashed, entry.get(key, []))


def absent(path):
    """No list at all: the one case where questions stay open."""
    try:
        os.lstat(path or project_policy.default_path())
    except FileNotFoundError:
        return True
    except OSError:
        pass
    return False


class Policy:
    """Strictest answer over every project the call touches."""

    def __init__(self, folders, path=None, unread=False):
        """unread: a folder of the call is missing from folders."""
        # broken: a list is there and cannot be used
        self.why, self.unread, self.broken = '', unread, False
        try:
            self.entries = project_policy.load(path)
        except project_policy.PolicyError as e:
            self.entries, self.why = [], str(e)
            self.broken = not absent(path)
        self.roots = sorted({client_inside(
            self.entries, f, project_policy.project_root(f)
            or os.path.realpath(f)) for f in folders}) or ['']
        self.found = [project_policy.entry_for(self.entries, r)
                      for r in self.roots]

    def kind(self):
        if any(e is None for e in self.found):
            return 'unknown: ' + (self.why or 'not in the private list')
        return 'client' if any(e['class'] == 'client' for e in self.found) \
            else 'personal'

    def denied(self, call):
        """A question with a folder left unread obeys every deny."""
        wide = self.unread and call.family == 'question'
        return any(e and named(e, 'deny', call.provider)
                   for e in (self.entries if wide else self.found))

    def family(self, cat, name):
        """By the catalogue, else by the lists of the entries judged; ''
        for a name found nowhere."""
        said = family_of(cat, name)
        if said:
            return said
        if self.listed(name, 'providers'):
            return 'model'
        return 'connector' if self.listed(name, 'connectors', 'deny') else ''

    def listed(self, name, *keys):
        """Whether an entry judged holds the name in one of these lists."""
        return any(e and named(e, k, name)
                   for e in self.found for k in keys)

    def step(self, call):
        """What a refusal of this call asks of the user."""
        if self.broken:
            return 'list'
        return 'denied' if self.denied(call) else call.family or 'unknown'

    def allows(self, call):
        """'' when allowed, else the reason, without any private name."""
        p, kind = call.provider, self.kind()
        if self.denied(call):
            return f'{p} is denied for this project'
        if call.family == 'question':
            return self.question(call)
        if not call.family:
            return f'{p} is not a known provider or connector ({kind})'
        key = 'providers' if call.family == 'model' else 'connectors'
        if call.family == 'connector' and kind == 'personal':
            return ''
        if all(e and named(e, key, p) for e in self.found):
            return ''
        what = 'another model provider' if key == 'providers' \
            else 'an account connector'
        return f'{p} ({what}) is not allowed for this project ({kind})'

    def free_names(self):
        """What "public_names" frees: the names of the projects at hand, and
        nothing when one of them is not marked."""
        if self.unread or not all(
                e and e.get('public_names') for e in self.found):
            return set()
        return set().union(*(project_policy.public_names(self.entries, r)
                             for r in self.roots))

    def in_host(self, host):
        """Protected names a site carries in its own address."""
        said = {n for e in self.entries for n in e.get('names', [])}
        known = [*project_policy.private_names(self.entries),
                 *map(os.path.basename, self.roots)]
        # glued initials are read in capitals, in the site's own labels only
        seen = (host, *own_labels(host))
        return {n for n in known if n and any(map(re.compile(
            project_policy.whole(project_policy.word(n, n in said))).search,
            seen))}

    def question(self, call):
        if self.broken:  # its client names and its "deny" are lost
            return f'{call.provider} question refused: the private list ' \
                f'cannot be used ({self.why})'
        free = own = self.free_names()
        if call.provider == 'webfetch':  # a site may carry its own name
            own = free | self.in_host(host_of(call.text))
        # what a fetched page is asked is no file: no limit of length
        page = call.provider == 'webfetch'
        clients = [e for e in self.entries if e['class'] == 'client']
        for text, said, sized in ((call.text, own, True),
                                  (call.also, free, not page)):
            names = project_policy.names_pattern(
                self.entries, said, self.roots)
            why = questions.problem(text, names, functools.partial(
                project_policy.names_pattern, clients, said, self.roots),
                sized)
            if why:
                return f'{call.provider} question refused: {why}'
        return ''
