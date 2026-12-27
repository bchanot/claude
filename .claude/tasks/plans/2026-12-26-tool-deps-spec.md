# SPEC: one list of the tools this configuration needs, and the bun link

Lot L1, branch `feature/tool-deps`, start 649301a. Option B
approved by the user on 2026-12-26; this file settles what it left open and
was approved by the user on 2026-12-26, python3 required.

Settled by the plan since: `lib/tools.sh` is called as a program, never sourced,
so that a fault in it stops none of its readers (verbs `start`, `problems`,
`all`, `link bun`, `link rtk`); Higgsfield keeps its own probe in doctor
(BDR-109) and has no row.

## Design

`lib/tools.sh`, bash 3.2, sourced by `doctor.sh`, `hooks/session-start.sh`,
`lib/orchestration.sh` and `link.sh`, or run: `bash lib/tools.sh
{problems|all|link}`. It holds one table, one line per tool:

    name | need | home | missing means | get it

- `need` says who needs it:
  - `core`: every session. git, jq, python3, node, claude.
  - `helper`: always on, works less well without it, blocks nothing. rtk
    (output compression), semgrep (security gate), gitleaks (secret scan of
    commits), timeout (bounds of checks and hooks).
  - `<pack>[,<pack>]`: needed only while one of these packs is on. bun
    (`pack-gstack-dev,pack-gstack-browser,pack-gstack-design`), 21st
    (`pack-design`), higgsfield (`pack-higgsfield`).
  - `optional`: everything else worth naming: npm, shellcheck, ctx7, graphify,
    gsd, pipx, cargo, gh, docker.
- `home`: folders under `$HOME` where its installer puts it (`.bun/bin`,
  `.cargo/bin`, `.local/bin`), tried when `command -v` finds nothing.
- `missing means`: what stops working, five words at most.

A tool is `ok`, `unreachable` (its file is in `home`, no PATH leads to it) or
`missing`. `tools_state <name>` answers with shell builtins only: no process,
no network, no `--version`.

`tools_problems <plain>` prints one line per problem, nothing when all is well:

- `core` missing → `required`;
- a pack that is on, its tool missing → `needed`;
- `unreachable`, whatever the need, except when its packs are off: installed
  for nothing is always a defect;
- `helper` missing → `degraded`, given to doctor and preflight, not to the
  session start: a machine that never had it would read it every day;
- `optional` missing → nothing.

`<plain>` is the output of `profile.sh current --plain`: the session start has
it already (`PROFILE_PLAIN`), doctor and preflight run it once (25 ms). Failed
→ the packs are unknown: said by doctor, packs counted as off elsewhere.

### Who prints what

| Reader | All well | Problem |
|---|---|---|
| session start | nothing | one line under the banner: `tools: bun (not on PATH: gstack tools) → make doctor`. Several: the names, cut at 160 characters |
| `/orchestrate preflight` | nothing | `WARN tools: …`, never `STOP`: a lot that needs none of them goes on |
| `make doctor` | one line per tool | the same line in red (`core`), yellow (`needed`, `unreachable`, `degraded`) or blue (`optional`), with what stops and the command that repairs it |

`doctor.sh` keeps its version lines (node ≥ 18, git, jq, python3, claude,
cargo) and their exit codes; the inline presence tests of § Prerequisites are
replaced by the table. A yellow line does not make doctor fail, so `make
update` stays green. python3 changes class: a warning today, required in the
table, since the gates of every workflow stop without it (user's choice).

Doctor also says when `~/.local/bin` is not on the PATH it runs with: the link
is worth nothing then. Seen on this Linux machine, not known for the Mac.

### The bun link

`tools_link <name>` in `lib/tools.sh`, called by `link.sh` (`make link`, and so
`make plugin` and `make update`) for bun and for rtk:

| `~/.local/bin/<name>` | Do |
|---|---|
| nothing there | link to `~/<home>/<name>` when that file is executable; say it once |
| our link, right target | nothing, silent |
| our link, target gone | keep it, say so: a tool removed by the user is not put back |
| any other file, folder or link | keep it, say what it is and how to settle it |
| nothing there, but the tool answers from a folder of the PATH other than `~/<home>` | no link, silent: another installation is in charge |

"Our link" = a link whose text is exactly `$HOME/<home>/<name>`. Made with `ln
-s`, never `-f`, so that a file born in between makes it fail instead of being
lost. The folder `~/<home>` itself is left out of the PATH that is looked at:
the installer puts it there for its own shell, which is how the rtk link was
missing for 30 days (BLK-016). The rtk bridge of `install-plugins.sh:423-427` uses `ln -sf` and can
replace a foreign file: it calls the same function. The bun step of
`install-plugins.sh` looks into `~/.bun/bin` before downloading: today it
installs bun again at each `make plugin`.

The three link outcomes that say something go to the user's terminal only:
`link.sh` is no hook.

### Tests that skip

`T18-entriesOf-vs-index-ids` (`lib/tests/memory.test.sh`) and `RED-10d`
(`skills/prune-memory/tests/run-deterministic.sh`) fail with `bun not on PATH:
make link` when bun is absent, alone or in the full suite. The wording of
`memory-feedback.test.sh` follows.

## What does not change

- `lib/detect-plugins.sh`: state of the plugins for the banner. The rows of the
  banner stay as they are, `gsd v2 ✗` included.
- Installers keep their own checks (BDR-027): they install, the table diagnoses.
- Guards and hooks keep their behaviour when jq or python3 is missing.
- Skills that already look into `~/.bun/bin` keep doing so.
- `settings.json` is not touched.

## Measures and proofs, by the orchestrator

- Session start, before and after, 15 runs each in turn, without the version
  fetch (`SESSION_START_OFFLINE=1` in front of the command): median and worst.
  The added function alone, 200 calls. Threshold: 10 ms. Bytes printed when all
  is well: the same.
- Positive control first: with the lot's files and no link yet, the three
  readers name bun on this machine.
- Then, once the gates of the lot are green, the link made on this machine by `bash <worktree>/lib/tools.sh link bun`
  (approved), then bun found by: this shell, a new login shell, a sub-agent, a
  new headless session inside a worktree, a hook's environment.
- gstack: telemetry and sync are off here (checked 2026-12-26), so its tools
  start writing local logs only.

## Effects to tell the user

- `make update` starts to upgrade bun: it is found now.
- gstack skills write their local logs again.

## Backlog, not in this lot

- Option C: the tools of each project, for `/onboard` and `/init-project`.
- Other silent skips of the test suites: shellcheck counted as a pass
  (`lib/gitflow-test.sh:446`), rtk, the claude CLI, pyyaml.
- Node: 18 asked by doctor, 24 by the installer. bash 4 needed by some scripts,
  checked nowhere (macOS).
