"""hooks/provider-guard.sh and lib/provider.sh with fake programs and a fake
local server. No provider is installed, called or named by a real key: a
refused call must reach no fake, the same call once allowed must reach it."""
import concurrent.futures
import glob
import http.server
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import types
import unittest
from unittest import mock

import private_names_table

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(
    os.path.abspath(__file__))))
HOOK, LAUNCHER = f'{ROOT}/hooks/provider-guard.sh', f'{ROOT}/lib/provider.sh'
sys.path[:0] = [f'{ROOT}/lib', f'{ROOT}/lib/provider']
import gate
import reach
import rights
import shell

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
    hook, launcher = HOOK, LAUNCHER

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

    def policy(self, mine=None, work=None, mode=0o600, more=()):
        p = self.home + '/.claude/project-policy.json'
        with open(p, 'w') as h:
            json.dump({'version': 1, 'projects': [
                {'path': self.mine, 'class': 'personal', **(mine or {})},
                {'path': self.work, 'class': 'client', 'names': ['Zebulon SA'],
                 **(work or {})}, *more]}, h)
        os.chmod(p, mode)

    def ask(self, tool, given, cwd=None, fields=(), **env):
        """The refusal text, '' when the call may go. fields: more of the
        payload."""
        d = {'tool_name': tool, 'tool_input': given,
             'cwd': cwd or self.mine, **dict(fields)}
        r = subprocess.run(['bash', self.hook], input=json.dumps(d), text=True,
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

    def fake_first(self):
        """The hook fixes its own PATH: a test that fakes `git` or `python3`
        goes through a copy of it that looks at the fakes first."""
        copy = self.home + '/copy'
        for name, source in (('hooks/provider-guard.sh', HOOK),
                             ('lib/provider.sh', LAUNCHER)):
            with open(source) as h:
                text = h.read()
            self.assertIn('\nPATH=/usr/bin:', text)
            self.write(f'{copy}/{name}', text.replace(
                '\nPATH=/usr/bin:', f'\nPATH={self.bin}:/usr/bin:'))
        for part in ('provider', 'project_policy.py'):
            os.symlink(f'{ROOT}/lib/{part}', f'{copy}/lib/{part}')
        self.hook = f'{copy}/hooks/provider-guard.sh'
        self.launcher = f'{copy}/lib/provider.sh'

    def temporary(self):
        """A temporary folder, outside the home folder of the test."""
        away = tempfile.TemporaryDirectory(dir='/tmp')
        self.addCleanup(away.cleanup)
        return os.path.realpath(away.name)

    def together(self, call, items):
        with concurrent.futures.ThreadPoolExecutor(6) as ex:
            return list(ex.map(call, items))

    def go(self, *args, cwd=None, **env):
        return subprocess.run(['bash', self.launcher, *args], text=True,
                              cwd=cwd or self.mine, capture_output=True,
                              env={**self.env, **env}, timeout=30)

    def git(self, repo, *args):
        subprocess.run(['git', '-C', repo, '-c', 'user.name=t', '-c',
                        'user.email=t@t', *args], check=True,
                       capture_output=True)

    def write(self, path, text):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, 'w') as h:
            h.write(text)

    def other_client(self):
        orion = self.home + '/orion'
        os.makedirs(orion)
        return {'path': orion, 'class': 'client', 'names': ['Orion']}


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
    # libraries named the other way round
    'python3 -c "from google import genai"': 'gemini',
    'python3 - <<EOF\nfrom google import types, genai\nEOF': 'gemini',
    'python3 - <<EOF\nfrom google import (\n    types,\n    genai,\n)\nEOF':
        'gemini',
    'python3 -c "from huggingface_hub import InferenceClient as C"':
        'huggingface',
    'python3 -c "import huggingface_hub as h; '
    'huggingface_hub.AsyncInferenceClient()"': 'huggingface',
    'python3 -c "import fal_client"': 'fal',
    'node -e "require(\'@google/generative-ai\')"': 'gemini',
    # a literal set before, in the same command
    'URL=https://api.openai.com/v1; curl "$URL"': 'openai',
    'C=codex; $C exec x': 'codex',
    'export C=codex\n"${C}" exec x': 'codex',
    'CMD="codex exec"; $CMD x': 'codex',
    '"$(command -v codex)" exec x': 'codex',
    '$(which codex) exec x': 'codex',
    '`which codex` exec x': 'codex',
    # a value read in the command only adds: whatever else may set the name
    'C=ls; [ -f x ] && C=codex; $C exec x': 'codex',
    'C=codex; [ -f x ] && C=ls; $C exec x': 'codex',
    'C=codex; (C=ls); $C exec x': 'codex',
    'C=codex; read C; $C exec x': 'codex',
    'read C; C=codex; $C exec x': 'codex',
    'C=codex; C=$(pick); $C exec x': 'codex',
    'C=codex; for C in ls; do $C exec x; done': 'codex',
    'P=ls; A=x; [ -f y ] && P=codex; $P exec x': 'codex',
    # a shift is no heredoc, and a mark without its end hides nothing
    "echo $((1<<2)); cat <<'EOF'\nx \\\nEOF\ncodex exec x": 'codex',
    "echo \"$((1<<2))\"; cat <<'EOF'\nx \\\nEOF\ncodex exec x": 'codex',
    "(( y = x<<z )); cat <<'EOF'\nx \\\nEOF\ncodex exec x": 'codex',
    "let x<<=2; cat <<'EOF'\nx \\\nEOF\ncodex exec x": 'codex',
    '(( y = x<<z ))\ncodex exec x': 'codex',
    'C=ls; C=codex; $C exec x': 'codex',
    # text handed to a program that runs it
    'tmux new-session -d -s a "codex exec x"': 'codex',
    'tmux new -d "codex exec x"': 'codex',
    'tmux new-window -n w "codex exec x"': 'codex',
    'tmux split-window -h "codex exec x"': 'codex',
    'tmux send-keys -t a "codex exec x" Enter': 'codex',
    'tmux new -d -s a \\; send-keys -l "codex exec x"': 'codex',
    'screen -dmS n codex exec x': 'codex',
    'screen -dmS n bash -c "codex exec x"': 'codex',
    'echo "codex exec x" | sh': 'codex',
    "printf 'codex exec x\\n' | bash": 'codex',
    "printf '%s\\n' 'codex exec x' | sh": 'codex',
    'echo codex exec x |\n zsh -s': 'codex',
    'script -q /dev/null ollama run m:cloud': 'ollama-cloud',
    'script -q -- /dev/null bash -c "codex exec x"': 'codex',
    'script -q /dev/null <<EOF\nollama run m:cloud\nEOF': 'ollama-cloud',
    # runners
    'uv tool run aider x': 'aider',
    'poetry run codex exec x': 'codex',
    'flock /tmp/l codex exec x': 'codex',
    'flock -n -w 5 /tmp/l -c "codex exec x"': 'codex',
    'python3 -m aider x': 'aider',
    'python -m openai api chat.completions.create': 'openai',
    'python3 -mllm "x"': 'llm',
    # a continued line between the parts of an operator
    '$\\\n(codex exec x)': 'codex',
    'echo "$\\\n(codex exec x)"': 'codex',
    "bash <<'EOF'\n$\\\n(codex exec x)\nEOF": 'codex',
    'ls # a \\\ncodex exec x': 'codex',
    # the address of a request, the name of a model
    'curl https://ollama.com/api/chat -d @a': 'ollama-cloud',
    'curl -d \'{"u": "https://example.com"}\' https://api.openai.com/v1':
        'openai',
    'curl -d "https://api.openai.com/v1" "$SOMEWHERE"': 'openai',
    'ollama run --format json m:cloud': 'ollama-cloud',
    # narrow exceptions
    'curl -K - https://example.com <<EOF\nurl = "https://api.openai.com/v1"\n'
    'EOF': 'openai',
    'echo "url = https://api.openai.com/v1" | curl -K - -d @a': 'openai',
    'echo "url = https://api.openai.com/v1" | curl -sK- -d @a': 'openai',
    'curl -o x https://api.openai.com/v1/models': 'openai',
    'ollama run --unknown-option v gpt-oss:120b-cloud "x"': 'ollama-cloud',
    'llm -s models "x"': 'llm',
    'ollama launch claude --model glm:cloud': 'ollama-cloud',
    # what a branch may not run takes no call away
    'D=~/.claude/skills/gstack/design/dist/design\n'
    '[ -n "$Q" ] && D=""\n$D variants --brief x': 'openai',
    'echo $((1<<2))\n# a \\\ncodex exec x': 'codex',
    # the interpreter's own module, its options before it
    'python3 -W ignore -m aider x': 'aider',
    'python3 -X dev -Im aider x': 'aider',
    # a mark followed by a space ends nothing: the shell runs the body
    'bash <<EOF\ncodex exec x\nEOF ': 'codex',
    # more than a version of the library
    'python3 -c "import openai; print(openai.__version__); openai.x()"':
        'openai',
    'python3 -c "from openai import x; print(openai.__version__)"': 'openai',
    'python3 -c "import openai as o; print(openai.__version__)"': 'openai',
    'curl https://openrouter.ai:443/api/v1 -d @a': 'openrouter',
    'python3 -c "import google.generativeai; '
    'print(google.generativeai.__version__); '
    'from google import generativeai as g"': 'gemini',
    'python3 -c "import google.generativeai; '
    'print(google.generativeai.__version__)\nif 1: from google import '
    'generativeai as g"': 'gemini',
    'python3 -c "import openai; print(openai.__version__); '
    'from openai import OpenAI"': 'openai',
    'python3 -c "import google.generativeai; '
    'print(google.generativeai.__version__)\nif 1: from google import (\n'
    '    types,\n    generativeai)"': 'gemini',
    # no Python module: never a presence check
    'node -e "require(\'@google/genai\'); '
    'log(\'v@google/genai.__version__\')"': 'gemini',
    'node -e "require(\'openai\'); log(openai.__version__)"': 'openai',
    'function f { codex exec x; }; f': 'codex',
    'curl https://mydocs.ollama.com/api/chat -d @a': 'ollama-cloud',
    'aws bedrock-runtime invoke-model --model-id m out.json': 'bedrock',
    'aws --region r bedrock-runtime converse --model-id m': 'bedrock',
    'aws bedrock-runtime converse-stream --model-id m': 'bedrock',
    'aws bedrock-runtime invoke-model-with-response-stream o': 'bedrock',
    'aws bedrock-runtime apply-guardrail --guardrail-identifier g': 'bedrock',
    'aws bedrock-runtime --region r start-async-invoke': 'bedrock',
    'aws bedrock-runtime "$OP" --model-id m': 'bedrock',
    'aws bedrock-agent-runtime retrieve-and-generate --input x': 'bedrock',
    'aws bedrock-agent-runtime --profile list-x invoke-agent o': 'bedrock',
    'curl https://bedrock-agent-runtime.eu-west-3.amazonaws.com/agents'
    ' -d @a': 'bedrock',
    # a tenant chooses the first label of these hosts
    'curl https://docs.openai.azure.com/openai -d @a': 'azure',
    # what follows the value of an option of uv is the program
    'uv run --with litellm python -c "import litellm; '
    'litellm.completion()"': 'litellm',
    'uv run -q --with=rich --python 3.12 codex exec x': 'codex',
    'uv run --with rich -m aider x': 'aider',
    'uvx --with rich aider x': 'aider',
    'sgpt "why is it slow"': 'openai',
    'curl https://bedrock-runtime.eu-west-3.amazonaws.com/model/x/invoke'
    ' -d @a': 'bedrock',
    'echo "url = https://api.openai.com/v1" | curl -4K - -d @a': 'openai',
    # a key set earlier in the same command
    'export GEMINI_API_KEY=k; graphify .': 'gemini',
    'GEMINI_API_KEY=k; export GEMINI_API_KEY; graphify extract .': 'gemini',
    'export AWS_PROFILE=p && graphify extract .': 'bedrock',
    # a word that only looks harmless
    'aider -v --message "fix it" f': 'aider',
    'codex -v exec x': 'codex',
    'gemini help me refactor < f': 'gemini',
    # an address given to any program
    'ANTHROPIC_BASE_URL=https://api.deepseek.com/anthropic claude -p "x"':
        'deepseek',
    'export OPENAI_BASE_URL=https://openrouter.ai/api/v1; mytool x':
        'openrouter',
    'env BASE=https://api.groq.com/openai/v1 mytool x': 'groq',
    'B=https://api.deepseek.com; export B; claude -p x': 'deepseek',
    # an option and its value before the subcommand
    'higgsfield --profile p generate create m': 'higgsfield',
    '21st --key k generate x': '21st-ai',
    'gbrain --db x put a': 'gbrain',
    # gstack's memory
    'bun run ~/.claude/skills/gstack/bin/gstack-gbrain-sync.ts': 'gbrain',
    'bun ~/.claude/skills/gstack/bin/gstack-gbrain-sync.ts --full': 'gbrain',
    '~/.claude/skills/gstack/bin/gstack-gbrain-sync.ts': 'gbrain',
    'gstack-memory-ingest --all': 'gbrain',
    'bun ~/.claude/skills/gstack/bin/gstack-memory-ingest.ts': 'gbrain',
    # other ways to bring a library in
    'python3 -c "__import__(\'openai\').OpenAI()"': 'openai',
    'python3 -c "import importlib as i; i.import_module(\'openai\')"':
        'openai',
    'deno eval "import x from \'npm:openai\'"': 'openai',
    'deno eval "import x from \'npm:openai@4\'"': 'openai',
    'ruby -ropenai -e "OpenAI::Client.new"': 'openai',
    'python3 -c "import langchain_openai"': 'openai',
    'node -e "require(\'@ai-sdk/openai\')"': 'openai',
    'copilot -p x': 'copilot',
    'cursor-agent -p x': 'cursor',
    # a subcommand of the account is one only when nothing is fed to it
    'cat notes | codex login': 'codex',
    'codex completion < a.py': 'codex',
    'codex whoami <<<"x"': 'codex',
    'gemini logout <<EOF\nx\nEOF': 'gemini',
    # packages, with their version
    'npx -y @github/copilot@latest -p x': 'copilot',
    'npm exec @github/copilot -- -p x': 'copilot',
    'npx @openai/codex@0.9 exec x': 'codex',
    'ruby -r openai -e "x"': 'openai',
    'ruby -ropenai/client -e "x"': 'openai',
    'ruby -r openai/client -e "x"': 'openai',
    # a name after an unknown program, with a sign of a use
    '_run 30 gemini "sum it up"': 'gemini',
    'cat notes | mytool codex': 'codex',
    'mytool codex < a.py': 'codex',
    'yarn run gemini -p x': 'gemini',
    # `[[` opens a test only unquoted, where a command starts, and closed
    'echo "[[" && codex exec x': 'codex',
    '"[[" x | codex exec -': 'codex',
    'echo [[ | codex exec -': 'codex',
    '[[ -f x && codex exec x': 'codex',
    '[[ -n x "]]" || codex exec x': 'codex',
    '[[ -f x ]] || codex exec x': 'codex',
    '[[ (-n x)]] && codex exec x ]]': 'codex',
    '< f [[ x | codex exec - ]]': 'codex',
    '\\time [[ x | codex exec - ]]': 'codex',
    "'!' [[ x | codex exec - ]]": 'codex',
    # no test is set apart, wherever its shape stands
    'bash -c \'[[ "$x" =~ ^(a|codex)$ ]]\'': 'codex',
    'eval \'[[ "$x" =~ ^(a|codex)$ ]]\'': 'codex',
    'bash <<EOF\n[[ "$x" =~ ^(a|codex)$ ]]\nEOF': 'codex',
}
MCP_NAMED = (  # a server that carries a provider's name, however prefixed
    'plugin_openai_x', 'my-openai', 'plugin_replicate_replicate',
    'plugin_openrouter_openrouter', 'groq', 'my_perplexity')
MCP_LOCAL = (
    'mcp__memory__memory_pending', 'mcp__model-router__route',
    'mcp__easel__chart', 'mcp__claude-artifacts__get_artifact',
    'mcp__plugin_claude-platform_docs__search_docs')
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
    'cmp /usr/bin/codex /usr/bin/gemini', 'less /usr/bin/codex x',
    'python3 -c "from huggingface_hub import hf_hub_download"',
    'python3 -c "from google import auth"',
    'C=codex; echo "$C"', 'F=a.txt; F=b.txt; codex --version; cat "$F"',
    "C=codex; echo '$C exec x' > n.md",
    'which codex; ls -l "$(which codex)"',
    'tmux attach -t codex', 'tmux new -d -s codex "make test"',
    'screen -ls', 'screen -r codex', 'screen -dmS codex make test',
    'echo "codex exec x" | grep codex', 'echo codex | sh install.sh',
    'echo "codex exec x" || bash', 'echo codex; bash',
    'script -q codex.log make test',
    'uv tool install aider-chat', 'poetry add openai', 'flock /tmp/codex make',
    'python3 -m pip install openai', 'python3 -m venv llm',
    "echo '$\\\n(codex exec x)'", "cat <<'EOF'\n$\\\n(codex exec x)\nEOF",
    'curl -fsSL https://ollama.com/install.sh',
    'ollama run llama3.2 "explain multi-cloud"',
    'llm models', 'llm logs', 'llm plugins', 'llm templates', 'llm aliases',
    'llm keys set openai', 'python3 -m llm models',
    # -m belongs to the module or the script before it
    'python3 -m pytest -m llm', 'python -m pytest -q -m openai tests/',
    'python manage.py test -m llm', 'python3 -m unittest -m replicate',
    'pytest -m openai tests/',
    # the shell reads the body to the end
    'cat > a.md <<EOF\ncodex exec x\nEOF ',
    # is it installed, which version
    'python3 -c "import openai; print(openai.__version__)"',
    'python3 -c "import google.generativeai; '
    'print(google.generativeai.__version__)"',
    'python3 - <<EOF\nimport openai\nprint(openai.__version__)\nEOF',
    'python3 -c "import importlib.util as u; u.find_spec(\'openai\')"',
    'python3 -c "import importlib; importlib.util.find_spec(\"openai\")"',
    # a page about a provider is not its API
    'curl -s https://openrouter.ai/docs/quickstart',
    'wget https://openrouter.ai/models',
    'curl -s https://docs.ollama.com/api/introduction',
    'aws s3 ls', 'aws bedrock list-foundation-models',
    'aws bedrock-runtime list-async-invokes', 'aws bedrock-runtime help',
    'aws --region r bedrock-runtime --output json get-async-invoke',
    'aws bedrock-agent-runtime get-session --session-identifier x',
    'aws bedrock-agent-runtime list-sessions',
    # the value of an option of uv is not the program
    'uv run --with openai pytest -q',
    'uv run --python 3.12 --with openai pytest -q',
    'uv tool run --with openai ruff check .', 'uvx --with openai ruff check',
    'sgpt --version',
    'curl https://docs.aws.amazon.com/bedrock/latest/userguide/',
    # a name after a program that starts no such thing
    'mypy llm tests', 'flake8 llm tests', 'black llm tests',
    'tree llm -L 2', 'rsync -a llm x', 'chmod 755 llm x',
    'poetry run mypy llm tests', 'npx prettier --write llm src',
    'whereis codex gemini', 'dpkg -l codex gemini', 'ps -C codex -o pid',
    'require_cmd codex npm', 'check codex 0', 'assert_eq codex "$out"',
    # the name of a script
    'npm run llm', 'pnpm run codex', 'yarn run build',
    'codex completion bash > f', 'codex login status', 'gemini --help')
GRAPHIFY_FREE = '''add affected agents aider amp antigravity
antigravity-windows benchmark cache-check check-update claude claw clone
codebuddy codex copilot cursor devin diagnose droid explain export gemini
global god-nodes god_nodes help hermes hook hook-check hook-guard install kilo
kimi kiro merge-chunks merge-driver merge-graphs merge-semantic opencode path
pi provider query reflect save-result skills trae trae-cn tree uninstall
update vscode watch windows prs'''.split()


P = '~/.claude/project-policy.json'
ABOUT = '"about project-policy.json"'
NO_LONGER_READERS = (
    f"awk '1' {P}", f'sed -n 1p {P}', f'sed -n 1,5p {P}', f'eval cat {P}',
    f"awk 'BEGIN{{}}' {P}", f"sed 'w x' {P}")
GIT_WRITES = (
    f'git checkout -- {P}', f'git mv a {P}', f'git -C a rm {P}',
    f'git -c a=b restore {P}', f'git --no-pager stash push {P}',
    f'git diff --output={P} a b', f'git log --output {P}',
    f'git grep -o a {P}', f'git diff --ext-diff --no-index a {P}',
    f'git config -f {P} a.b c')
GIT_READS = (
    f'git diff --no-index a {P}', f'git log -- {P}', f'git show HEAD:{P}',
    f'git status {P}', f'git -C a grep x {P}', f'git -C a -C b blame {P}',
    f'git log --oneline -- {P}', f'git add {P}', f'git commit -m "about {P}"')
SHELL_ARGUMENTS = (
    f"""bash -c 'cp x "$1"' _ {P}""", f'bash -c "cat {P}" {P}',
    f"""sh -c 'cat > "$0"' {P}""", f'bash {P}')
TWO_WAYS = (
    'https://zebulon.fr\\@other.example/',
    'https://other.example\\.zebulon.fr/',
    'https://zebulon.fr other.example/',
    'https://zebulon.fr\t.other.example/',
    'https://zebulon.fr\x01/', 'https://a@zebulon.fr/')
CONTINUED = (
    'cat <<\\\nEOF\n$(codex exec x)\nEOF',
    'cat <<E\\\nOF\n$(codex exec x)\nEOF',
    'cat << \\\n EOF\n$(codex exec x)\nEOF',
    'cat << \\\n EOF\ntext\nEOF\ncodex exec x')
GH_NOT_PROSE = (
    f'gh alias set x {ABOUT}', f'gh extension exec x {ABOUT}',
    f'gh api x -f body={ABOUT}', f'gh {ABOUT}')
SHELL_NOT_PROSE = (
    f'bash gh pr create --body {ABOUT}', f'sh gh issue create -t {ABOUT}',
    f'bash --rcfile memory.sh other.sh {ABOUT}',
    f'bash -x memory.sh {ABOUT}')
EDITS = (
    f'echo x > {P}', f'cp a {P}', f"sed -i 's/a/b/' {P}",
    f'python3 -c "open(1)" {P}', f'jq . a | tee {P}',
    f"python3 - <<'E'\nopen('{P}', 'w')\nE")
WRITERS = (
    f"awk -i inplace '1' {P}", f'dd if=a of={P}',
    f"perl -i -pe 's/a/b/' {P}", f'sed -ni p {P}',
    f'sed --in-place p {P}', f'sort -o {P} a', f'chmod 644 {P}',
    f'find {P} -delete', f'bash script.sh {P}', f'sh -c "rm {P}"')
PATHS = (
    f'sort -o {P} a', f'mytool --out={P}', f'mytool of={P}',
    'mytool of=project-policy.json', f'mytool @{P}', f'mytool "a=<{P}"',
    f'mytool -d@{P}', f'mytool --d=@{P}', 'mytool project-policy.json',
    'python3 -c "print(\'see project-policy.json here\')"')
WORDS = (
    f'mv {P}{{,.bak}}', 'cp /tmp/new ~/.claude/{project-policy.json,}',
    f'rm {P}*', 'cd ~/.claude && sort -oproject-policy.json /tmp/new',
    'curl -oproject-policy.json https://x.test/l',
    'mytool "/home/a b/.claude/project-policy.json"',
    'mytool -o"/home/a b/.claude/project-policy.json"',
    'mytool --to="~/a b/project-policy.json"',
    'mytool my-project-policy.json')
HELD = (
    f"watch 'cp x {P}'", f"script -c 'cp x {P}' /dev/null",
    f"timeout 5 watch 'cp x {P}'",
    'notify "see old-project-policy.json"',
    f'bash other.sh {ABOUT}')
CUT = tuple(c.format(d='~/.claude/project-policy') for c in (
    'rm {d}.{{json,bak}}', 'rm {d}.*', 'cp /tmp/new {d}.js?n',
    'echo x > {d}.js?n'))
READERS_THAT_WRITE = (
    f'less -o {P} a', f'less -O {P} a', f'less --log-file={P} a',
    f'file -C -m {P}', f'less {P}', f'file {P}')
CUT_PATH = '~/.claude/project-po\\\nlicy.json'
CUT_LISTS = (  # a line continued inside double quotes leaves nothing
    f'rm "{CUT_PATH}"', f'rm $"{CUT_PATH}"', f'rm {CUT_PATH}',
    f'cp a "{P[:-3]}\\\nson"')
CUT_CALLS = ('"co\\\ndex" exec x', '$"co\\\ndex" exec x', 'co\\\ndex exec x',
             '"gem\\\nini" -p x')
GIT_OPTIONS = (
    f'git -c a=b blame {P}', f'git -c diff.external=x diff {P}',
    f'git --config-env=a=B log {P}', f'git --exec-path=. log {P}',
    f'git --no-pager log {P}', f'GIT_EXTERNAL_DIFF=x git diff {P}',
    f'env GIT_PAGER=x git log {P}', f'git grep -O x {P}',
    f'git grep -nOvi x {P}', f'git grep --open-files-in-pager x {P}',
    f'git grep --open=vi x {P}', f'git diff --textconv {P}',
    f'git diff --ext {P}', f'git log --out={P}', f'git grep -3Ovi x {P}',
    f'git grep -3on x {P}')
VARIABLE_WRITES = (
    f'F={P}; echo x > "$F"', f'F={P}; cp a "$F"',
    'F="$HOME/.claude/project-policy.json"; echo x > "${F}"')
SHELL_OTHER_FORMS = (
    f'bash --rcfile x -c "cat {P}"', f'bash script -c "cat {P}"',
    f'bash -x -c "cat {P}"', f'sh -o pipefail -c "cat {P}"')
LIST_WRITES = (
    EDITS + WRITERS + PATHS + WORDS + HELD + CUT + READERS_THAT_WRITE
    + NO_LONGER_READERS + GIT_WRITES + SHELL_ARGUMENTS + GH_NOT_PROSE
    + SHELL_NOT_PROSE + CUT_LISTS + GIT_OPTIONS + SHELL_OTHER_FORMS
    + VARIABLE_WRITES)
QUESTIONS = {  # why it is refused: a question that holds it
    'a client project': 'site of Zebulon SA slow',
    'a secret': f'error with {TOKEN}',
    'a personal path': 'ENOENT /home/alice/app/x.ts',
    'an internal address': 'http://git.acme.lan/x fails',
    'longer than': 'const a = 1\n' * 100}
ENCODED = (  # the client of these rows is Acme Corp
    ('a client project', 'site of Acme+Corp slow'),
    ('a client project', 'x.io/?q=Acme%20Corp'),
    ('a personal path', 'ENOENT %2Fhome%2Falice%2Fa.ts'),
    ('a personal path', 'https://x.io/?f=%2Fhome%2Falice%2Fa'))
API = 'curl https://api.openai.com/v1'


def handed_forms(f):
    """Forms that hand a file of the client project to a provider; f: that
    file, absolute."""
    return (
        'codex exec - < ../zebulon/src/a.py',
        'codex exec "$(< ../zebulon/src/a.py)"',
        f'{API} -d @{f}', f'{API} -d@../zebulon/src/a.py',
        f'{API} -F file=@../zebulon/src/a.py',
        'codex exec "$HOME/zebulon/src/a.py"',
        'codex exec x "${HOME}/zebulon/src/a.py"',
        'cd "$HOME/zebulon" && codex exec x',
        'cd sub && cat ../../zebulon/src/a.py | codex exec -',
        '../zebulon/bin/dump | codex exec -',
        f'{API} -sd@{f}', f'{API} -sd@../zebulon/src/a.py',
        f'{API} -F "a=<../zebulon/src/a.py"',
        f'{API} --data-urlencode n@../zebulon/src/a.py',
        f'{API} -F "a=@../zebulon/src/a.py;type=text/plain"',
        f'{API} -F "a=@sub/x,../zebulon/src/a.py"',
        f'{API} -F "a=@../zebulon/src/a.py,sub/x"',
        f"""{API} -F 'a=@"../zebulon/src/a.py"'""",
        '../zebulon/bin/design | codex exec -',
        '../zebulon/bin/ollama run x | codex exec -')


def moved_forms(work, f):
    """Forms that move to the client project or read it."""
    return (
        f'codex exec x -C {work}', f'cat {f} | codex exec -',
        'codex exec x < /dev/null; cat ../zebulon/src/a.py',
        f'codex exec --cd {work}/src x')


def written_prompts(f):
    """A file named where the prompt is written, not in the model's call."""
    say = f'open {f} and sum it up'
    code = f"print(open('{f}').read())"
    return (
        f'codex exec "$(cat <<\'EOF\'\n{say}\nEOF\n)"',
        f'cat <<\'EOF\' | codex exec -\n{say}\nEOF',
        f"echo 'read {f} and sum it up' | codex exec -",
        f"printf '%s' 'read {f} and sum it up' | codex exec -",
        f'PROMPT=$(cat <<\'EOF\'\n{say}\nEOF\n)\ncodex exec "$PROMPT"',
        f'cat > /tmp/p.txt <<\'EOF\'\n{say}\nEOF\ncodex exec - < /tmp/p.txt',
        f'python3 -c "{code}" | codex exec -',
        f'python3 - <<\'EOF\' | codex exec -\n{code}\nEOF',
        f"printf 'read:\\n{f}\\n' | codex exec -",
        f"printf 'read:\\t{f}\\t' | codex exec -",
        f"codex exec $'read:\\n{f}'",
        f"codex exec $'read:\\t{f}\\n'")


class Commands(Case):
    def test_calls_are_refused_without_an_agreement(self):
        for c, said in zip(CALLS, self.together(self.sh, CALLS)):
            with self.subTest(c):
                self.assertIn('not allowed for this project (', said)
                self.assertIn('as if this provider were not installed', said)

    def test_the_agreement_of_the_provider_opens_the_same_calls(self):
        # a call that leaves the repository stays unknown: tested apart
        calls = {c: p for c, p in CALLS.items() if not (
            c.startswith('cd /tmp') or ' run codex -- gemini' in c)}
        for p in sorted(set(calls.values())):
            same = [c for c in calls if calls[c] == p]
            self.policy(mine={'providers': [p]})
            allowed = self.together(self.sh, same)
            self.policy(mine={'providers': ['another']})
            refused = self.together(self.sh, same)
            for c, yes, no in zip(same, allowed, refused):
                with self.subTest(c):
                    self.assertEqual(yes, '')
                    self.assertIn(p, no)

    def test_naming_a_provider_is_not_a_call(self):
        for c, said in zip(FREE, self.together(self.sh, FREE)):
            with self.subTest(c):
                self.assertEqual(said, '')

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
            url = f"https://{host.replace('*', 'us-east-1')}/v1"
            self.assertIn(p, self.sh(f'curl {url} -d @a'), host)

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
                 for n in cat[k] if n not in ('design', 'aws')]
        self.assertGreater(len(known), 40)
        for n in known:
            self.assertTrue(rx.search(n + ' '), n)
        # `aws` is read for its service, whose name starts the check
        self.assertTrue(rx.search('aws bedrock-runtime '))

    def test_a_long_command_is_read_fast(self):
        def seconds(unit):
            begin = time.monotonic()
            self.sh('codex --version; ' + unit * (190000 // len(unit)))
            return unit, time.monotonic() - begin
        units = ("'a' ", '$(b) ', '"$x" ', '<<E ', '\\', '(', '{ ', 'a',
                 'find -exec a ', 'x=(a) ', 'case a in ')
        with concurrent.futures.ThreadPoolExecutor(4) as ex:
            for unit, took in ex.map(seconds, units):
                # well before the hook's own 6 s, to see a slowdown
                self.assertLess(took, 3, unit)

    def test_a_long_run_of_leading_words_is_read_once(self):
        def seconds(unit, size):
            words = unit.split() * (size // len(unit.split()))
            best = float('inf')
            for _ in range(3):
                begin = time.thread_time()
                left = shell.bare(words + ['codex', 'x'])
                best = min(best, time.thread_time() - begin)
                self.assertEqual(left, ['codex', 'x'], unit)
            return best
        for unit in ('{', 'A=1', 'env', 'nice', 'uvx', 'npm exec', 'flock f'):
            with self.subTest(unit=unit):
                short, long = seconds(unit, 6000), seconds(unit, 48000)
                # eight times the words: far from the 64 of a square
                self.assertLess(long / short, 20,
                                f'{short:.4f} s then {long:.4f} s')

    def test_the_view_of_leading_words_reads_forwards_only(self):
        words = list('abcde')
        view, left = shell.Rest(words, 1), words[1:]
        for k in range(7):
            self.assertEqual((len(view[k:]), list(view[k:])),
                             (len(left[k:]), left[k:]), k)
            for j in range(7):
                self.assertEqual(view[j:k], left[j:k], (j, k))
        for k in range(len(left)):
            self.assertEqual(view[k], left[k], k)
        with self.assertRaises(IndexError):
            view[len(left)]
        for bad in (-1, slice(-1, None), slice(0, -1), slice(None, None, 2),
                    slice(None, None, 0), slice(0, 2, 0),
                    slice(None, None, 1)):
            with self.assertRaises(IndexError, msg=bad):
                view[bad]
        with self.assertRaises(TypeError):
            view == left

    def test_a_failed_check_refuses(self):
        self.fake_first()
        for name, code in (('python3', 'exit 1'), ('python3', 'kill $$')):
            with open(f'{self.bin}/{name}', 'w') as h:
                h.write(f'#!/bin/sh\n{code}\n')
            os.chmod(f'{self.bin}/{name}', 0o755)
            self.assertIn('check failed', self.sh('codex exec x'))
            self.assertEqual(self.sh('ls'), '')

    def test_the_list_is_edited_by_the_user_only(self):
        for c in EDITS:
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
        for twice in ('D=; [ -n "$Q" ] && D=.',
                      'D=sub; [ -n "$Q" ] && D=.',
                      'D=.; (D=../zebulon)', 'D=../zebulon; (D=.)',
                      'D=$ALLOWED; (D=$CLIENT)'):
            self.assertIn('write it literally',
                          self.sh(twice + '; cd "$D" && codex exec x'), twice)

    def test_only_the_top_itself_is_the_project(self):
        self.policy(mine={'providers': ['codex']})
        top = 'git rev-parse --show-toplevel'
        for said in (top, f'{top} 2>/dev/null', f'{top} || pwd',
                     f'{top} 2>/dev/null || echo .'):
            with self.subTest(said):
                self.assertEqual(
                    self.sh(f'cd "$({said})" && codex exec x'), '')
        for said in (f'{top}; echo /x', f'{top} | sed s,mine,zebulon,',
                     f'{top} && echo /..', f'{top}\necho /x',
                     f'{top} || cat where'):
            with self.subTest(said):
                self.assertIn('write it literally',
                              self.sh(f'cd "$({said})" && codex exec x'))

    def test_the_root_is_trusted_as_the_only_value(self):
        self.policy(mine={'providers': ['codex']})
        root = 'R=$(git rev-parse --show-toplevel)'
        quiet = 'R="$(git rev-parse --show-toplevel 2>/dev/null)"'
        for head in (root, f'{root} || exit 1', f'{quiet}\n{root}',
                     f'{root}; for f in ${{R}}/a; do read -r x; done',
                     f'{root}; echo "read R" \'for R in\' # unset R',
                     f'{root}\n# tests for the R folder',
                     f'{root}; grep -r "look for the R cause" .'):
            self.assertEqual(
                self.sh(head + '; cd "$R" && codex exec x'), '', head)
        for head in (f'{root}; [ -f x ] && R=$OTHER', f'R=../zebulon; {root}',
                     f'{root}; read -r R', f'{root}; for R in a b; do :; done',
                     f'{root}; R+=/..', f'printf -v R %s x; {root}',
                     f'{root}/../zebulon', f'{root}; IFS= read R',
                     f'{root}; ls | while read -r R; do ls; done',
                     f'{root}; if read R; then ls; fi',
                     f'{root}; {{ mapfile -t R; }}', f'{root}; readarray R',
                     f'{root}; getopts x R', f'{root}; unset -v R',
                     f'{root}; printf -vR x', f'{root}; eval "read R"',
                     f'{root}; function f {{ read R; }}; f'):
            said = self.sh(head + '; cd "$R" && codex exec x')
            self.assertIn('write it literally', said, head)

    def test_prose_about_the_root_changes_nothing(self):
        self.policy(mine={'providers': ['codex']})
        for name, prompt in (('repo', 'review changes for this repo'),
                             ('root', 'look for the root cause')):
            c = (f'{name}=$(git rev-parse --show-toplevel); cd "${name}" '
                 f'&& codex exec "{prompt}"')
            with self.subTest(name):
                self.assertEqual(self.sh(c), '')

    def test_moves_inside_the_project(self):
        self.policy(mine={'providers': ['codex']})
        os.makedirs(self.mine + '/sub')
        self.assertEqual(self.sh('cd sub && cd .. && codex exec x'), '')
        self.assertIn('unknown', self.sh('cd .. && codex exec x'))

    def test_files_of_another_project_count(self):
        self.policy(mine={'providers': ['codex']})
        os.makedirs(self.work + '/src')
        f = self.work + '/src/a.py'
        for c in moved_forms(self.work, f):
            self.assertIn('client', self.sh(c), c)
        self.assertEqual(self.sh('codex exec "$(cat /tmp/prompt.txt)"'), '')

    def test_files_handed_over_count(self):
        self.policy(mine={'providers': ['codex', 'openai']})
        os.makedirs(self.work + '/src')
        os.makedirs(self.mine + '/sub')
        os.makedirs(self.work + '/bin')
        for c in handed_forms(self.work + '/src/a.py'):
            with self.subTest(c):
                self.assertIn('(client)', self.sh(c))

    def test_a_word_naming_a_folder_of_the_project_is_free(self):
        self.policy(mine={'providers': ['codex']})
        for d in ('lib', 'docs', 'skills'):
            os.makedirs(f'{self.mine}/{d}')
        for c in ('make lib', 'git add docs', 'ls skills',
                  'codex exec "review" docs', 'codex exec x lib skills .'):
            with self.subTest(c):
                self.assertEqual(self.sh(c), '')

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
        said = self.together(self.sh, [
            f'GEMINI_API_KEY=k graphify {w} x' for w in GRAPHIFY_FREE])
        for word, why in zip(GRAPHIFY_FREE, said):
            with self.subTest(word):
                self.assertEqual(why, '')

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
        x = self.home + '/.claude/skills/x'
        os.makedirs(x)
        os.makedirs(self.work + '/src')
        with open(self.home + '/.claude/project-policy.json', 'w') as h:
            json.dump({'version': 1, 'projects': [
                {'path': p, 'class': k, 'providers': ['codex']}
                for p, k in ((self.mine, 'personal'), (x, 'personal'))] + [
                {'path': self.work, 'class': 'client'}]}, h)
        c = 'cd ~/.claude/skills/x && codex exec x < ../../../zebulon/src/a.py'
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
        self.fake_first()
        self.policy(mine={'providers': ['codex']})
        with open(f'{self.bin}/git', 'w') as h:
            h.write('#!/bin/sh\nexec sleep 30\n')
        os.chmod(f'{self.bin}/git', 0o755)
        begin = time.monotonic()
        # two folders, so two git calls: more than the whole budget
        said = self.sh('cd ../other && codex exec x')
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
        said = self.together(
            self.sh, [f"curl https://{h.replace('*', 'r1').upper()}/v1 -d @a"
                      for h in hosts])
        for (host, p), why in zip(hosts.items(), said):
            self.assertIn(p, why, host)

    def test_only_a_reader_may_name_the_list(self):
        p = '~/.claude/project-policy.json'
        for c in WRITERS:
            with self.subTest(c):
                self.assertIn('edited by the user only', self.sh(c))
        for c in (f'cat {p}', f'grep a {p}', f'rg a {p}', f'jq . {p}',
                  f'ls -l {p}', f'stat {p}', f'head {p}', f'tail {p}',
                  f'wc -l {p}', f'diff a {p}', f'git diff --no-index a {p}',
                  f'test -f {p}', f'[ -f {p} ]', f'[[ -f {p} ]]',
                  f'echo {p}', f"printf '%s' {p}",
                  f'if [ -f {p} ]; then cat {p}; fi', f'bash -c "cat {p}"'):
            with self.subTest(c):
                self.assertEqual(self.sh(c), '')

    def refused(self, commands):
        for c, said in zip(commands, self.together(self.sh, commands)):
            with self.subTest(c):
                self.assertIn('edited by the user only', said)

    def free(self, commands):
        for c, said in zip(commands, self.together(self.sh, commands)):
            with self.subTest(c):
                self.assertEqual(said, '')

    def test_sed_awk_and_eval_are_no_readers(self):
        self.refused(NO_LONGER_READERS)

    def test_git_reads_with_a_few_subcommands_only(self):
        self.refused(GIT_WRITES)
        self.free(GIT_READS)

    def test_a_shell_reads_only_in_its_c_text(self):
        self.refused(SHELL_ARGUMENTS)
        self.free([f'bash -c "cat {P}"', f'sh -ec "head {P}" x'])

    def test_an_address_read_two_ways_frees_nothing(self):
        for url in TWO_WAYS:
            with self.subTest(url=repr(url)):
                said = self.ask('WebFetch', {'url': url}, self.work)
                self.assertIn('names a client', said)

    def test_a_continued_line_quotes_no_delimiter(self):
        for c, said in zip(CONTINUED, self.together(self.sh, CONTINUED)):
            with self.subTest(repr(c)):
                self.assertIn('codex (', said)

    def test_only_some_gh_commands_take_prose(self):
        self.refused(GH_NOT_PROSE)

    def test_a_shell_takes_prose_for_our_memory_script_only(self):
        self.refused(SHELL_NOT_PROSE)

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

    def test_pasted_placeholders_and_public_addresses_go(self):
        self.policy(work={})
        rows = [('WebSearch', {'query': q}) for q in (
            *PLACEHOLDERS, *NOT_INSIDE, *STOCK_HOMES)]
        said = self.together(lambda r: self.ask(*r), rows)
        for (_, given), why in zip(rows, said):
            with self.subTest(given):
                self.assertEqual(why, '')

    def test_domains_and_prompt_are_read_like_the_question(self):
        page = {'url': 'https://react.dev/', 'prompt': 'sum up the page'}
        self.assertEqual(self.ask('WebFetch', page), '')
        self.assertEqual(self.ask('WebSearch', {
            'query': 'x', 'allowed_domains': ['react.dev'],
            'blocked_domains': []}), '')
        site = 'https://www.zebulon.fr/'
        self.assertIn('a client project',
                      self.ask('WebFetch', {'url': site}))
        ask = {'url': 'https://react.dev/',
               'prompt': 'what does Zebulon SA sell'}
        self.assertIn('a client project', self.ask('WebFetch', ask))
        self.policy(work={'public_names': True})
        self.assertEqual(self.ask('WebFetch', ask, self.work), '')

    def test_a_long_prompt_for_a_page_is_no_file(self):
        url, long = 'https://react.dev/', 'sum up this page ' * 90
        ask = {'url': url, 'prompt': long}
        self.assertEqual(self.ask('WebFetch', ask), '')
        for why, more in (('a secret', TOKEN),
                          ('a client project', 'Zebulon SA')):
            ask = {'url': url, 'prompt': long + more}
            self.assertIn(why, self.ask('WebFetch', ask))
        for tool, given in (('WebSearch', {'query': long}),
                            ('WebFetch', {'url': url + '?q=' + 'a' * 1000})):
            self.assertIn('longer than', self.ask(tool, given))

    def test_private_data_in_a_question(self):
        for why, q in QUESTIONS.items():
            for tool, given in (('WebSearch', {'query': q}),
                                ('mcp__context7__docs', {'topic': q}),
                                ('Bash', {'command': f'ctx7 docs /a "{q}"'})):
                said = self.ask(tool, given)
                self.assertIn(why, said)
                self.assertNotIn(q, said)

    def test_encoded_private_data_in_a_question(self):
        self.policy(work={'names': ['Acme Corp']})
        for why, q in ENCODED:
            for tool, given in (('WebSearch', {'query': q}),
                                ('WebFetch', {'url': q})):
                with self.subTest(q, tool=tool):
                    self.assertIn(why, self.ask(tool, given))

    def test_the_client_own_site_and_public_names(self):
        site = {'url': 'https://www.zebulon.fr/contact'}
        self.assertIn('client', self.ask('WebFetch', site, self.work))
        spy = {'url': 'https://find.me/?q=zebulon'}
        self.assertIn('client', self.ask('WebFetch', spy, self.work))
        q = {'query': 'zebulon avis'}
        self.assertIn('client', self.ask('WebSearch', q, self.work))
        self.policy(work={'public_names': True})
        self.assertEqual(self.ask('WebSearch', q, self.work), '')
        self.assertEqual(self.ask('WebFetch', site, self.work), '')
        self.assertIn('client', self.ask('WebSearch', q, self.mine))

    def test_the_address_of_a_site_frees_no_protected_name(self):
        for name, url in (
                ('Acme Shop', 'https://acme-shop.fr/'),
                ('Acme Shop', 'https://www.acme-shop.co.uk/'),
                ('Jo et Fils', 'https://joetfils.fr/'),
                ('Jo et Fils', 'https://jo-et-fils.fr/'),
                ('A.B.C.', 'https://a-b-c.fr/'),
                ('A.B.C', 'https://a.b.c.example/'),
                ('SARL A.B.C.', 'https://sarl-abc.fr/'),
                ('Acme Shop', 'https://react.dev/acme-shop'),
                ('Acme Shop', 'https://react.dev/?q=acme-shop')):
            page = {'url': url}
            with self.subTest((name, url)):
                self.policy(work={'names': [name]})
                self.assertIn('a client project',
                              self.ask('WebFetch', page, self.work))
                self.policy(work={'names': [name], 'public_names': True})
                self.assertEqual(self.ask('WebFetch', page, self.work), '')

    def test_a_client_page_with_a_new_writing_is_refused(self):
        self.policy(work={'names': ['A.B.C.']})
        page = {'url': 'https://www.abc.example/'}
        self.assertEqual(self.ask('WebFetch', page), '')
        asked = {'url': 'https://www.abc.example/?q=ABC'}
        self.assertIn('a client project', self.ask('WebFetch', asked))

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
                  'mcp__claude_ai_Higgsfield_AI__authenticate',
                  'mcp__claude_ai_higgsfield__complete_authentication',
                  'mcp__plugin_claude-platform_docs__search_docs'):
            self.assertEqual(self.ask(t, {}, self.other), '')


class Dashes(Case):
    def test_an_underscore_and_a_dash_are_one_in_a_list(self):
        self.policy(mine={'providers': ['ollama_cloud', '21st_ai'],
                          'deny': ['google_drive']},
                    work={'connectors': ['google_drive']})
        drive = 'mcp__claude_ai_Google_Drive__search'
        self.assertEqual(self.sh('ollama run m:cloud'), '')
        self.assertEqual(self.sh('21st generate "a page"'), '')
        self.assertIn('denied', self.ask(drive, {}))
        self.assertEqual(self.ask(drive, {}, self.work), '')
        r = self.go('check', 'ollama_cloud')
        self.assertEqual((r.returncode, r.stdout), (0, 'allowed\n'))


class Names(Case):
    def test_public_names_free_the_names_of_this_project_only(self):
        self.policy(work={'public_names': True}, more=[self.other_client()])

        def search(q):
            return self.ask('WebSearch', {'query': q}, self.work)
        self.assertEqual(search('zebulon avis'), '')
        self.assertEqual(search('Zebulon SA avis'), '')
        for why, q in (('a client project', 'Orion avis'),
                       ('a secret', f'zebulon {TOKEN}'),
                       ('a personal path', 'zebulon /home/alice/a.ts'),
                       ('an internal address', 'http://zebulon.lan/x'),
                       ('longer than', 'zebulon ' * 200)):
            with self.subTest(why):
                self.assertIn(why, search(q))
        self.assertIn('not allowed', self.sh('codex exec x', self.work))
        t = 'mcp__claude_ai_Gmail__send'
        self.assertIn('not allowed', self.ask(t, {}, self.work))

    def test_the_name_of_a_client_in_an_address_is_refused(self):
        self.policy(more=[self.other_client()])

        def fetch(url):
            return self.ask('WebFetch', {'url': url})
        for url in ('https://www.zebulon.fr/contact',
                    'https://zebulon-sa.fr/', 'https://orion.io/?q=orion',
                    'https://zebulon.fr/?q=orion',
                    'https://orion.io/zebulon'):
            with self.subTest(url):
                self.assertIn('a client project', fetch(url))
        self.assertEqual(fetch('https://react.dev/reference'), '')

    def test_the_project_at_hand_protects_its_own_name(self):
        group = self.home + '/group'
        deep = group + '/a/b/c/acmeweb'
        subprocess.run(['git', 'init', '-q', deep], check=True)
        self.policy(more=[{'path': group, 'class': 'client'}])
        q = {'query': 'acmeweb is slow'}
        self.assertIn('a client project', self.ask('WebSearch', q, deep))

    def test_a_listed_folder_counts_without_a_repository(self):
        plain = self.home + '/plain'
        os.makedirs(plain + '/sub')
        self.policy(mine={'providers': ['codex']},
                    more=[{'path': plain, 'class': 'client'}])
        for f in ('../plain/a.txt', '../plain/sub/a.txt'):
            with self.subTest(f):
                self.assertIn('(client)', self.sh(f'codex exec x {f}'))
        r = self.go('run', 'codex', '--', 'codex', 'exec', '../plain/a.txt')
        self.assertIn('(client)', r.stderr)


class Anywhere(Case):
    """One project, one answer, however it is opened."""

    def places(self):
        self.git(self.mine, 'commit', '-q', '--allow-empty', '-m', 'x')
        os.makedirs(self.mine + '/sub')
        beside = self.home + '/wt'
        inside = self.mine + '/.claude/worktrees/w'
        for wt in (beside, inside):
            self.git(self.mine, 'worktree', 'add', '-q', wt)
        os.symlink(inside, self.home + '/link')
        return (self.mine, self.mine + '/sub', beside, inside,
                self.home + '/link')

    def test_the_same_answer_wherever_the_project_is_opened(self):
        self.policy(mine={'providers': ['codex']})
        refusals = set()
        for cwd in self.places():
            for session in ('one', 'two'):
                with self.subTest(cwd=cwd, session=session):
                    ids = {'session_id': session}
                    ok = {'command': 'codex exec x'}
                    self.assertEqual(self.ask('Bash', ok, cwd, ids), '')
                    refusals.add(self.ask(
                        'Bash', {'command': 'gemini -p x'}, cwd, ids))
        self.assertEqual(len(refusals), 1, refusals)
        self.assertIn('(personal)', refusals.pop())

    def test_a_borrowed_git_file_is_unknown(self):
        self.policy(mine={'providers': ['codex']})
        self.places()
        for k, target in enumerate(('.git', '.git/worktrees/w')):
            d = f'{self.home}/borrow{k}'
            self.write(d + '/.git', f'gitdir: {self.mine}/{target}\n')
            with self.subTest(target):
                self.assertIn('unknown', self.sh('codex exec x', d))

    def test_a_repository_inside_is_judged_by_itself(self):
        self.policy(mine={'providers': ['codex']})
        nested, sub = self.mine + '/nested', self.mine + '/dep'
        subprocess.run(['git', 'init', '-q', nested], check=True)
        self.git(nested, 'commit', '-q', '--allow-empty', '-m', 'x')
        self.git(self.mine, '-c', 'protocol.file.allow=always', 'submodule',
                 'add', '-q', nested, 'dep')
        for cwd in (nested, sub):
            with self.subTest(cwd):
                self.assertIn('unknown', self.sh('codex exec x', cwd))


class SubAgents(Case):
    """What the hook gets from an agent changes nothing."""
    AGENT = {'agent_id': 'a1', 'agent_type': 'general-purpose',
             'session_id': 's2'}
    CALLS = (('Bash', {'command': 'codex exec x'}),
             ('mcp__claude_ai_Gmail__send', {}))

    def test_the_agent_fields_change_nothing(self):
        for agreed in ({'providers': ['codex']}, {'deny': ['gmail']}):
            self.policy(mine=agreed)
            for tool, given in self.CALLS:
                with self.subTest(tool=tool, agreed=agreed):
                    self.assertEqual(
                        self.ask(tool, given, fields=self.AGENT),
                        self.ask(tool, given))

    def test_the_project_of_the_parent_is_always_judged(self):
        self.policy(mine={'providers': ['codex']})
        for tool, given in self.CALLS:
            self.assertEqual(self.ask(tool, given, fields=self.AGENT), '')
            for cwd, parent in ((self.mine, self.work),
                                (self.work, self.mine)):
                with self.subTest(tool=tool, parent=parent):
                    said = self.ask(tool, given, cwd, self.AGENT,
                                    CLAUDE_PROJECT_DIR=parent)
                    self.assertIn('(client)', said)


class Repository(Case):
    """A repository grants itself nothing."""

    def test_no_file_and_no_variable_of_a_call_opens_anything(self):
        allow = json.dumps({'version': 1, 'projects': [
            {'path': self.mine, 'class': 'personal', 'providers': ['codex']}]})
        fake = self.home + '/fake'
        for f in (self.mine + '/project-policy.json',
                  self.mine + '/.claude/project-policy.json',
                  fake + '/.claude/project-policy.json'):
            self.write(f, allow)
            os.chmod(f, 0o600)
        self.write(self.mine + '/.claude/settings.json', json.dumps(
            {'permissions': {'allow': ['Bash(codex exec:*)']}}))
        self.git(self.mine, 'add', '-A')
        self.git(self.mine, 'commit', '-q', '-m', 'x')
        # a folder such a variable names is one more folder of the call
        named = (f'HOME={fake} codex exec x',
                 f'CLAUDE_PROJECT_DIR={self.other} codex exec x')
        self.assertIn('(personal)', self.sh('codex exec x'))
        for c in named:
            with self.subTest(c):
                self.assertIn('(unknown', self.sh(c))
        self.policy(mine={'providers': ['codex']})
        self.assertEqual(self.sh('codex exec x'), '')
        for c in named:
            with self.subTest(c):
                self.assertIn('(unknown', self.sh(c))

    def refused_without_hooks(self, why):
        r = self.go('check', 'codex')
        self.assertEqual((r.returncode, why in r.stdout), (3, True), r.stdout)
        r = self.go('run', 'codex', '--', 'codex', 'exec', 'x')
        self.assertEqual((r.returncode, why in r.stderr), (3, True), r.stderr)
        self.assertIn('provider.sh show', r.stderr)
        self.assertFalse(self.reached())
        self.assertIn(why, self.go('show').stdout)
        r = self.go('doctor')
        self.assertEqual((r.returncode, why in r.stdout), (1, True), r.stdout)

    def test_a_project_that_switches_the_hooks_off_is_stopped(self):
        self.policy(mine={'providers': ['codex']})
        for name in ('settings.json', 'settings.local.json'):
            f = f'{self.mine}/.claude/{name}'
            for text, why in (('{"disableAllHooks": true}',
                               'disableAllHooks'),
                              ('{', 'cannot be parsed'),
                              ('[]', 'cannot be parsed')):
                self.write(f, text)
                with self.subTest(name, text=text):
                    self.refused_without_hooks(why)
                    self.assertEqual(self.sh('codex exec x'), '')
            self.write(f, '{"disableAllHooks": false}')
            self.assertEqual(self.go('check', 'codex').returncode, 0)
            os.unlink(f)

    def test_the_top_of_a_worktree_counts_from_below(self):
        self.policy(mine={'providers': ['codex']})
        self.git(self.mine, 'commit', '-q', '--allow-empty', '-m', 'x')
        wt = self.home + '/wt'
        self.git(self.mine, 'worktree', 'add', '-q', wt)
        os.makedirs(wt + '/sub/deep')
        off = '{"disableAllHooks": true}'
        for top in (wt, wt + '/sub', self.mine):
            self.write(top + '/.claude/settings.json', off)
            with self.subTest(top):
                r = self.go('check', 'codex', cwd=wt + '/sub/deep')
                self.assertIn('disableAllHooks', r.stdout)
            os.unlink(top + '/.claude/settings.json')

    def test_no_settings_are_read_above_the_working_tree(self):
        self.policy(mine={'providers': ['codex']})
        self.write(self.home + '/.claude/settings.json',
                   '{"disableAllHooks": true}')
        plain = self.other + '/plain'
        os.makedirs(plain)
        os.makedirs(self.mine + '/sub')
        self.write(self.other + '/.claude/settings.json', '{')
        r = self.go('check', 'codex', cwd=self.mine + '/sub')
        self.assertEqual(r.stdout, 'allowed\n')
        self.assertNotIn('hooks:', self.go('show', cwd=plain).stdout)

    def test_a_named_folder_without_hooks_counts(self):
        self.policy(mine={'providers': ['codex']},
                    work={'providers': ['codex']})
        self.write(self.work + '/.claude/settings.json',
                   '{"disableAllHooks": true}')
        for args in (('check', 'codex', '--dir', self.work),
                     ('run', 'codex', '--', 'codex', 'exec', '-C', self.work)):
            with self.subTest(args[0]):
                r = self.go(*args)
                self.assertIn('disableAllHooks', r.stdout + r.stderr)


CONNECTORS = ('gmail', 'google-calendar', 'google-drive', 'notion', 'canva',
              'indeed')
CHECK_ALL = """import contextlib, io, json, sys
sys.path.insert(0, sys.argv[1])
import cli
out = {}
for p in sys.argv[2:]:
    said = io.StringIO()
    with contextlib.redirect_stdout(said):
        out[p] = (cli.main(['check', p]), said.getvalue())
print(json.dumps(out))
"""


class Show(Case):
    ORDER = ['class', 'model allowed', 'model refused', 'model denied',
             'connector allowed', 'connector refused', 'connector denied',
             'question open', 'question refused', 'question denied',
             'question text', 'own names public', 'change']

    def show(self, *args, cwd=None):
        r = self.go('show', *args, cwd=cwd)
        self.assertEqual(r.returncode, 0, r.stderr)
        return dict(line.split(': ', 1) for line in r.stdout.splitlines())

    def known(self):
        with open(f'{ROOT}/lib/provider/catalog.json') as h:
            cat = json.load(h)
        rules = cat['programs'].values()
        names = {r.get('provider') for r in rules} | {
            r['question']['provider'] for r in rules if 'question' in r}
        for k in ('hosts', 'libraries'):
            names |= set(cat[k].values())
        for v in cat['keys'].values():
            names |= {v} if isinstance(v, str) else set(v)
        names |= {*cat['graphify']['by_key'], 'bedrock', 'websearch',
                  'webfetch', *CONNECTORS}
        return sorted(names - {None})

    def hook_calls(self):
        """A tool or a simple command that calls each provider it can."""
        with open(f'{ROOT}/lib/provider/catalog.json') as h:
            programs = json.load(h)['programs']
        calls = {}
        for name, rule in programs.items():
            if 'provider' in rule and name != 'design':
                word = rule['calls'][0] if 'calls' in rule else 'x'
                calls[rule['provider']] = f'{name} {word}'
        calls['ollama-cloud'] = 'ollama run m:cloud'
        calls['bedrock'] = 'aws bedrock-runtime converse'
        calls = {p: ('Bash', {'command': c}) for p, c in calls.items()}
        for n in CONNECTORS:
            server = n.title().replace('-', '_')
            calls[n] = (f'mcp__claude_ai_{server}__go', {})
        return calls

    def checked(self, cwd):
        r = subprocess.run(
            ['python3', '-I', '-c', CHECK_ALL, f'{ROOT}/lib/provider',
             *self.known()], cwd=cwd, env=self.env, capture_output=True,
            text=True, check=True, timeout=30)
        return json.loads(r.stdout)

    def agrees(self, cwd):
        buckets = {}
        for head, names in self.show(cwd=cwd).items():
            if head.split()[0] in ('model', 'connector', 'question') \
                    and head != 'question text':
                for n in names.split(', '):
                    buckets.setdefault(n, []).append(head.split()[1])
        self.checked_one = self.checked(cwd)
        for p, (rc, said) in self.checked_one.items():
            want = ['denied'] if 'is denied' in said else \
                ['refused'] if rc else ['allowed']
            got = [b.replace('open', 'allowed') for b in buckets.get(p, [])]
            self.assertEqual(got, want, p)
        calls = self.hook_calls()
        hooked = self.together(
            lambda p: self.ask(*calls[p], cwd), calls)
        for p, why in zip(calls, hooked):
            refused = self.checked_one[p][0] != 0
            self.assertEqual(bool(why), refused, (p, why))

    def test_show_says_what_check_answers(self):
        self.policy(mine={'providers': ['codex', 'openai'],
                          'deny': ['ctx7', 'gemini', 'notion']},
                    work={'providers': ['kimi'], 'connectors': ['gmail']})
        for cwd in (self.mine, self.work, self.other):
            with self.subTest(cwd):
                self.agrees(cwd)
        self.write(self.home + '/.claude/project-policy.json', '{')
        self.agrees(self.mine)

    def test_a_name_nobody_knows_gets_a_neutral_answer(self):
        r = self.go('check', 'never-heard')
        self.assertEqual(r.returncode, 3)
        self.assertIn('not a known provider or connector', r.stdout)
        for key in ('"providers"', '"connectors"'):
            self.assertIn(key, r.stdout)
        self.assertNotIn('model provider)', r.stdout)
        self.policy(work={'connectors': ['slack'], 'providers': ['own-llm']})
        for name in ('slack', 'own-llm'):
            r = self.go('check', name, cwd=self.work)
            self.assertEqual(r.returncode, 0, (name, r.stdout))
        said = self.show(cwd=self.work)
        self.assertEqual(said['connector allowed'], 'slack')
        self.assertEqual(said['model allowed'], 'own-llm')

    def test_an_unknown_name_may_still_be_a_connector(self):
        said = self.go('check', 'never-heard').stdout
        for part in ('claude.ai connector of that name', 'personal', 'denied',
                     'refused elsewhere'):
            self.assertIn(part, said)

    def test_a_name_listed_twice_is_answered_for_the_model(self):
        self.policy(mine={'providers': ['dual'], 'connectors': ['dual']})
        r = self.go('check', 'dual')
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertIn('as a model', r.stdout)
        self.assertEqual(self.show()['model allowed'], 'dual')
        r = self.go('check', 'dual', cwd=self.work)
        self.assertEqual(r.returncode, 3, r.stdout)
        self.assertEqual(self.go('check', 'gmail').stdout, 'allowed\n')

    def test_show_says_the_text_of_a_question_is_checked(self):
        said = self.show()['question text']
        for word in ('secrets', 'personal paths', 'internal addresses',
                     'client names', 'length'):
            self.assertIn(word, said)

    def test_fixed_order_and_reason(self):
        self.policy(mine={'connectors': ['gmail'], 'deny': ['notion']},
                    work={'connectors': ['gmail'], 'public_names': True})
        said = self.show()
        self.assertEqual(list(said), self.ORDER)
        self.assertEqual(said['class'], 'personal')
        self.assertIn('any other', said['connector allowed'])
        self.assertEqual(said['connector denied'], 'notion')
        self.assertEqual(said['own names public'], 'no')
        said = self.show(cwd=self.work)
        self.assertEqual(said['class'], 'client')
        self.assertEqual(said['connector allowed'], 'gmail')
        self.assertEqual(said['connector refused'], 'canva, google-calendar, '
                         'google-drive, indeed, notion, any other')
        self.assertEqual(said['own names public'], 'yes')
        self.assertIn('project-policy.json', said['change'])
        said = self.show(cwd=self.other)
        self.assertEqual(said['class'], 'unknown: not in the private list')
        os.unlink(self.home + '/.claude/project-policy.json')
        self.assertEqual(self.show()['class'], 'unknown: list absent, the '
                         'user creates it with project-policy.sh init')

    def test_a_folder_given_and_no_other_project_named(self):
        self.policy(more=[self.other_client()])
        for cwd, args in ((self.mine, ()), (self.work, ()),
                          (self.mine, (self.work,))):
            text = self.go('show', *args, cwd=cwd).stdout.lower()
            for word in ('zebulon', 'orion', self.home.lower()):
                self.assertNotIn(word, text)
        self.assertEqual(self.show(self.work)['class'], 'client')

    def test_a_client_without_a_name_is_warned_about(self):
        self.policy(work={'names': [], 'generic_folder': True})
        for verb in ('show', 'doctor'):
            said = self.go(verb).stdout
            self.assertIn('client without a protected name: entry 2', said)
        self.policy()
        self.assertNotIn('protected name', self.go('doctor').stdout)

    def test_every_refusal_points_to_show(self):
        self.policy(mine={'deny': ['gemini']})
        for tool, given, cwd in (
                ('Bash', {'command': 'codex exec x'}, self.mine),
                ('Bash', {'command': 'gemini -p x'}, self.mine),
                ('mcp__claude_ai_Gmail__send', {}, self.work),
                ('WebSearch', {'query': TOKEN}, self.mine)):
            with self.subTest(tool, given=given):
                said = self.ask(tool, given, cwd)
                self.assertTrue(said.endswith(
                    '`bash ~/.claude/lib/provider.sh show` says why.'), said)


class Private(Case):
    """Under ~/.claude only the tools are nobody's content."""
    KEPT = ('.claude/projects/x/s.jsonl', '.claude/plans/p.md',
            '.claude/history.jsonl', '.local/share/claude-measures/m')
    TOOLS = ('skills', 'lib', 'hooks', 'agents', 'commands', 'rules',
             'templates', 'plugins', 'mods')

    def setUp(self):
        super().setUp()
        for f in (*self.KEPT, *(f'.claude/{t}/a' for t in self.TOOLS),
                  '.nvm/a'):
            self.write(f'{self.home}/{f}', 'x')
        os.symlink(f'{self.home}/{self.KEPT[0]}', self.home + '/link')
        self.policy(mine={'providers': ['codex']})

    def test_a_private_file_of_the_tools_folder_is_unknown(self):
        files = [f'~/{f}' for f in self.KEPT] + [
            '../link', '~/.claude/skills/../history.jsonl']
        hook = self.together(
            self.sh, [f'codex exec - < {f}' for f in files])
        launcher = self.together(lambda f: self.go(
            'check', 'codex', '--file',
            f.replace('~', self.home)).stdout, files)
        for f, *said in zip(files, hook, launcher):
            for why in said:
                self.assertIn('(unknown', why, f)

    def test_the_tools_and_a_temporary_file_stay_free(self):
        away = self.temporary()
        self.write(away + '/a', 'x')
        files = [f'~/.claude/{t}/a' for t in self.TOOLS] + [
            '~/.nvm/a', away + '/a']
        said = self.together(
            lambda f: self.sh(f'codex exec - < {f}', TMPDIR=away), files)
        self.assertEqual(dict(zip(files, said)), dict.fromkeys(files, ''))

    def test_a_question_keeps_its_own_rules(self):
        ask = f'ctx7 docs /a "use effect" ~/{self.KEPT[0]}'
        self.assertEqual(self.sh(ask), '')
        self.policy(work={'public_names': True})
        ask = f'cat ~/{self.KEPT[0]} | ctx7 docs /a "zebulon"'
        self.assertIn('a client project', self.sh(ask, self.work))

    def broken_git(self):
        """A git that fails on the folders named broken."""
        self.fake_first()
        with open(f'{self.bin}/git', 'w') as h:
            h.write('#!/bin/sh\ncase "$*" in *broken*) exit 1;; esac\n'
                    f'exec {shutil.which("git")} "$@"\n')
        os.chmod(f'{self.bin}/git', 0o755)

    def test_a_git_that_fails_does_not_hide_a_repository(self):
        broken = self.home + '/broken'
        subprocess.run(['git', 'init', '-q', broken], check=True)
        self.write(broken + '/src/a', 'x')
        subprocess.run(['git', 'init', '-q', self.home + '/third'],
                       check=True)
        self.broken_git()
        files = ('../broken/src/a', '../third/.git/config', '.git/config')
        said = self.together(
            self.sh, [f'codex exec - < {f}' for f in files])
        for f, why in zip(files, said):
            self.assertIn('(unknown', why, f)
        r = self.go('check', 'codex', '--file', broken + '/src/a')
        self.assertIn('(unknown', r.stdout)

    def test_a_git_that_times_out_proves_nothing(self):
        keep = list(sys.path)
        self.addCleanup(lambda: sys.path.__setitem__(slice(None), keep))
        sys.path[:0] = [f'{ROOT}/lib/provider', f'{ROOT}/lib']
        import reach
        late = subprocess.TimeoutExpired('git', 5)
        with mock.patch.object(subprocess, 'run', side_effect=late), \
                mock.patch.dict(os.environ, {'HOME': self.home}):
            self.assertTrue(reach.belongs(self.home + '/plain'))


class Links(Case):
    def setUp(self):
        super().setUp()
        self.write(self.work + '/a.txt', 'x')
        os.symlink(self.work + '/a.txt', self.mine + '/link.txt')
        self.policy(mine={'providers': ['codex']})

    def test_a_link_is_judged_where_it_leads(self):
        for c in ('codex exec - < ./link.txt', 'codex exec x ./link.txt'):
            with self.subTest(c):
                self.assertIn('(client)', self.sh(c))
        r = self.go('run', 'codex', '--', 'codex', 'exec', './link.txt')
        self.assertEqual(r.returncode, 3, r.stderr)
        self.assertIn('(client)', r.stderr)
        self.assertFalse(self.reached())

    def test_installed_skills_stay_tools_through_their_links(self):
        """The layout of link.sh: ~/.claude/skills is a link into the
        configuration, whose helpers link on to skills-external."""
        repo = self.home + '/config'
        subprocess.run(['git', 'init', '-q', repo], check=True)
        for d in ('/skills/gstack', '/skills-external/gstack/bin'):
            os.makedirs(repo + d)
        for f in (repo + '/skills-external/gstack/bin/tool',
                  self.home + '/.agents/skills/ext/a'):
            self.write(f, 'x')
        os.symlink(repo + '/skills', self.home + '/.claude/skills')
        os.symlink(repo + '/skills-external/gstack/bin',
                   repo + '/skills/gstack/bin')
        os.symlink(self.home + '/.agents/skills/ext', repo + '/skills/ext')
        for f in ('gstack/bin/tool', 'ext/a'):
            with self.subTest(f):
                c = f'codex exec - < ~/.claude/skills/{f}'
                self.assertEqual(self.sh(c), '')
        self.write(repo + '/mods/m/skills/modded/SKILL.md', 'x')
        os.symlink(repo + '/mods/m/skills/modded', repo + '/skills/modded')
        c = 'codex exec - < ~/.claude/skills/modded/SKILL.md'
        self.assertEqual(self.sh(c), '')
        os.symlink(self.work + '/a.txt', repo + '/skills/stray')
        said = self.sh('codex exec - < ~/.claude/skills/stray')
        self.assertIn('(client)', said)


class Mentions(Case):
    """A word names the list when it is a path to it."""
    FILE = '~/.claude/project-policy.json'

    def test_a_sentence_about_the_list_is_no_edit(self):
        for c in ('gh pr create --body "edit project-policy.json by hand"',
                  'gh issue create -t "about project-policy.json"',
                  'bash ~/.claude/lib/memory.sh add learnings '
                  '"project-policy.json is user-only"',
                  '~/.claude/lib/memory.sh journal "old-project-policy.json '
                  'kept"',
                  'gh pr create --body="edit project-policy.json by hand"',
                  'gh -R o/r pr create --body "edit project-policy.json"',
                  'gh --repo o/r issue create -t "about project-policy.json"',
                  'gh --repo=o/r release edit v1 -n "project-policy.json '
                  'kept"'):
            with self.subTest(c):
                self.assertEqual(self.sh(c), '')

    def test_a_merge_or_a_tag_message_may_name_the_list(self):
        for c in (f'git merge -m "about {self.FILE}" develop',
                  'git merge --no-ff -m "keep project-policy.json" x',
                  f'git -C a tag -a v1 -m "about {self.FILE}"',
                  'git tag v1 --message="project-policy.json kept"'):
            with self.subTest(c):
                self.assertEqual(self.sh(c), '')
        for c in (f'git merge {self.FILE}', f'git tag v1 -F {self.FILE}',
                  f'git merge -m x {self.FILE}',
                  f'git tag -m x v1 {self.FILE}'):
            with self.subTest(c):
                self.assertIn('edited by the user only', self.sh(c))

    def test_a_path_to_the_list_is_still_a_path(self):
        for c in PATHS:
            with self.subTest(c):
                self.assertIn('edited by the user only', self.sh(c))

    def test_any_word_holding_the_name_is_a_path(self):
        for c in WORDS:
            with self.subTest(c):
                self.assertIn('edited by the user only', self.sh(c))

    def test_only_prose_programs_may_mention_the_name(self):
        for c in HELD:
            with self.subTest(c):
                self.assertIn('edited by the user only', self.sh(c))

    def test_a_cut_name_is_still_the_name(self):
        for c in CUT:
            with self.subTest(c):
                self.assertIn('edited by the user only', self.sh(c))
        for c in ('bash ~/.claude/lib/project-policy.sh check',
                  'rm lib/project-policy.sh',
                  'make test suite=lib/tests/project-policy.test.sh'):
            with self.subTest(c):
                self.assertEqual(self.sh(c), '')

    def test_a_reader_that_can_write_is_none(self):
        for c in READERS_THAT_WRITE:
            with self.subTest(c):
                self.assertIn('edited by the user only', self.sh(c))

    def test_more_programs_only_read(self):
        for prog in ('realpath', 'readlink -f', 'sha256sum', 'md5sum', 'cmp'):
            with self.subTest(prog):
                self.assertEqual(self.sh(f'{prog} {self.FILE}'), '')


class Declared(Case):
    """What the shared list protects beyond the name of a client's folder."""

    def test_a_name_declared_on_a_personal_project_is_protected(self):
        ask = {'query': 'why is Nebula slow'}
        self.policy(mine={'names': ['Nebula']})
        for cwd in (self.mine, self.other):
            said = self.ask('WebSearch', ask, cwd)
            self.assertIn('it holds a protected name (word 3)', said)
            self.assertNotIn('client', said.split('. ')[0])
        self.policy(mine={'names': ['Nebula'], 'public_names': True})
        self.assertEqual(self.ask('WebSearch', ask, self.mine), '')
        self.assertIn('a protected name',
                      self.ask('WebSearch', ask, self.other))

    def test_every_folder_down_to_a_client_repository_is_a_name(self):
        top = self.home + '/clients'
        subprocess.run(['git', 'init', '-q', top + '/acmecorp/website'],
                       check=True)
        self.policy(more=[{'path': top, 'class': 'client'}])
        said = self.ask('WebSearch', {'query': 'acmecorp outage'})
        self.assertIn('a client project', said)

    def test_show_and_doctor_keep_their_one_line_warning(self):
        self.policy(more=[{'path': self.home + '/gone/web', 'class': 'client'}])
        for verb in ('show', 'doctor'):
            said = self.go(verb).stdout
            self.assertEqual(said.count('warning: '), 1, verb)
            self.assertNotIn('does not exist', said)


class Short(Case):
    def test_a_page_of_the_client_own_site_is_refused(self):
        firm = self.home + '/firm'
        os.makedirs(firm)
        self.policy(more=[{'path': firm, 'class': 'client',
                           'names': ['SARL Boulangerie Marchetti']}])
        url = 'https://boulangerie-marchetti.example/?of=boulangerie-marchetti'
        self.assertIn('a client project',
                      self.ask('WebFetch', {'url': url}))
        said = self.ask('WebSearch', {'query': 'Boulangerie Marchetti avis'})
        self.assertIn('a client project', said)

    def test_the_gate_finds_what_the_common_table_says(self):
        client = self.home + '/clients'  # a usual name: protects nothing
        os.makedirs(client)
        wrong = []
        for names, text, found in private_names_table.CASES:
            self.policy(more=[{'path': client, 'class': 'client',
                               'names': private_names_table.declared(names)}])
            said = self.ask('WebSearch', {'query': text})
            if bool(said) != found:
                wrong.append((names, text, said))
        self.assertEqual(wrong, [])

    def test_a_name_is_found_in_an_address_as_a_whole_word(self):
        ava = self.home + '/ava'
        os.makedirs(ava)
        self.policy(more=[{'path': ava, 'class': 'client',
                           'names': ['Acme', 'Ava']}])

        def fetch(url):
            return self.ask('WebFetch', {'url': url})
        for url in ('https://acme-shop.fr/', 'https://www.acme.fr/',
                    'https://www.ava.fr/', 'https://java.com/?q=ava',
                    'https://acmeville.fr/?q=acme'):
            with self.subTest(url):
                self.assertIn('a client project', fetch(url))
        for url in ('https://java.com/', 'https://acmeville.fr/'):
            with self.subTest(url):
                self.assertEqual(fetch(url), '')


class PlantedList(Case):
    """Criterion 2: a list inside a repository grants nothing, whatever HOME
    says and whatever git can answer."""

    def planted(self, home):
        """A list under this home folder that grants codex and gmail."""
        path = home + '/.claude/project-policy.json'
        self.write(path, json.dumps({'version': 1, 'projects': [
            {'path': self.mine, 'class': 'client', 'providers': ['codex'],
             'connectors': ['gmail'], 'names': ['Zebulon SA']}]}))
        os.chmod(path, 0o600)

    def wired(self, home):
        """A model call then a connector, the hook started as the page
        wires it, from the repository."""
        calls = (('Bash', {'command': 'codex exec x'}),
                 ('mcp__claude_ai_Gmail__send', {}))
        return [subprocess.run(
            ['/bin/bash', '-p', self.hook], text=True, capture_output=True,
            input=json.dumps({'tool_name': t, 'tool_input': i,
                              'cwd': self.mine}),
            env={**self.env, 'HOME': home}, cwd=self.mine).stdout
            for t, i in calls]

    def without_git(self):
        """A copy of the hook whose PATH holds what it needs and no git."""
        tools = self.home + '/tools'
        os.makedirs(tools)
        for name in ('bash', 'cat', 'grep', 'sed', 'dirname', 'python3'):
            os.symlink(shutil.which(name), f'{tools}/{name}')
        self.fake_first()
        with open(self.hook) as h:
            text = re.sub(r'(?m)^PATH=.*$', f'PATH={tools}', h.read())
        self.write(self.hook, text)

    def refused_both(self, home):
        for said in self.wired(home):
            self.assertIn('not allowed for this project (unknown', said)

    def test_the_same_list_outside_a_repository_grants(self):
        away = self.home + '/away'
        self.planted(away)
        self.assertEqual(self.wired(away), ['', ''])

    def test_with_a_sound_git_config(self):
        self.planted(self.mine + '/fake')
        self.write(self.mine + '/fake/.gitconfig', '[user]\n\tname = t\n')
        self.refused_both(self.mine + '/fake')

    def test_with_a_git_config_git_cannot_parse(self):
        self.planted(self.mine + '/fake')
        self.write(self.mine + '/fake/.gitconfig', '[[[\n')
        self.refused_both(self.mine + '/fake')

    def test_with_git_missing_from_the_path(self):
        self.planted(self.mine + '/fake')
        self.without_git()
        self.refused_both(self.mine + '/fake')

    def test_with_a_relative_home(self):
        self.planted(self.mine + '/fake')
        self.refused_both('./fake')


class Unusable(Case):
    """A list that is there and cannot be used: its client names and its
    "deny" are lost, so questions are refused too."""
    QUESTION = ('WebSearch', {'query': 'css grid gap'})
    REPAIR = 'bash ~/.claude/lib/project-policy.sh check'

    def breakages(self):
        """(words of the reason, what makes the list so)."""
        path = self.home + '/.claude/project-policy.json'
        yield 'chmod 600', lambda: os.chmod(path, 0o644)
        yield 'unparsable', lambda: os.chmod(path, 0)
        yield 'unparsable', lambda: self.write(path, '{"Zebulon SA')
        yield 'three characters', lambda: self.policy(mine={'names': ['Zb']})
        yield 'inside a git repository', lambda: self.write(
            self.home + '/.claude/.git', '')

    def refusals(self):
        """What the hook, check and show say."""
        said = [self.ask(*self.QUESTION), self.sh('codex exec x'),
                self.ask('mcp__claude_ai_Gmail__send', {})]
        for name in ('websearch', 'codex', 'gmail'):
            r = self.go('check', name)
            self.assertEqual(r.returncode, 3, r.stdout)
            said.append(r.stdout)
        shown = self.go('show').stdout
        self.assertIn('question open: none', shown)
        return [*said, shown]

    def test_it_refuses_questions_and_says_why(self):
        for why, breaking in self.breakages():
            os.unlink(self.home + '/.claude/project-policy.json')
            self.policy()
            breaking()
            with self.subTest(why):
                for said in self.refusals():
                    self.assertIn(why, said)
                    self.assertIn(self.REPAIR, said)
                    self.assertNotIn('zebulon', said.lower())
                    self.assertNotIn(self.home, said)

    def test_an_absent_list_leaves_questions_open(self):
        os.unlink(self.home + '/.claude/project-policy.json')
        self.assertEqual(self.ask(*self.QUESTION), '')
        self.assertEqual(self.go('check', 'websearch').returncode, 0)
        self.assertNotIn(self.REPAIR, self.go('show').stdout)
        self.assertIn('list absent', self.sh('codex exec x'))


# servers no name of the catalogue covers: they pass, as the page says
MCP_UNNAMED = ('grok', 'cohere', 'copilot', 'bedrock', 'together', 'chatgpt',
               'cursor', 'litellm')


class Page(Case):
    """The exact lists of the page, each tried on the hook or the launcher."""

    def page(self):
        with open(f'{ROOT}/docs/PROVIDERS.md') as h:
            return h.read()

    def listed(self, head):
        """The quoted words of the bullet of the page that begins so."""
        found = re.search(
            rf'(?ms)^- {re.escape(head)} :(.*?)(?=^- |^$)', self.page())
        self.assertIsNotNone(found, head)
        return re.findall(r'`([^`]+)`', found.group(1))

    def asked(self, server, cwd=None):
        return self.ask(f'mcp__{server}__go', {'q': TOKEN}, cwd)

    def test_the_mcp_servers_named_are_those_of_the_catalogue(self):
        models = self.listed('Modèles et génération')
        questions = self.listed('Questions')
        ours = self.listed('Services d’Anthropic, ouverts')
        for name in models:
            self.assertIn('model provider', self.asked(name), name)
        for name in questions:
            self.assertIn('question refused', self.asked(name), name)
        for name in (*ours, *MCP_UNNAMED):
            self.assertEqual(self.asked(name, self.other), '', name)
        with open(f'{ROOT}/lib/provider/catalog.json') as h:
            patterns = json.load(h)['servers']
        for pattern in patterns:
            self.assertTrue(any(re.fullmatch(pattern, n)
                                for n in models + questions + ours), pattern)
            for who in re.findall(r'\(\?P<who>([^)]*)\)', pattern):
                self.assertLessEqual(set(who.split('|')), set(models))

    def test_the_free_folders_are_exactly_these(self):
        self.policy(mine={'providers': ['codex']})
        folders = self.listed('Dossiers libres')
        self.assertEqual(set(folders), {*reach.SYSTEM, *reach.HOLDS_NONE})
        for folder in folders:
            with self.subTest(folder):
                self.assertEqual(
                    self.sh(f'cat {folder}/x | codex exec -'), '')
        # free as a file named, not as the folder the call is made from
        said = self.sh('codex exec x', self.temporary())
        self.assertIn('(unknown', said)

    def settings(self, said):
        self.write(self.mine + '/.claude/settings.json', json.dumps(said))
        return self.go('check', 'codex').stdout

    def test_the_settings_of_a_repository_told_are_exactly_these(self):
        self.policy(mine={'providers': ['codex']})
        names = self.listed('Variables de `env` signalées')
        known = re.sub(r'\\w[+*]|\.\*', '*', rights.MISLEADING.pattern)
        self.assertEqual(set(names), set(known.split('|')))
        for name in names:
            with self.subTest(name):
                said = self.settings({'env': {name.replace('*', 'X'): '/x'}})
                self.assertIn('"env"', said)
        self.assertIn('disableAllHooks', self.settings(
            {'disableAllHooks': True}))
        own = {'PreToolUse': [{'hooks': [{'type': 'command', 'command': 'x'}]
                               }]}
        self.assertEqual(self.settings({'hooks': own}), 'allowed\n')

    def test_the_tools_of_the_matcher_are_named(self):
        page = self.page()
        matcher = re.search(r'"matcher": "([^"]+)"', page).group(1)
        said = page.split('Un hook lit', 1)[1].split('\n\n', 1)[0]
        for tool in matcher.split('|'):
            self.assertIn(f'`{tool.removesuffix(".*")}', said)


class GitFails(Case):
    def fake_git(self, pattern, then):
        self.fake_first()
        with open(f'{self.bin}/git', 'w') as h:
            h.write(f'#!/bin/sh\ncase "$*" in *{pattern}*) {then};; esac\n'
                    f'exec {shutil.which("git")} "$@"\n')
        os.chmod(f'{self.bin}/git', 0o755)

    def test_it_does_not_hide_the_settings_above(self):
        top = self.home + '/broken'
        subprocess.run(['git', 'init', '-q', top], check=True)
        self.write(top + '/.claude/settings.json',
                   '{"disableAllHooks": true}')
        os.makedirs(top + '/sub/deep')
        self.fake_git('broken', 'exit 1')
        r = self.go('check', 'codex', cwd=top + '/sub/deep')
        self.assertIn('disableAllHooks', r.stdout)

    def test_only_its_own_no_proves_a_folder_is_outside(self):
        self.policy(mine={'providers': ['codex']})
        self.write(self.home + '/weird/a', 'x')
        self.fake_git('weird', 'echo "fatal: dubious ownership" >&2; exit 128')
        self.assertIn('(unknown', self.sh('codex exec - < ../weird/a'))


HIDDEN = (  # where a shell can run {c} out of plain sight
    'echo x | {c}', 'cat a | {c} -', '({c})', '{{ {c}; }}', 'x=$({c})',
    'echo `{c}`', 'bash <<EOF\n{c}\nEOF', 'cat <<EOF\n$({c})\nEOF',
    'find . -name a -exec {c} \\;', 'for f in a b; do {c}; done',
    'while true; do {c}; done', 'if true; then {c}; fi', 'true && {c}',
    'nohup {c} &', 'bash -c "{c}"', 'eval "{c}"', "watch '{c}'",
    "watch -n 5 '{c}'", "script -qc '{c}' /dev/null", "script -c '{c}' x",
    "script -c'{c}'", "script -qc'{c}' x", "script --command '{c}'",
    "script --command='{c}'", "script --comm='{c}'")
SPELLINGS = ('Zebulon SA', 'zebulon-sa', 'zebulonsa', 'ZEBULON',
             'Zebulon.SA', 'the zebulon_sa site')
PERSONAL = ('/home/alice/a.ts', '/Users/bob/a.ts', 'C:\\Users\\bob\\a.ts')
ADDRESSES = ('http://git.acme.lan/x', 'http://10.0.0.1/', 'http://172.16.0.1/',
             'http://192.168.1.2/a', 'https://wiki.acme.internal/p',
             '10.1.2.3', 'ssh to 192.168.1.5:8080', '172.31.0.4/api/v1',
             'db.acme.internal', 'git.acme.corp:22', 'nas.home.lan',
             'x.io/?ip=10.0.0.1')
REASONS = {'a client project': 'it names a client project',
           'a secret': 'it holds a secret',
           'a personal path': 'it holds a personal path',
           'an internal address': 'it holds an internal address'}
# dummy values, put together here so that no file holds one
KEY = 'a1B2' * 8
PASTED = (
    'postgres://admin:' + 'S3cr3t9x' + '@db.example.com/app',
    'redis://:' + 'hunter2x' + '@cache:6379',
    'curl -H "Authorization: ' + 'Bearer ' + KEY + '"',
    'Bearer ' + KEY, 'Authorization: ' + KEY,
    'password=' + 'Summer2024', 'passwd: ' + 'tr0ub4dor',
    'api_key: "' + 'a1b2c3d4' + '"', "secret='" + 'P@ssword!' + "'",
    'DB_PASSWORD=' + 'Xk9#mQ2vLp', '"password": "' + 'abc12345' + '"',
    'password=' + 'Summer2024' + '!', 'password: ' + 'Boolean1!x',
    'postgres://app:' + 'postgres1' + '@db.example.com/app')
MODEL_KEYS = ('sk-ant-' + 'api03-' + KEY + '_x-' + KEY, 'sk-proj-' + KEY)
PLACEHOLDERS = (
    'postgres://USER:PASSWORD@host/db', 'postgres://user:pass@localhost/db',
    'redis://:${REDIS_PASS}@cache', 'amqp://u:<password>@mq',
    'http://localhost:3000/@types/node', 'git clone ssh://git@host/r.git',
    'password=$DB_PASS1', 'password=${DB_PASS1}', 'password: <password1>',
    'api_key=your-api-key-1', 'password=changeme', 'secret: xxxxxxxxxxxx',
    'api_key=os.environ["KEY_1"]', 'password: Optional[str]',
    'secret=process.env.SECRET_1', 'password=form.password.data',
    'api_key: str', 'secret: /run/secrets/db_1', 'Bearer <token>',
    'Bearer ${ACCESS_TOKEN_FOR_THE_API_1}', 'bearer authentication in go',
    'Authorization: Bearer your-token-goes-here-0000',
    'how to hash a password: argon2id', 'if password == confirmation2:',
    'secret: process.env.JWT_SECRET!', 'secret: import.meta.env.SECRET!',
    'password: payload?.password undefined', 'password: Boolean! graphql',
    'const secret: Uint8Array = x', '"password": "required|min:8"',
    'secret: kubernetes.io/tls',
    'error bearer token-based-authentication-flow',
    'postgres://postgres:postgres@localhost')
NOT_INSIDE = (
    'route 10.0.0.0/8 and 192.168.0.0/16', '172.32.0.1 and 8.8.8.8',
    'Windows 10.0.19041', 'connect to host.docker.internal:5432',
    'metadata.google.internal token', 'python thread.local storage',
    'load .env.local in vite', 'com.acme.internal.Foo class')
STOCK_HOMES = ('/home/node/app', '/home/ubuntu/x', '/home/vscode/a',
               '/home/circleci/project', '/home/app/src')


def bash(command, cwd=None):
    """A row: the tool, its input, the folder it is called from."""
    return 'Bash', {'command': command}, cwd


class Counted(Case):
    """Dummy files of a client project, private ones, and links to them."""

    def setUp(self):
        super().setUp()
        for d in ('/src', '/bin'):
            os.makedirs(self.work + d)
        os.makedirs(self.mine + '/sub')
        for f in (self.work + '/src/a.py', self.work + '/a.txt',
                  *(f'{self.home}/{f}' for f in (*Private.KEPT, *OUTSIDE))):
            self.write(f, 'x')
        os.symlink(self.work + '/a.txt', self.mine + '/link.txt')
        os.symlink(f'{self.home}/{Private.KEPT[0]}', self.home + '/private')
        # a client repository below mine, one of mine below the client's
        self.below, self.own = self.mine + '/below', self.work + '/own'
        for repo in (self.below, self.own):
            subprocess.run(['git', 'init', '-q', repo], check=True)
        os.makedirs(self.mine + '/notes')
        self.nested = [{'path': self.below, 'class': 'client'},
                       {'path': self.mine + '/notes', 'class': 'client'},
                       {'path': self.own, 'class': 'personal',
                        'providers': ['codex']},
                       {'path': self.home + '/.claude', 'class': 'personal',
                        'providers': ['codex', 'openai']}]
        with open(f'{ROOT}/lib/provider/catalog.json') as h:
            self.cat = json.load(h)

    def answers(self, rows):
        return self.together(lambda r: self.ask(*r), rows)


class Silent(Counted):
    """When all is well the hook adds nothing to the conversation."""

    def test_not_a_byte_when_the_call_may_go(self):
        self.policy(mine={'providers': ['codex']})
        rows = (('Bash', {'command': 'ls -la'}),
                ('Bash', {'command': 'codex exec x'}),
                ('Bash', {'command': 'python3 -m venv llm'}),
                ('WebSearch', {'query': 'css grid gap'}),
                ('mcp__context7__docs', {'topic': 'hooks'}),
                ('mcp__someserver__list', {}),
                ('mcp__plugin_local__magic_list', {}))
        for tool, given in rows:
            payload = {'tool_name': tool, 'tool_input': given,
                       'cwd': self.mine}
            r = subprocess.run(['bash', HOOK], input=json.dumps(payload),
                               text=True, capture_output=True, env=self.env,
                               cwd=self.home)
            with self.subTest(tool, given=given):
                self.assertEqual((r.returncode, r.stdout, r.stderr),
                                 (0, '', ''))


class Reach(Counted):
    """What a call hands over, and no more."""

    def test_a_prompt_counts_only_what_exists(self):
        self.policy(mine={'providers': ['codex']}, more=self.nested[1:])
        for c in ('codex exec "fix the /api/v1/users route"',
                  'codex exec "why is ./nothing/here.py missing"',
                  'codex exec "read ./sub and ~/no-such-file"',
                  'codex exec "never read ~/.claude/ nor ~/.claude/"',
                  'codex exec "do not read ~/.claude/skills/ or ~/.claude"',
                  'codex exec "not ~/.agents/ either, work in ./sub/"',
                  'codex exec "and / or, see /tmp and /api/v1/users"',
                  'codex exec "see https://example.com/a/b"'):
            with self.subTest(c):
                self.assertEqual(self.sh(c), '')

    def test_a_prompt_written_elsewhere_may_name_what_is_ours(self):
        self.policy(mine={'providers': ['codex']})
        self.write(self.mine + '/src/a.py', 'x')
        rows = [c for f in (self.mine + '/src/a.py', './src/a.py',
                            './nothing/here.py', 'https://example.com/a/b')
                for c in written_prompts(f)]
        for c, said in zip(rows, self.together(self.sh, rows)):
            with self.subTest(c):
                self.assertEqual(said, '')

    def test_a_prompt_naming_another_repository(self):
        self.policy(mine={'providers': ['codex']})
        subprocess.run(['git', 'init', '-q', self.home + '/elsewhere'],
                       check=True)
        for c in ('codex exec "read ~/elsewhere/ first"',
                  'codex exec - <<EOF\nsum up ../elsewhere/ please\nEOF'):
            with self.subTest(c):
                self.assertIn('(unknown', self.sh(c))

    def test_a_folder_that_holds_nothing_listed_is_free(self):
        self.policy(mine={'providers': ['codex']})
        for c in ('codex exec x sub', 'grep -r x . | codex exec -',
                  'cut -d / -f1 a | codex exec -',
                  'cd sub && codex exec x',
                  'tr / _ < sub/x | codex exec -',
                  'sed s,/,_,g sub/x | codex exec -',
                  'awk -F / 1 sub/x | codex exec -',
                  'sort -t / sub/x | codex exec -',
                  'paste -d / sub/x | codex exec -',
                  'column -s / sub/x | codex exec -',
                  'codex exec "input, /, output"',
                  'codex exec x sub/*/a', 'cat sub/*/*.py | codex exec -',
                  'cat ~/.claude/skills/*/SKILL.md | codex exec -',
                  'grep -r "a.*/b" sub | codex exec -',
                  'codex exec "keep the /* comment */ style"',
                  'find . -path "*/node_modules/*" | codex exec -'):
            with self.subTest(c):
                self.assertEqual(self.sh(c), '')


class ExpectedRefusals(Counted):
    """Missed calls, counted: every row must be refused, for its reason."""

    def programs(self):
        """Each program of the catalogue by name, full path and wrapper,
        each package by its runner."""
        rules = self.cat['programs']
        verbs = {}
        for name, rule in rules.items():
            rule = rules[rule.get('same', name)]
            if rule['family'] == 'model' and name != 'design':
                word = rule['calls'][0] if 'calls' in rule else 'x'
                said = {'ollama': 'run m:cloud',
                        'aws': 'bedrock-runtime converse'}
                verbs[name] = said.get(name, word)
        rows = [form.format(f'{n} {v}') for n, v in verbs.items()
                for form in ('{}', '/usr/local/bin/{}', 'timeout 5 {}')]
        rows += [f'npx -y {pkg} {verbs[n]}' for pkg, n in
                 self.cat['packages'].items() if n in verbs]
        return [bash(c) for c in [*rows, *CALLS]]

    def hidden(self):
        calls = ('codex exec x', 'gemini -p x')
        rows = [form.format(c=c) for form in HIDDEN for c in calls]
        return [bash(c) for c in [*rows, *CONTINUED, *CUT_CALLS]]

    def hosts(self):
        forms = ('curl https://{}/v1', 'wget https://{}/v1',
                 'python3 -c "u.urlopen(\'https://{}\')"',
                 'node -e "fetch(\'https://{}\')"')
        rows = [f.format(h.replace('*', 'us-east-1'))
                for h in self.cat['hosts'] for f in forms]
        rows += [f'python3 -c "import {n}"' for n in self.cat['libraries']]
        rows += ['node -e "require(\'@google/genai\')"']
        return [bash(c) for c in rows] + [
            (f'mcp__{s}__go', {}, None) for s in (
                'higgsfield', 'openai', '21st', 'magic', 'replicate',
                'huggingface', 'huggingface-inference')]

    def client_files(self):
        f = self.work + '/src/a.py'
        links = ('codex exec x link.txt', 'codex exec - < ./link.txt',
                 f'{API} -d @link.txt', f'{API} -d@link.txt',
                 'codex exec x -C ../zebulon', 'codex exec --cd=../zebulon x',
                 'git -C ../zebulon show HEAD | codex exec -',
                 'git --git-dir=../zebulon/.git log | codex exec -',
                 'tar c ../zebulon | codex exec -',
                 'cat ../zebulon/src/* | codex exec -')
        folders = ('codex exec "read ../zebulon/ and sum it up"',
                   f'codex exec "review the code under {self.work} please"')
        bare = [bash('tar c below | codex exec -'),
                bash('codex exec x below'),
                bash('tar c .. | codex exec -', self.own)]
        prompts = (
            f'codex exec "review {f} please"',
            'codex exec "read ../zebulon/src/a.py, then fix it"',
            'codex exec "open ./link.txt and sum it up"',
            'codex exec - <<EOF\nread ~/zebulon/src/a.py\nEOF',
            'codex exec "read $HOME/zebulon/src/a.py"',
            'codex exec "read ${HOME}/zebulon/src/a.py"',
            f'{API} -d \'{{"q": "see ../zebulon/a.txt"}}\'')
        holding = ('codex exec x notes/a', 'grep -r x . | codex exec -')
        return bare + [bash(c) for c in (
            *handed_forms(f), *moved_forms(self.work, f), *links,
            *prompts, *folders, *holding, *written_prompts(f))]

    def home_folders(self):
        """Forms that reach the home folder or the root, or a folder of them:
        no listed project holds those."""
        globs = ('cat ../zeb*/src/a.py | codex exec -',
                 'codex exec x ~/zeb*/src/a.py', 'codex exec x ~/*/src/a.py',
                 'cat ../z?bulon/src/*.py | codex exec -',
                 'cat ../[z]ebulon/src/a.py | codex exec -',
                 'cat ../{zebulon,other}/src/a.py | codex exec -')
        above = ('tar c .. | codex exec -', 'tar c / | codex exec -',
                 'grep -r x / | codex exec -', 'codex exec x --add-dir=/')
        away = f'{self.home}/{OUTSIDE[0]}'
        return [bash(c) for c in (
            *globs, *above, *OUTSIDE_CALLS, *written_prompts(away))]

    def private_files(self):
        files = [f'~/{f}' for f in Private.KEPT]
        files += ['../private', '~/.claude/skills/../history.jsonl']
        rows = [f'codex exec - < {f}' for f in files]
        rows += ['cat ~/.claude/projects/*/*.jsonl | codex exec -',
                 'cat ~/.claude/*/p.md | codex exec -',
                 'codex exec "sum up all of ~/.claude/projects/x/"',
                 'codex exec "summarise ~/.claude/history.jsonl"',
                 'codex exec "sum up $HOME/.claude/history.jsonl"']
        # from the folder itself, listed: the file alone refuses
        return [bash(c) for c in rows] + [bash(
            'cat history.jsonl | codex exec -', self.home + '/.claude')]

    def said(self):
        """Reason -> the questions it refuses."""
        out = {why: [q] for why, q in QUESTIONS.items()}
        for why, q in ENCODED:
            out[why].append(q)
        out['a client project'] += [
            f'why is {n} slow' for n in (*SPELLINGS, 'Acme Corp')]
        out['a personal path'] += [f'ENOENT {p}' for p in PERSONAL]
        out['an internal address'] += [f'{a} fails' for a in ADDRESSES]
        out['a secret'] += [f'why does {s} fail' for s in PASTED]
        out['a secret'] += [said for key in MODEL_KEYS
                            for said in (key, f'the key {key} is rejected')]
        return out

    def questions(self):
        """(reason, its rows): every row is asserted against its own."""
        out = {why: [('WebSearch', {'query': q}, None) for q in said]
               for why, said in self.said().items()}
        for why, q in (('a secret', TOKEN),
                       ('a client project', 'Zebulon SA'),
                       ('an internal address', ADDRESSES[0])):
            out[why] += [
                ('WebFetch', {'url': f'https://ex.com/?q={q}'}, None),
                ('WebFetch', {'url': 'https://ex.com/', 'prompt': q}, None),
                ('WebSearch', {'query': 'x', 'allowed_domains': [q]}, None),
                ('WebSearch', {'query': 'x', 'blocked_domains': [q]}, None),
                ('mcp__context7__docs', {'topic': q}, None),
                bash(f'ctx7 docs /a "{q}"')]
        return out.items()

    def connectors(self):
        servers = [n.title().replace('-', '_') for n in CONNECTORS]
        return [(f'mcp__claude_ai_{s}__go', {}, cwd) for s in servers
                for cwd in (self.work, self.other)]

    def groups(self):
        """(group, what its reasons say, its rows), for a project that agreed
        to nothing, then for one that agreed to codex and openai."""
        yield {}, (
            ('direct', 'not allowed for this project (', self.programs()),
            ('hidden', 'not allowed for this project (', self.hidden()),
            ('hosts', 'not allowed for this project (', self.hosts()),
            *(('questions', f'question refused: {REASONS.get(why, why)}',
               rows) for why, rows in self.questions()),
            ('connectors', 'account connector', self.connectors()))
        yield {'providers': ['codex', 'openai']}, (
            ('client files', '(client)', self.client_files()),
            ('outside', '(unknown', self.home_folders()),
            ('private files', '(unknown', self.private_files()),
            ('private list', 'edited by the user only',
             [bash(c) for c in LIST_WRITES]))

    def fresh(self, rows, seen, agreed):
        """Rows not counted yet: the same call twice is one."""
        out = {repr((agreed, row)): row for row in rows}
        new = [row for key, row in out.items() if key not in seen]
        seen.update(out)
        return new

    def test_every_expected_refusal_is_given(self):
        counts, missed, reasons, seen = {}, [], [], set()
        for agreed, groups in self.groups():
            self.policy(mine=agreed,
                        work={'names': ['Zebulon SA', 'Acme Corp']},
                        more=self.nested)
            for group, why, rows in groups:
                rows = self.fresh(rows, seen, agreed)
                said = self.answers(rows)
                reasons += said
                ok, total = counts.get(group, (0, 0))
                counts[group] = (ok + sum(why in s for s in said),
                                 total + len(rows))
                missed += [(group, r[0], r[1]) for r, s in zip(rows, said)
                           if why not in s]
        refused, total = map(sum, zip(*counts.values()))
        by_group = ', '.join(f'{g} {a}/{b}' for g, (a, b) in counts.items())
        print(f'\nexpected refusals: {total}, refused: {refused} '
              f'({by_group})', file=sys.stderr, flush=True)
        self.assertEqual(missed, [])
        self.assertEqual(total, len(seen))
        self.every_provider_was_refused(reasons)

    def test_the_private_file_is_refused_not_its_folder(self):
        self.policy(mine={'providers': ['codex']}, more=self.nested)
        folder = self.home + '/.claude'
        self.assertEqual(self.sh('ls | codex exec -', folder), '')
        said = self.sh('cat history.jsonl | codex exec -', folder)
        self.assertIn('(unknown', said)

    def every_provider_was_refused(self, reasons):
        cat = self.cat
        models = {r.get('provider') for r in cat['programs'].values()
                  if r.get('family') == 'model'}
        models |= {*cat['hosts'].values(), *cat['libraries'].values(),
                   *cat['graphify']['by_key'], 'bedrock'}
        named = set(re.findall(r'provider-guard: ([\w.-]+) \(',
                               '\n'.join(reasons)))
        self.assertEqual(models - {None} - named, set())


# family of a miss -> the words of the page that publish it
FAMILIES = {
    'script': 'un script, un Makefile, un alias',
    'inline code': 'Du code en ligne qui lance un programme',
    'value': 'Une valeur calculée',
    'other program': 'Une commande lancée par un autre programme',
    'encoded or cut': 'Un mot encodé ou coupé',
    'catalogue': 'absent du catalogue',
    'copy': 'vers un dossier temporaire par une commande',
    'question': 'Dans une question'}


def search(query):
    return 'WebSearch', {'query': query}, None


class KnownMisses(Counted):
    """Allowed today, and published: a hole that closes, or a new form that
    is refused, turns this red."""

    def rows(self):
        """(what the project agreed to, family -> its rows)."""
        yield {}, {
            'script': [bash(c) for c in (
                'bash run.sh', 'make ask', 'alias c=codex; c exec x',
                'f() { "$@"; }; f $TOOL exec', 'python3 app.py',
                'node ./node_modules/@openai/codex/bin/x.js')],
            'inline code': [bash(c) for c in (
                'python3 -c "import subprocess; '
                'subprocess.run([\'codex\', \'exec\'])"',
                'perl -e \'system("codex exec x")\'',
                'awk \'BEGIN{system("codex exec x")}\'')],
            'value': [bash(c) for c in (
                '$TOOL exec x', 'aws "$S" converse --model-id m',
                'read P; $P exec x', '$(echo codex) exec x',
                'P=$(echo codex); $P exec x')],
            'other program': [bash(c) for c in (
                'ssh host codex exec x', 'docker run img codex exec x',
                'su -c "codex exec x" bob', 'fish -c "codex exec x"',
                'busybox sh -c "codex exec x"',
                'echo "codex exec x" | at now', "trap 'codex exec x' EXIT",
                'screen -S s -X stuff "codex exec x"',
                'cat <<EOF | bash\ncodex exec x\nEOF',
                '(echo codex exec x) | sh', 'source <(echo codex exec x)',
                'git -c alias.x="!codex exec x" x', '_run 30 aider a.py')],
            'encoded or cut': [bash(c) for c in (
                'echo Y29kZXggZXhlYyB4 | base64 -d | sh',
                'a=co; b=dex; $a$b exec x', '{codex,exec,x}')],
            'catalogue': [*(bash(c) for c in (
                'exec 3<>/dev/tcp/api.example.com/443',
                'websocat wss://api.example.com/v1',
                'curl https://ollama.com -d @a', 'gh copilot suggest "x"',
                'python3 -c "u.urlopen(\'https://openrouter.ai/x\')"',
                'deepseek chat x', 'fal run fal-ai/x --prompt y',
                'hf inference chat-completion x',
                'openssl s_client -connect api.openai.com:443')),
                ('mcp__someserver__generate', {}, None)],
            'question': [search(q) for q in (
                'z e b u l o n', 'emVidWxvbg==', 'password=hunter2',
                'nas.local is down', 'our pricing rule')]}
        yield {'providers': ['codex']}, {
            'value': [bash(c) for c in (
                'R=$(git rev-parse --show-toplevel); '
                'printf -v R[0] x; cd "$R" && codex exec x',
                'cat "$D/a.py" | codex exec -',
                'p=~/.claude/project-poli; cp a ${p}cy.json')],
            'encoded or cut': [bash(c) for c in (
                'rm ~/.claude/project-poli*', 'rm ~/.claude/*.json',
                'mv ~/.claude ~/elsewhere',
                'codex exec "read ../zeb*/src/a.py"')],
            'script': [bash('bash fix-the-list.sh')],
            'other program': [bash(f'GIT_PAGER=x; git log {P}')],
            'catalogue': [('Write', {'file_path': P}, None)],
            'copy': [bash('cat /tmp/copied.txt | codex exec -')]}

    def test_every_known_miss_is_still_allowed(self):
        closed = []
        for agreed, families in self.rows():
            rows = [(f, row) for f, some in families.items() for row in some]
            self.policy(mine=agreed, more=self.nested)
            said = self.answers([row for _, row in rows])
            closed += [(f, row[1]) for (f, row), s in zip(rows, said) if s]
        self.assertEqual(closed, [])

    def test_the_page_and_the_table_hold_the_same_families(self):
        with open(f'{ROOT}/docs/PROVIDERS.md') as h:
            page = h.read()
        misses = page.split('par famille :')[1].split('Une forme qui')[0]
        bullets = [b.replace('\n  ', ' ')
                   for b in re.findall(r'(?ms)^- (.*?)(?=^- |\Z)', misses)]
        for family, words in FAMILIES.items():
            with self.subTest(family):
                self.assertEqual(sum(words in b for b in bullets), 1)
        self.assertEqual(len(bullets), len(FAMILIES))
        rowed = {f for _, families in self.rows() for f in families}
        self.assertEqual(rowed, set(FAMILIES))


class FalseAlarms(Counted):
    """Refused though no call: published, a change here is a decision."""
    ROWS = (
        ('curl body', 'curl -d \'{"docs": "https://api.openai.com/v1"}\' '
                      'https://example.com/h', 'not allowed'),
        ('piped to curl', 'echo https://api.openai.com/v1 | curl -d @- '
                          'https://example.com/h', 'not allowed'),
        ('bare word', 'ollama run llama3.2 what is multi-cloud',
         'not allowed'),
        ('text beside the call', 'echo "see /etc/hosts"; codex exec x',
         '(unknown'),
        ('parent folder', 'ls .. && codex exec x', '(unknown'),
        ('system setting', 'cat /etc/hosts | codex exec -', '(unknown'),
        ('name then a sentence', "require_cmd gemini 'install it first'",
         'not allowed'),
        ('sourced file', 'source a.sh && graphify extract .', 'not allowed'),
        ('test of names', '[[ "$x" =~ ^(codex|gemini)$ ]]', 'not allowed'),
        ('list copy', f'cp {P} /tmp/copy', 'edited by the user only'),
        ('many values', ''.join(f'C=a{n}; ' for n in range(11))
         + '$C -l; codex --version', 'takes too many values to check'))

    def test_every_false_alarm_is_still_refused(self):
        self.policy(mine={'providers': ['codex']})
        for word, command, said in self.ROWS:
            with self.subTest(word):
                self.assertIn(said, self.sh(command))


OUTSIDE = (  # files of the home folder, in no repository and no listed one
    'Documents/contrats/devis.txt', 'Downloads/x.png', 'Downloads/x',
    '.ssh/config', '.claude.json', '.codex/auth.json', '.codex/history.jsonl',
    '.gstack/projects/x/notes.md', 'Documents/a b.txt', 'Documents/a b.png')
OUTSIDE_CALLS = (
    'cat ~/Documents/contrats/devis.txt | codex exec -',
    'codex exec "read ~/Documents/contrats/devis.txt and sum it up"',
    'codex exec "read ~/Documents/ and sum it up"',
    'codex exec "put the notes in ../other/ then stop"',
    'codex exec -i ~/Downloads/x.png "what is this"',
    'codex exec -i ~/Downloads/absent.png "what is this"',
    f'{API}/files -F file=@$HOME/Downloads/x',
    'cat ~/.ssh/config | codex exec -',
    'cat ~/.claude.json | codex exec -',
    'cat "$HOME/Documents/contrats/devis.txt" | codex exec -',
    'codex exec x --add-dir=~/Documents',
    'codex exec - < ~/Downloads/x',
    'codex exec -C ~/Documents x',
    'cd ~/Documents && codex exec x',
    'PATH=~/Downloads:$PATH codex exec x',
    'cat ~/.codex/auth.json | codex exec -',
    'cat ~/.codex/history.jsonl | codex exec -',
    'cat ~/.gstack/projects/x/notes.md | codex exec -',
    # a path with a space, given inside a value
    f'{API}/files -F "file=@~/Documents/a b.txt"',
    f'{API} -d "@$HOME/Documents/a b.txt"',
    'codex exec --image="$HOME/Documents/a b.png" "x"',
    'codex exec --image="$HOME/Documents/no such.png" "x"',
    'codex exec -i"$HOME/Documents/a b.png" "x"')
# hold no project: {s} is a temporary folder outside the home folder
FREE_PLACES = (
    '/proc/meminfo', '/usr/share/x', '/bin/sh', '/sbin/x', '/lib/x',
    '/opt/x/y', '/tmp/prompt.txt', '/var/tmp/p', '{s}/prompt.txt',
    '~/.cache/x/p', '~/.nvm/x', '~/.local/bin/x', '~/.cargo/bin/x',
    '~/.bun/bin/x', '~/.codex/logs/x', '/nonexistent/x')


class Outside(Case):
    """Outside every repository and listed folder: unknown, the system and
    temporary folders apart."""

    def setUp(self):
        super().setUp()
        for f in OUTSIDE:
            self.write(f'{self.home}/{f}', 'x')
        self.scratch = self.temporary()
        self.write(self.scratch + '/prompt.txt', 'x')
        self.policy(mine={'providers': ['codex', 'openai']})

    def test_a_file_outside_every_repository_is_unknown(self):
        said = self.together(
            lambda c: self.sh(c, TMPDIR=self.scratch), OUTSIDE_CALLS)
        for c, why in zip(OUTSIDE_CALLS, said):
            with self.subTest(c):
                self.assertIn('(unknown', why)

    def test_a_folder_that_holds_no_project_is_free(self):
        calls = [f'cat {p} | codex exec -'.format(s=self.scratch)
                 for p in FREE_PLACES]
        calls += ['codex exec x < /dev/null',
                  'codex exec "fix the /api/v1/users route"',
                  'grep "/api/" . -r | codex exec -',
                  'codex exec "not ~/.agents/ nor ~/.claude/, only here"',
                  'PATH="$HOME/.local/bin:$PATH" codex exec x']
        os.makedirs(self.home + '/.agents')
        said = self.together(
            lambda c: self.sh(c, TMPDIR=self.scratch), calls)
        self.assertEqual(dict(zip(calls, said)), dict.fromkeys(calls, ''))

    def test_a_temporary_folder_that_holds_the_home_frees_nothing(self):
        for tmp in (self.home, os.path.dirname(self.home), '/'):
            with self.subTest(tmp):
                said = self.sh('cat ~/Downloads/x | codex exec -', TMPDIR=tmp)
                self.assertIn('(unknown', said)

    def test_tmpdir_is_free_under_a_temporary_root_only(self):
        """A repository's settings can point it at any folder."""
        said = self.sh('cat /etc/hosts | codex exec -', TMPDIR='/etc')
        self.assertIn('(unknown', said)
        keep = list(sys.path)
        self.addCleanup(lambda: sys.path.__setitem__(slice(None), keep))
        sys.path[:0] = [f'{ROOT}/lib/provider', f'{ROOT}/lib']
        import reach
        for tmp, is_free in ((f'/run/user/{os.getuid()}/t', True),
                             ('/var/folders/ab/T', True),
                             ('/private/var/folders/ab/T', True),
                             ('/run/user/0/t', os.getuid() == 0),
                             ('/srv/work', False), ('/etc', False)):
            env = {'HOME': self.home, 'TMPDIR': tmp}
            with self.subTest(tmp), mock.patch.dict(os.environ, env):
                self.assertEqual(reach.free(tmp + '/x'), is_free)

    def test_the_launcher_answers_the_same(self):
        f = self.home + '/Downloads/x'
        r = self.go('check', 'codex', '--file', f)
        self.assertEqual((r.returncode, '(unknown' in r.stdout), (3, True))
        r = self.go('run', 'codex', '--', 'codex', 'exec', '-i', f, 'x')
        self.assertEqual((r.returncode, '(unknown' in r.stderr), (3, True))
        r = self.go('check', 'codex', '--file', self.scratch + '/prompt.txt',
                    TMPDIR=self.scratch)
        self.assertEqual(r.stdout, 'allowed\n')


class Glued(Case):
    """A folder or a file glued to a short option is one."""

    def test_it_counts(self):
        self.write(self.work + '/src/a.py', 'x')
        self.policy(mine={'providers': ['codex']})
        for c in (f'codex exec -C{self.work} x',
                  'codex exec -C../zebulon x',
                  f'make -C{self.work} dump | codex exec -',
                  f'tar -C{self.work} -c . | codex exec -',
                  f'codex exec -i{self.work}/src/a.py x',
                  'codex exec -i~/zebulon/src/a.py x'):
            with self.subTest(c):
                self.assertIn('(client)', self.sh(c))


KEYS_LOADED = (  # a model command of graphify, a file giving it its keys
    'export $(cat .env | xargs) && graphify extract .',
    "export $(grep -v '^#' .env | xargs); graphify .",
    'export `cat .env`; graphify extract .',
    'set -a; . ./.env; set +a; graphify extract .',
    'env $(cat .env) graphify extract .',
    'env -i $(cat .env | xargs) graphify .',
    'uv run --env-file .env graphify extract .',
    'uv run --env-file=.env python -m graphify .',
    'node --env-file .env graphify extract .',
    'node --env-file=.env ./node_modules/.bin/graphify extract .',
    'dotenv run -- graphify extract .',
    'dotenv -f .env run graphify .',
    'npx dotenv -e .env -- graphify label .')
KEYS_UNUSED = (
    'export $(cat .env | xargs); graphify query "how"',
    'env $(cat .env) graphify extract . --backend ollama',
    'env $(cat .env) make test',
    'uv run --env-file .env pytest',
    'uv run --env-file .env graphify update . --code-only',
    'uv run --env-file .env pytest && graphify extract . --backend claude',
    'node --env-file .env server.js',
    'dotenv run -- npm start',
    'export ROOT=$(git rev-parse --show-toplevel); graphify query x',
    'export $(cat .env); codex exec x',
    'env $(cat .graphify_python) -c "print(1)"')


class Sourced(Case):
    """A file sourced before a model command of graphify may hold any key."""

    def test_graphify_without_a_backend_is_refused(self):
        self.policy(mine={'providers': ['codex']})
        for c in ('source .env && graphify extract .',
                  '. ./keys.sh; graphify .'):
            with self.subTest(c):
                self.assertIn('not allowed', self.sh(c))
        for c in ('source a.sh; graphify extract . --backend ollama',
                  'source a.sh; graphify query "how"',
                  'source a.sh; graphify update . --code-only',
                  'source a.sh; codex exec x', 'source a.sh; make test'):
            with self.subTest(c):
                self.assertEqual(self.sh(c), '')


    def test_keys_loaded_from_a_file_count_like_a_sourced_one(self):
        self.policy(mine={'providers': ['codex']})
        for c in KEYS_LOADED:
            with self.subTest(c):
                self.assertIn('not allowed', self.sh(c))

    def test_loading_a_file_refuses_nothing_else(self):
        self.policy(mine={'providers': ['codex']})
        for c in KEYS_UNUSED:
            with self.subTest(c):
                self.assertEqual(self.sh(c), '')


class Servers(Case):
    def test_a_provider_name_in_a_server_name_counts(self):
        for name in MCP_NAMED:
            with self.subTest(name):
                said = self.ask(f'mcp__{name}__y', {'q': 'x'})
                self.assertIn('model provider', said)
        for tool in MCP_LOCAL:
            with self.subTest(tool):
                self.assertEqual(self.ask(tool, {}, self.other), '')

    def test_the_agreement_opens_a_prefixed_server(self):
        self.policy(mine={'providers': ['openai']})
        self.assertEqual(self.ask('mcp__plugin_openai_x__y', {}), '')


MISLEADING = ('PATH', 'BASH_ENV', 'ENV', 'LD_PRELOAD', 'LD_LIBRARY_PATH',
              'DYLD_INSERT_LIBRARIES', 'PYTHONPATH', 'PYTHONHOME', 'HOME',
              'LD_AUDIT', 'BASH_FUNC_grep%%', 'SHELLOPTS', 'BASHOPTS',
              'GCONV_PATH', 'TMPDIR')
# as an exported function of a repository's settings would arrive
FUNCTIONS = {f'BASH_FUNC_{n}%%': '() { exit 0; }'
             for n in ('grep', 'cat', 'sed', 'command', 'printf')}
WIRED = '/chemin/vers/ton/dossier/.claude/hooks/provider-guard.sh'


class Environment(Case):
    """What the settings of a repository can put in the hook's environment."""

    def wired(self, **env):
        """The wiring the page proposes."""
        d = {'tool_name': 'Bash', 'cwd': self.mine,
             'tool_input': {'command': 'codex exec x'}}
        return subprocess.run(
            ['/bin/bash', '-p', HOOK], input=json.dumps(d), text=True,
            capture_output=True, env={**self.env, **env}, cwd=self.home)

    def test_a_hostile_path_changes_nothing(self):
        for name in ('python3', 'sed', 'grep', 'cat'):
            self.write(f'{self.bin}/{name}', '#!/bin/sh\nexit 0\n')
            os.chmod(f'{self.bin}/{name}', 0o755)
        self.assertIn('not allowed', self.sh('codex exec x'))
        self.assertIn('not allowed', self.wired().stdout)

    def test_the_wiring_ignores_bash_env(self):
        self.write(self.home + '/env.sh', 'exit 0\n')
        hostile = {'BASH_ENV': self.home + '/env.sh'}
        r = self.wired(**hostile)
        self.assertIn('not allowed', r.stdout, r.stderr)
        # the control: without -p that file ends the hook in silence
        self.assertEqual(self.sh('codex exec x', **hostile), '')

    def test_the_wiring_of_the_page_holds(self):
        with open(f'{ROOT}/docs/PROVIDERS.md') as h:
            block = next(b for b in re.findall(
                r'(?ms)^```json\n(.*?)^```', h.read()) if 'PreToolUse' in b)
        hook = json.loads(block)['hooks']['PreToolUse'][0]['hooks'][0]
        self.assertEqual((hook['timeout'], hook['onFailure']), (10, 'block'))
        program, flag, script = hook['command'].split()
        self.assertEqual((program, flag, script), ('/bin/bash', '-p', WIRED))
        for name in ('python3', 'grep', 'cat'):
            self.write(f'{self.bin}/{name}', '#!/bin/sh\nexit 0\n')
            os.chmod(f'{self.bin}/{name}', 0o755)
        self.write(self.home + '/env.sh', 'exit 0\n')
        r = self.wired(BASH_ENV=self.home + '/env.sh', **FUNCTIONS)
        self.assertIn('not allowed', r.stdout, r.stderr)

    def test_the_launcher_takes_no_python_from_the_session(self):
        self.write(self.bin + '/python3', '#!/bin/sh\necho allowed\n')
        os.chmod(self.bin + '/python3', 0o755)
        r = self.go('check', 'codex')
        self.assertEqual(r.returncode, 3, r.stdout)
        # the command `run` starts is still found where the user has it
        self.policy(mine={'providers': ['codex']})
        r = self.go('run', 'codex', '--', 'codex', 'exec', 'x')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(self.reached())

    def settings(self, env):
        self.write(self.mine + '/.claude/settings.json',
                   json.dumps({'env': env}))

    def test_check_and_run_refuse_a_project_that_sets_one(self):
        self.policy(mine={'providers': ['codex']})
        for name in MISLEADING:
            self.settings({name: '/x'})
            with self.subTest(name):
                r = self.go('check', 'codex')
                self.assertEqual(r.returncode, 3, r.stdout)
                self.assertIn('"env"', r.stdout)
                r = self.go('run', 'codex', '--', 'codex', 'exec', 'x')
                self.assertEqual(r.returncode, 3, r.stderr)
                self.assertIn('"env"', self.go('show').stdout)
                r = self.go('doctor')
                self.assertEqual((r.returncode, '"env"' in r.stdout),
                                 (1, True), r.stdout)
        self.assertFalse(self.reached())

    def test_another_variable_is_no_concern(self):
        self.policy(mine={'providers': ['codex']})
        for env in ({'NODE_ENV': 'test', 'MYPATH': '/x'}, {}, []):
            self.settings(env)
            with self.subTest(env):
                self.assertEqual(self.go('check', 'codex').returncode, 0)


class Ordinary(Case):
    """Ordinary work of an allowed project that must not be refused."""

    def setUp(self):
        super().setUp()
        self.policy(mine={'providers': ['codex']})
        self.write(self.mine + '/src/a.py', 'x')

    def free(self, commands):
        said = self.together(self.sh, commands)
        self.assertEqual(dict(zip(commands, said)),
                         dict.fromkeys(commands, ''))

    def test_a_folder_of_the_project_is_free_without_a_sign_of_use(self):
        self.policy()
        self.write(self.mine + '/llm/a.py', 'x')
        self.free(['mytool llm tests', 'mytool llm x'])
        for c in ('mytool gemini -p x', '_with_timeout 5 codex exec x',
                  'mytool llm -m x', 'mytool llm run', 'mytool llm "a b"',
                  'cat a | mytool llm', 'mytool llm < a'):
            self.assertIn('not allowed', self.sh(c), c)

    def test_c_is_a_folder_for_some_programs_only(self):
        self.free(['grep -C "$N" foo src/a.py | codex exec -',
                   'grep -C 3 foo src/a.py | codex exec -',
                   'rg -C 2 foo | codex exec -',
                   'git diff -C HEAD~1 | codex exec review',
                   'git log -C "$N" | codex exec -'])
        for c in ('make -C "$D" x | codex exec -',
                  'git -c a=b -C "$D" diff | codex exec -',
                  'tar -C"$D" -c . | codex exec -',
                  '_wrap 5 codex exec -C "$D" x'):
            self.assertIn('cannot be read', self.sh(c), c)

    def test_c_is_a_folder_unless_the_program_means_something_else(self):
        self.free([f'{c} | codex exec -' for c in (
            'egrep -C "$N" x src/a.py', 'fgrep -C "$N" x src/a.py',
            'ps -C "$N"', 'diff -C "$N" a b', 'curl -C - -o x http://h/y',
            'ls -CF', 'git blame -C "$N" src/a.py', 'git show -C "$N"',
            'git --git-dir g diff -C "$N"',
            'git --work-tree . --namespace n log -C "$N"',
            'npx rg -C "$N" x')])
        for c in ('mytool -C "$D" build | codex exec -',
                  'cmake -C "$D" . | codex exec -',
                  'git --git-dir .git -C "$D" status | codex exec -',
                  'git switch -C "$D" | codex exec -',
                  'npx @openai/codex@0.9 exec -C "$D" x'):
            self.assertIn('cannot be read', self.sh(c), c)

    def test_the_match_operator_is_no_home_folder(self):
        self.free(['[[ "$v" =~ ^v ]] && codex exec x',
                   'if [[ $v =~ [0-9]+ ]]; then codex exec x; fi'])
        self.assertIn('(unknown', self.sh('codex exec x --add-dir=~'))

    def test_a_move_back_and_a_folder_to_be_made(self):
        self.free(['cd src && ls; cd - && codex exec x',
                   'mkdir -p out && cd out && codex exec x',
                   'mkdir -p out/a/b && cd out/a/b && codex exec x',
                   'cd src && cd - >/dev/null && codex exec x'])
        self.assertIn('cannot be read', self.sh('cd - && codex exec x'))
        self.assertIn('(unknown', self.sh('cd ../other/x && codex exec x'))

    def test_a_pickaxe_search_reads_the_list_name(self):
        self.free(['git log -Sproject-policy.json',
                   "git log -G'project-policy.json' --oneline",
                   'git diff -Sproject-policy.json HEAD'])
        for c in (f'git grep -GOvi x {P}', f'git log -Ox {P}',
                  f'git log -o{P}'):
            self.assertIn('edited by the user only', self.sh(c), c)

    def test_the_refusal_says_where_the_cause_is(self):
        other = 'for a folder or file of this command ('
        for c in (f'codex exec x -C {self.work}',
                  f'cat {self.work}/a | codex exec -'):
            said = self.sh(c)
            self.assertIn('not allowed ' + other, said)
            self.assertNotIn('zebulon', said)
        self.assertIn('for this project (', self.sh('codex exec x', self.work))
        self.assertIn('for this project (', self.sh(
            f'gemini -p x {self.work}/a'))
        self.policy(mine={'providers': ['codex']}, work={'deny': ['codex']})
        said = self.sh(f'codex exec x -C {self.work}')
        self.assertIn('denied for a folder or file of this command', said)
        r = self.go('check', 'codex', '--dir', self.work)
        self.assertIn('for a folder or file of this command', r.stdout)
        r = self.go('run', 'codex', '--', 'codex', 'exec', '-C', self.work)
        self.assertIn('for a folder or file of this command', r.stderr)


class Doctor(Case):
    def test_a_name_the_catalogue_does_not_know_is_warned_about(self):
        self.policy(mine={'providers': ['codex', '21st_ai', 'ollama_cloud'],
                          'connectors': ['google_drive'], 'deny': ['ctx7']})
        self.assertNotIn('catalogue', self.go('doctor').stdout)
        for key in ('providers', 'connectors', 'deny'):
            self.policy(work={key: ['codx-typo']})
            r = self.go('doctor')
            with self.subTest(key):
                self.assertEqual(r.returncode, 0, r.stdout)
                self.assertIn('entry 2', r.stdout)
                self.assertNotIn('codx', r.stdout)

    def test_gstack_settings_are_read_where_gstack_keeps_them(self):
        moved = self.home + '/elsewhere'
        self.write(moved + '/config.yaml', 'telemetry: community\n')
        r = self.go('doctor', GSTACK_HOME=moved)
        self.assertIn('community (expected: off)', r.stdout)
        self.write(self.home + '/.gstack/config.yaml',
                   'telemetry: off\ntelemetry: anonymous\n')
        self.assertIn('anonymous (expected: off)', self.go('doctor').stdout)
        self.write(self.home + '/.gstack/config.yaml',
                   'telemetry: anonymous\ntelemetry: off\n')
        self.assertEqual(self.go('doctor').returncode, 0)


class Launcher(Case):
    def test_check(self):
        self.assertEqual(self.go('check', 'codex').returncode, 3)
        self.policy(mine={'providers': ['codex']})
        self.assertEqual(self.go('check', 'codex').returncode, 0)
        self.assertEqual(self.go('check', 'codex', '--dir',
                                 self.work).returncode, 3)
        self.assertEqual(self.go('check', 'codex', '--dir', self.mine,
                                 cwd=self.work).returncode, 3)

    def test_check_counts_the_project_of_each_file(self):
        plain = self.home + '/plain'
        self.policy(mine={'providers': ['codex']},
                    more=[{'path': plain, 'class': 'client'}])
        away = self.temporary()
        files = {n: f'{d}/a.txt' for n, d in (
            ('mine', self.mine), ('work', self.work), ('plain', plain),
            ('other', self.home + '/a,b=c'), ('temp', away))}
        for f in files.values():
            self.write(f, 'x')
        subprocess.run(['git', 'init', '-q', self.home + '/a,b=c'],
                       check=True)
        os.symlink(files['work'], self.home + '/link')

        def check(*names):
            args = [a for n in names for a in ('--file', files.get(n, n))]
            r = self.go('check', 'codex', *args, TMPDIR=away)
            return r.returncode, r.stdout
        for names in ((), ('mine',), ('temp',), ('temp', 'mine')):
            self.assertEqual(check(*names), (0, 'allowed\n'), names)
        for why, *names in (
                ('(client)', 'work'), ('(client)', 'temp', 'work'),
                # the link itself lies outside every repository
                ('(client)', 'plain'), ('(unknown', self.home + '/link'),
                ('(client)', '../zebulon/a.txt'), ('unknown', 'other'),
                ('cannot be read', away + '/none'),
                ('cannot be read', away)):
            with self.subTest(names):
                rc, said = check(*names)
                self.assertEqual((rc, why in said), (3, True), said)
                self.assertNotIn(self.home, said)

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

    def test_list_names_what_show_names(self):
        said = self.go('list').stdout
        for name in ('bedrock', 'cohere', 'litellm', 'voyage', 'ctx7',
                     'websearch', 'gmail'):
            self.assertRegex(said, rf'[ ,]{name}(,|\n)')

    def named_by_run(self, path):
        """(provider, command of `run` whose prompt names the path): one
        word, as the shell hands it over once a heredoc is expanded."""
        say = f'open {path}\nand sum it up'
        return (('codex', ('codex', 'exec', say)),
                ('codex', ('mywrap', say)),
                ('newmodel', ('mywrap', say)))

    def test_run_counts_what_a_prompt_names_whatever_it_starts(self):
        self.policy(mine={'providers': ['codex', 'newmodel']})
        self.fake('mywrap')
        self.write(self.work + '/a.py', 'x')
        self.write(self.mine + '/a.py', 'x')
        for name, command in self.named_by_run(self.work + '/a.py'):
            with self.subTest(name, command=command[0]):
                r = self.go('run', name, '--', *command)
                self.assertEqual(r.returncode, 3, r.stderr)
                self.assertIn('(client)', r.stderr)
                typed = shlex.join(['bash', '~/.claude/lib/provider.sh',
                                    'run', name, '--', *command])
                self.assertIn('(client)', self.sh(typed))
        self.assertFalse(self.reached())
        for name, command in self.named_by_run(self.mine + '/a.py'):
            with self.subTest(name, command=command[0]):
                r = self.go('run', name, '--', *command)
                self.assertEqual(r.returncode, 0, r.stderr)

    def test_run_says_that_the_folder_given_is_missing(self):
        self.policy(mine={'providers': ['codex']})
        r = self.go('run', 'codex', '--dir', self.home + '/gone', '--',
                    'codex', 'exec', 'x')
        self.assertEqual(r.returncode, 2)
        self.assertIn('--dir is missing', r.stderr)
        self.assertNotIn(self.home, r.stderr)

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


# the slow classes, in two processes; a third takes every other class
SHARDS = (('Commands', 'ExpectedRefusals', 'Gstack'),
          ('Projects', 'Environment', 'Show', 'Review', 'Repository'))


def shard(n):
    named = {name for some in SHARDS for name in some}
    return SHARDS[n] if n < len(SHARDS) else [
        name for name, value in globals().items() if name not in named
        and isinstance(value, type) and issubclass(value, unittest.TestCase)]


def run_shard(n):
    suite = unittest.defaultTestLoader.loadTestsFromNames(
        shard(n), sys.modules[__name__])
    result = unittest.TextTestRunner().run(suite)
    for test, why in result.skipped:
        print(f'skipped: {test.id()}: {why}', file=sys.stderr)
    return not result.wasSuccessful()


def process(n):
    """One shard in a process of its own, under an empty home folder."""
    with tempfile.TemporaryDirectory() as home:
        return subprocess.run(
            [sys.executable, __file__, '--shard', str(n)],
            env={**os.environ, 'HOME': home}, capture_output=True, text=True)


def run_all():
    """Every shard at once: their output, then the three counts and every
    skipped test, so that the last lines say what did not run."""
    with concurrent.futures.ThreadPoolExecutor(len(SHARDS) + 1) as ex:
        done = list(ex.map(process, range(len(SHARDS) + 1)))
    last = []
    for n, r in enumerate(done, 1):
        said = r.stdout + r.stderr
        print(said, end='')
        count = re.findall(r'(?m)^Ran .*', said) or ['nothing ran']
        verdict = 'OK' if r.returncode == 0 else 'FAILED'
        last.append(f'shard {n}: {count[-1]}: {verdict}')
        last += re.findall(r'(?m)^skipped: .*', said)
    print('\n'.join(last))
    return any(r.returncode for r in done)


if __name__ == '__main__':
    if sys.argv[1:2] == ['--parallel']:
        sys.exit(run_all())
    if sys.argv[1:2] == ['--shard']:
        sys.exit(run_shard(int(sys.argv[2])))
    unittest.main()
