# Agents of a lot

An agent knows only what its prompt says: never "as discussed", never a file it
cannot open.

## The lot block

Take the prompt the workflow's own step gives. Replace its `BRANCH:` line and
its sentence about commits and branch operations by this block. Keep all the
rest, its report included. Dispatch with `isolation: "worktree"`.

```
LOT: <id>
ROOT: <absolute path of the main checkout, read only>
START: <full commit id: develop at the first dispatch of this lot>
BRANCH: <type>/<slug>
MESSAGE: <the commit message, per ~/.claude/lib/commit-message.md>
FILES: Owned by another lot, never touched: <paths, or none>.
RUNTIME: port <n>; data and temporary files in a directory you create with
  mktemp -d; <docker rule>
SUITES: <commands>. Only these: the full suite runs at the gate.
READ: <ROOT>/CLAUDE.md; <ROOT>/.claude/rules/<name>.md; <other documents>

First, in this order:
1. git rev-parse --show-toplevel is under <ROOT>/.claude/worktrees/. Otherwise
   STATUS BLOCKED, touch nothing.
2. bash ~/.claude/lib/gitflow.sh start <type> <slug> --at <START>
   A refusal is STATUS BLOCKED with its text.
3. Read every READ item that is not already in your context, with the Read
   tool. Start no edit before that.

Rules:
- Install the dependencies in this worktree: it starts without any, and Node
  would silently use the main checkout's.
- Commit on BRANCH, files named one by one, hooks on; the hooks push. MESSAGE
  for the finished work. Before you report NEED-DECISION or BLOCKED, or when a
  step will be long, commit what you have as `wip: <what>`: uncommitted work
  and files ignored by Git can be lost when you stop.
- No merge (except the one this brief orders), rebase, stash, push by hand,
  branch deletion, forced operation or --no-verify. No `git config`, not even
  to read it. Write only inside your worktree, on your branch.
- Run git in your own worktree: every branch and commit is visible there
  (`git show <commit>:<path>`), and git aimed at <ROOT> is refused.
- No real data, production service, secret, or container, volume or port of
  another lot. No deployment, no publication.
- No destructive tool (recursive delete, mirror, sync with delete, docker
  volume removal), not even to try it.
- A command that is refused is reported with the rule that stopped it. Never
  run it in another form, through a script, another shell or another tool.
- Edit nothing under .claude/, no TODO, no CHANGELOG: return those lines.
- Spawn no agent. You cannot ask the user.

Add these lines to your report:
COMMIT: <full commit id>, git status --short is empty: yes|no
READ: <what you read, what was already in your context>
NOT RUN: <what and why, or none>
ENTRIES: <CHANGELOG, TODO, decision or lesson lines, or none>
LEFT RUNNING: <processes, containers, temp directories, or none>
```

Docker rule: `no docker compose` as soon as `preflight` warns that the compose
file fixes a project name, a container name or a host port: from a worktree it
would act on the real instance. Otherwise `docker compose -p <project>-<lot>`
with the lot's own ports, and `down` without `-v` at the end.

A command an `ask` rule covers stops the agent until the user answers. Plan the
lot so that it needs none. When it does need one, that command is asked for,
never replaced by an equivalent that no rule covers.

## Several agents in turn on one branch

A fresh agent when the workflow says fresh, the same one (SendMessage) when it
says the same. A branch stands in one worktree at a time, so before a fresh one:

| The previous worktree | Do |
|---|---|
| clean | `gitflow.sh worktree-remove <path>` |
| kept for ignored files only | `git -C <path> switch --detach`; it is removed after the merge |
| modified files | `orchestration.sh snapshot`, look at the patch (a secret, real data → tell the user), `orchestration.sh hold`, then an agent by path |

The fresh agent's step 2 becomes `git switch <branch>`, then `git log --oneline
<START>..HEAD` must match `DONE SO FAR: <commits>`.

**Agent by path**, the only one without `isolation`: an isolated agent cannot
enter another worktree. Add to the block:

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

**Per-task loop** (`subagent-driven-development`): run its scripts from the main
checkout, one plan file per lot, with explicit commits: BASE is START for the
first task, then the tip of the lot's branch, never the main checkout's HEAD.
The implementer cannot write its report file: it returns the report, you save
it at the path the skill gives. Its worktree stays until the task is closed.

## The START worktree

Reflection reads the main checkout. Whatever executes code before the first
dispatch (a reproduction, a related test, the contract dry run) runs in
`git worktree add --detach <ROOT>/.claude/worktrees/start-<short> <START>`, one
for all the lots with that START, each command there as
`( cd <it> && <command> )`. `run-base` in the contract is START.

## Gates

They judge ONE commit, the tip of the lot's branch, once its executor has
stopped and `orchestration.sh check` prints no UNSAVED, MOVED or CONFLICT for
it.

- GATE 0 runs in the executor's worktree, where the dependencies are:
  `( cd <worktree> && bash ~/.claude/lib/gates.sh run <absolute contract> )`.
  Worktree gone → a detached one on the commit, dependencies installed. The
  contract has no runnable suite criterion → run the project suite there too and
  record `suites`. A full suite is the heavy one: one at a time for the project,
  in background.
- Each reviewer gets its workflow prompt, `isolation: "worktree"`, and:

```
AT: <full commit id>
DIFF: develop...<full commit id>
Run git in your own worktree, every commit is visible there: git aimed at the
main checkout or at another worktree is refused.
Dependencies are not installed here: GATE 0 ran the suites, read its EVIDENCE.
```

  `DIFF` is `SCOPE` for the security-auditor. No `TEST:`. A report that does not
  name the commit it judged is not a verdict. `AT:` is known to `verifier`,
  `security-auditor` and `rejection-reviewer` only; for any other reviewer
  (code review, whole-branch review) add:

```
Your worktree is disposable and stands on another commit. First `git rev-parse
--show-toplevel`, which must end in .claude/worktrees/agent-<id>, then `git
switch -q --detach <commit>`: the only state change you may make. It replaces
any `git worktree add` your instructions suggest, which is refused here.
Start your report with `AT: <commit>`.
```

  A re-read (lib/rejected-findings.md) of a lot is dispatched the same way:
  isolation, AT:, no DIFF.

- Record each verdict in `checks` as `<name>:ok@<commit>`: `gate0`, `verifier`,
  `security`, `review`, `smoke`, and `gate<n>` for any other numbered gate. A
  new commit makes them stale, except `review`, which its workflow runs again
  only when it was red.
- A test that fails then passes with no change is not green: run it 3 times
  alone, record it as flaky, tell the user. Never delete, skip or loosen it, and
  never change a criterion, to get a green line.
