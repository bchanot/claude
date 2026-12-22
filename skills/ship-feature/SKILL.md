---
name: ship-feature
effort: xhigh
description: 'Use when shipping a new feature end-to-end — needs design brainstorm, planning, TDD implementation with subagents, error recovery, code review, and finish. Multi-agent orchestrator (9-step pipeline). Triggers: "ship feature", "ship-feature", "build and merge", "feature end-to-end", "implement and ship", "ship this feature".'
argument-hint: <feature description>
allowed-tools: Read, Write, Edit, Bash, Grep, Glob
---

# ORCHESTRATOR: SHIP FEATURE

## MODEL GATE (blocking — run before any other step)

Run `$HOME/.claude/lib/model-gate.md`. Reflection here (planning, audit
judgment, loop decisions) requires Fable/Opus. Verdict `small` → STOP: the
gate prints the remedy; end the turn — no later step, no dispatch. Nominal
(big) path is silent.
ROUTING: follow $HOME/.claude/lib/effort-shift.md (phases via mcp__model-router__route).

## REQUEST
$ARGUMENTS

---

## STEP 0 — PLUGIN CHECK + AUTO-ACTIVATE
Run `$HOME/.claude/lib/plugin-gate.md`. Feed request (dispatch plugin-probe →
checkpoint → dispatch plugin-advisor; gates stay in this loop — BDR-077).
- ACTION REQUIRED → show RECOMMENDATIONS block, offer: A) fix plugins
  (print "run `make plugin` in your claude-config checkout", run nothing)
  B) type "force". STOP.
- PROPOSED CHANGES exist → show list, ask "Apply? (yes / no / customize)". Apply on confirm.
- OK → `✅ Plugin check passed — [active plugins] — complexity: <score>%`, continue.

## STEP 0b — PROJECT CONTEXT CHECK
Verify the project has a `CLAUDE.md` and print a brief orientation summary:
```bash
ls CLAUDE.md .claude/CLAUDE.md 2>/dev/null | head -1
git branch --show-current 2>/dev/null || echo "not a git repo"
git log --oneline -3 --format="%h %<(50,trunc)%s" 2>/dev/null || true
# gsd-pi ≥ 3: state in .gsd/STATE.md + gsd.db + milestones/<ID>/<ID>-ROADMAP.md (no .gsd/ROADMAP.md)
ls .gsd/ 2>/dev/null >/dev/null && head -20 .gsd/STATE.md 2>/dev/null
```
- **CLAUDE.md found** → read it silently, then print orientation header (informational, not a gate):
  ```
  📋 PROJECT CONTEXT
  Project : <name from CLAUDE.md>
  Stack   : <stack from CLAUDE.md>
  Branch  : <current git branch>
  Recent  : <last 3 commit messages>
  GSD     : <current milestone read from .gsd/STATE.md if .gsd/ exists, else "not initialized">
  ```
  Continue to STEP 1.
- **Not found** →
  Print: "⚠️ No CLAUDE.md found in this directory.
  This project has not been onboarded into claude-config.
  Run `/onboard` first to generate CLAUDE.md and project settings,
  then re-run `/ship-feature`."
  STOP.

## STEP 0c — CTX7 CACHE CHECK (if fast-libs in project)
Check if the project uses fast-moving libs — single source of truth:
`bash ~/.claude/lib/fast-libs.sh detect .` (exit 1 = none; BDR-078):
1. If `.ctx7-cache/` exists with recent files (<7 days old) → print `📚 ctx7 cache found: <libs>` and continue.
2. If `.ctx7-cache/` missing or stale AND `ctx7` is installed AND fast-libs detected:
   ```bash
   mkdir -p .ctx7-cache
   # Fetch docs for each detected fast-lib (adapt to actual deps):
   ctx7 docs /vercel/next.js "app router middleware routing" > .ctx7-cache/nextjs-core.md 2>/dev/null || true
   ctx7 docs /prisma/prisma "schema client queries" > .ctx7-cache/prisma-core.md 2>/dev/null || true
   ```
   Print: `📚 ctx7 docs pre-fetched for: <libs>`
3. If no fast-libs or `ctx7` not installed → skip silently.

During implementation (STEP 4), when making decisions about fast-lib APIs:
- Read the relevant `.ctx7-cache/<lib>.md` file before writing code.
- This avoids repeated ctx7 calls and keeps docs available without context cost.

## STEP 0d — ANALYZE BEFORE PLAN (code + memory, read-before)
Dispatch the analyzer subagent (fresh context) on the request — it produces the
read-before digest the plan must not form without:

  Agent(subagent_type="analyzer", description="ship-feature — read-before", prompt="""
    Read-only analysis to PRIME a feature plan (NOT debug). REQUEST: <$ARGUMENTS>.
    1. CODE — locate the zone the feature touches: grep/glob the request's nouns /
       identifiers across the tree → candidate files (PASS 1), read them (PASS 2).
       >50 candidates → scoped sweep per your EDGE CASES, list zones, don't read all.
       Too vague to locate → report ambiguous zones, do NOT block.
    2. MEMORY — run the scan per $HOME/.claude/lib/analyze-before-plan.md, emit
       RELATED MEMORY (disposed).
    Output your standard ANALYSIS + RELATED MEMORY. No solutions.""")

The returned digest (ANALYSIS + RELATED MEMORY) stays in the orchestrator's context — it
is FED to STEP 1 and STEP 2 and reconciled at STEP 3. Degradation: request too vague →
analyzer flags ambiguous zones, does not block (STEP 1 refines). `.claude/memory/` empty or
absent → analyzer omits RELATED MEMORY (no-op); the step still returns the code ANALYSIS.
Additive — distinct from STEP 5 VERIFY + SECURE (post-impl) and STEP 4b DEBUG.

## STEP 0e — CONTRACT

Run `$HOME/.claude/lib/contract-interview.md`. REQUEST verbatim = the feature
request as typed; initial ACCEPTANCE CRITERIA from the request; FILE SCOPE
seeded from 0d's KEY COMPONENTS. It writes
`.claude/tasks/contracts/<date>-<slug>-<HHMM>.md`; keep the path — the design
approved at STEP 3 ENRICHES it, and STEP 5's verifier judges the diff against
the ENRICHED contract. This is the only flow where the contract grows mid-run.

## STEP 1 — BRAINSTORM
Invoke `brainstorming` (vendored superpowers skill) — but FEED it the STEP 0d digest as binding context,
not the raw request alone:
  "Feature request: <$ARGUMENTS>.
   In-force constraints (must hold): <only the IN-FORCE + ALREADY-SEEN items from 0d's
     RELATED MEMORY, detailed>.
   Existing code that bears: <ANALYSIS CONTEXT / KEY COMPONENTS from 0d>.
   Brainstorm WITHIN these — don't re-explore a direction an in-force BDR rejects or a
   BLK already closed."
When the feature picks a language, a framework or an API shape, Read
`~/.claude/lib/architecture-defaults.md` first and add to the in-force
constraints the defaults whose Scope applies (an existing codebase keeps its
language).
Inject ONLY what constrains: the NON-BINDING count does NOT enter the brainstorm input
(the injection inherits the OUTPUT filter — detail what binds, drop what doesn't).
Consumption = INPUT INJECTION (we can't modify the external skill; we control its input).
Where Claude's files stay local (`bash "$HOME/.claude/lib/gitflow.sh" claude-files` prints `local`): add to that input that the spec is written but NOT committed (skip its commit step).
Refine request into validated design via Socratic questioning. Don't proceed until design approved.
The first step of every turn after a user reply is `mcp__model-router__route(phase="plan")` (route: resumed turn).

## STEP 2 — PLAN
`mcp__model-router__route(phase="plan")` first (route: resumed turn after the brainstorm gate).
Invoke `writing-plans` (vendored superpowers skill) with the validated design AND the 0d digest (when Claude's files stay local, `claude-files` prints `local`: the plan is written but NOT committed, skip its commit step; say so in the input): every task
must be consistent with the in-force constraints; where a task implements or affects one,
note the ID inline. Break design into tasks (2-5 min each). Each task: exact file paths, full code, verification steps.
Each task also names its suite: the command that runs only that task's tests
(`make test suite=<file>` in claude-config, the project's own equivalent
elsewhere).
The plan's design choices are settled here, in the main loop. A delegated
draft or prototype of plan tasks is a general-purpose dispatch with
`model: "sonnet"` and a brief whose decisions are closed (`lib/model-gate.md`).
Then run pass B of `$HOME/.claude/lib/contract-interview.md` against the plan:
every VISIBLE / PUBLIC NAME / SCOPE choice the plan settles that neither the
request nor the STEP 1 brainstorm settled (check the contract's CLARIFICATIONS
first) → one batch before STEP 2b; answers append to the contract `[gated]`.

## STEP 2b — CHALLENGE THE PLAN (adversarial, before the gate)
`mcp__model-router__route(phase="plan")` first (route: own level before the challenge; send it with the first tool call of lib/challenge-plan.md, the advisor call when one is due).
Before the human sees the plan, harden it. Run `$HOME/.claude/lib/challenge-plan.md`:
- `PLAN` = the plan STEP 2 wrote under `docs/superpowers/plans/`
- `KIND` = `build-plan`
- `SCOPE` = the files/dirs the plan touches
- `CONSTRAINTS` = the STEP 1 validated design's decided trade-offs / rejected options

Three blind `plan-challenger` subagents (correctness / robustness / simplicity)
attack it in parallel on the big model; the main loop RE-THINKS every aspect a
BLOCKER lands (a named plan change, or `[deferred <date>]`), re-challenges once if
the plan materially changed, and feeds the REVISED plan + a CHALLENGE SUMMARY into
STEP 3. Advisory — the human remains the decider.

## STEP 3 — VALIDATION GATE ★ MANDATORY STOP
```
SHIP FEATURE — VALIDATION GATE
FEATURE: <n> | TASKS: <count>
<numbered task list>

RELATED MEMORY — disposition CLAIMED by this plan (review each):
  - BDR-026 [in force]     — plan honors it by: <how>
  - LRN-050 [in force]     — plan applies it by: <how>
  - BLK-009 [already seen] — <how avoided / why N-A>

Review the claims above — flag any item the plan does NOT actually honor.

CHALLENGE SUMMARY (STEP 2b — 3 lenses):
  BLOCKERs addressed : <n> — <finding → the named plan change that closes it>
  Deferred (human-ack): <list | none>
  Lenses returned    : correctness / robustness / simplicity (NAME any that failed to return)
  Advisor            : <the plan change it drove | called, no change | not called (absent | error | already called this run | sub-agent)>
Approve and execute? (yes / request changes)
```
This block EXPOSES each in-force item with the plan's CLAIMED disposition, for human
review — it does NOT auto-detect conflicts. An agent blind to a conflict won't list it;
forcing a per-item claim is what gives the reviewer the surface to catch it. A display,
never a guarantee (same discipline as the memory-commit `✅<hash>`: show what's true, never
assert a check not performed). No RELATED MEMORY from 0d → omit the block.
Changes → back to STEP 2. Approved → continue.

**On approval — ENRICH the STEP 0e contract.** The design just validated adds
detail the raw request lacked: append the design-derived acceptance criteria
to the contract's ACCEPTANCE CRITERIA, each tagged `[gated <date>]` (this is
the human micro-gate that authorizes contract growth). STEP 5's verifier
judges the diff against this ENRICHED contract, not the STEP 0e seed — so a
criterion the design introduced is verified, not lost.

## STEP 4 — IMPLEMENT
First: `mcp__model-router__route(phase="orchestrate")` (route: dispatch span starts; send it with this step's first dispatch).
Start the feature branch off develop, then implement on it:
```bash
bash "$HOME/.claude/lib/gitflow.sh" start feature <name>
```
Then, before the first dispatch, the contract dry run on this branch
(`lib/contract-interview.md` STEP 4;
`lib/verify-secure-loop.md` § BEFORE THE FIRST DISPATCH).
Invoke `subagent-driven-development` (vendored superpowers skill) for the per-task implement loop
**and** the final whole-branch review **only**. Where Claude's files stay local
(`bash "$HOME/.claude/lib/gitflow.sh" claude-files` prints `local`) it works IN
PLACE (no worktree; tell it so), the plan and spec passed as absolute paths of
this checkout. Do NOT run its terminal
`finishing-a-development-branch` step — this orchestrator owns integration via
`gitflow finish` (STEP 9). When SDD's flow reaches "Use
finishing-a-development-branch", stop and return.

**Model routing (BDR-066):** every subagent dispatched under SDD — per-task
implementers AND its reviewers — MUST carry `model: "sonnet"` and
`effort="medium"` (the `implement` level; a main route never reaches a child) in the Agent
call. The plan is closed; execution and plan-conformity review are sonnet
work. Reflection (task decomposition, review verdict arbitration) stays in
this loop.
This includes SDD's final whole-branch review, its re-reviews and its fix
rounds at any round: dispatch them on sonnet too, whatever the SDD skill's
Model Selection says about the most capable model or a tier above; the
opus craft review is STEP 6.

Every implementer and fix-round brief names the suites to run and says
"run only these suites, never the full suite" (the two exceptions below name the full suite instead); the full suite runs at STEP 5, in GATE 0 (the contract's suite criterion).
A task that names no suite, and a fix round for a red suite criterion, run
the full suite; any other fix round that covers the whole branch (SDD final
review fixes, STEP 5 gate fixes) runs the suites of the tasks its red items
touch.
This overrides the SDD implementer prompt's "run the full suite once before
committing", as the sonnet override above does (BDR-066).

## STEP 4b — ERROR RECOVERY (if STEP 4 fails)
If a subagent returns a build error, failing test, or type error:
1. `mcp__model-router__route(phase="escalate")` (route: error recovery; send it with the Read of the analyzer file below), then load
   `$HOME/.claude/agents/analyzer.md` in DEBUG MODE on the exact error output.
   Produce: root cause hypotheses (ordered), affected files, what NOT to touch.
2. Present gate:
```
SHIP FEATURE — ERROR IN STEP 4
TASK    : <task name that failed>
ERROR   : <one-line summary>
HYPOTHESES:
  1. [HIGH] <cause> — evidence: <…>
  2. [MED]  <cause> — evidence: <…>
OPTIONS :
  A) Apply fix for hypothesis 1 and re-run this task
  B) Skip this task and continue with remaining tasks
  C) Abort feature — preserve work done so far
```
3. Wait for user choice. Do NOT auto-fix. Do NOT proceed without explicit approval.
4. On resume: `mcp__model-router__route(phase="plan")` first (route: resumed turn).
   If A → `mcp__model-router__route(phase="orchestrate")` sent with the re-dispatch, apply minimal fix, re-run STEP 4 for the failed task only. Max 2 retry attempts.
   If still failing after 2 → fall back to options B or C.
   If B or C → continue at the plan level set above.
   If B → before skipping: scan remaining task list for tasks that depend on the failed task
     (look for references to the same file or function in subsequent tasks).
     If dependents found → present: "Tasks [N, M] depend on the skipped task.
       Skip them too? (yes / keep and accept partial implementation)"
     If no dependents → skip cleanly and continue.

## STEP 5 — VERIFY + SECURE (fresh gates, bounded loops)
Run the two fresh gates per `$HOME/.claude/lib/verify-secure-loop.md` with
`CONTRACT` = the STEP 0e path (ENRICHED at STEP 3), `DIFF` = the branch diff
(`develop..HEAD`), `TEST` = the project suite:
- GATE 0 — deterministic floor, no dispatch: `bash ~/.claude/lib/gates.sh
  run "$CONTRACT"` executes the criteria's declared oracles fail-closed.
  UNMET → hand the dev with the NOT-MET rows verbatim — no
  verifier is spent on a red floor; own budget, max 3 → escalate.
  MET (an all-manual contract too) → first pass: see First pass below; a
  re-loop → GATE 1.
- GATE 1 — a FRESH verifier judges the branch against the ENRICHED contract
  (all criteria, including the `[gated]` design ones). On a re-loop:
  CONFORME → GATE 2. ECARTS → hand the dev the gap list, fix, re-verify,
  max 3 → STOP + human escalation with the CRITERIA table.
- GATE 2 — a FRESH security-auditor (`MODE: gate`, `SCOPE: develop..HEAD`)
  scans the branch. On a re-loop: PASS → STEP 6. BLOCK → fix, re-verify the
  request THEN re-scan, max 3 → escalate.

First pass (`lib/verify-secure-loop.md` § FIRST PASS): once GATE 0 is MET,
GATE 1, GATE 2 and the STEP 6 opus code review go out in ONE message on the
same branch diff. The review brief is prepared before that message:
`requesting-code-review` invoked, the SHAs, `model: "opus"`, `effort="xhigh"`,
and the advisor sentence. All green (the review's findings triaged per STEP 6:
one attempt at a failing command, MINOR drop lines, a security finding to the
user) → STEP 7. Any red → the human-routed verdicts first, then ONE fix
dispatch with the dev-fixable reds only (§ FIRST PASS); the re-loop then runs
GATE 0 → GATE 1 → GATE 2 in order.

This is a verdict against the contract, a DISTINCT axis from STEP 6 code review (contract
conformity + security vs. craft/design) — both run, neither subsumes the
other ([[LRN-095]]).

Stuck: a gate loop fails twice with no main-loop advisor call since GATE 0
first ran → the main loop calls the advisor per `lib/verify-secure-loop.md`
(`lib/effort-shift.md` § Advisor); the answer never enters an executor brief.

## STEP 6 — CODE REVIEW
First pass: dispatched with the gates (STEP 5 First pass). After a fix it
re-runs only when it was red on the first pass, otherwise STEP 7 follows.
Its brief says not to run the project suite: GATE 0 ran it.
Invoke `requesting-code-review` (vendored superpowers skill). **Model routing (BDR-077):** the
review subagent it dispatches MUST carry `model: "opus"` and `effort="xhigh"` in the Agent call —
craft review is dispatched judgment, never inherited from the session.
Add to its brief: "make exactly one `advisor` call when the tool is
listed, before your verdict (tool not listed or call erroring → proceed,
no retry), and end your report with one line:
`ADVISOR: changed: <what> | no change | not called (absent | error)`"
(code review, BDR-150). Fix every CRITICAL or Important finding
that carries reproducible evidence (a command that fails on HEAD, or real
output shown wrong) before proceeding. Without it, one attempt at a failing
command, else it is a MINOR; a security finding goes to the user
(`lib/verify-secure-loop.md` § DONE;
`lib/verify-secure-loop.md` § MINOR triage).

## STEP 7 — CAPITALIZE (memory registries)
Call memory_pending first, per /capitalize STEP 1 "Captured first".

Feature shipped implies at least one design decision worth capturing. Run this BEFORE STEP 9 FINISH — the implementation commits (STEP 4) already exist, so the entries' hash references are valid, and the memory commit lands on the branch that FINISH integrates (otherwise it strands outside the PR):

1. Scan conversation context for:
   - **Design / architecture choices with rationale** → candidate for `decisions.md` (BDR-XXX).
   - **Reusable patterns, surprising discoveries** → candidate for `learnings.md` (LRN-XXX).
   - **Dead-ends with identified root cause** → candidate for `blockers.md` (BLK-XXX).
2. For each candidate, pre-fill a full entry (ID, date, title, body per registry schema) from conversation context.
3. Present them grouped:
   ```
   CAPITALIZE — registres proposés
   
   [ decisions.md ]
     BDR-XXX — <titre> — <1-line why>
   [ learnings.md ]
     LRN-XXX — <pattern>
   [ blockers.md ]
     (aucun)
   
   Valider lesquels ? (all / <IDs> / edit / skip)
   ```
4. Write approved entries per `lib/capitalize-commit.md` § WRITE (`memory.sh add`, one call each; no Index to update).
5. Journal line: `memory.sh journal` (same section).

**Language rule**: written entries are ALWAYS English AND caveman — fragments, articles dropped, code/IDs/quoted errors verbatim — per CLAUDE.md "Memory registries" (Always English, always caveman). The interactive gate above may mirror the user's language; the appended entries must not.

If nothing substantive to log → print `CAPITALIZE: nothing substantive to log` and skip.

`mcp__model-router__route(phase="apply")` first (route: bookkeeping tail; send it with the memory-commit command).

**Then commit the memory** — follow `$HOME/.claude/lib/capitalize-commit.md`: it
surgically commits what capitalize just wrote (`.claude/memory` + `.claude/tasks`
only, never `git add -A`) as one `chore(memory)` commit, reports the memory-commit
hash, and no-ops if nothing was written. It runs BEFORE STEP 9 FINISH so the
memory is integrated with the branch, not stranded outside the PR.

## STEP 8 — DOC SYNC
Run BEFORE STEP 9 FINISH. doc-syncer PATCHES public docs but does NOT commit them, and
`gitflow finish` integrates only COMMITTED history — so a patch left
uncommitted (or committed after) never reaches the merge/PR. Same PR-stranding class as the
STEP 7 capitalize fix (BDR-034).

Dispatch the doc pipeline (BDR-077 — audit judgment on opus, patch on the
sonnet pin, gate HERE): `Agent(subagent_type="doc-syncer", model="opus")` —
`MODE: audit` + `auto-mode scope: <list of files modified during this
session>`. NONE → done; `[MINOR]` PATCH PLAN → re-dispatch
`Agent(subagent_type="doc-syncer")` with `MODE: patch` + the plan verbatim
(SHAPE ESCALATION comes back here, gated); SIGNIFICANT → gate here, then
`MODE: patch` with the approved subset.

**Then commit the docs** — follow `$HOME/.claude/lib/doc-commit.md`: it surgically commits
ONLY the files doc-syncer patched (its `PATCHED_FILES` output, one path per line → one argv
arg each), never `git add -A`, never `.claude/`/`CLAUDE.md`, and no-ops if nothing was
patched. Report per its rc table — rc 4 = a LOUD upstream BDR-022 anomaly (doc-syncer
surfaced a forbidden path), not a silent skip. It runs BEFORE FINISH so the doc commit lands
on the branch FINISH integrates.

## STEP 9 — FINISH
`mcp__model-router__route(phase="plan")` first (route: end-of-run review).
Before proposing the finish, the main loop prints the run's diff stat,
then makes its end-of-run advisor call (`lib/effort-shift.md` § Advisor);
its effect (`changed: <what>`, `no change` or `not called (<reason>)`) goes
with the proposal as an `Advisor:` line, and a fix it
drives goes back through the gates. A later merge proposal reuses this
answer and names any code commit made after it (doc and memory
commits excepted).

Tests pass, build clean. Integrate the feature into develop — **only on the
user's explicit go** (the `gitflow` finish gate):
```bash
bash "$HOME/.claude/lib/gitflow.sh" finish   # feature/<name> → develop
```

---

## RULES
- No skipping steps. No merged agent responsibilities.
- No implement without user approval at STEP 3.
- Subagents isolated — no shared context between tasks.
- Fix every CRITICAL or Important review issue that carries
  reproducible evidence before proceeding (STEP 6).
- Stop if requirements unclear at any step.
- STEP 4 errors → STEP 4b gate required before any fix. Never auto-patch a failing subagent.

---

## FAILURE PATHS (orchestrator-level)

The pipeline must handle these without aborting silently:

| Situation | Behavior |
|---|---|
| STEP 0b — `CLAUDE.md` missing | STOP with the printed message ("Run `/onboard` first…"). Do not proceed. |
| STEP 0c — `ctx7` not installed but fast-libs detected | Skip pre-fetch silently. During STEP 4, log `📚 ctx7 cache miss for <lib>` and continue with vanilla model knowledge. |
| STEP 0d — request too vague for analyzer to locate a code zone | analyzer reports ambiguous zones and does NOT block; STEP 1 brainstorm refines scope. The memory disposition is still produced. |
| STEP 0d — `.claude/memory/` absent (project not yet onboarded) | analyzer's scan no-ops (`memory.sh index` prints no row for an absent directory); proceed with the code ANALYSIS alone. STEP 7 creates registries later. |
| STEP 1 — brainstorming returns "design unclear" twice | Escalate: ask user "Switch to /init-project (greenfield-style design) or refine the feature request?" |
| STEP 3 — user replies "request changes" | Loop back to STEP 2 with user's notes. Cap at 3 iterations; on the 3rd "request changes" without approval, ask "Pause and rescope this feature?" |
| STEP 4 — subagent crashes (tool error, not test failure) | Treat as STEP 4b error path, present hypothesis-led gate. |
| STEP 4b — option A retried 2× still failing | Force fall-through to B or C. Do not loop a 3rd time. |
| STEP 6 — review returns CRITICAL or Important items with reproducible evidence | Loop back to STEP 4 for those items only: STEP 5 First pass routes them on the first pass. Cap at 2 review-cycle iterations; if still CRITICAL, escalate. |
| STEP 7 — `.claude/memory/` missing | Create the registry files from `~/.claude/templates/memory/` first, then proceed. |

---

## FINAL OUTPUT
```
FEATURE SHIPPED: <n>
TASKS: <N>/<N> | TESTS: ✅/❌ | REVIEW: APPROVED/CHANGES REQUIRED
REMAINING ISSUES: <list or none>
```
