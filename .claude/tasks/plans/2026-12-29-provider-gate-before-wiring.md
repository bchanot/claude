# Provider gate: what is left before the hook is wired

Follow-up of lot 3, separate from its contract (user, 2026-12-29). The hook is not wired: nothing below is live.
The user's rules: « Aucun défaut permettant une transmission non autorisée de données confidentielles ne doit être considéré comme acceptable pour l'activation du hook. » The authorisation by project and by provider comes first, the reading of the content second.

Since 2026-12-29 lot 3B (refusal by default) comes before any activation: `docs/context-performance/15-lot-3b-refus-par-defaut.md` on the audit branch says which of the rows below its architecture closes. No new syntax is added to the present hook.

## A. Blocking before activation: content could leave, or a provider be used without agreement

| | Defect | Severity | Closed when |
|---|---|---|---|
| A1 | an MCP server of a provider the catalogue does not name passes from any project (`grok`, `cohere`, `copilot`, `bedrock`, `together`, `chatgpt`, `cursor`, `litellm`) | HIGH, goes round the authorisation | MCP servers are refused by default unless local, Anthropic's, or named for the project: an allowlist in place of the present list of names |
| A1b | a provider's program behind a launcher that takes a word of its own first passes from any project: `dotenv run -- codex exec x`, `mise exec --`, `direnv exec .`, `doppler run --`, `op run --`, `aws-vault exec prod --` (seen by the main loop on 2026-12-29, older than the closing round) | HIGH, goes round the authorisation | a program of the catalogue with a sign of use counts wherever it stands in the command, not only right after the first word |
| A1c | the hook looks for `"tool_name":"Bash"` in the whole JSON of the call: an MCP call, WebSearch or WebFetch whose input holds a key `tool_name` worth `Bash` leaves unchecked (hooks/provider-guard.sh:32-33, 54) | HIGH, goes round the authorisation; one key is enough for an agent led by injected text | the tool is read from its own place in the call; a test with the extra key, nested too |
| A1d | `deny` and `providers` compared letter by letter: `"deny": ["Gmail"]` blocks nothing, `project-policy.sh check` says « usable » | HIGH for `deny`: it needs no attacker, a capital letter is enough | names compared without case nor signs; `check` names the unknown ones by entry number |
| A1e | launchers and inline code: `npx -c 'codex exec hi'`, `npm exec --package=@openai/codex -c`, `deno run -A npm:@openai/codex`, `node ./node_modules/.bin/codex`; `login`, `logout`, `whoami`, `completion` free programs that have no such word; an option's value read as the subcommand (`codex -p doctor exec hi`); the Hugging Face connector open as an account connector | HIGH, goes round the authorisation | each form refused; the account words listed by program |
| A1f | class `personal` opens account connectors with no agreement by name (lib/provider/gate.py, `Policy.allows`); `deny` closes the named ones only, any other connector passes | HIGH: the user's rule of 2026-12-30 says a class is never an authorisation | connectors refused by default in every class, opened by name; owner, confidentiality, organisation and grants kept apart in the list (study, lot 3B) |
| A2b | a file of another project named through the current folder: `cat $PWD/../client/notes.md`, `$(pwd)/..`, `$(git rev-parse --show-toplevel)/..`, `$(dirname "$PWD")`, `${PWD%/*}`, piped to an allowed model | HIGH | `$PWD` and the two substitutions read like `$HOME`; an unread `$` followed by `/..` refused; `codex exec "$(cat "$_PROMPT_FILE")"` still allowed |
| A2d | a folder held in a variable and glued to its option: `codex exec --cd="$D" x`, `--add-dir="$D"`, `--include-directories="$D"`, `env -C "$D"` | HIGH, a client folder could go to a provider allowed for another project | read like the separate form, which is refused |
| A2c | a question service given a file by substitution or a pipe: `ctx7 docs react "$(cat notes.md)"`, `"$(git diff)"`, `xargs -a notes.md` | HIGH, a whole client file | a question whose text is computed from a file is refused |
| A2 | Codex called as an MCP tool: its `cwd` and the paths of its input are not read | HIGH | folders and prompts of a model tool are judged like those of a command |
| A3 | a relative path without `./` in a prompt, leading to another project by a link or from a parent folder | HIGH | a word with `/` that exists on disk counts |
| A4 | secrets in a question: `define('DB_PASSWORD', …)`, `apiKey`, `SECRET_KEY`, `token`, prefixes `npm_`, `hf_`, `gsk_`, `xai-`, `whsec_`, `sbp_`, `glsa_`, `dop_v1_`, `ASIA`, Slack webhooks | HIGH | shapes added, each with its test |
| A5 | bare `cd`, `cd ~-`, and a name found both in the project and above it after `cd ..` | HIGH | the three calls are refused |
| A6 | in a prompt: a path with a space, `read:../x`, `file://`, `**/x**` | MEDIUM | the forms count, or are published |
| A6b | a path glued to a sign in a prompt: `src/a.py#L12`, `a.py!`, `«a.py»`, `“a.py”` | MEDIUM | the signs around a path are read |
| A8g | other loaders before graphify: `dotenvx run --`, `npx dotenv-cli -e .env --`, `eval "$(cat .env)"`, `while read … export`, `xargs -a .env env`, `bun --env-file` | MEDIUM | the names added, an `eval` of a substitution counts as a sourced file |
| A7 | `provider.sh run` leaves the keys of other providers (`ANTHROPIC_*`, `HUGGING*`, `AZURE_API_KEY`, `GH_TOKEN`…) | MEDIUM | every `*_API_KEY`, `*_TOKEN`, `*_SECRET*` that is not the provider's goes |
| A8 | `cross-env`, a tab after the program's name, `env -S`, a program piped to python | MEDIUM | the forms count, or are published |
| A8b | keys of a file loaded around a nested shell (`env $(cat .env) bash -c 'graphify …'`), `--env-file-if-exists`, `dotenv` with options before another program | MEDIUM | the loaded state follows the nested command; `dotenv` read as a real wrapper |
| A8c | a prompt held in a shell array | MEDIUM | counts, or stays published |
| A8d | shared list: `Jo et Fils` glued (`joetfils.fr`), `A.B.C.` written `ABC` | MEDIUM, alias in `names` meanwhile | the joiner kept as a literal part; three initials or more found glued |
| A8e | escapes other than `\n` and `\t` before a path (`\r`, `\012`, `\x0a`) | MEDIUM | the escapes of printf and `$'…'` are decoded |
| A8f | `provider.sh run <connector or question service> -- <wrapper> "<text naming a client file>"` | MEDIUM | the files named count for every family but questions; a question launched carries its text |
| A9 | the check can pass its 10 s on a very long text; without `onFailure: block` the call would leave | MEDIUM | length capped before the patterns, wiring with `onFailure: block` tried |
| A10 | `rg --pre` on the private list | LOW | refused |
| A11 | subcommands the catalogue does not list (`higgsfield`, `gbrain`, `21st`); `CDPATH`, `~+`, `${HOME%/}`, `file://` with curl; hosts `api.together.ai`, `api.cohere.ai`, `api.kimi.com`, `dashscope-us` | LOW | refused, or published |

## B. Blocking before activation: ordinary work refused, or a false reason given

| | Defect | Closed when |
|---|---|---|
| B1 | `ps aux \| egrep codex` and other readers fed by a pipe | the readers are known, `< /dev/null` feeds nothing |
| B2 | another folder is the cause and the message advises « providers » | its own next step: leave the file out, or list its folder |
| B3 | `source .venv/bin/activate && graphify …` names providers nobody uses | the reason is the sourced file, `--backend` asked |
| B4 | `codex login status < /dev/null`, `codex help exec`, `-C` of `hexdump`, `jq`, `git commit`, the search of the 21st catalogue | free |
| B5 | in an allowed project, a home file beside the call (`source ~/.bashrc`, `PATH="$HOME/bin…"`, `-o ~/out.md`) | decided: free or published |
| B6 | `/home` or `/media` as a route in a prompt (`add a /home route`), advice to add a provider already there | the message names the folder, or published |
| B7 | a dangling link at the list's place: « absent, run init », and `init` says « already there » | one true message |

## C. What no hook can close: a decision of the user at activation
A provider called from a script, a Makefile, an alias, the project's own code, a container or another machine; a value computed elsewhere; a file copied to a temporary folder, or a prompt written there, by one command and sent by the next; a repository whose accepted settings switch hooks off or load a library. The hook reads a call, never what a program will do.
Read word for word, the user's rule forbids the activation as long as these exist. Options to put to them: keep no provider key and no provider program on the machine outside the launcher; a network filter by the administrator; or accept the family in writing.

## D. Before the wiring, in any case
- lot 2 merged, exact diff of settings.json approved, absolute path and `/bin/bash -p`, `onFailure: block`;
- the user's real list filled, `check --names` read by them;
- one real session on dummy projects with the final wiring, one week of refusals counted without blocking if the program allows it;
- the network filter: a machine where the sandbox starts (user namespaces allowed for bubblewrap by the administrator), then a push, an install, a refused host and an allowed one, each with its control.
