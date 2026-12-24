# Brief of an executor

One lot, one agent, one branch, one worktree. The agent knows only what is
here: never "as discussed", never a file it cannot open.

Who: `bugfixer` when the root cause is known, `feater` for a closed plan,
`general-purpose` with `model: "sonnet"` for a longer lot. The design is
settled by the orchestrator before the dispatch, never by the executor.

```
Agent(subagent_type="feater", isolation="worktree",
      description="<lot>: <goal in 3 words>", prompt="""
LOT: <id>, <goal>
ROOT: <absolute path of the main checkout, read only>
START: <full commit id: develop at the time of this dispatch>
BRANCH: <type>/<slug>
CONTRACT: <ROOT>/.claude/tasks/contracts/<file>.md
PLAN: <files, approach, edge cases, tests>
FILES: you write only <paths>. Owned by another lot, never touched: <paths>.
READ: <ROOT>/CLAUDE.md; <ROOT>/.claude/rules/<name>.md; <other documents>
DECISIONS IN FORCE: <each registry entry that binds this lot, one line, its id>
RUNTIME: port <n>; data and temporary files in a directory you create with
  mktemp -d; <docker rule>
SUITES: <commands>. Only these, never the full suite.

First, in this order:
1. git rev-parse --show-toplevel is under <ROOT>/.claude/worktrees/. Otherwise
   STATUS BLOCKED, touch nothing.
2. bash ~/.claude/lib/gitflow.sh start <type> <slug> --at <START>
   A refusal is STATUS BLOCKED with its text.
3. Read every READ item that is not already in your context. Start no edit
   before that.

Rules:
- Install the dependencies in this worktree: it starts without any, and Node
  would silently use the main checkout's.
- Commit on your branch at each green step, files named one by one, hooks on.
  The hooks push. Uncommitted work and files ignored by Git can be lost when
  you stop.
- Never merge, rebase, push by hand, delete a branch, force anything or pass
  --no-verify. Never write outside your worktree.
- Never use real data, a production service, another lot's container, volume
  or port. Never read or print a secret. Never deploy or publish.
- No destructive tool (recursive delete, mirror, sync with delete, docker
  volume removal), not even to try it.
- A command that is refused is reported with the rule that stopped it. Never
  run it in another form, through a script, another shell or another tool.
- Edit nothing under .claude/, no TODO, no CHANGELOG: return those lines in
  ENTRIES.
- Spawn no agent. Never call the advisor tool. You cannot ask the user
  anything: report NEED-DECISION.

End with exactly this:
LOT REPORT
STATUS: DONE | NEED-DECISION | BLOCKED
BRANCH / COMMIT: <branch> <full commit id>, git status --short is empty: yes|no
READ: <what you read, what was already in your context>
FILES: <changed paths>
TESTS: <command, result line verbatim>; NOT RUN: <what and why>
ENTRIES: <CHANGELOG, TODO, decision or lesson lines, or none>
LEFT RUNNING: <processes, containers, temp directories, or none>
NOTES: <question with options and CLASS, blocker, or none>
""")
```

Docker rule: `no docker compose` as soon as `preflight` warns that the compose
file fixes a project name, a container name or a host port: from a worktree it
would act on the real instance. Otherwise `docker compose -p <project>-<lot>`
with the lot's own ports, and `down` without `-v` at the end.

Never give a lot a command an `ask` rule covers when another way exists: the
prompt would wait for the user while the lot stands still.

## Variants

**Same agent again** (a fix, an answer): SendMessage to its id. It keeps its
worktree and its context. Send only the answer or the red lines, verbatim, and
the REPORT grammar.

**New agent on an existing branch, nothing unsaved**: same brief, step 2 becomes
`git switch <branch>`, then `git log --oneline <START>..HEAD` must match
`DONE SO FAR: <commits>`.

**New agent on a worktree that holds unsaved work**: no `isolation`, because an
isolated agent cannot enter another worktree. Add:

```
WORKTREE: <absolute path>. Start every Bash call with cd <path> && and give
absolute paths under it to every other tool: your own directory is the main
checkout and you must not write there.
Step 1 becomes: cd <path> && git rev-parse --show-toplevel && git branch
--show-current && git status --short; compare with <branch> and <files>.
Step 2: read the unsaved changes, finish the interrupted step, run its suite,
then commit. Discard nothing: a change you do not understand is
NEED-DECISION.
```
