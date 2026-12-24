# Checks of a lot

Everything below judges ONE commit, the tip of the lot's branch. When the tip
moves, the checks recorded on the old commit are stale: rerun what the change
can affect, always GATE 0 and the check that was red.

| Lot | Checks |
|---|---|
| text, style, single config value | GATE 0, verifier |
| ordinary code | GATE 0, verifier, security-auditor |
| login, rights, payments, personal data, migration, a public interface other lots or projects rely on | the same, plus the opus code review |
| anything visible | the same as its row, plus a screenshot shown to the user |

**Before**: `orchestration.sh check` shows no UNSAVED, MOVED or CONFLICT for the
lot, and the executor has stopped.

**GATE 0**, by the orchestrator, in the lot's worktree where the dependencies
are installed:
`( cd <worktree> && bash ~/.claude/lib/gates.sh run <absolute contract path> )`.
No worktree left for the lot → `git worktree add --detach
<ROOT>/.claude/worktrees/gate-<lot> <commit>`, removed by `worktree-remove`.
A contract whose oracle is the full suite counts as the heavy suite: one at a
time for the whole project, in the background.

**Reviewers**, in one message, each with `isolation: "worktree"`, each counted
in the agent ceiling:

```
Agent(subagent_type="verifier", isolation="worktree", prompt="""
AT: <full commit id>
CONTRACT: <absolute path>
DIFF: develop...<full commit id>
Dependencies are not installed here: GATE 0 ran the suites, read its EVIDENCE.
""")
Agent(subagent_type="security-auditor", isolation="worktree", prompt="""
AT: <full commit id>
MODE: gate
SCOPE: develop...<full commit id>
""")
```

The opus code review follows `requesting-code-review`: general-purpose, `model:
"opus"`, `effort: "xhigh"`, `isolation: "worktree"`, the same `AT:` line, and the
advisor sentence of `/ship-feature` STEP 6.

A report that does not name the commit it judged is not a check. Verdicts,
fix rounds and the cap of 3 follow `~/.claude/lib/verify-secure-loop.md`. A
security finding goes to the user. A critical one stops the integration of that
lot and of every lot that depends on it, nothing else.

A test that fails then passes with no change is not green: run it 3 times
alone, record it as flaky in the lot, tell the user. Never delete, skip or
loosen it, and never change a criterion, to get a green line.
