"""hooks/provider-guard.sh and lib/provider.sh with fake programs and a fake
local server. No provider is installed, called or named by a real key: a
refused call must reach no fake, the same call once allowed must reach it."""
import concurrent.futures
import glob
import http.server
import json
import os
import re
import subprocess
import tempfile
import threading
import time
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(
    os.path.abspath(__file__))))
HOOK, LAUNCHER = f'{ROOT}/hooks/provider-guard.sh', f'{ROOT}/lib/provider.sh'
FAKES = ('codex', 'gemini', 'ollama', 'higgsfield', 'hf', '21st', 'ctx7',
         'graphify', 'npx', 'design')
TOKEN = 'ghp_' + 'a1B2' * 9


class Server(http.server.BaseHTTPRequestHandler):
    hits = []

    def do_GET(self):
        self.hits.append(self.headers.get('Host'))
        self.send_response(200)
        self.end_headers()

    def log_message(self, *a):
        pass


class Case(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.home = os.path.realpath(self.tmp.name)
        self.bin, self.log = self.home + '/bin', self.home + '/reached'
        self.mine, self.work = self.home + '/mine', self.home + '/zebulon'
        self.other = self.home + '/other'
        for d in (self.bin, self.home + '/.claude', self.other):
            os.makedirs(d)
        for r in (self.mine, self.work):
            subprocess.run(['git', 'init', '-q', r], check=True)
        for n in FAKES:
            self.fake(n if n != 'design' else 'design/dist/design')
        self.env = {'PATH': f'{self.bin}:{os.environ["PATH"]}',
                    'HOME': self.home, 'LOG': self.log}
        self.policy()

    def tearDown(self):
        self.tmp.cleanup()

    def fake(self, name):
        p = os.path.join(self.bin, name)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, 'w') as h:
            h.write('#!/bin/sh\necho "$0 $*" >> "$LOG"\n')
        os.chmod(p, 0o755)

    def policy(self, mine=None, work=None, mode=0o600):
        p = self.home + '/.claude/project-policy.json'
        with open(p, 'w') as h:
            json.dump({'version': 1, 'projects': [
                {'path': self.mine, 'class': 'personal', **(mine or {})},
                {'path': self.work, 'class': 'client', 'names': ['Zebulon SA'],
                 **(work or {})}]}, h)
        os.chmod(p, mode)

    def ask(self, tool, given, cwd=None, **env):
        """The refusal text, '' when the call may go."""
        d = {'tool_name': tool, 'tool_input': given,
             'cwd': cwd or self.mine}
        r = subprocess.run(['bash', HOOK], input=json.dumps(d), text=True,
                           capture_output=True, env={**self.env, **env},
                           cwd=self.home)
        self.assertEqual(r.returncode, 0, r.stderr)
        if not r.stdout:
            return ''
        out = json.loads(r.stdout)['hookSpecificOutput']
        self.assertEqual(out['permissionDecision'], 'deny')
        return out['permissionDecisionReason']

    def sh(self, command, cwd=None, **env):
        return self.ask('Bash', {'command': command}, cwd, **env)

    def attempt(self, command, cwd=None):
        """As Claude Code does: the command runs only when not refused."""
        if self.sh(command, cwd):
            return False
        subprocess.run(['bash', '-c', command], env=self.env,
                       cwd=cwd or self.mine, capture_output=True, timeout=20)
        return True

    def reached(self):
        return os.path.exists(self.log)


CALLS = {  # command: provider that must be in the list to let it go
    'codex exec "review this"': 'codex',
    'codex': 'codex',
    'cd /tmp && codex review --base main': 'codex',
    'timeout 330 codex exec -s read-only "$P" < /dev/null': 'codex',
    'env A=1 nohup codex exec x &': 'codex',
    'echo x | xargs -I {} codex exec {}': 'codex',
    'echo x | xargs -I % codex exec %': 'codex',
    'sudo -u bob codex exec x': 'codex',
    'npm exec @openai/codex -- exec x': 'codex',
    'find . -name "*.py" -exec codex exec {} ;': 'codex',
    '_gstack_codex_timeout_wrapper 330 codex exec -s read-only '
    '"$(cat "$_PROMPT_FILE")" -c \'model_reasoning_effort="high"\' '
    '--enable web_search_cached < /dev/null 2>"$TMPERR"': 'codex',
    '_REPO_ROOT=$(git rev-parse --show-toplevel) || { echo "no" >&2; exit '
    '1; }\ncd "$_REPO_ROOT"\n_gstack_codex_timeout_wrapper 600 codex exec '
    '"x" -C "$_REPO_ROOT" -s read-only < /dev/null': 'codex',
    'bash <<EOF | tee log\ncodex exec x\nEOF': 'codex',
    "python3 - <<'EOF' | tail -5\nfrom openai import x\nEOF": 'openai',
    'cat > a <<A && bash <<B\nx\nA\ncodex exec x\nB': 'codex',
    'x=($(codex exec x))': 'codex',
    'case $1 in a) codex exec x;; esac': 'codex',
    'case $1 in\n a|b) ls;;\n c) codex exec x;;\nesac': 'codex',
    'case $1 in a) ls;; esac; codex exec x': 'codex',
    'case $1 in (a) codex exec x;; esac': 'codex',
    'case $1 in\n (a|b) codex exec x;;\n (c) ls;;\nesac': 'codex',
    'case x in\n a) ls;;\n b)\n codex exec x ;;\nesac': 'codex',
    'git commit -m "$(cat <<\'EOF\'\nit doesn\'t\nEOF\n)" && codex exec x':
        'codex',
    'cd "$(git rev-parse --show-toplevel)" && codex review x': 'codex',
    'graphify . --backend azure': 'azure',
    'graphify extract . --backend=bedrock': 'bedrock',
    'GEMINI_API_KEY=k $(cat graphify-out/.graphify_python) -c "'
    'from graphify.llm import x; x(f, backend=\\"gemini\\")"': 'gemini',
    '~/.claude/skills/gstack/bin/gstack-model-benchmark --models gpt':
        'gstack-benchmark',
    'gbrain sync': 'gbrain',
    'python3 -c "import os, openai"': 'openai',
    'curl https://us-central1-aiplatform.googleapis.com/v1 -d @a': 'gemini',
    'curl https://queue.fal.run/x -d @a': 'fal',
    'if codex exec x; then echo ok; fi': 'codex',
    'OUT=$(codex exec "x" 2>&1)': 'codex',
    'echo "`codex exec x`"': 'codex',
    'bash -c "codex exec x"': 'codex',
    'bash <<EOF\ncodex exec x\nEOF': 'codex',
    "c'od'ex exec x": 'codex',
    '/usr/local/bin/codex exec x': 'codex',
    'npx @openai/codex@latest exec x': 'codex',
    'npx -y @google/gemini-cli -p x': 'gemini',
    'cat a.py | gemini -p "explain"': 'gemini',
    'ollama run gpt-oss:120b-cloud "x"': 'ollama-cloud',
    'bash ~/.claude/lib/provider.sh run codex -- gemini -p x': 'gemini',
    'higgsfield generate create m --prompt x': 'higgsfield',
    'hf upload a.png': 'higgsfield',
    '21st generate "a page"': '21st-ai',
    'graphify extract . --backend gemini': 'gemini',
    'GEMINI_API_KEY=k graphify label .': 'gemini',
    'D=~/.claude/skills/gstack/design/dist/design\n$D variants --brief x':
        'openai',
    'bash ~/.claude/lib/deepseek-delegate.sh run --kind explore /b':
        'deepseek',
    'bash ~/.claude/lib/provider.sh run kimi -- kimi x': 'kimi',
    'curl -s https://api.openai.com/v1/responses -d @a.json': 'openai',
    'python3 -c "import openai; openai.x()"': 'openai',
    'python3 - <<EOF\nfrom google.genai import x\nEOF': 'gemini',
    'node -e "require(\'openai\')"': 'openai',
    'GEMINI_API_KEY=k graphify .': 'gemini',
    'GEMINI_API_KEY=k graphify src': 'gemini',
    'GEMINI_API_KEY=k graphify ./src/app --mode deep': 'gemini',
    'GEMINI_API_KEY=k python3 -m graphify extract .': 'gemini',
    'GEMINI_API_KEY=k $(cat graphify-out/.graphify_python) -m graphify .':
        'gemini',
    'AWS_PROFILE=p graphify extract .': 'bedrock',
    'AWS_REGION=r graphify .': 'bedrock',
    'AWS_DEFAULT_REGION=r python3 -m graphify extract .': 'bedrock',
    'D=~/.claude/skills/gstack/design/dist/design\n'
    'find . -name a -exec true {} \\;\n$D variants --brief x': 'openai',
    'gbrain put notes/a "text"': 'gbrain',
    'gbrain put_page a b': 'gbrain',
    '_with_timeout 330 /usr/local/bin/codex exec x': 'codex',
    '_with_timeout 330 ~/.nvm/bin/codex exec x': 'codex',
    '_with_timeout 330 "$HOME/.nvm/bin/codex" exec x': 'codex',
    '_with_timeout 330 ./codex exec x': 'codex',
    '_with_timeout 330 node_modules/.bin/codex exec x': 'codex',
    'GEMINI_API_KEY=k graphify prs --triage': 'gemini',
    'GEMINI_API_KEY=k graphify --budget 100 extract .': 'gemini',
    'GEMINI_API_KEY=k graphify --force .': 'gemini',
    'GEMINI_API_KEY=k graphify --backend gemini .': 'gemini',
    'GEMINI_API_KEY=k python3 -mgraphify .': 'gemini',
}
FREE = (
    'which codex || echo none',
    'case $1 in\n  codex) echo a;;\n  gemini|kimi) echo b;;\nesac',
    'case $1 in\n  (codex) echo a;;\n  (gemini|kimi) echo b;;\nesac',
    'tools=(codex gemini ollama); echo "${tools[@]}"',
    'for t in codex gemini; do command -v "$t"; done',
    'brew install codex', 'pkill codex', 'python3 codex.py codex',
    "python3 - <<'E'\nprint('codex exec')\nE\n",
    'command -v codex >/dev/null 2>&1',
    'codex --version', 'codex login status', 'grep -rn "codex exec" skills',
    'echo "codex exec x" > notes.md', 'git commit -m "codex exec refused"',
    'cat > a.md <<EOF\ncodex exec x\nEOF', '# codex exec x\nls',
    'grep api.openai.com lib/provider/catalog.json', 'ls ~/.codex',
    '[ -n "$OPENAI_API_KEY" ] && echo set', 'higgsfield generate cost m',
    'higgsfield auth login', '21st get 12', 'graphify query "how"',
    'bash ~/.claude/lib/deepseek-delegate.sh status',
    'bash ~/.claude/lib/provider.sh check codex',
    'ollama run qwen3 "x"', 'graphify label . --backend ollama',
    'git commit -m "docs: describe project-policy.json"',
    'find . -name project-policy.json',
    'sed -n 1,5p ~/.claude/project-policy.json',
    'graphify update . --code-only', 'GEMINI_API_KEY=k graphify update .',
    'codex exec --help', 'codex doctor',
    "cat > n.md <<'EOF' && make test\ncodex exec x\nEOF",
    'git commit -m "$(cat <<\'EOF\'\ncodex exec doesn\'t run\nEOF\n)"',
 'graphify extract .',
    'D=~/.claude/skills/gstack/design/dist/design; $D compare --images a',
    'cat ~/.claude/project-policy.json', 'design generate', 'make test',
    'GEMINI_API_KEY=k graphify query "how"',
    'GEMINI_API_KEY=k python3 -m graphify path a b',
    'GEMINI_API_KEY=k graphify hook install',
    'pytest tests/llm -q', '[[ codex == "$x" ]] && echo y',
    'hash codex gemini', 'diff codex gemini',
    'GEMINI_API_KEY=k graphify --budget 100 query "how"',
    'GEMINI_API_KEY=k graphify --no-viz query "how"',
    'stat /usr/local/bin/codex /usr/bin/gemini',
    'file /usr/local/bin/codex /usr/bin/gemini',
    'du -sh ~/.nvm/bin/codex x', 'shellcheck bin/llm lib/a.sh',
    'sha256sum /usr/bin/codex /usr/bin/gemini',
    'md5sum /usr/bin/codex x', 'wc -l /usr/bin/codex x',
    'readlink -f /usr/bin/codex x', 'realpath /usr/bin/codex x',
    'cmp /usr/bin/codex /usr/bin/gemini', 'less /usr/bin/codex x')
GRAPHIFY_FREE = '''add affected agents aider amp antigravity
antigravity-windows benchmark cache-check check-update claude claw clone
codebuddy codex copilot cursor devin diagnose droid explain export gemini
global god-nodes god_nodes help hermes hook hook-check hook-guard install kilo
kimi kiro merge-chunks merge-driver merge-graphs merge-semantic opencode path
pi provider query reflect save-result skills trae trae-cn tree uninstall
update vscode watch windows prs'''.split()


class Commands(Case):
    def test_calls_are_refused_without_an_agreement(self):
        for c in CALLS:
            with self.subTest(c):
                said = self.sh(c)
                self.assertIn('not allowed for this project (', said)
                self.assertIn('as if this provider were not installed', said)

    def test_the_agreement_of_the_provider_opens_the_same_calls(self):
        # a call that leaves the repository stays unknown: tested apart
        for c, p in CALLS.items():
            if c.startswith('cd /tmp') or ' run codex -- gemini' in c:
                continue
            with self.subTest(c):
                self.policy(mine={'providers': [p]})
                self.assertEqual(self.sh(c), '')
                self.policy(mine={'providers': ['another']})
                self.assertIn(p, self.sh(c))

    def test_naming_a_provider_is_not_a_call(self):
        for c in FREE:
            with self.subTest(c):
                self.assertEqual(self.sh(c), '')

    def test_refused_reaches_no_program_allowed_does(self):
        for c in ('codex exec x', 'npx @openai/codex exec x',
                  f'D={self.bin}/design/dist/design; $D generate --brief x'):
            self.assertFalse(self.attempt(c), c)
        self.assertFalse(self.reached())
        self.policy(mine={'providers': ['codex']})
        self.assertTrue(self.attempt('codex exec x'))
        self.assertTrue(self.reached())

    def test_refused_reaches_no_server_allowed_does(self):
        s = http.server.HTTPServer(('127.0.0.1', 0), Server)
        threading.Thread(target=s.serve_forever, daemon=True).start()
        self.addCleanup(s.server_close)
        self.addCleanup(s.shutdown)
        c = ('curl -s --noproxy "*" --connect-to '
             f'::127.0.0.1:{s.server_port} http://api.openai.com/v1')
        self.assertFalse(self.attempt(c))
        self.assertEqual(Server.hits, [])
        self.policy(mine={'providers': ['openai']})
        self.assertTrue(self.attempt(c))
        self.assertEqual(Server.hits, ['api.openai.com'])

    def test_each_known_address_is_recognised(self):
        with open(f'{ROOT}/lib/provider/catalog.json') as h:
            hosts = json.load(h)['hosts']
        for host, p in hosts.items():
            self.assertIn(p, self.sh(f'curl https://{host}/v1 -d @a'), host)

    def test_too_long_or_too_nested_is_refused(self):
        self.assertIn('too long', self.sh('codex exec ' + 'x' * 210000))
        self.assertIn('too nested', self.sh('$(' * 40 + 'codex x' + ')' * 40))
        self.assertIn('too nested', self.sh('codex -V;' * 5000))

    def test_the_first_filter_knows_the_whole_catalogue(self):
        with open(f'{ROOT}/lib/provider/catalog.json') as h:
            cat = json.load(h)
        with open(HOOK) as h:
            words = '|'.join(re.findall(r"words=['\"](?:\$words\|)?(.*)['\"]",
                                        h.read()))
        rx = re.compile(words.replace('\\\\', '\\'))
        known = [n for k in ('programs', 'packages', 'hosts', 'libraries')
                 for n in cat[k] if n != 'design']
        self.assertGreater(len(known), 40)
        for n in known:
            self.assertTrue(rx.search(n + ' '), n)

    def test_a_long_command_is_read_fast(self):
        def seconds(unit):
            begin = time.monotonic()
            self.sh('codex --version; ' + unit * (190000 // len(unit)))
            return unit, time.monotonic() - begin
        units = ("'a' ", '$(b) ', '"$x" ', '<<E ', '\\', '(', '{ ', 'a',
                 'find -exec a ', 'x=(a) ', 'case a in ')
        with concurrent.futures.ThreadPoolExecutor(4) as ex:
            for unit, took in ex.map(seconds, units):
                self.assertLess(took, 8, unit)  # the hook has 10 s

    def test_a_failed_check_refuses(self):
        for name, code in (('python3', 'exit 1'), ('python3', 'kill $$')):
            with open(f'{self.bin}/{name}', 'w') as h:
                h.write(f'#!/bin/sh\n{code}\n')
            os.chmod(f'{self.bin}/{name}', 0o755)
            self.assertIn('check failed', self.sh('codex exec x'))
            self.assertEqual(self.sh('ls'), '')

    def test_the_list_is_edited_by_the_user_only(self):
        p = '~/.claude/project-policy.json'
        for c in (f'echo x > {p}', f'cp a {p}', f"sed -i 's/a/b/' {p}",
                  f'python3 -c "open(1)" {p}', f'jq . a | tee {p}',
                  f"python3 - <<'E'\nopen('{p}', 'w')\nE"):
            self.assertIn('edited by the user only', self.sh(c), c)


class Projects(Case):
    def test_strictest_project_wins(self):
        self.policy(mine={'providers': ['codex']})
        self.assertEqual(self.sh('codex exec x'), '')
        for cwd, kind in ((self.work, 'client'), (self.other, 'unknown')):
            self.assertIn(kind, self.sh('codex exec x', cwd))
            self.assertIn(kind, self.sh(f'cd {cwd} && codex exec x'))
            self.assertIn(kind, self.sh('codex exec x',
                                        CLAUDE_PROJECT_DIR=cwd))
        self.assertIn('write it literally',
                      self.sh('cd "$X" && codex exec x'))

    def test_moves_inside_the_project(self):
        self.policy(mine={'providers': ['codex']})
        os.makedirs(self.mine + '/sub')
        self.assertEqual(self.sh('cd sub && cd .. && codex exec x'), '')
        self.assertIn('unknown', self.sh('cd .. && codex exec x'))

    def test_files_of_another_project_count(self):
        self.policy(mine={'providers': ['codex']})
        os.makedirs(self.work + '/src')
        f = self.work + '/src/a.py'
        for c in (f'codex exec x -C {self.work}', f'cat {f} | codex exec -',
                  f'codex exec x < /dev/null; cat ../zebulon/src/a.py',
                  f'codex exec --cd {self.work}/src x'):
            self.assertIn('client', self.sh(c), c)
        self.assertEqual(self.sh('codex exec "$(cat /tmp/prompt.txt)"'), '')

    def test_files_handed_over_count(self):
        self.policy(mine={'providers': ['codex', 'openai']})
        os.makedirs(self.work + '/src')
        os.makedirs(self.mine + '/sub')
        os.makedirs(self.work + '/bin')
        f = self.work + '/src/a.py'
        api = 'curl https://api.openai.com/v1'
        for c in ('codex exec - < ../zebulon/src/a.py',
                  'codex exec "$(< ../zebulon/src/a.py)"',
                  f'{api} -d @{f}', f'{api} -d@../zebulon/src/a.py',
                  f'{api} -F file=@../zebulon/src/a.py',
                  'codex exec "$HOME/zebulon/src/a.py"',
                  'codex exec x "${HOME}/zebulon/src/a.py"',
                  'cd "$HOME/zebulon" && codex exec x',
                  'cd sub && cat ../../zebulon/src/a.py | codex exec -',
                  '../zebulon/bin/dump | codex exec -',
                  f'{api} -sd@{f}', f'{api} -sd@../zebulon/src/a.py',
                  f'{api} -F "a=<../zebulon/src/a.py"',
                  f'{api} --data-urlencode n@../zebulon/src/a.py',
                  f'{api} -F "a=@../zebulon/src/a.py;type=text/plain"',
                  f'{api} -F "a=@sub/x,../zebulon/src/a.py"',
                  f'{api} -F "a=@../zebulon/src/a.py,sub/x"',
                  f"""{api} -F 'a=@"../zebulon/src/a.py"'""",
                  '../zebulon/bin/design | codex exec -',
                  '../zebulon/bin/ollama run x | codex exec -'):
            with self.subTest(c):
                self.assertIn('(client)', self.sh(c))

    def test_the_program_and_its_version_manager_are_not_cited(self):
        self.policy(mine={'providers': ['codex']})
        for r in ('/tools', '/.nvm'):
            subprocess.run(['git', 'init', '-q', self.home + r], check=True)
            os.makedirs(self.home + r + '/bin')
        for c in (f'{self.home}/tools/bin/codex exec x',
                  f'env A=1 {self.home}/tools/bin/codex exec x',
                  'source ~/.nvm/bin/nvm.sh && codex exec x'):
            with self.subTest(c):
                self.assertEqual(self.sh(c), '')
        self.assertIn('unknown', self.sh('cat ~/tools/bin/a | codex exec -'))

    def test_every_free_graphify_command_stays_free(self):
        for word in GRAPHIFY_FREE:
            with self.subTest(word):
                c = f'GEMINI_API_KEY=k graphify {word} x'
                self.assertEqual(self.sh(c), '')

    def test_bedrock_counts_whatever_other_keys(self):
        self.policy(mine={'providers': ['kimi', 'gemini']})
        for set_ in ('KIMI_API_KEY=k', 'GEMINI_API_KEY=k',
                     'ANTHROPIC_API_KEY= GEMINI_API_KEY=k',
                     'ANTHROPIC_API_KEY=k'):
            with self.subTest(set_):
                c = f'{set_} AWS_PROFILE=p graphify extract .'
                self.assertIn('bedrock', self.sh(c))
        c = 'graphify extract . --backend claude'
        self.assertEqual(self.sh(c, AWS_REGION='r'), '')
        c = 'graphify extract . --backend kimi'
        self.assertEqual(self.sh(c, AWS_REGION='r'), '')

    def test_own_tools_are_judged_where_they_are(self):
        self.policy(mine={'providers': ['codex']})
        os.makedirs(self.work + '/src')
        os.makedirs(self.home + '/.nvm')
        subprocess.run(['git', 'init', '-q', self.home + '/tools'],
                       check=True)
        os.makedirs(self.home + '/tools/lib')
        os.symlink(self.home + '/tools/lib', self.home + '/.claude/lib')
        for c in ('cat ~/.claude/../zebulon/src/a.py | codex exec -',
                  'cat ~/.nvm/../zebulon/src/a.py | codex exec -',
                  'cat ~/.claude/lib/../a | codex exec -'):
            with self.subTest(c):
                self.assertIn('not allowed', self.sh(c))
        self.assertEqual(self.sh('cat ~/.claude/lib/a.sh | codex exec -'), '')

    def test_a_move_into_own_tools_hides_nothing(self):
        x = self.home + '/.claude/x'
        os.makedirs(x)
        os.makedirs(self.work + '/src')
        with open(self.home + '/.claude/project-policy.json', 'w') as h:
            json.dump({'version': 1, 'projects': [
                {'path': p, 'class': k, 'providers': ['codex']}
                for p, k in ((self.mine, 'personal'), (x, 'personal'))] + [
                {'path': self.work, 'class': 'client'}]}, h)
        c = 'cd ~/.claude/x && codex exec x < ../../zebulon/src/a.py'
        self.assertIn('(client)', self.sh(c))

    def many_folders(self):
        """Paths into more folders than git is asked about."""
        for i in range(61):
            os.makedirs(f'{self.other}/d{i}')
        return ' '.join(f'{self.other}/d{i}/x' for i in range(61))

    def test_too_many_folders_are_refused(self):
        self.policy(mine={'providers': ['codex']})
        c = f'cat {self.many_folders()} | codex exec -'
        self.assertIn('cannot be read', self.sh(c))

    def test_the_checker_gives_up_before_the_hook_does(self):
        self.policy(mine={'providers': ['codex']})
        with open(f'{self.bin}/git', 'w') as h:
            h.write('#!/bin/sh\nexec sleep 30\n')
        os.chmod(f'{self.bin}/git', 0o755)
        begin = time.monotonic()
        said = self.sh('codex exec x')
        self.assertLess(time.monotonic() - begin, 8)
        self.assertIn('took more than', said)

    def test_an_unread_folder_takes_the_public_names_away(self):
        self.policy(work={'public_names': True})
        many = self.many_folders()
        for c in ('cd "$X" && ctx7 docs /a "zebulon"',
                  f'cat {many} | ctx7 docs /a "zebulon"'):
            with self.subTest(c[:40]):
                self.assertIn('client', self.sh(c, self.work))

    def test_an_unread_folder_keeps_every_deny(self):
        self.policy(mine={'deny': ['ctx7']})
        many = self.many_folders()
        for c in ('cd "$X" && ctx7 docs /a b', f'ctx7 docs /a b {many}'):
            with self.subTest(c[:40]):
                self.assertIn('denied', self.sh(c, self.work))
        self.assertEqual(self.sh('ctx7 docs /a b', self.work), '')

    def test_a_url_path_is_not_a_personal_path(self):
        for url in ('https://ex.com/a+b/home/start',
                    'https://ex.com/a%20b/home/start'):
            with self.subTest(url):
                self.assertEqual(self.ask('WebFetch', {'url': url}), '')

    def test_a_question_passes_an_unreadable_folder(self):
        self.assertEqual(self.sh('cd "$X" && ctx7 docs /a/b "use effect"'), '')
        said = self.sh(f'cd "$X" && ctx7 docs /a/b "{TOKEN}"')
        self.assertIn('a secret', said)
        self.assertIn('write it literally',
                      self.sh('cd "$X" && ctx7 docs /a b; codex exec x'))

    def test_a_worktree_follows_its_main_checkout(self):
        self.policy(mine={'providers': ['codex']})
        subprocess.run(['git', '-C', self.mine, '-c', 'user.name=t', '-c',
                        'user.email=t@t', 'commit', '-q', '--allow-empty',
                        '-m', 'x'], check=True)
        wt = self.home + '/wt'
        subprocess.run(['git', '-C', self.mine, 'worktree', 'add', '-q', wt],
                       check=True, capture_output=True)
        self.assertEqual(self.sh('codex exec x', wt), '')

    def test_a_list_that_cannot_be_trusted_authorises_nothing(self):
        p = self.home + '/.claude/project-policy.json'
        self.policy(mine={'providers': ['codex']}, mode=0o644)
        self.assertIn('chmod 600', self.sh('codex exec x'))
        for text in ('', '{', '[]', '{"version": 1}'):
            with open(p, 'w') as h:
                h.write(text)
            os.chmod(p, 0o600)
            self.assertIn('unknown', self.sh('codex exec x'), text)
        os.unlink(p)
        self.assertIn('list absent', self.sh('codex exec x'))

    def test_a_repository_never_authorises(self):
        os.makedirs(self.mine + '/.claude')
        with open(self.mine + '/.claude/project-policy.json', 'w') as h:
            json.dump({'version': 1, 'projects': [
                {'path': self.mine, 'class': 'personal',
                 'providers': ['codex']}]}, h)
        self.assertIn('not allowed', self.sh('codex exec x'))

    def test_the_refusal_names_no_project(self):
        said = self.sh('codex exec x', self.work)
        self.assertNotIn('zebulon', said.lower())


class Review(Case):
    """Gaps found by the security review of the first commits."""

    def test_an_unquoted_heredoc_runs_what_it_holds(self):
        for body in ('$(codex exec x)', '`codex exec x`',
                     'a $(echo "$(codex exec x)") b'):
            for mark in ('EOF', '-EOF'):
                c = f'cat <<{mark}\n{body}\nEOF'
                with self.subTest(c):
                    self.assertIn('codex (', self.sh(c))
        for mark in ("'EOF'", '"EOF"', '\\EOF', "E'O'F"):
            c = f'cat <<{mark}\n$(codex exec x)\nEOF'
            with self.subTest(c):
                self.assertEqual(self.sh(c), '')
        self.assertEqual(self.sh('cat <<EOF\n\\$(codex exec x)\nEOF'), '')

    def test_a_host_counts_in_any_case(self):
        with open(f'{ROOT}/lib/provider/catalog.json') as h:
            hosts = json.load(h)['hosts']
        for host, p in hosts.items():
            c = f'curl https://{host.upper()}/v1 -d @a'
            self.assertIn(p, self.sh(c), host)

    def test_only_a_reader_may_name_the_list(self):
        p = '~/.claude/project-policy.json'
        for c in (f"awk -i inplace '1' {p}", f'dd if=a of={p}',
                  f"perl -i -pe 's/a/b/' {p}", f'sed -ni p {p}',
                  f'sed --in-place p {p}', f'sort -o {p} a',
                  f'chmod 644 {p}', f'find {p} -delete',
                  f"bash script.sh {p}", f'sh -c "rm {p}"'):
            with self.subTest(c):
                self.assertIn('edited by the user only', self.sh(c))
        for c in (f'cat {p}', f'grep a {p}', f'rg a {p}', f'jq . {p}',
                  f'ls -l {p}', f'stat {p}', f'head {p}', f'tail {p}',
                  f'wc -l {p}', f'diff a {p}', f'git diff --no-index a {p}',
                  f'test -f {p}', f'[ -f {p} ]', f'[[ -f {p} ]]',
                  f'echo {p}', f"printf '%s' {p}", f"awk '1' {p}",
                  f'sed -n 1p {p}', f'if [ -f {p} ]; then cat {p}; fi',
                  f'bash -c "cat {p}"'):
            with self.subTest(c):
                self.assertEqual(self.sh(c), '')

    def test_the_login_part_of_an_address_frees_nothing(self):
        for url in ('https://zebulon@other.example/',
                    'https://zebulon:x@other.example/'):
            with self.subTest(url):
                said = self.ask('WebFetch', {'url': url}, self.work)
                self.assertIn('names a client', said)
        self.assertNotEqual(
            self.ask('WebFetch', {'url': 'https://[zebulon'}), '')

    def test_white_space_around_a_handed_file(self):
        self.policy(mine={'providers': ['openai']})
        os.makedirs(self.work + '/src')
        api, f = 'curl https://api.openai.com/v1', '../zebulon/src/a.py'
        for c in (f"{api} -F 'a=@ {f}'", f"{api} -F 'a=@sub/x, {f}'",
                  f"{api} -F 'a=@ {f} ;type=text/plain'"):
            with self.subTest(c):
                self.assertIn('(client)', self.sh(c))

    def test_the_hook_reads_run_with_the_keys_run_keeps(self):
        self.policy(mine={'providers': ['openai']})
        env = {'AWS_REGION': 'r', 'OPENAI_API_KEY': 'k'}
        run = 'bash ~/.claude/lib/provider.sh run openai -- '
        self.assertEqual(self.sh(run + 'graphify extract .', **env), '')
        self.assertIn('bedrock', self.sh('graphify extract .', **env))
        inside = run + 'env AWS_REGION=r graphify extract .'
        self.assertIn('bedrock', self.sh(inside))
        after = run + 'graphify extract .; graphify extract .'
        self.assertIn('bedrock', self.sh(after, **env))


class Questions(Case):
    def test_open_from_every_project(self):
        for cwd in (self.mine, self.work, self.other):
            for tool, given in (
                    ('WebSearch', {'query': 'next.js localhost:3000 cors'}),
                    ('WebFetch', {'url': 'https://react.dev/reference'}),
                    ('mcp__context7__get-library-docs', {'topic': 'hooks'}),
                    ('Bash', {'command': 'ctx7 docs /a/b "use effect"'}),
                    ('Bash', {'command': '21st search "pricing table"'})):
                self.assertEqual(self.ask(tool, given, cwd), '', given)

    def test_ordinary_questions_go(self):
        self.policy(work={})
        for q in ('https://learn.example.com/en-us/home/index',
                  'https://api.example.com/Users/octocat',
                  'best static site generator', 'web app api design'):
            self.assertEqual(self.ask('WebSearch', {'query': q}), '', q)
            self.assertEqual(self.ask('WebFetch', {'url': q}), '', q)

    def test_private_data_in_a_question(self):
        bad = {'a client project': 'site of Zebulon SA slow',
               'a secret': f'error with {TOKEN}',
               'a personal path': 'ENOENT /home/alice/app/x.ts',
               'an internal address': 'http://git.acme.lan/x fails',
               'longer than': 'const a = 1\n' * 100}
        for why, q in bad.items():
            for tool, given in (('WebSearch', {'query': q}),
                                ('mcp__context7__docs', {'topic': q}),
                                ('Bash', {'command': f'ctx7 docs /a "{q}"'})):
                said = self.ask(tool, given)
                self.assertIn(why, said)
                self.assertNotIn(q, said)

    def test_encoded_private_data_in_a_question(self):
        self.policy(work={'names': ['Acme Corp']})
        for why, q in (('a client project', 'site of Acme+Corp slow'),
                       ('a client project', 'x.io/?q=Acme%20Corp'),
                       ('a personal path', 'ENOENT %2Fhome%2Falice%2Fa.ts'),
                       ('a personal path',
                        'https://x.io/?f=%2Fhome%2Falice%2Fa')):
            for tool, given in (('WebSearch', {'query': q}),
                                ('WebFetch', {'url': q})):
                with self.subTest(q, tool=tool):
                    self.assertIn(why, self.ask(tool, given))

    def test_the_client_own_site_and_public_names(self):
        site = {'url': 'https://www.zebulon.fr/contact'}
        self.assertEqual(self.ask('WebFetch', site, self.work), '')
        spy = {'url': 'https://find.me/?q=zebulon'}
        self.assertIn('client', self.ask('WebFetch', spy, self.work))
        q = {'query': 'zebulon avis'}
        self.assertIn('client', self.ask('WebSearch', q, self.work))
        self.policy(work={'public_names': True})
        self.assertEqual(self.ask('WebSearch', q, self.work), '')
        self.assertIn('client', self.ask('WebSearch', q, self.mine))

    def test_without_a_list_questions_stay_open(self):
        os.unlink(self.home + '/.claude/project-policy.json')
        self.assertEqual(self.ask('WebSearch', {'query': 'x'}), '')
        self.assertIn('secret', self.ask('WebSearch', {'query': TOKEN}))


    def test_every_line_of_a_tool_input_is_read(self):
        for q in (f'why\n{TOKEN}', 'why\nZebulon SA is slow'):
            self.assertNotEqual(self.ask('mcp__context7__docs',
                                         {'a': {'b': [q]}}), '')

    def test_the_refusal_tells_which_word(self):
        said = self.ask('WebSearch', {'query': 'speed of Zebulon SA site'})
        self.assertIn('(word 3)', said)


class Gstack(Case):
    def test_every_codex_call_site_is_recognised(self):
        """On the text of the installed skills, not on our idea of it."""
        files = glob.glob(f'{ROOT}/skills-external/gstack/**/*.md',
                          recursive=True)
        if not files:
            self.skipTest('gstack submodule absent')
        blocks = []
        for f in files:
            with open(f, encoding='utf-8', errors='replace') as h:
                blocks += [b for b in re.findall(
                    r'(?ms)^```bash\n(.*?)^```', h.read()) if re.search(
                    r'(?m)^\s*(\w+ \d+ )?codex (exec|review) ', b)]
        self.assertGreater(len(blocks), 10)
        # the skill's own folder, a repository of its own as on a real machine
        subprocess.run(['git', 'init', '-q',
                        self.home + '/.claude/skills/gstack'], check=True)
        os.makedirs(self.home + '/.claude/skills/gstack/bin')
        for b in blocks:
            self.assertIn('provider-guard: codex (', self.sh(b), b[:300])
        self.policy(mine={'providers': ['codex']})
        for b in blocks:
            self.assertEqual(self.sh(b), '', b[:300])


class Connectors(Case):
    def test_by_class_of_project(self):
        t = 'mcp__claude_ai_Gmail__send'
        self.assertEqual(self.ask(t, {}), '')
        self.assertIn('client', self.ask(t, {}, self.work))
        self.assertIn('unknown', self.ask(t, {}, self.other))
        self.policy(mine={'deny': ['gmail']}, work={'connectors': ['gmail']})
        self.assertIn('denied', self.ask(t, {}))
        self.assertEqual(self.ask(t, {}, self.work), '')

    def test_a_denied_provider_has_its_own_sentence(self):
        self.policy(mine={'deny': ['codex', 'gmail', 'ctx7']})
        for tool, given in (
                ('Bash', {'command': 'codex exec x'}),
                ('Bash', {'command': 'ctx7 docs /a b'}),
                ('mcp__claude_ai_Gmail__send', {})):
            with self.subTest(tool, given=given):
                said = self.ask(tool, given)
                self.assertIn('denied for this project', said)
                self.assertIn('listed it in "deny"', said)
                self.assertNotIn('adds it to', said)

    def test_generators_need_an_agreement_everywhere(self):
        for s in ('claude_ai_Higgsfield_AI', 'higgsfield', 'openai'):
            self.assertIn('model provider', self.ask(f'mcp__{s}__go', {}))

    def test_a_folder_outside_a_repository_can_be_listed(self):
        t = 'mcp__claude_ai_Gmail__send'
        p = self.home + '/.claude/project-policy.json'
        with open(p, 'w') as h:
            json.dump({'version': 1, 'projects': [
                {'path': self.other, 'class': 'personal'}]}, h)
        self.assertEqual(self.ask(t, {}, self.other), '')
        self.assertIn('unknown', self.ask(t, {}, self.home))

    def test_own_and_local_servers_stay_open(self):
        for t in ('mcp__claude_ai_Claude_Docs__create', 'mcp__memory__find',
                  'mcp__claude_ai_Gmail__authenticate',
                  'mcp__plugin_claude-platform_docs__search_docs'):
            self.assertEqual(self.ask(t, {}, self.other), '')


class Launcher(Case):
    def go(self, *args, cwd=None, **env):
        return subprocess.run(['bash', LAUNCHER, *args], text=True,
                              cwd=cwd or self.mine, capture_output=True,
                              env={**self.env, **env}, timeout=30)

    def test_check(self):
        self.assertEqual(self.go('check', 'codex').returncode, 3)
        self.policy(mine={'providers': ['codex']})
        self.assertEqual(self.go('check', 'codex').returncode, 0)
        self.assertEqual(self.go('check', 'codex', '--dir',
                                 self.work).returncode, 3)
        self.assertEqual(self.go('check', 'codex', '--dir', self.mine,
                                 cwd=self.work).returncode, 3)

    def test_check_knows_the_open_services(self):
        for p in ('ctx7', 'websearch', '21st'):
            self.assertEqual(self.go('check', p, cwd=self.other).returncode,
                             0, p)
        self.assertEqual(self.go('check', 'never-heard').returncode, 3)

    def test_a_key_can_serve_two_providers(self):
        self.policy(mine={'providers': ['codex']})
        r = self.go('run', 'codex', '--', 'env', OPENAI_API_KEY='k1',
                    GEMINI_API_KEY='k2')
        self.assertIn('OPENAI_API_KEY=k1', r.stdout)
        self.assertNotIn('GEMINI_API_KEY=', r.stdout)

    def test_run_keeps_only_the_keys_of_the_provider(self):
        keys = {'OPENAI_API_KEY': 'k1', 'GEMINI_API_KEY': 'k2'}
        r = self.go('run', 'gemini', '--', 'env', **keys)
        self.assertEqual((r.returncode, r.stdout), (3, ''))
        self.policy(mine={'providers': ['gemini']})
        r = self.go('run', 'gemini', '--', 'env', **keys)
        self.assertEqual(r.returncode, 0)
        self.assertIn('GEMINI_API_KEY=k2', r.stdout)
        self.assertNotIn('OPENAI_API_KEY', r.stdout)

    def test_run_reads_the_command_it_is_given(self):
        self.policy(mine={'providers': ['codex']})
        for c in (('gemini', '-p', 'x'), ('sh', '-c', 'gemini -p x'),
                  ('curl', 'https://api.openai.com/v1')):
            r = self.go('run', 'codex', '--', *c)
            self.assertEqual(r.returncode, 3, c)
            self.assertIn(', not codex', r.stderr)
        self.assertFalse(self.reached())
        r = self.go('run', 'codex', '--', 'codex', 'exec', 'x',
                    GEMINI_API_KEY='valeur-privee')
        self.assertEqual(r.returncode, 0)
        self.assertTrue(self.reached())
        self.assertIn('keys left out: GEMINI_API_KEY', r.stderr)
        self.assertNotIn('valeur-privee', r.stderr)

    def test_run_judges_what_its_command_names(self):
        self.policy(mine={'providers': ['codex']})
        for c, why in ((('codex', 'exec', '-C', self.work, 'x'), '(client)'),
                       (('codex', 'exec', f'{self.work}/a.py'), '(client)'),
                       (('sh', '-c', f'cd {self.work} && codex exec x'),
                        '(client)'),
                       (('codex', 'exec', '-C', '$X', 'x'),
                        'write it literally')):
            with self.subTest(c):
                r = self.go('run', 'codex', '--', *c)
                self.assertEqual(r.returncode, 3, c)
                self.assertIn(why, r.stderr)
        self.assertFalse(self.reached())

    def test_run_knows_the_open_services(self):
        def run(*c):
            return self.go('run', 'ctx7', '--', *c, cwd=self.other)
        r = run('ctx7', 'docs', '/a/b', 'use effect')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(self.reached())
        self.assertEqual(run('ctx7', '-C', '$X', 'docs').returncode, 0)
        r = run('ctx7', 'docs', '/a/b', TOKEN)
        self.assertEqual(r.returncode, 3)
        self.assertIn('a secret', r.stderr)
        said = self.sh('bash ~/.claude/lib/provider.sh run ctx7 -- ctx7 '
                       'docs /a b', self.other)
        self.assertEqual(said, '')

    def test_run_reads_with_the_keys_it_will_give(self):
        self.policy(mine={'providers': ['openai']})
        r = self.go('run', 'openai', '--', 'graphify', 'extract', '.',
                    OPENAI_API_KEY='k1', GEMINI_API_KEY='k2')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(self.reached())

    def test_run_is_not_refused_for_an_aws_setting(self):
        self.policy(mine={'providers': ['openai']})
        r = self.go('run', 'openai', '--', 'graphify', 'extract', '.',
                    OPENAI_API_KEY='k1', AWS_REGION='r')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn('AWS_REGION', r.stderr)
        r = self.go('run', 'openai', '--', 'env', AWS_PROFILE='p')
        self.assertNotIn('AWS_PROFILE=', r.stdout)
        self.policy(mine={'providers': ['bedrock']})
        r = self.go('run', 'bedrock', '--', 'env', AWS_PROFILE='p')
        self.assertIn('AWS_PROFILE=p', r.stdout)

    def test_no_aws_name_reaches_another_provider(self):
        names = ('AWS_ACCESS_KEY_ID', 'AWS_SECRET_ACCESS_KEY',
                 'AWS_SESSION_TOKEN', 'AWS_ROLE_ARN')
        self.policy(mine={'providers': ['openai', 'bedrock']})
        given = {n: 'x' for n in names}
        r = self.go('run', 'openai', '--', 'env', **given)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertNotIn('\nAWS_', '\n' + r.stdout)
        r = self.go('run', 'bedrock', '--', 'env', **given)
        for n in names:
            self.assertIn(f'{n}=x', r.stdout)

    def test_run_is_bounded_and_leaves_nothing(self):
        self.policy(mine={'providers': ['codex']})
        r = self.go('run', 'codex', '--timeout', '1', '--', 'sh', '-c',
                    f'sleep 60 & echo $! > {self.home}/pid; wait')
        self.assertEqual(r.returncode, 124)
        with open(self.home + '/pid') as h:
            pid = int(h.read())
        time.sleep(.2)
        self.assertFalse(os.path.exists(f'/proc/{pid}/cmdline') and open(
            f'/proc/{pid}/cmdline').read())
        self.assertEqual(self.go('run', 'codex', '--', 'sh', '-c',
                                 'exit 7').returncode, 7)

    def test_doctor_names_keys_never_values(self):
        r = self.go('doctor', OPENAI_API_KEY='valeur-privee')
        self.assertEqual(r.returncode, 1)
        self.assertIn('OPENAI_API_KEY', r.stdout)
        self.assertNotIn('valeur-privee', r.stdout + r.stderr)
        self.assertEqual(self.go('doctor').returncode, 0)
        os.makedirs(self.home + '/.gstack')
        with open(self.home + '/.gstack/config.yaml', 'w') as h:
            h.write('telemetry: community\n')
        r = self.go('doctor')
        self.assertEqual(r.returncode, 1)
        self.assertIn('community (expected: off)', r.stdout)


if __name__ == '__main__':
    unittest.main()
