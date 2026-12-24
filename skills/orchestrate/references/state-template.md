# State file: `.claude/tasks/orchestration.md`

One per project, in the main checkout. Written by the orchestrator only, read
by `~/.claude/lib/orchestration.sh`. Local: `claim` lists it in
`.git/info/exclude`, so it is never committed or pushed and never blocks a
checkout between two merges. It survives a crash, `/clear` and a new session.

Rules the script relies on:

- `- status:` is `active`, `paused` or `closed`; `- updated:` is a date.
- `## LOTS` holds one table; columns are found by their header name, a cell
  never contains `|`, an empty cell is `-`.
- `state` is one word: `available`, `waiting-lot`, `waiting-user`, `running`,
  `review`, `fixing`, `ready`, `integrated`, `blocked`, `dropped`.
- a lot id uses letters, digits, `.`, `_`, `-`. `after` lists ids separated by
  commas. `start` is the commit the branch was started from, `commit` the tip
  the checks were run on, `worktree` an absolute path.
- `checks` lists `<check>:<result>@<short commit>` for each check really run:
  `dev`, `suites`, `gate0`, `verifier`, `security`, `review`, `visual`. A check
  that did not run is absent, never written as passed.

Copy from here:

```markdown
# ORCHESTRATION: <project>
- status: active
- updated: <YYYY-MM-DD HH:MM>
- goal: <the request in one line>
- limits: executors=4 agents=8 heavy=1
- next: <the next thing the orchestrator does>

## LOTS
| lot | goal | state | after | branch | start | commit | worktree | agent | checks | next |
|---|---|---|---|---|---|---|---|---|---|---|
| L1 | <goal> | available | - | feature/<slug> | - | - | - | - | - | dispatch |
| L2 | <goal> | waiting-lot | L1 | feature/<slug> | - | - | - | - | - | after L1 is merged |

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
- <HH:MM> L1 dispatched to feater <agent id>, start <sha>
```
