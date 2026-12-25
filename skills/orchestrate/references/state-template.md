# State file: `.claude/tasks/orchestration.md`

One per project, in the main checkout. Written by the orchestrator only, read
by `~/.claude/lib/orchestration.sh`. Local: `claim` lists it in
`.git/info/exclude`, so it is never committed or pushed and never blocks a
checkout between two merges. It survives a crash, `/clear` and a new session.
A repository that tracks it, or reaches it through a link, is refused: it could
ship its own approvals.

Rules the script relies on:

- `- status:` is `active`, `paused` or `closed`; `- updated:` is a date.
- `## LOTS` holds one table; columns are found by their header name, a cell
  never contains `|`, an empty cell is `-`.
- `state` is one word: `available`, `waiting-lot`, `waiting-user`, `preparing`
  (its workflow's steps before the first dispatch), `running`,
  `review`, `fixing`, `paused`, `ready`, `integrated`, `blocked`, `dropped`.
- `workflow` is the name of the skill the lot runs, or `<lot>/<step>` for a part
  (SKILL.md § Parts).
- a lot id uses letters, digits, `.`, `_`, `-`. `after` lists ids separated by
  commas. `start` is the develop commit the lot is worked out on and its branch
  starts from, `commit` the tip the checks were run on, `worktree` an absolute
  path.
- `agent` holds the executor only, never a challenger, an analyzer or a gate
  agent: a filled cell says the lot's work was dispatched.
- `checks` lists `<name>:<result>@<short commit>` for each verdict given:
  `gate0`, `verifier`, `security`, `review`, `smoke`, `gate<n>` for any other
  numbered gate of the workflow, and `suites` or `visual` when run. `ok` is
  the only result that counts. A check that did not run is absent.
- `## STEPS` holds one line per lot and step:
  `- <lot> <workflow>/<step> <TITLE>: <mark> <text>`. TITLE is the whole
  title `orchestration.sh steps` prints, colons included, compared as text; a
  step without one is `<workflow>/<step>:`. A proof belongs to a titled step, so
  that an edited workflow cannot pass it to another one. Marks: `open`
  (dispatched: commit, round, then agent), `done` (its proof: a path, a commit,
  a verdict, the user's answer), `skipped` (the workflow's rule), `central`
  (what waits for the merge). A step that holds gates points to `checks`.

Copy from here:

```markdown
# ORCHESTRATION: <project>
- status: active
- updated: <YYYY-MM-DD HH:MM>
- goal: <the request in one line>
- limits: executors=4 agents=8 heavy=1
- next: <the next thing the orchestrator does>

## LOTS
| lot | workflow | goal | state | after | branch | start | commit | worktree | agent | checks | next |
|---|---|---|---|---|---|---|---|---|---|---|---|
| L1 | feat | <goal> | available | - | feature/<slug> | - | - | - | - | - | dispatch |
| L2 | bugfix | <goal> | waiting-lot | L1 | bugfix/<slug> | - | - | - | - | - | after L1 is merged |

## STEPS
- L1 feat/0 SCOPE CHECK: done rule <n>, PROCEED

## FILES
- L1 writes: <paths>
- shared: <path> → owner L1, the others wait or report

## DECISIONS (validated by the user, never asked again)
- <date> <decision>

## QUESTIONS (waiting for the user)
- [L2] <question> (options, recommendation)

## ENTRIES (written to TODO, CHANGELOG and registries only after the merge)
- [L1] CHANGELOG: <line>

## LOG (what was seen, newest last, last 20 lines)
- <HH:MM> L1 feat/3 dispatched to feater <agent id>, start <sha>
```
