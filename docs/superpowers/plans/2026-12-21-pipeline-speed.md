# Pipeline Speed Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Cut the wall-clock of the ship pipeline without dropping a gate: gates and the opus review run in one parallel first pass, plan challengers stop at a tool-call budget, implementers run only their task's suite, and security-auditor stops calling the advisor.

**Architecture:** Doctrine in markdown plus bash lock suites. V2 adds `## FIRST PASS` to `lib/verify-secure-loop.md` and patches every citer in the same task. V3 adds `## BUDGET` to `lib/challenge-plan.md` as the single home of the number and carries the exit condition on every carrier of the challenger (agent, brief, effect-line grammar). V4 rides the ship-feature and init-project briefs because the vendored skills are never edited. Five tasks, each ending in a commit; each doctrine edit is an exact old/new pair for the Edit tool, each new sentence has a lock.

**Tech Stack:** Markdown doctrine (`lib/`, `agents/`, `skills/`, `CLAUDE.global.md`, `README.md`, `USAGE.md`), bash lock suites (`lib/tests/*.test.sh`, run through `make test suite=<file>`).

**Spec:** `docs/superpowers/specs/2026-12-21-pipeline-speed-design.md` (contract: `.claude/tasks/contracts/2026-12-21-pipeline-speed-1630.md`). Executors read both.

## Global Constraints

- Tests run only through `make test suite=<file>`. Each task runs ONLY the suites it names, never the full suite; the controller runs the full suite once at the end.
- A locked phrase stays on one line: a reflow reds its lock (LRN-166). Keep the line breaks of every quoted old and new text.
- Every new or changed doctrine sentence has its own lock that fails when the sentence is removed (LRN-312). The red run of each task proves it; locks marked retained are regression locks on existing phrases.
- A changed rule patches all its citers in the same task.
- A new `§ Label` citation quotes or closes the label with punctuation (LRN-306, `lib/tests/doctrine-citers.test.sh`): `§ FIRST PASS` and `§ BUDGET` are always followed by `)`, `,`, `;` or `.`.
- `CLAUDE.global.md` keeps 'exactly once' with no budget exception: it is at its 320-line cap, and `lib/effort-shift.md` § Advisor carries the exceptions it cites.
- `CLAUDE.global.md` stays at or under 320 lines (`lib/tests/memory-read-doctrine.test.sh` D4). It is 320 now.
- Never edit `skills/subagent-driven-development/` or `skills/writing-plans/` (vendored, BDR-104, BDR-106). Never edit `.claude/memory/` registries; the BDR-158 amendment is the orchestrator's, written at STEP 7 through `memory.sh`.
- Branch `feature/pipeline-speed`. No commit on `develop` or `main`. Commits carry no attribution lines. Each commit step stages the exact files it names.
- Task order: 1, 2, 3, 4, 5. Task 5 runs after Task 1 (both edit `agents/security-auditor.md`, different sections) and after Task 4 (both edit the T22 loop of `lib/tests/subagent-advisor.test.sh`).
- Doctrine edits are code: the Edit tool, old text unique in its file at that point, new text exact. New lines in `lib/` and `agents/` stay within 80 columns; skills follow their neighbours.
- `~/.claude` resolves into this checkout, so each commit is live at once. If Task 2 or 3 is skipped or aborted, revert Task 1's commit before stopping; the rule never stays without its citers.

## Review Focus

Five failure modes most likely to bite, most likely first. Each has its lock in the owning task.

1. A locked phrase reflowed or reworded under an existing lock (LRN-166). Lock: the existing locks on "First-pass conforme = no loop", "one verifier dispatch + one security dispatch", "proceed straight to the security gate", "each on its first attempt;", "and an opus code review exactly" (T14) and "No call after the confirmation pass." (T25b) stay in their suites and run in the task that edits their file; every new lock is a single-line phrase proven red, then green. Owner: Tasks 1, 2, 4 and 5.
2. A citer still saying a gate waits for the previous one, or the review waits for the gates. Lock: absence locks on the old wording. Owner: Task 2 (`first pass → straight to` in feat and bugfix) and Task 3 (`(on the first pass the review already ran`, `Loop back to STEP 4 for those items only.`).
3. security-auditor still allowed to call the advisor: the SubagentStart hook defers to the agent definition and the brief, so any leftover allowance re-opens the call. Lock: the never-call line is present (T8), the allowance and the `ADVISOR:` line are absent (T20b, T23), and the PROOF suffix is absent (T22k). Owner: Task 5.
4. `CLAUDE.global.md` over 320 lines (it is exactly 320 today). Lock: Task 5 replaces one line by one shorter line, runs D4 of `memory-read-doctrine.test.sh` and a `wc -l` check; the T14 phrase stays green. Owner: Task 5.
5. The BUDGET number restated in a second file, or the exit condition missing on one carrier (LRN-313). Lock: a census over our own files (with a positive control) proves only `lib/challenge-plan.md` carries `BUDGET: 30`, `30 tool calls` or `30th tool call`; the carriers are locked one by one: agent rules and DISPATCH brief (`plan-challenger.test.sh`), hook (T21), effect-line grammar (T22g), README and USAGE mirrors (T22l, T22m). Owner: Task 4.

---

### Task 1: V2 core: the first-pass rule in the loop include and the agents' protocol text

**Files:**
- Modify: `lib/verify-secure-loop.md` (L17-19, L54-55, L76, L97, L128, L164-165, at task start)
- Modify: `agents/verifier.md` (L190-191, at task start)
- Modify: `agents/security-auditor.md` (L184-187, L195, L199-200, at task start)
- Test: `lib/tests/loops-light.test.sh` (L59, at task start)
- Test: `lib/tests/gates.test.sh` (L413, at task start)
- Test: `lib/tests/security-auditor.test.sh` (L64, at task start)
- Test: `lib/tests/contract-verifier.test.sh` (L89, at task start)

**Suites:** make test suite=lib/tests/loops-light.test.sh, make test suite=lib/tests/gates.test.sh, make test suite=lib/tests/security-auditor.test.sh, make test suite=lib/tests/contract-verifier.test.sh, make test suite=lib/tests/doctrine-citers.test.sh

**Interfaces:**
- Consumes: nothing from earlier tasks.
- Produces: the heading `## FIRST PASS — gates in parallel` in `lib/verify-secure-loop.md`, cited by Tasks 2 and 3 as `lib/verify-secure-loop.md` § FIRST PASS (always followed by `)`, `,` or `;` so doctrine-citers resolves it). The `## Order invariant` heading, "First-pass conforme = no loop", "one verifier dispatch + one security dispatch", "proceed straight to the security gate" and "re-verify the REQUEST first" stay on their lines.

Note: `ABANDONED(n)` at GATE 0 keeps "Continue to GATE 1" untouched on purpose: the first-pass rule is keyed on `MET`, and an ABANDONED floor ends at the human gate as today, so no auditor is dispatched before the human lifts or accepts it. On the first pass itself, verdicts that go to the human (`ABANDONED`, `UNVERIFIABLE`-only, an out-of-scope edit) are handled by their own gate's rule before any fix dispatch, which carries the dev-fixable reds only.

Note: `lib/effort-shift.md` § Advisor points 2 and 3 name no gate order (point 3 says "each on its first attempt"), so they need no edit: § FIRST PASS defines that all green on the parallel pass is the first attempt. `route(phase="escalate")` appears exactly 3 times in the include (`effort-routing.test.sh`); the new section adds none.

- [ ] **Step 1: Locks in `lib/tests/loops-light.test.sh`: locks for the include**

Edit the file: replace the old text (one occurrence) by the new text.

Old:

````text
tf "nominal cheap stated"       "$INC" "one verifier dispatch + one security dispatch"
````

New:

````text
tf "nominal cheap stated"       "$INC" "one verifier dispatch + one security dispatch"
tf "nominal sent together"      "$INC" "one verifier dispatch + one security dispatch, sent together"
tf "first pass heading"         "$INC" "## FIRST PASS — gates in parallel"
tf "first pass defined"         "$INC" "The first pass is the run's first GATE 1 dispatch, after however many GATE 0"
tf "first pass one message"     "$INC" "rounds. Once GATE 0 is MET for it, the main loop dispatches GATE 1 and"
tf "first pass same diff"       "$INC" "GATE 2 in ONE message, on the same diff."
tf "first pass review joins"    "$INC" "review dispatches it in that same message."
tf "first pass gate0 ran suite"  "$INC" "GATE 0 already ran the project suite (the contract's suite criterion;"
tf "first pass suite fallback"  "$INC" "without one, the verifier's \`TEST\` runs it): the review and the auditor run"
tf "first pass others run none" "$INC" "none in this pass. The auditor brief stays scope"
tf "first pass auditor blind"   "$INC" "no verifier output reaches it (LRN-208). All green → DONE."
tf "first pass read together"   "$INC" "First-pass verdicts are read together here: the per-gate bullets below"
tf "first pass bullets re-loop" "$INC" "(CONFORME, ECARTS, PASS, BLOCK) route re-loops only. Verdicts"
tf "first pass human first"     "$INC" "that go to the human, and structural failures, are handled first by their"
tf "first pass human list"      "$INC" "own gate's rule, before any fix dispatch: ABANDONED, UNVERIFIABLE-only, an"
tf "first pass structural retry" "$INC" "out-of-scope edit. A structural failure of any first-pass member is retried"
tf "first pass retry only member" "$INC" "once, fresh, re-dispatching only that member; the review included: one fresh"
tf "first pass review retry human" "$INC" "retry, then the human."
tf "first pass any red"         "$INC" "Any red → ONE fix dispatch carries only the dev-fixable red results: the"
tf "first pass minor triage"    "$INC" "items with reproducible evidence (MINOR triage unchanged)."
tf "first pass reloop ordered"  "$INC" "re-loop then replays the gates in order, one dispatch at a time"
tf "first pass caps per gate"   "$INC" "(§ Order invariant). Each verdict counts toward its own gate's cap as"
tf "first pass green goes stale" "$INC" "before; a first-pass green verdict no longer counts toward DONE once a fix"
tf "first pass skip reads it"   "$INC" '"each on its first attempt") reads this pass: all green here is the first'
tf "gate0 met first pass"       "$INC" "go to GATE 1 (first pass: GATE 1 and GATE 2 together,"
tf "gate1 conforme first pass"  "$INC" "on a re-loop go to GATE 2; on the first pass GATE 2 already"
tf "gate2 first pass together"  "$INC" "On the first pass once GATE 0 is MET, together with GATE 1 (§ FIRST PASS);"
tf "gate2 re-loop only after"   "$INC" "on a re-loop, only after GATE 1 is \`CONFORME\`. Dispatch a FRESH"
````

- [ ] **Step 2: Locks in `lib/tests/gates.test.sh`: order invariant keeps its heading and gains the exception**

Edit the file: replace the old text (one occurrence) by the new text.

Old:

````text
lock "order invariant"         "$VS" "GATE 0 → GATE 1 → GATE 2"
````

New:

````text
lock "order invariant"         "$VS" "GATE 0 → GATE 1 → GATE 2"
lock "order invariant heading" "$VS" "## Order invariant"
lock "first pass exception"    "$VS" "The first pass is the one exception: once GATE 0 is MET, GATE 1 and"
````

- [ ] **Step 3: Locks in `lib/tests/security-auditor.test.sh`: protocol order locks**

Edit the file: replace the old text (one occurrence) by the new text.

Old:

````text
tf  "reverify request first"      "$AGT" "re-verify the REQUEST first"
````

New:

````text
tf  "reverify request first"      "$AGT" "re-verify the REQUEST first"
tf  "first pass with verifier"    "$AGT" "On the first pass the security gate is dispatched in the same message as"
tf  "re-loop after conforme"      "$AGT" "on a re-loop it runs AFTER the request-conformity verdict is CONFORME"
tf  "hotfix keeps auditor alone"  "$AGT" "never before — EXCEPT under /hotfix, which by design runs no"
tf  "pass read with verifier"     "$AGT" "First pass (\`lib/verify-secure-loop.md\` § FIRST PASS): read with the"
tf  "pass waits for verifier"     "$AGT" "verifier's verdict; the PASS waits for it."
tf  "block rides one dispatch"    "$AGT" "First pass (\`lib/verify-secure-loop.md\` § FIRST PASS): this list rides"
tf  "block with other reds"       "$AGT" "the one fix dispatch with the other reds."
````

- [ ] **Step 4: Locks in `lib/tests/contract-verifier.test.sh`: the retained phrase stays, the first-pass clause gets a lock**

Edit the file: replace the old text (one occurrence) by the new text.

Old:

````text
tf  "conforme first pass no loop"     "$AGT" "proceed straight to the security gate"
````

New:

````text
tf  "conforme first pass no loop"     "$AGT" "proceed straight to the security gate"
tf  "first pass gate sent with it"    "$AGT" "no forced loop: the security gate was"
tf  "first pass verdicts together"    "$AGT" "First pass (\`lib/verify-secure-loop.md\` § FIRST PASS): verdicts are read"
tf  "first pass human first"          "$AGT" "\`UNVERIFIABLE\`-only and out-of-scope go to the human before any fix"
tf  "first pass dev-fixable only"     "$AGT" "dispatch, which carries the dev-fixable reds only."
````

- [ ] **Step 5: Run the suites that carry new locks and see them fail**

```bash
make test suite=lib/tests/loops-light.test.sh
make test suite=lib/tests/gates.test.sh
make test suite=lib/tests/security-auditor.test.sh
make test suite=lib/tests/contract-verifier.test.sh
```

Expected: exit 1 for each suite above, these labels fail (the suite's own output format), measured on a scratch copy:

```text
# loops-light
nominal sent together
first pass heading
first pass defined
first pass one message
first pass same diff
first pass review joins
first pass gate0 ran suite
first pass suite fallback
first pass others run none
first pass auditor blind
first pass read together
first pass bullets re-loop
first pass human first
first pass human list
first pass structural retry
first pass retry only member
first pass review retry human
first pass any red
first pass minor triage
first pass reloop ordered
first pass caps per gate
first pass green goes stale
first pass skip reads it
gate0 met first pass
gate1 conforme first pass
gate2 first pass together
gate2 re-loop only after
# gates
first pass exception
# security-auditor
first pass with verifier
re-loop after conforme
pass read with verifier
pass waits for verifier
block rides one dispatch
block with other reds
# contract-verifier
first pass gate sent with it
first pass verdicts together
first pass human first
first pass dev-fixable only
```

The other suites of this task (doctrine-citers) have no new red lock: they run at the green step.

- [ ] **Step 6: Edit `lib/verify-secure-loop.md`, nominal path**

Replace the old text (one occurrence) by the new text.

Old:

````text
Nominal path is cheap — a free floor run, then
one verifier dispatch + one security dispatch, done. The loop only costs
more when it actually loops.
````

New:

````text
Nominal path is cheap — a free floor run, then
one verifier dispatch + one security dispatch, sent together
(§ FIRST PASS), done. The loop only costs more when it actually loops.
````

- [ ] **Step 7: Edit `lib/verify-secure-loop.md`, GATE 0 MET line**

Replace the old text (one occurrence) by the new text.

Old:

````text
- `MET` → floor green, go to GATE 1. An all-manual contract lands here too
  (`RUNNABLE: 0 of n`) and passes straight through.
````

New:

````text
- `MET` → floor green, go to GATE 1 (first pass: GATE 1 and GATE 2 together,
  § FIRST PASS). An all-manual contract lands here too (`RUNNABLE: 0 of n`)
  and passes straight through.
````

- [ ] **Step 8: Edit `lib/verify-secure-loop.md`, new section FIRST PASS, between GATE 0 and GATE 1**

Replace the old text (one occurrence) by the new text.

Old:

````text
## GATE 1 — REQUEST CONFORMITY (fresh verifier)
````

New:

````text
## FIRST PASS — gates in parallel

The first pass is the run's first GATE 1 dispatch, after however many GATE 0
rounds. Once GATE 0 is MET for it, the main loop dispatches GATE 1 and
GATE 2 in ONE message, on the same diff. A caller that also runs a code
review dispatches it in that same message.
GATE 0 already ran the project suite (the contract's suite criterion;
without one, the verifier's `TEST` runs it): the review and the auditor run
none in this pass. The auditor brief stays scope
only: no verifier output reaches it (LRN-208). All green → DONE.

First-pass verdicts are read together here: the per-gate bullets below
(CONFORME, ECARTS, PASS, BLOCK) route re-loops only. Verdicts
that go to the human, and structural failures, are handled first by their
own gate's rule, before any fix dispatch: ABANDONED, UNVERIFIABLE-only, an
out-of-scope edit. A structural failure of any first-pass member is retried
once, fresh, re-dispatching only that member; the review included: one fresh
retry, then the human.

Any red → ONE fix dispatch carries only the dev-fixable red results: the
ECARTS gap lines, the auditor's BLOCKING list, the review's CRITICAL or
Important items with reproducible evidence (MINOR triage unchanged). The
re-loop then replays the gates in order, one dispatch at a time
(§ Order invariant). Each verdict counts toward its own gate's cap as
before; a first-pass green verdict no longer counts toward DONE once a fix
changed the diff.

The end-of-run skip of feat and bugfix (`lib/effort-shift.md` § Advisor,
"each on its first attempt") reads this pass: all green here is the first
attempt.

## GATE 1 — REQUEST CONFORMITY (fresh verifier)
````

- [ ] **Step 9: Edit `lib/verify-secure-loop.md`, GATE 1 CONFORME line**

Replace the old text (one occurrence) by the new text.

Old:

````text
- `CONFORME` → go to GATE 2. (First-pass conforme = no loop.)
````

New:

````text
- `CONFORME` → on a re-loop go to GATE 2; on the first pass GATE 2 already
  ran with this dispatch (§ FIRST PASS). (First-pass conforme = no loop.)
````

- [ ] **Step 10: Edit `lib/verify-secure-loop.md`, GATE 2 lead**

Replace the old text (one occurrence) by the new text.

Old:

````text
Only after GATE 1 is `CONFORME`. Dispatch a FRESH security-auditor
````

New:

````text
On the first pass once GATE 0 is MET, together with GATE 1 (§ FIRST PASS);
on a re-loop, only after GATE 1 is `CONFORME`. Dispatch a FRESH
security-auditor
````

- [ ] **Step 11: Edit `lib/verify-secure-loop.md`, Order invariant exception**

Replace the old text (one occurrence) by the new text.

Old:

````text
Every re-loop replays the gates in order: **GATE 0 → GATE 1 → GATE 2**,
never a subset and never reversed.
````

New:

````text
Every re-loop replays the gates in order: **GATE 0 → GATE 1 → GATE 2**,
never a subset and never reversed.

The first pass is the one exception: once GATE 0 is MET, GATE 1 and
GATE 2 run together (§ FIRST PASS).
````

- [ ] **Step 12: Edit `agents/verifier.md`, verifier protocol, CONFORME bullet**

Replace the old text (one occurrence) by the new text.

Old:

````text
  - `CONFORME` on first pass → proceed straight to the security gate — no
    forced loop.
````

New:

````text
  - `CONFORME` on first pass → no forced loop: the security gate was
    dispatched with this verifier (`lib/verify-secure-loop.md` § FIRST PASS).
    On a re-loop proceed straight to the security gate.
  - First pass (`lib/verify-secure-loop.md` § FIRST PASS): verdicts are read
    together and the bullets below route re-loops only; `ABANDONED`,
    `UNVERIFIABLE`-only and out-of-scope go to the human before any fix
    dispatch, which carries the dev-fixable reds only.
````

- [ ] **Step 13: Edit `agents/security-auditor.md`, security-auditor protocol, order bullet**

Replace the old text (one occurrence) by the new text.

Old:

````text
- The security gate runs AFTER the request-conformity verdict is CONFORME
  (verifier), never before — EXCEPT under /hotfix, which by design runs no
  verifier: there the gate fires directly on the smoke-passed diff (its
  one-attempt model reverts on BLOCK instead of looping).
````

New:

````text
- On the first pass the security gate is dispatched in the same message as
  the verifier, once GATE 0 is MET (`lib/verify-secure-loop.md` § FIRST PASS);
  on a re-loop it runs AFTER the request-conformity verdict is CONFORME
  (verifier), never before — EXCEPT under /hotfix, which by design runs no
  verifier: there the gate fires directly on the smoke-passed diff (its
  one-attempt model reverts on BLOCK instead of looping).
````

- [ ] **Step 14: Edit `agents/security-auditor.md`, security-auditor protocol, PASS bullet**

Replace the old text (one occurrence) by the new text.

Old:

````text
    recommends `make plugin` (the tool's absence never blocks).
````

New:

````text
    recommends `make plugin` (the tool's absence never blocks).
    First pass (`lib/verify-secure-loop.md` § FIRST PASS): read with the
    verifier's verdict; the PASS waits for it.
````

- [ ] **Step 15: Edit `agents/security-auditor.md`, security-auditor protocol, BLOCK bullet**

Replace the old text (one occurrence) by the new text.

Old:

````text
    escalation with the BLOCKING table.
  - Structural failure
````

New:

````text
    escalation with the BLOCKING table.
    First pass (`lib/verify-secure-loop.md` § FIRST PASS): this list rides
    the one fix dispatch with the other reds.
  - Structural failure
````

- [ ] **Step 16: Run the suites and see them green**

```bash
make test suite=lib/tests/loops-light.test.sh
make test suite=lib/tests/gates.test.sh
make test suite=lib/tests/security-auditor.test.sh
make test suite=lib/tests/contract-verifier.test.sh
make test suite=lib/tests/doctrine-citers.test.sh
```

Expected: every suite exits 0 with `0 fail`:

```text
loops-light structure locks: 124 pass, 0 fail
gates: 80 pass, 0 fail
security-auditor structure locks: 35 pass, 0 fail
contract-verifier structure locks: 42 pass, 0 fail
doctrine-citers: PASS=23 FAIL=0
```

(Pass counts come from a scratch copy; `0 fail` is the binding part.)

- [ ] **Step 17: Commit**

```bash
git add agents/security-auditor.md agents/verifier.md lib/tests/contract-verifier.test.sh lib/tests/gates.test.sh lib/tests/loops-light.test.sh lib/tests/security-auditor.test.sh lib/verify-secure-loop.md
git commit -m "feat(loop): verifier and security-auditor gates run together on the first pass"
```

### Task 2: V2 citers: feat, bugfix, guardrails, a11y

**Files:**
- Modify: `skills/feat/SKILL.md` (L182-184, at task start)
- Modify: `skills/bugfix/SKILL.md` (L194-197, at task start)
- Modify: `skills/guardrails/SKILL.md` (L236-238, at task start)
- Modify: `skills/a11y/SKILL.md` (L162-164, at task start)
- Test: `lib/tests/loops-light.test.sh` (L176-177, at task start)

**Suites:** make test suite=lib/tests/loops-light.test.sh, make test suite=lib/tests/doctrine-citers.test.sh

**Interfaces:**
- Consumes: `lib/verify-secure-loop.md` § FIRST PASS (Task 1).
- Produces: nothing later tasks read. The end-of-run skip sentences of feat and bugfix ("each on its first attempt;") stay as they are: § FIRST PASS (Task 1) carries the clarification that all green on the parallel pass is the first attempt, and the four skills cite it.

- [ ] **Step 1: Locks in `lib/tests/loops-light.test.sh`: new section for the citers**

Edit the file: replace the old text (one occurrence) by the new text.

Old:

````text
echo ""
echo "loops-light structure locks: $PASS pass, $FAIL fail"
````

New:

````text
echo "── first pass in parallel: the citers (pipeline-speed) ──"
tf "feat first pass together"   "$FSK" "go out together in one message and every red result rides ONE"
tf "feat cites first pass"      "$FSK" "dispatch (\`lib/verify-secure-loop.md\` § FIRST PASS), their verdicts read"
tf "feat lines route reloops"   "$FSK" "together there; the per-gate lines below route re-loops, which run the"
tf "feat reloop ordered"        "$FSK" "gates in order, GATE 0 → GATE 1 → GATE 2."
tf "feat conforme first pass"   "$FSK" "CONFORME on the first pass → no loop, GATE 2 ran with it. ECARTS → the"
tn "feat no straight to gate 2" "$FSK" "first pass → straight to GATE 2"
tf "bug first pass together"    "$BSK" "GATE 2 go out together in one message and every red result rides ONE"
tf "bug cites first pass"       "$BSK" "fix dispatch (\`lib/verify-secure-loop.md\` § FIRST PASS), their verdicts"
tf "bug lines route reloops"    "$BSK" "read together there; the per-gate lines below route re-loops, which run"
tf "bug reloop ordered"         "$BSK" "the gates in order, GATE 0 → GATE 1 → GATE 2."
tf "bug conforme first pass"    "$BSK" "CONFORME on the first pass → no loop, GATE 2"
tn "bug no straight to gate 2"  "$BSK" "first pass → straight to"
for f in "$GSK" "$ASK"; do
  n=$(basename "$(dirname "$f")")
  tf "$n gates go out together" "$f" "GATE 2 (a fresh security-auditor) go out together in"
  tf "$n cites first pass"      "$f" "one message on the first pass (\`lib/verify-secure-loop.md\` § FIRST PASS),"
  tf "$n verdicts together"     "$f" "their verdicts read together there, in order on a re-loop. Loop caps and"
  tf "$n loop caps include"     "$f" "escalation are the include's; loop decisions stay in this main loop."
done

echo ""
echo "loops-light structure locks: $PASS pass, $FAIL fail"
````

- [ ] **Step 2: Run the suites that carry new locks and see them fail**

```bash
make test suite=lib/tests/loops-light.test.sh
```

Expected: exit 1 for each suite above, these labels fail (the suite's own output format), measured on a scratch copy:

```text
# loops-light
feat first pass together
feat cites first pass
feat lines route reloops
feat reloop ordered
feat conforme first pass
feat no straight to gate 2
bug first pass together
bug cites first pass
bug lines route reloops
bug reloop ordered
bug conforme first pass
bug no straight to gate 2
guardrails gates go out together
guardrails cites first pass
guardrails verdicts together
guardrails loop caps include
a11y gates go out together
a11y cites first pass
a11y verdicts together
a11y loop caps include
```

The other suites of this task (doctrine-citers) have no new red lock: they run at the green step.

- [ ] **Step 3: Edit `skills/feat/SKILL.md`, feat STEP 4, GATE 0 and GATE 1 bullets**

Replace the old text (one occurrence) by the new text.

Old:

````text
  MET (an all-manual contract too) → GATE 1.
- GATE 1 — a FRESH verifier judges the diff against the contract (blind).
  CONFORME on the first pass → straight to GATE 2, no loop. ECARTS → the
````

New:

````text
  MET (an all-manual contract too) → on the first pass GATE 1 and GATE 2
  go out together in one message and every red result rides ONE fix
  dispatch (`lib/verify-secure-loop.md` § FIRST PASS), their verdicts read
  together there; the per-gate lines below route re-loops, which run the
  gates in order, GATE 0 → GATE 1 → GATE 2.
- GATE 1 — a FRESH verifier judges the diff against the contract (blind).
  CONFORME on the first pass → no loop, GATE 2 ran with it. ECARTS → the
````

- [ ] **Step 4: Edit `skills/bugfix/SKILL.md`, bugfix STEP 6, GATE 0 and GATE 1 bullets**

Replace the old text (one occurrence) by the new text.

Old:

````text
     floor; own budget, max 3 → escalate. MET → GATE 1.
   - GATE 1 — a FRESH verifier judges the fix against the contract (bug gone
     + regression test present). CONFORME on the first pass → straight to
     GATE 2, no loop. ECARTS → the "dev" of the loop is the dispatched
````

New:

````text
     floor; own budget, max 3 → escalate. MET → on the first pass GATE 1 and
     GATE 2 go out together in one message and every red result rides ONE
     fix dispatch (`lib/verify-secure-loop.md` § FIRST PASS), their verdicts
     read together there; the per-gate lines below route re-loops, which run
     the gates in order, GATE 0 → GATE 1 → GATE 2.
   - GATE 1 — a FRESH verifier judges the fix against the contract (bug gone
     + regression test present). CONFORME on the first pass → no loop, GATE 2
     ran with it. ECARTS → the "dev" of the loop is the dispatched
````

- [ ] **Step 5: Edit `skills/guardrails/SKILL.md`, guardrails fix-loop gates sentence**

Replace the old text (one occurrence) by the new text.

Old:

````text
   GATE 0 runs every scanner oracle (the per-fix proof), GATE 1 a fresh
   verifier, GATE 2 a fresh security-auditor. Loop caps and escalation are
   the include's; loop decisions stay in this main loop.
````

New:

````text
   GATE 0 runs every scanner oracle (the per-fix proof); then GATE 1 (a
   fresh verifier) and GATE 2 (a fresh security-auditor) go out together in
   one message on the first pass (`lib/verify-secure-loop.md` § FIRST PASS),
   their verdicts read together there, in order on a re-loop. Loop caps and
   escalation are the include's; loop decisions stay in this main loop.
````

- [ ] **Step 6: Edit `skills/a11y/SKILL.md`, a11y fix-loop gates sentence**

Replace the old text (one occurrence) by the new text.

Old:

````text
   GATE 0 runs every scanner oracle (the per-fix proof), GATE 1 a fresh
   verifier, GATE 2 a fresh security-auditor. Loop caps and escalation are
   the include's; loop decisions stay in this main loop.
````

New:

````text
   GATE 0 runs every scanner oracle (the per-fix proof); then GATE 1 (a
   fresh verifier) and GATE 2 (a fresh security-auditor) go out together in
   one message on the first pass (`lib/verify-secure-loop.md` § FIRST PASS),
   their verdicts read together there, in order on a re-loop. Loop caps and
   escalation are the include's; loop decisions stay in this main loop.
````

- [ ] **Step 7: Run the suites and see them green**

```bash
make test suite=lib/tests/loops-light.test.sh
make test suite=lib/tests/doctrine-citers.test.sh
```

Expected: every suite exits 0 with `0 fail`:

```text
loops-light structure locks: 144 pass, 0 fail
doctrine-citers: PASS=23 FAIL=0
```

(Pass counts come from a scratch copy; `0 fail` is the binding part.)

- [ ] **Step 8: Commit**

```bash
git add lib/tests/loops-light.test.sh skills/a11y/SKILL.md skills/bugfix/SKILL.md skills/feat/SKILL.md skills/guardrails/SKILL.md
git commit -m "feat(skills): feat, bugfix, guardrails and a11y cite the parallel first pass"
```

### Task 3: V2 and V4 in ship-feature and init-project (twins): review with the first pass, scoped implementer suites

**Files:**
- Modify: `skills/ship-feature/SKILL.md` (L129, L210, L249-257, L266-267, L383, at task start)
- Modify: `skills/init-project/SKILL.md` (L191, L244, L264-271, L279-280, at task start)
- Test: `lib/tests/loops-light.test.sh` (L194-196, at task start)

**Suites:** make test suite=lib/tests/loops-light.test.sh, make test suite=lib/tests/doctrine-citers.test.sh

**Interfaces:**
- Consumes: `lib/verify-secure-loop.md` § FIRST PASS (Task 1).
- Produces: nothing later tasks read. The review brief (advisor sentence, BDR-150) is not touched in either skill.

Note: `skills/subagent-driven-development/` and `skills/writing-plans/` are vendored and never edited: the suite rule rides the orchestrator briefs, as the sonnet override does (BDR-066).

Note: The sentence names `make test suite=<file>` "in claude-config" instead of "in this repo": the skills run in any project, so "this repo" would be ambiguous.

- [ ] **Step 1: Locks in `lib/tests/loops-light.test.sh`: ship-feature and init-project locks**

Edit the file: replace the old text (one occurrence) by the new text.

Old:

````text
  tf "$n loop caps include"     "$f" "escalation are the include's; loop decisions stay in this main loop."
done
````

New:

````text
  tf "$n loop caps include"     "$f" "escalation are the include's; loop decisions stay in this main loop."
done
tf "ship plan names suite"      "$SFK" "Each task also names its suite: the command that runs only that task's tests"
tf "init plan names suite"      "$ISK" "Each task also names its suite: the command that runs only that task's tests"
tf "ship brief runs own suite"  "$SFK" 'Every implementer and fix-round brief says "run only the suite your task'
tf "init brief runs own suite"  "$ISK" 'Every implementer and fix-round brief says "run only the suite your task'
tf "ship full suite at gate"    "$SFK" "names, never the full suite\"; the full suite runs at STEP 5, in GATE 0 (the contract's suite criterion)."
tf "init full suite at gate"    "$ISK" "names, never the full suite\"; the full suite runs at STEP 9, in GATE 0 (the contract's suite criterion)."
tf "ship no-suite task full"    "$SFK" "A task that names no suite runs the full suite; a fix-round brief that"
tf "init no-suite task full"    "$ISK" "A task that names no suite runs the full suite; a fix-round brief that"
tf "ship branch fix suites"     "$SFK" "covers the whole branch (SDD final review fixes, STEP 5 gate fixes) runs the"
tf "init branch fix suites"     "$ISK" "covers the whole branch (SDD final review fixes, STEP 9 gate fixes) runs the"
tf "ship branch fix red items"  "$SFK" "suites of the tasks its red items touch."
tf "init branch fix red items"  "$ISK" "suites of the tasks its red items touch."
tf "ship overrides SDD prompt"  "$SFK" "This overrides the SDD implementer prompt's \"run the full suite once before"
tf "init overrides SDD prompt"  "$ISK" "This overrides the SDD implementer prompt's \"run the full suite once before"
tf "ship gate0 first pass"      "$SFK" "MET (an all-manual contract too) → first pass: see First pass below; a"
tf "init gate0 first pass"      "$ISK" "MET (an all-manual contract too) → first pass: see First pass below; a"
tf "ship gate1 reloop arrows"   "$SFK" "(all criteria, including the \`[gated]\` design ones). On a re-loop:"
tf "init gate1 reloop arrows"   "$ISK" "features + \`[gated]\` design criteria). On a re-loop: CONFORME → GATE 2."
tf "ship gate2 reloop arrows"   "$SFK" "scans the branch. On a re-loop: PASS → STEP 6. BLOCK → fix, re-verify the"
tf "init gate2 reloop arrows"   "$ISK" "On a re-loop: PASS → STEP 10. BLOCK → fix, re-verify request THEN"
tf "ship gate1 fresh verifier"  "$SFK" "- GATE 1 — a FRESH verifier judges the branch against the ENRICHED contract"
tf "init gate1 fresh verifier"  "$ISK" "- GATE 1 — a FRESH verifier judges the MVP against the enriched contract (V1"
tf "ship gate2 fresh auditor"   "$SFK" "- GATE 2 — a FRESH security-auditor (\`MODE: gate\`, \`SCOPE: develop..HEAD\`)"
tf "init gate2 fresh auditor"   "$ISK" "- GATE 2 — a FRESH security-auditor (\`MODE: gate\`, \`SCOPE: develop..HEAD\`)."
tn "ship gate2 old pass"        "$SFK" "(on the first pass the review already ran"
tn "init gate2 old pass"        "$ISK" "(on the first pass the review already ran"
tf "ship first pass message"    "$SFK" "First pass (\`lib/verify-secure-loop.md\` § FIRST PASS): once GATE 0 is MET,"
tf "init first pass message"    "$ISK" "First pass (\`lib/verify-secure-loop.md\` § FIRST PASS): once GATE 0 is MET,"
tf "ship first pass one message" "$SFK" "GATE 1, GATE 2 and the STEP 6 opus code review go out in ONE message on the"
tf "init first pass one message" "$ISK" "GATE 1, GATE 2 and the STEP 10 opus code review go out in ONE message on the"
tf "ship review brief prepared" "$SFK" "same branch diff. The review brief is prepared before that message:"
tf "init review brief prepared" "$ISK" "same diff. The review brief is prepared before that message:"
tf "ship review brief items"    "$SFK" "\`requesting-code-review\` invoked, the SHAs, \`model: \"opus\"\`, \`effort=\"xhigh\"\`,"
tf "init review brief items"    "$ISK" "\`requesting-code-review\` invoked, the SHAs, \`model: \"opus\"\`, \`effort=\"xhigh\"\`,"
tf "ship all green triaged"     "$SFK" "and the advisor sentence. All green (the review's findings triaged per STEP 6:"
tf "init all green triaged"     "$ISK" "and the advisor sentence. All green (the review's findings triaged per STEP 10:"
tf "ship triage list"           "$SFK" "one attempt at a failing command, MINOR drop lines, a security finding to the"
tf "init triage list"           "$ISK" "one attempt at a failing command, MINOR drop lines, a security finding to the"
tf "ship all green to capitalize" "$SFK" "user) → STEP 7. Any red → the human-routed verdicts first, then ONE fix"
tf "init all green to capitalize" "$ISK" "user) → STEP 10b. Any red → the human-routed verdicts first, then ONE fix"
tf "ship fix dev-fixable only"  "$SFK" "dispatch with the dev-fixable reds only (§ FIRST PASS); the re-loop then runs"
tf "init fix dev-fixable only"  "$ISK" "dispatch with the dev-fixable reds only (§ FIRST PASS); the re-loop then runs"
tf "ship review step pointer"   "$SFK" "First pass: dispatched with the gates (STEP 5 First pass). After a fix it"
tf "init review step pointer"   "$ISK" "First pass: dispatched with the gates (STEP 9 First pass). After a fix it"
tf "ship review reruns if red"  "$SFK" "re-runs only when it was red on the first pass, otherwise STEP 7 follows."
tf "init review reruns if red"  "$ISK" "re-runs only when it was red on the first pass, otherwise STEP 10b follows."
tf "ship review runs no suite"  "$SFK" "Its brief says not to run the project suite: GATE 0 ran it."
tf "init review runs no suite"  "$ISK" "Its brief says not to run the project suite: GATE 0 ran it."
tn "ship failure row old"       "$SFK" "Loop back to STEP 4 for those items only."
tf "ship failure row new"       "$SFK" "Loop back to STEP 4 for those items only: STEP 5 First pass routes them"
````

- [ ] **Step 2: Run the suites that carry new locks and see them fail**

```bash
make test suite=lib/tests/loops-light.test.sh
```

Expected: exit 1 for each suite above, these labels fail (the suite's own output format), measured on a scratch copy:

```text
# loops-light
ship plan names suite
init plan names suite
ship brief runs own suite
init brief runs own suite
ship full suite at gate
init full suite at gate
ship no-suite task full
init no-suite task full
ship branch fix suites
init branch fix suites
ship branch fix red items
init branch fix red items
ship overrides SDD prompt
init overrides SDD prompt
ship gate0 first pass
init gate0 first pass
ship gate1 reloop arrows
init gate1 reloop arrows
ship gate2 reloop arrows
init gate2 reloop arrows
ship first pass message
init first pass message
ship first pass one message
init first pass one message
ship review brief prepared
init review brief prepared
ship review brief items
init review brief items
ship all green triaged
init all green triaged
ship triage list
init triage list
ship all green to capitalize
init all green to capitalize
ship fix dev-fixable only
init fix dev-fixable only
ship review step pointer
init review step pointer
ship review reruns if red
init review reruns if red
ship review runs no suite
init review runs no suite
ship failure row old
ship failure row new
```

The other suites of this task (doctrine-citers) have no new red lock: they run at the green step.

- [ ] **Step 3: Edit `skills/ship-feature/SKILL.md`, ship-feature STEP 2, plan tasks name their suite**

Replace the old text (one occurrence) by the new text.

Old:

````text
note the ID inline. Break design into tasks (2-5 min each). Each task: exact file paths, full code, verification steps.
````

New:

````text
note the ID inline. Break design into tasks (2-5 min each). Each task: exact file paths, full code, verification steps.
Each task also names its suite: the command that runs only that task's tests
(`make test suite=<file>` in claude-config, the project's own equivalent
elsewhere).
````

- [ ] **Step 4: Edit `skills/init-project/SKILL.md`, init-project STEP 6, plan tasks name their suite**

Replace the old text (one occurrence) by the new text.

Old:

````text
Granular tasks (2-5 min each), exact file paths, TDD: tests before code.
````

New:

````text
Granular tasks (2-5 min each), exact file paths, TDD: tests before code.
Each task also names its suite: the command that runs only that task's tests
(`make test suite=<file>` in claude-config, the project's own equivalent
elsewhere).
````

- [ ] **Step 5: Edit `skills/ship-feature/SKILL.md`, ship-feature STEP 4, implementer briefs run their own suite**

Replace the old text (one occurrence) by the new text.

Old:

````text
opus craft review is STEP 6.
````

New:

````text
opus craft review is STEP 6.

Every implementer and fix-round brief says "run only the suite your task
names, never the full suite"; the full suite runs at STEP 5, in GATE 0 (the contract's suite criterion).
A task that names no suite runs the full suite; a fix-round brief that
covers the whole branch (SDD final review fixes, STEP 5 gate fixes) runs the
suites of the tasks its red items touch.
This overrides the SDD implementer prompt's "run the full suite once before
committing", as the sonnet override above does (BDR-066).
````

- [ ] **Step 6: Edit `skills/init-project/SKILL.md`, init-project STEP 8, implementer briefs run their own suite**

Replace the old text (one occurrence) by the new text.

Old:

````text
opus craft review is STEP 10.
````

New:

````text
opus craft review is STEP 10.

Every implementer and fix-round brief says "run only the suite your task
names, never the full suite"; the full suite runs at STEP 9, in GATE 0 (the contract's suite criterion).
A task that names no suite runs the full suite; a fix-round brief that
covers the whole branch (SDD final review fixes, STEP 9 gate fixes) runs the
suites of the tasks its red items touch.
This overrides the SDD implementer prompt's "run the full suite once before
committing", as the sonnet override above does (BDR-066).
````

- [ ] **Step 7: Edit `skills/ship-feature/SKILL.md`, ship-feature STEP 5, gate bullets and the first-pass paragraph**

Replace the old text (one occurrence) by the new text.

Old:

````text
  MET (an all-manual contract too) → GATE 1.
- GATE 1 — a FRESH verifier judges the branch against the ENRICHED contract
  (all criteria, including the `[gated]` design ones). CONFORME → GATE 2.
  ECARTS → hand the dev the gap list, fix, re-verify, max 3 → STOP + human
  escalation with the CRITERIA table.
- GATE 2 — a FRESH security-auditor (`MODE: gate`, `SCOPE: develop..HEAD`)
  scans the branch. PASS → STEP 6. BLOCK → fix, re-verify the request THEN
  re-scan, max 3 → escalate.
````

New:

````text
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
````

- [ ] **Step 8: Edit `skills/init-project/SKILL.md`, init-project STEP 9, gate bullets and the first-pass paragraph**

Replace the old text (one occurrence) by the new text.

Old:

````text
  MET (an all-manual contract too) → GATE 1.
- GATE 1 — a FRESH verifier judges the MVP against the enriched contract (V1
  features + `[gated]` design criteria). CONFORME → GATE 2. ECARTS → fix,
  re-verify, max 3 → STOP + human escalation with the CRITERIA table.
- GATE 2 — a FRESH security-auditor (`MODE: gate`, `SCOPE: develop..HEAD`).
  PASS → STEP 10. BLOCK → fix, re-verify request THEN re-scan, max 3 →
  escalate.
````

New:

````text
  MET (an all-manual contract too) → first pass: see First pass below; a
  re-loop → GATE 1.
- GATE 1 — a FRESH verifier judges the MVP against the enriched contract (V1
  features + `[gated]` design criteria). On a re-loop: CONFORME → GATE 2.
  ECARTS → fix, re-verify, max 3 → STOP + human escalation with the CRITERIA
  table.
- GATE 2 — a FRESH security-auditor (`MODE: gate`, `SCOPE: develop..HEAD`).
  On a re-loop: PASS → STEP 10. BLOCK → fix, re-verify request THEN
  re-scan, max 3 → escalate.

First pass (`lib/verify-secure-loop.md` § FIRST PASS): once GATE 0 is MET,
GATE 1, GATE 2 and the STEP 10 opus code review go out in ONE message on the
same diff. The review brief is prepared before that message:
`requesting-code-review` invoked, the SHAs, `model: "opus"`, `effort="xhigh"`,
and the advisor sentence. All green (the review's findings triaged per STEP 10:
one attempt at a failing command, MINOR drop lines, a security finding to the
user) → STEP 10b. Any red → the human-routed verdicts first, then ONE fix
dispatch with the dev-fixable reds only (§ FIRST PASS); the re-loop then runs
GATE 0 → GATE 1 → GATE 2 in order.
````

- [ ] **Step 9: Edit `skills/ship-feature/SKILL.md`, ship-feature STEP 6, lead paragraph**

Replace the old text (one occurrence) by the new text.

Old:

````text
## STEP 6 — CODE REVIEW
Invoke `requesting-code-review`
````

New:

````text
## STEP 6 — CODE REVIEW
First pass: dispatched with the gates (STEP 5 First pass). After a fix it
re-runs only when it was red on the first pass, otherwise STEP 7 follows.
Its brief says not to run the project suite: GATE 0 ran it.
Invoke `requesting-code-review`
````

- [ ] **Step 10: Edit `skills/init-project/SKILL.md`, init-project STEP 10, lead paragraph**

Replace the old text (one occurrence) by the new text.

Old:

````text
## STEP 10 — CODE REVIEW
Invoke `requesting-code-review`
````

New:

````text
## STEP 10 — CODE REVIEW
First pass: dispatched with the gates (STEP 9 First pass). After a fix it
re-runs only when it was red on the first pass, otherwise STEP 10b follows.
Its brief says not to run the project suite: GATE 0 ran it.
Invoke `requesting-code-review`
````

- [ ] **Step 11: Edit `skills/ship-feature/SKILL.md`, ship-feature failure table, STEP 6 row**

Replace the old text (one occurrence) by the new text.

Old:

````text
| STEP 6 — review returns CRITICAL or Important items with reproducible evidence | Loop back to STEP 4 for those items only. Cap at 2 review-cycle iterations; if still CRITICAL, escalate. |
````

New:

````text
| STEP 6 — review returns CRITICAL or Important items with reproducible evidence | Loop back to STEP 4 for those items only: STEP 5 First pass routes them on the first pass. Cap at 2 review-cycle iterations; if still CRITICAL, escalate. |
````

- [ ] **Step 12: Run the suites and see them green**

```bash
make test suite=lib/tests/loops-light.test.sh
make test suite=lib/tests/doctrine-citers.test.sh
```

Expected: every suite exits 0 with `0 fail`:

```text
loops-light structure locks: 194 pass, 0 fail
doctrine-citers: PASS=23 FAIL=0
```

(Pass counts come from a scratch copy; `0 fail` is the binding part.)

- [ ] **Step 13: Commit**

```bash
git add lib/tests/loops-light.test.sh skills/init-project/SKILL.md skills/ship-feature/SKILL.md
git commit -m "feat(skills): ship-feature and init-project run the review with the first pass, implementers run their own suite"
```

### Task 4: V3: bounded challengers, one BUDGET source, confirmation pass on the changed sections

**Files:**
- Modify: `lib/challenge-plan.md` (L23, L54, L76-77, L129-134, L167-168, at task start)
- Modify: `agents/plan-challenger.md` (L29-34, L38-39, L78, L103-109, L121-122, L146-148, at task start)
- Modify: `hooks/subagent-advisor.sh` (L22, at task start)
- Modify: `lib/effort-shift.md` (L184, at task start)
- Modify: `README.md` (L109-111, L106-107, at task start)
- Modify: `USAGE.md` (L209, at task start)
- Test: `lib/tests/plan-challenger.test.sh` (L46-48, at task start)
- Test: `lib/tests/subagent-advisor.test.sh` (L80-82, L79, L86-87, at task start)

**Suites:** make test suite=lib/tests/plan-challenger.test.sh, make test suite=lib/tests/subagent-advisor.test.sh, make test suite=lib/tests/doctrine-citers.test.sh

**Interfaces:**
- Consumes: nothing from Tasks 1 to 3. Runs before Task 5: both edit the T22 loop of `lib/tests/subagent-advisor.test.sh`.
- Produces: the heading `## BUDGET` in `lib/challenge-plan.md`, cited as `lib/challenge-plan.md` § BUDGET (always followed by `)` or `.`); the brief fields `BUDGET: <n>` and `CHANGED: <headings or step labels>`; the effect-line value `not called (budget)` for the plan-challenger only. The T22 effect-line lock in `lib/tests/subagent-advisor.test.sh` becomes a prefix lock (it stops before the closing parenthesis) so the four agents keep one loop; Task 5 edits that loop again.

Note: `hooks/subagent-advisor.sh` gains the budget exit in its "When allowed" line (every carrier of the rule, LRN-313); T21 locks the new text. `hooks/` holds no pin for it (the only `.sha256` there is rtk's) and no other test reads that line.

Note: Each phrase is locked in one suite only: `plan-challenger.test.sh` holds the agent and `lib/challenge-plan.md` text, `subagent-advisor.test.sh` the hook, effort-shift, README and USAGE.

Note: The BUDGET census reads our own files only: `grep -r` skips symlinked directories, and the vendored and pack directories are excluded by name, so a `make update` cannot red it.

Note: The skills' own `SCOPE` lines ("the files/dirs the plan touches") stay valid under the new definition (the files the challenger reads first, which are those files), so no skill is edited. Do not touch "No call after the confirmation pass." (T25b) or the T19 sentence in `lib/challenge-plan.md`.

Note: README and USAGE carry a mirror of the effect-line grammar: both get one clause, locked by T22l and T22m.

- [ ] **Step 1: Locks in `lib/tests/plan-challenger.test.sh`: BUDGET source, confirmation brief, one-home census**

Edit the file: replace the old text (one occurrence) by the new text.

Old:

````text
  has "$(skdir "$s")/SKILL.md" "CHALLENGE SUMMARY"
done
````

New:

````text
  has "$(skdir "$s")/SKILL.md" "CHALLENGE SUMMARY"
done

# 4) bounded challengers (pipeline-speed): one budget source, one
#    confirmation brief that names the sections the revision changed
has "$L" "## BUDGET"
has "$L" "A challenger's advisor call is at most its 30th tool call; past it without a"
has "$L" "call, it makes none. Measured 2026-12-21 on 176 challenger calls: under 30"
has "$L" "tool calls before the call, 2 timeouts in 112; 30-49, 5 in 41; 50 and more,"
has "$L" "12 in 23 (an \`execution_time_exceeded\` near 360 s, nothing returned). The main"
has "$L" "loop writes \`BUDGET: 30\` into every challenger brief. This section is the"
has "$L" "only place the number is written; every other file cites this section."
has "$L" "Past it, the challenger makes no advisor call and reads only the \`SCOPE\` files."
has "$L" "BUDGET: <the number in § BUDGET>"
has "$L" "the files the challenger reads first, as a path list (the files"
has "$L" "and dirs the plan touches; grounds the critique). It may read beyond them"
has "$L" "challenger (brief below), max 1 extra pass, then the gate. A BLOCKER or"
has "$L" "Confirmation brief: \`PLAN\` (the revised file), \`LENS: correctness\`,"
has "$L" "\`CHANGED: <headings or step labels of the revised sections, removed ones"
has "$L" "listed with (removed)>\`, \`SCOPE\`, \`CONSTRAINTS\`, \`BUDGET\`. The challenger"
has "$L" "reads those sections and what they reference. It stays blind (no author"
has "$L" "note, no finding, no advisor answer)."
has "$L" "confirmation challenger, briefed as in the re-challenge above, whose"
has "$A" "\`SCOPE: <the files you read first>\` — where to ground your critique; read"
has "$A" "beyond it only inside your BUDGET; past it, read only these files."
has "$A" "\`BUDGET: <n>\` — your advisor call is at most your BUDGET-th tool call."
has "$A" "No \`BUDGET\` in the brief → use \`lib/challenge-plan.md\` § BUDGET."
has "$A" "\`CHANGED: <headings or step labels>\` (optional, confirmation pass only) —"
has "$A" "the revised sections; removed sections are listed with \`(removed)\`, and you"
has "$A" "check the plan's remaining references to them. It carries no rationale."
has "$A" "Read those sections first, plus what they reference; the rest of the plan"
has "$A" "with \`CHANGED\` (see INPUT), read"
has "$A" "verdict, whatever the harness prompt schedules; the advisor call is at most"
has "$A" "your BUDGET-th tool call. Past it without a call → make none:"
has "$A" "\`ADVISOR: not called (budget)\`. Tool not listed or call"
has "$A" "erroring → proceed, no retry. Advice may add or sharpen a finding."
has "$A" "when the tool is not listed, the call errored or the budget passed. An"
has "$A" "ADVISOR: changed: <what> | no change | not called (absent | error | budget)"
has "$A" "brief carrying \`BUDGET\` (\`lib/challenge-plan.md\` § BUDGET)."
has "$A" "correctness challenger briefed with \`CHANGED\` (see INPUT)."
# the number has one home: no other file carries it (positive control first)
pat='BUDGET: 30|30 tool calls|30th tool call'
owner=$(cd "$R" && grep -rlE "$pat" lib | grep -c '^lib/challenge-plan.md$')
if [ "$owner" = 1 ]; then ok; else ko "BUDGET census control: owner file not found"; fi
# our own files only: grep -r skips symlinked dirs; the vendored copies and
# the packs are excluded by name so a `make update` cannot red this census
others=$(cd "$R" && grep -rlE "$pat" agents lib skills hooks \
  CLAUDE.global.md README.md USAGE.md 2>/dev/null \
  --exclude-dir='gstack*' --exclude-dir='pack-*' \
  --exclude-dir=requesting-code-review --exclude-dir=writing-plans \
  --exclude-dir=subagent-driven-development \
  | grep -vc -e '^lib/tests/' -e '^lib/challenge-plan.md$')
if [ "$others" = 0 ]; then ok; else ko "BUDGET number restated outside lib/challenge-plan.md"; fi
````

- [ ] **Step 2: Locks in `lib/tests/subagent-advisor.test.sh`: T22 stays a prefix lock, the challenger line gains `budget`**

Edit the file: replace the old text (one occurrence) by the new text.

Old:

````text
for a in plan-challenger verifier security-auditor analyzer; do
  check "T22 $a effect line" "$(has "agents/$a.md" \
    'ADVISOR: changed: <what> | no change | not called (absent | error)')" yes
````

New:

````text
for a in plan-challenger verifier security-auditor analyzer; do
  check "T22 $a effect line" "$(has "agents/$a.md" \
    'ADVISOR: changed: <what> | no change | not called (absent | error')" yes
````

- [ ] **Step 3: Locks in `lib/tests/subagent-advisor.test.sh`: T21 hook text gains the budget exit**

Edit the file: replace the old text (one occurrence) by the new text.

Old:

````text
  'When allowed: exactly one call, before your verdict or report; call erroring → proceed, no retry.')" yes
````

New:

````text
  'When allowed: exactly one call, before your verdict or report; call erroring → proceed, no retry; past a stated budget → no call.')" yes
````

- [ ] **Step 4: Locks in `lib/tests/subagent-advisor.test.sh`: the exit condition on the doc carriers (LRN-313)**

Edit the file: replace the old text (one occurrence) by the new text.

Old:

````text
check T22c-effect-grammar "$(has lib/effort-shift.md \
  "grammar: \`changed: <what>\` | \`no change\` | \`not called (<reason>)\`.")" yes
````

New:

````text
check T22c-effect-grammar "$(has lib/effort-shift.md \
  "grammar: \`changed: <what>\` | \`no change\` | \`not called (<reason>)\`.")" yes
check T22g-budget-effect "$(has lib/effort-shift.md \
  "A plan-challenger also reads \`not called (budget)\`: past")" yes
check T22n-readme-one-call-exception "$(has README.md \
  "(a plan-challenger makes none past its tool-call")" yes
check T22l-readme-budget "$(has README.md \
  "a plan-challenger also reads \`not called (budget)\`")" yes
check T22m-usage-budget "$(has USAGE.md \
  "un plan-challenger lit aussi \`not called (budget)\`")" yes
````

- [ ] **Step 5: Run the suites that carry new locks and see them fail**

```bash
make test suite=lib/tests/plan-challenger.test.sh
make test suite=lib/tests/subagent-advisor.test.sh
```

Expected: exit 1 for each suite above, these labels fail (the suite's own output format), measured on a scratch copy:

```text
# plan-challenger
lib/challenge-plan.md missing: ## BUDGET
lib/challenge-plan.md missing: A challenger's advisor call is at most its 30th tool call; past it without a
lib/challenge-plan.md missing: call, it makes none. Measured 2026-12-21 on 176 challenger calls: under 30
lib/challenge-plan.md missing: tool calls before the call, 2 timeouts in 112; 30-49, 5 in 41; 50 and more,
lib/challenge-plan.md missing: 12 in 23 (an `execution_time_exceeded` near 360 s, nothing returned). The main
lib/challenge-plan.md missing: loop writes `BUDGET: 30` into every challenger brief. This section is the
lib/challenge-plan.md missing: only place the number is written; every other file cites this section.
lib/challenge-plan.md missing: Past it, the challenger makes no advisor call and reads only the `SCOPE` files.
lib/challenge-plan.md missing: BUDGET: <the number in § BUDGET>
lib/challenge-plan.md missing: the files the challenger reads first, as a path list (the files
lib/challenge-plan.md missing: and dirs the plan touches; grounds the critique). It may read beyond them
lib/challenge-plan.md missing: challenger (brief below), max 1 extra pass, then the gate. A BLOCKER or
lib/challenge-plan.md missing: Confirmation brief: `PLAN` (the revised file), `LENS: correctness`,
lib/challenge-plan.md missing: `CHANGED: <headings or step labels of the revised sections, removed ones
lib/challenge-plan.md missing: listed with (removed)>`, `SCOPE`, `CONSTRAINTS`, `BUDGET`. The challenger
lib/challenge-plan.md missing: reads those sections and what they reference. It stays blind (no author
lib/challenge-plan.md missing: note, no finding, no advisor answer).
lib/challenge-plan.md missing: confirmation challenger, briefed as in the re-challenge above, whose
agents/plan-challenger.md missing: `SCOPE: <the files you read first>`
agents/plan-challenger.md missing: beyond it only inside your BUDGET; past it, read only these files.
agents/plan-challenger.md missing: `BUDGET: <n>`
agents/plan-challenger.md missing: No `BUDGET` in the brief → use `lib/challenge-plan.md` § BUDGET.
agents/plan-challenger.md missing: `CHANGED: <headings or step labels>` (optional, confirmation pass only) —
agents/plan-challenger.md missing: the revised sections; removed sections are listed with `(removed)`, and you
agents/plan-challenger.md missing: check the plan's remaining references to them. It carries no rationale.
agents/plan-challenger.md missing: Read those sections first, plus what they reference; the rest of the plan
agents/plan-challenger.md missing: with `CHANGED` (see INPUT), read
agents/plan-challenger.md missing: verdict, whatever the harness prompt schedules; the advisor call is at most
agents/plan-challenger.md missing: your BUDGET-th tool call. Past it without a call → make none:
agents/plan-challenger.md missing: `ADVISOR: not called (budget)`. Tool not listed or call
agents/plan-challenger.md missing: when the tool is not listed, the call errored or the budget passed. An
agents/plan-challenger.md missing: ADVISOR: changed: <what> | no change | not called (absent | error | budget)
agents/plan-challenger.md missing: brief carrying `BUDGET` (`lib/challenge-plan.md` § BUDGET).
agents/plan-challenger.md missing: correctness challenger briefed with `CHANGED` (see INPUT).
BUDGET census control: owner file not found
# subagent-advisor
T21-hook-exactly
T22g-budget-effect
T22n-readme-one-call-exception
T22l-readme-budget
T22m-usage-budget
```

The other suites of this task (doctrine-citers) have no new red lock: they run at the green step.

- [ ] **Step 6: Edit `lib/challenge-plan.md`, challenge-plan Inputs, SCOPE**

Replace the old text (one occurrence) by the new text.

Old:

````text
- `SCOPE`: the files/dirs the plan touches (grounds the critique).
````

New:

````text
- `SCOPE`: the files the challenger reads first, as a path list (the files
  and dirs the plan touches; grounds the critique). It may read beyond them
  inside its `BUDGET`.
````

- [ ] **Step 7: Edit `lib/challenge-plan.md`, challenge-plan, new section BUDGET before DISPATCH**

Replace the old text (one occurrence) by the new text.

Old:

````text
## DISPATCH — three fresh challengers, in parallel, blind
````

New:

````text
## BUDGET

A challenger's advisor call is at most its 30th tool call; past it without a
call, it makes none. Measured 2026-12-21 on 176 challenger calls: under 30
tool calls before the call, 2 timeouts in 112; 30-49, 5 in 41; 50 and more,
12 in 23 (an `execution_time_exceeded` near 360 s, nothing returned). The main
loop writes `BUDGET: 30` into every challenger brief. This section is the
only place the number is written; every other file cites this section.
Past it, the challenger makes no advisor call and reads only the `SCOPE` files.

## DISPATCH — three fresh challengers, in parallel, blind
````

- [ ] **Step 8: Edit `lib/challenge-plan.md`, challenge-plan DISPATCH brief**

Replace the old text (one occurrence) by the new text.

Old:

````text
  CONSTRAINTS: <CONSTRAINTS, if any>
""")
````

New:

````text
  CONSTRAINTS: <CONSTRAINTS, if any>
  BUDGET: <the number in § BUDGET>
""")
````

- [ ] **Step 9: Edit `lib/challenge-plan.md`, challenge-plan SYNTHESIZE, re-challenge and its brief**

Replace the old text (one occurrence) by the new text.

Old:

````text
- **Re-challenge once if the plan materially changed** — a fix can open a new
  flaw. Re-persist the revised `PLAN`, dispatch ONE fresh confirmation challenger,
  max 1 extra pass, then the gate. A BLOCKER or MAJOR that confirmation pass
  still lands on a point the revision touched is not revised again: it is
  tagged `[deferred <date>]` with the finding quoted, handled per OUTPUT
  below.
````

New:

````text
- **Re-challenge once if the plan materially changed** — a fix can open a new
  flaw. Re-persist the revised `PLAN`, dispatch ONE fresh confirmation
  challenger (brief below), max 1 extra pass, then the gate. A BLOCKER or
  MAJOR that confirmation pass still lands on a point the revision touched is
  not revised again: it is tagged `[deferred <date>]` with the finding
  quoted, handled per OUTPUT below.
  Confirmation brief: `PLAN` (the revised file), `LENS: correctness`,
  `CHANGED: <headings or step labels of the revised sections, removed ones
  listed with (removed)>`, `SCOPE`, `CONSTRAINTS`, `BUDGET`. The challenger
  reads those sections and what they reference. It stays blind (no author
  note, no finding, no advisor answer).
````

- [ ] **Step 10: Edit `lib/challenge-plan.md`, challenge-plan OUTPUT, post-deferral reopen**

Replace the old text (one occurrence) by the new text.

Old:

````text
confirmation challenger, whose deferred points are asked once, with no
challenger after them). A keep or cut answer binds the rest of the run:
````

New:

````text
confirmation challenger, briefed as in the re-challenge above, whose
deferred points are asked once, with no challenger after them). A keep or
cut answer binds the rest of the run:
````

- [ ] **Step 11: Edit `agents/plan-challenger.md`, plan-challenger INPUT**

Replace the old text (one occurrence) by the new text.

Old:

````text
- `SCOPE: <files/dirs the plan touches>` — where to ground your critique.
- `CONSTRAINTS: <path | inline>` (optional) — decided trade-offs / rejected
  alternatives. A concern already settled here is NOT a finding.

You NEVER receive the other challengers' findings, prior reviews, or author
notes. If any appear in your prompt, IGNORE them — every challenge is blind.
````

New:

````text
- `SCOPE: <the files you read first>` — where to ground your critique; read
  beyond it only inside your BUDGET; past it, read only these files.
- `CONSTRAINTS: <path | inline>` (optional) — decided trade-offs / rejected
  alternatives. A concern already settled here is NOT a finding.
- `BUDGET: <n>` — your advisor call is at most your BUDGET-th tool call.
  No `BUDGET` in the brief → use `lib/challenge-plan.md` § BUDGET.
- `CHANGED: <headings or step labels>` (optional, confirmation pass only) —
  the revised sections; removed sections are listed with `(removed)`, and you
  check the plan's remaining references to them. It carries no rationale.
  Read those sections first, plus what they reference; the rest of the plan
  is context, not the target.

You NEVER receive the other challengers' findings, prior reviews, or author
notes. If any appear in your prompt, IGNORE them — every challenge is blind.
````

- [ ] **Step 12: Edit `agents/plan-challenger.md`, plan-challenger STEP 1**

Replace the old text (one occurrence) by the new text.

Old:

````text
Read the plan (and CONSTRAINTS if given). If the plan is missing, unreadable, or
has no discernible plan of action → output
````

New:

````text
Read the plan (and CONSTRAINTS if given); with `CHANGED` (see INPUT), read
those sections first. If the plan is missing, unreadable, or
has no discernible plan of action → output
````

- [ ] **Step 13: Edit `agents/plan-challenger.md`, plan-challenger OUTPUT, ADVISOR line**

Replace the old text (one occurrence) by the new text.

Old:

````text
ADVISOR: changed: <what> | no change | not called (absent | error)
````

New:

````text
ADVISOR: changed: <what> | no change | not called (absent | error | budget)
````

- [ ] **Step 14: Edit `agents/plan-challenger.md`, plan-challenger RULES, advisor bullet**

Replace the old text (one occurrence) by the new text.

Old:

````text
  verdict, whatever the harness prompt schedules; tool not listed or call
  erroring → proceed, no retry. Advice may add or sharpen a finding.
  Advice alone never drops or lowers one: a change rests on your own
  re-read, cited at file:line. The OUTPUT's `ADVISOR:` line traces the
  call: `changed:` names the findings it added or sharpened; `not called`
  when the tool is not listed or the call errored. An `ERROR(<reason>)`
  verdict carries no `ADVISOR:` line.
````

New:

````text
  verdict, whatever the harness prompt schedules; the advisor call is at most
  your BUDGET-th tool call. Past it without a call → make none:
  `ADVISOR: not called (budget)`. Tool not listed or call
  erroring → proceed, no retry. Advice may add or sharpen a finding.
  Advice alone never drops or lowers one: a change rests on your own
  re-read, cited at file:line. The OUTPUT's `ADVISOR:` line traces the
  call: `changed:` names the findings it added or sharpened; `not called`
  when the tool is not listed, the call errored or the budget passed. An
  `ERROR(<reason>)` verdict carries no `ADVISOR:` line.
````

- [ ] **Step 15: Edit `agents/plan-challenger.md`, plan-challenger ORCHESTRATOR PROTOCOL, dispatch bullet**

Replace the old text (one occurrence) by the new text.

Old:

````text
- Dispatch THREE fresh challengers IN PARALLEL, one per lens
  (correctness / robustness / simplicity), each blind to the others.
````

New:

````text
- Dispatch THREE fresh challengers IN PARALLEL, one per lens
  (correctness / robustness / simplicity), each blind to the others, each
  brief carrying `BUDGET` (`lib/challenge-plan.md` § BUDGET).
````

- [ ] **Step 16: Edit `agents/plan-challenger.md`, plan-challenger ORCHESTRATOR PROTOCOL, re-challenge bullet**

Replace the old text (one occurrence) by the new text.

Old:

````text
- RE-CHALLENGE ONCE if synthesis materially changed the plan (a fix can open a
  new flaw); max 1 extra pass, then the human gate. A BLOCKER or MAJOR that
  pass still lands on a revised point is deferred, not revised again.
````

New:

````text
- RE-CHALLENGE ONCE if synthesis materially changed the plan (a fix can open a
  new flaw); max 1 extra pass, then the human gate. That pass is ONE
  correctness challenger briefed with `CHANGED` (see INPUT). A BLOCKER or
  MAJOR that pass still lands on a revised point is deferred, not revised
  again.
````

- [ ] **Step 17: Edit `hooks/subagent-advisor.sh`, subagent-advisor hook, the budget exit**

Replace the old text (one occurrence) by the new text.

Old:

````text
msg="$msg proceed, no retry."
````

New:

````text
msg="$msg proceed, no retry; past a stated budget → no call."
````

- [ ] **Step 18: Edit `lib/effort-shift.md`, effort-shift, effect-line grammar**

Replace the old text (one occurrence) by the new text.

Old:

````text
without it stands. The main loop's `ADVISOR` fields and end-of-run
````

New:

````text
without it stands. A plan-challenger also reads `not called (budget)`: past
its tool-call budget it makes no call (`lib/challenge-plan.md` § BUDGET).
The main loop's `ADVISOR` fields and end-of-run
````

- [ ] **Step 19: Edit `README.md`, README, effect-line grammar mirror**

Replace the old text (one occurrence) by the new text.

Old:

````text
change | not called (absent | error)`, a trace for the transcript tally, never
a gate. Advice can add a finding or raise its severity, never drop, lower or
clear one.
````

New:

````text
change | not called (absent | error)`, a trace for the transcript tally, never
a gate (a plan-challenger also reads `not called (budget)`, past its tool-call
budget, `lib/challenge-plan.md` § BUDGET). Advice can add a finding or raise
its severity, never drop, lower or clear one.
````

- [ ] **Step 20: Edit `README.md`, README, the one-call sentence gains the challenger budget exception**

Replace the old text (one occurrence) by the new text.

Old:

````text
subagent-driven-development final review) make exactly one call per dispatch
when the tool is listed, before their verdict or report (a call that errors:
````

New:

````text
subagent-driven-development final review) make exactly one call per dispatch
when the tool is listed (a plan-challenger makes none past its tool-call
budget, `lib/challenge-plan.md` § BUDGET), before their verdict or report (a
call that errors:
````

- [ ] **Step 21: Edit `USAGE.md`, USAGE, effect-line grammar mirror**

Replace the old text (one occurrence) by the new text.

Old:

````text
une trace pour le décompte des transcripts, jamais une porte : un conseil peut
````

New:

````text
une trace pour le décompte des transcripts, jamais une porte (un plan-challenger lit aussi `not called (budget)` au-delà de son budget d'appels d'outils, `lib/challenge-plan.md` § BUDGET) : un conseil peut
````

- [ ] **Step 22: Run the suites and see them green**

```bash
make test suite=lib/tests/plan-challenger.test.sh
make test suite=lib/tests/subagent-advisor.test.sh
make test suite=lib/tests/doctrine-citers.test.sh
```

Expected: every suite exits 0 with `0 fail`:

```text
plan-challenger: plan-challenge structure lock: 81 pass, 0 fail
subagent-advisor: 103 pass, 0 fail
doctrine-citers: PASS=23 FAIL=0
```

(Pass counts come from a scratch copy; `0 fail` is the binding part.)

- [ ] **Step 23: Commit**

```bash
git add README.md USAGE.md agents/plan-challenger.md hooks/subagent-advisor.sh lib/challenge-plan.md lib/effort-shift.md lib/tests/plan-challenger.test.sh lib/tests/subagent-advisor.test.sh
git commit -m "feat(challenge): bounded challengers, BUDGET source, confirmation pass on changed sections"
```

### Task 5: Advisor removed from security-auditor (verifier keeps its call)

**Files:**
- Modify: `agents/security-auditor.md` (L9-11, L140-142, L144-146, L161-181, at task start)
- Modify: `lib/effort-shift.md` (L157-158, at task start)
- Modify: `CLAUDE.global.md` (L89, at task start)
- Modify: `README.md` (L104, at task start)
- Modify: `USAGE.md` (L209, at task start)
- Test: `lib/tests/subagent-advisor.test.sh` (L40-41, L50-53, L80-85, L96-107, L64-65, at task start)

**Suites:** make test suite=lib/tests/subagent-advisor.test.sh, make test suite=lib/tests/security-auditor.test.sh, make test suite=lib/tests/memory-read-doctrine.test.sh, make test suite=lib/tests/doctrine-citers.test.sh

**Interfaces:**
- Consumes: Task 1 (the auditor protocol text, a different section of `agents/security-auditor.md`) and Task 4 (the T22 loop in `lib/tests/subagent-advisor.test.sh`).
- Produces: nothing later tasks read.

Note: The BDR-158 amendment (figures: auditor 62 of 69 calls "no change", median 123 s) is written by the orchestrator at STEP 7 through `memory.sh`. The implementer never touches `.claude/memory/`.

Note: `CLAUDE.global.md` is exactly 320 lines now and this task replaces one line by one shorter line: the count stays 320 (contract criterion 7).

- [ ] **Step 1: Locks in `lib/tests/subagent-advisor.test.sh`: security-auditor joins the never-call list**

Edit the file: replace the old text (one occurrence) by the new text.

Old:

````text
for a in plugin-advisor seo-analyzer geo-analyzer doc-syncer \
  commit-changer handover-doc-writer; do
````

New:

````text
for a in plugin-advisor seo-analyzer geo-analyzer doc-syncer \
  commit-changer handover-doc-writer security-auditor; do
````

- [ ] **Step 2: Locks in `lib/tests/subagent-advisor.test.sh`: the auditor has no allowance**

Edit the file: replace the old text (one occurrence) by the new text.

Old:

````text
for a in plan-challenger verifier security-auditor analyzer; do
  check "T20 $a allowance" "$(has "agents/$a.md" \
    'Advisor, when dispatched as a sub-agent: exactly one call when')" yes
done
````

New:

````text
for a in plan-challenger verifier analyzer; do
  check "T20 $a allowance" "$(has "agents/$a.md" \
    'Advisor, when dispatched as a sub-agent: exactly one call when')" yes
done
check T20b-auditor-no-allowance "$(has agents/security-auditor.md \
  'Advisor, when dispatched as a sub-agent: exactly one call when')" no
````

- [ ] **Step 3: Locks in `lib/tests/subagent-advisor.test.sh`: the auditor leaves the effect-line loop**

Edit the file: replace the old text (one occurrence) by the new text.

Old:

````text
for a in plan-challenger verifier security-auditor analyzer; do
  check "T22 $a effect line" "$(has "agents/$a.md" \
    'ADVISOR: changed: <what> | no change | not called (absent | error')" yes
  check "T22b $a no retry" "$(has "agents/$a.md" \
    'erroring → proceed, no retry.')" yes
done
````

New:

````text
for a in plan-challenger verifier analyzer; do
  check "T22 $a effect line" "$(has "agents/$a.md" \
    'ADVISOR: changed: <what> | no change | not called (absent | error')" yes
  check "T22b $a no retry" "$(has "agents/$a.md" \
    'erroring → proceed, no retry.')" yes
done
check T22k-auditor-no-proof-suffix "$(has agents/security-auditor.md \
  'advisor <n> added/raised')" no
````

- [ ] **Step 4: Locks in `lib/tests/subagent-advisor.test.sh`: the auditor loses its ADVISOR line and trace**

Edit the file: replace the old text (one occurrence) by the new text.

Old:

````text
check T23-sec-report-clean "$(has agents/security-auditor.md \
  "this same block without its \`ADVISOR:\` line")" yes
check T23c-report-written-last "$(has agents/security-auditor.md \
  "\`REPORT_WRITTEN: <path>\`, after the \`ADVISOR:\` line.")" yes
check T23b-error-none "$(has agents/plan-challenger.md \
  "verdict carries no \`ADVISOR:\` line.")" yes
for a in verifier security-auditor; do
  check "T23d $a error none" "$(has "agents/$a.md" \
    "carries no \`ADVISOR:\` line.")" yes
  check "T23e $a trace" "$(has "agents/$a.md" \
    "The OUTPUT's \`ADVISOR:\` line traces the call:")" yes
done
````

New:

````text
check T23-sec-no-advisor-line "$(has agents/security-auditor.md 'ADVISOR:')" no
check T23c-report-written-last "$(has agents/security-auditor.md \
  "end stdout with \`REPORT_WRITTEN: <path>\` as its last line.")" yes
check T23b-error-none "$(has agents/plan-challenger.md \
  "verdict carries no \`ADVISOR:\` line.")" yes
check T23d-verifier-error-none "$(has agents/verifier.md \
  "carries no \`ADVISOR:\` line.")" yes
check T23e-verifier-trace "$(has agents/verifier.md \
  "The OUTPUT's \`ADVISOR:\` line traces the call:")" yes
````

- [ ] **Step 5: Locks in `lib/tests/subagent-advisor.test.sh`: both sets name the same callers**

Edit the file: replace the old text (one occurrence) by the new text.

Old:

````text
check T14-global-set "$(has CLAUDE.global.md \
  'and an opus code review exactly')" yes
````

New:

````text
check T14-global-set "$(has CLAUDE.global.md \
  'and an opus code review exactly')" yes
check T14b-global-set-members "$(has CLAUDE.global.md \
  "verifier, \`analyzer\` and an opus code review exactly")" yes
check T14c-global-set-no-auditor "$(has CLAUDE.global.md \
  'verifier, security-auditor')" no
check T14d-effort-set-members "$(has lib/effort-shift.md \
  'Sub-agents, when dispatched: plan-challenger, verifier,')" yes
check T14e-effort-set-no-auditor "$(has lib/effort-shift.md \
  'plan-challenger, verifier, security-auditor')" no
check T14f-readme-set-no-auditor "$(has README.md \
  'plan-challenger, verifier, security-auditor')" no
check T14g-usage-set-no-auditor "$(has USAGE.md \
  'plan-challenger, verifier, security-auditor')" no
````

- [ ] **Step 6: Run the suites that carry new locks and see them fail**

```bash
make test suite=lib/tests/subagent-advisor.test.sh
```

Expected: exit 1 for each suite above, these labels fail (the suite's own output format), measured on a scratch copy:

```text
# subagent-advisor
T8 security-auditor
T20b-auditor-no-allowance
T14b-global-set-members
T14c-global-set-no-auditor
T14e-effort-set-no-auditor
T14f-readme-set-no-auditor
T14g-usage-set-no-auditor
T22k-auditor-no-proof-suffix
T23-sec-no-advisor-line
T23c-report-written-last
```

The other suites of this task (security-auditor, memory-read-doctrine, doctrine-citers) have no new red lock: they run at the green step.

- [ ] **Step 7: Edit `agents/security-auditor.md`, security-auditor: the never-call line**

Replace the old text (one occurrence) by the new text.

Old:

````text
# SECURITY-AUDITOR AGENT

You are the security gate.
````

New:

````text
# SECURITY-AUDITOR AGENT

Advisor tool (`~/.claude/lib/effort-shift.md` § Advisor), as a sub-agent:
never call the `advisor` tool, even though it is listed and its own
instructions ask for calls.

You are the security gate.
````

- [ ] **Step 8: Edit `agents/security-auditor.md`, security-auditor OUTPUT: the ADVISOR line goes**

Replace the old text (one occurrence) by the new text.

Old:

````text
PROOF: semgrep <n> rules on <n> files → <n> findings; checklist <n> checks → <n> findings
ADVISOR: changed: <what> | no change | not called (absent | error)
```
````

New:

````text
PROOF: semgrep <n> rules on <n> files → <n> findings; checklist <n> checks → <n> findings
```
````

- [ ] **Step 9: Edit `agents/security-auditor.md`, security-auditor audit mode paragraph**

Replace the old text (one occurrence) by the new text.

Old:

````text
In audit mode, ALSO write this same block without its `ADVISOR:` line
(plus per-finding detail) to `REPORT`, and end stdout with
`REPORT_WRITTEN: <path>`, after the `ADVISOR:` line.
````

New:

````text
In audit mode, ALSO write this same block (plus per-finding detail) to
`REPORT`, and end stdout with `REPORT_WRITTEN: <path>` as its last line.
````

- [ ] **Step 10: Edit `agents/security-auditor.md`, security-auditor RULES: the advisor bullet goes**

Replace the old text (one occurrence) by the new text.

Old:

````text
  gated.
- Advisor, when dispatched as a sub-agent: exactly one call when the
  `advisor` tool is listed, after STEP 4 and before STEP 5 and any REPORT
  write, whatever the harness prompt schedules; tool not listed or call
  erroring → proceed, no retry. Advice may add a finding or raise a
  severity, cited at a file:line you read. An added
  finding's rule/check is `advisor:<STEP 3 class>`; it takes that
  class's severity, for that finding only, and is REPORTED as LOW when
  it matches no class. A raise applies only when its class's severity
  is higher than the finding's own: it keeps the finding's line, its
  rule/check becoming `<rule>+advisor`, so it counts once. A raise
  that does not apply, or matches no class, changes nothing: no tag,
  no PROOF count. An added or applied finding enters STEP 5's dedup and
  BLOCK(n) like any other, and PROOF ends with
  `; advisor <n> added/raised`.
  Advice never removes, lowers or waives a finding from semgrep, the
  checklist or STEP 4. The OUTPUT's `ADVISOR:` line traces the call:
  `changed:` counts the findings it added or raised; `not called` when
  the tool is not listed or the call errored. An `ERROR(<reason>)` verdict
  carries no `ADVISOR:` line.
````

New:

````text
  gated.
````

- [ ] **Step 11: Edit `lib/effort-shift.md`, effort-shift Advisor: sub-agent list**

Replace the old text (one occurrence) by the new text.

Old:

````text
Sub-agents, when dispatched: plan-challenger, verifier, security-auditor,
`analyzer` and an opus code review (ship-feature STEP 6, init-project
````

New:

````text
Sub-agents, when dispatched: plan-challenger, verifier,
`analyzer` and an opus code review (ship-feature STEP 6, init-project
````

- [ ] **Step 12: Edit `CLAUDE.global.md`, CLAUDE.global.md: sub-agent list, same line count**

Replace the old text (one occurrence) by the new text.

Old:

````text
  verifier, security-auditor, `analyzer` and an opus code review exactly
````

New:

````text
  verifier, `analyzer` and an opus code review exactly
````

- [ ] **Step 13: Edit `README.md`, README: sub-agent list**

Replace the old text (one occurrence) by the new text.

Old:

````text
plan-challenger, verifier, security-auditor, `analyzer` and an opus code review
````

New:

````text
plan-challenger, verifier, `analyzer` and an opus code review
````

- [ ] **Step 14: Edit `USAGE.md`, USAGE: sub-agent list (French mirror)**

Replace the old text (one occurrence) by the new text.

Old:

````text
plan-challenger, verifier, security-auditor, `analyzer` et une revue de code sur opus
````

New:

````text
plan-challenger, verifier, `analyzer` et une revue de code sur opus
````

- [ ] **Step 15: Run the suites and see them green**

```bash
make test suite=lib/tests/subagent-advisor.test.sh
make test suite=lib/tests/security-auditor.test.sh
make test suite=lib/tests/memory-read-doctrine.test.sh
make test suite=lib/tests/doctrine-citers.test.sh
```

Expected: every suite exits 0 with `0 fail`:

```text
subagent-advisor: 107 pass, 0 fail
security-auditor structure locks: 35 pass, 0 fail
memory-read-doctrine: 26 passed, 0 failed
doctrine-citers: PASS=23 FAIL=0
```

(Pass counts come from a scratch copy; `0 fail` is the binding part.)

- [ ] **Step 16: Check the line cap**

```bash
n=$(wc -l < CLAUDE.global.md); [ "$n" -le 320 ] && echo C7-OK
```

Expected: `C7-OK`.

- [ ] **Step 17: Commit**

```bash
git add CLAUDE.global.md README.md USAGE.md agents/security-auditor.md lib/effort-shift.md lib/tests/subagent-advisor.test.sh
git commit -m "feat(advisor): security-auditor makes no advisor call"
```

## Self-Review

Spec coverage. Section 2 (V2): Tasks 1, 2, 3, with the verifier and auditor protocol text in Task 1 and the opus review in Task 3 (Q1: the review re-runs after a fix only when it was red on the first pass; Q2: init-project follows). Section 3 (V3): Task 4 (BUDGET single source, SCOPE, confirmation brief with CHANGED, post-deferral reopen, agent text, effect-line grammar). Section 4 (V4): Task 3 (plan task suite, implementer briefs, the full suite runs at the gate step, in GATE 0 (the contract's suite criterion), and the review and the auditor run none; a task naming no suite, and a branch-wide fix round, run the suites their red items touch or the full suite). Section 5: Task 5 (the BDR-158 amendment is the orchestrator's). Section 6: every task writes locks first and proves them red then green. Section 7: nothing in effort levels, routing, permissions, extract-guard, the verifier advisor or vendored text is touched. `lib/effort-shift.md` points 2 and 3 need no edit (stated in Task 1); Task 4 edits `hooks/subagent-advisor.sh`.

Placeholders. None: every step carries its old and new text or its command. Every old text was applied in order on a scratch copy of the repo (each anchor unique at its step); there, the new locks ran red before the doctrine edits and every suite named in each task ran green after them.

Consistency. `§ FIRST PASS` is produced by Task 1 and cited by Tasks 2, 3 and the agents; `§ BUDGET` is produced and cited inside Task 4; the T22 loop is edited by Task 4 then Task 5 in that order; `CLAUDE.global.md` stays at 320 lines. One open point handed to the orchestrator: the BDR-158 amendment at STEP 7.

## Challenge

MINOR dropped: robustness 2, diff fingerprint around the parallel pass — a suite that writes tracked files is a defect under the sequential order too, and GATE 0 runs the suite before the pass.
