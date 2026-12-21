# Pipeline speed: parallel first-pass gates, bounded challengers, scoped implementer suites

Date: 2026-12-21. Contract: `.claude/tasks/contracts/2026-12-21-pipeline-speed-1630.md`.
User choices (2026-12-21): V2, V3, V4; advisor removed from security-auditor only;
"no more waiting for a limit with nothing returned; cut what returns nothing".

## 1. Why (measured, 7 days to 2026-12-21, transcripts)

- Last /ship-feature run: 183.6 min active. The advisor took 41.8 min; 3 of 10
  calls hit the ~360 s cap (`execution_time_exceeded`) and returned nothing.
- All 19 sub-agent advisor timeouts were plan-challengers. Calibrated on what a
  challenger can count itself, tool calls before its advisor call:
  under 30 → 2 timeouts in 112 calls; 30-49 → 5 in 41; 50 and more → 12 in 23.
  Full history at the STEP 3 gate (314 calls, 37 timeouts): 1 before the 20th
  call, 3 before the 30th, 11 before the 50th; this run's challengers timed
  out at 20 and 28 calls (123k and 141k context). The user chose 20.
- Nothing client-side aborts an advisor call in flight. The only lever is not
  starting a call that will time out.
- security-auditor: 62 of 69 advisor calls changed nothing (median 123 s).
  verifier: 62 of 75, 13 changed a verdict row (kept).
- Verifier, security-auditor and opus review ran one after another: 27.4 min,
  about 14 min in parallel. Confirmation challenger alone: 24.6 min.
- Implementers ran the full suite: 14 min over 5 calls.

## 2. V2: one parallel first pass, ordered re-loops

`lib/verify-secure-loop.md` gains a first-pass rule; the Order invariant keeps
governing every re-loop.

- First pass: once GATE 0 is MET, the main loop dispatches GATE 1 (verifier)
  and GATE 2 (security-auditor) in ONE message, on the same diff. In
  /ship-feature it adds the STEP 6 opus code review to that message
  (/init-project STEP 10 likewise, Q2). The review brief is prepared before
  the message (skill invoked, SHAs, opus model and effort, advisor sentence).
- GATE 0 already ran the project suite (the contract's suite criterion;
  without one, the verifier's `TEST` runs it): the review and the auditor run
  none in this pass.
- The auditor brief stays scope only (LRN-208): no verifier output reaches it.
- All green on the first pass (the review's findings triaged per STEP 6)
  → DONE as today (three oracles, same diff, BDR-151). The feat and bugfix end-of-run skip ("each on its first attempt")
  reads the parallel pass: all green there = first attempt.
- First-pass verdicts are read together; the per-gate bullets (CONFORME,
  ECARTS, PASS, BLOCK) route re-loops only. Verdicts that go to the human
  (ABANDONED, UNVERIFIABLE-only, an out-of-scope edit) are handled first by
  their own gate's rule. A structural failure of any first-pass member is
  retried once, fresh, re-dispatching only that member (the review included:
  one fresh retry, then the human).
- Any red → ONE fix dispatch carrying only the dev-fixable reds: verifier gap
  lines, auditor BLOCKING list, review CRITICAL or Important items with
  reproducible evidence (MINOR triage unchanged). Then the re-loop runs in order,
  GATE 0 → GATE 1 → GATE 2, one dispatch at a time, as today. The review
  re-runs after the fix only when it was red on the first pass (Q1).
- Caps and the "fails twice" advisor trigger: each verdict counts toward its
  own gate's counter exactly as today. A green verdict from the first pass
  does not count toward DONE once a fix changed the diff.
- /hotfix is untouched (auditor alone).
- Citers that restate the sequence inline (LRN-297) are patched in the same
  commit: feat, bugfix, guardrails, a11y, ship-feature STEP 5-6, init-project
  gates and STEP 10, verifier and security-auditor ORCHESTRATOR PROTOCOL
  sections, `lib/effort-shift.md` advisor points 2-3 wording if it names the
  order.

## 3. V3: bounded challengers, a confirmation pass on what changed

- Budget, one source: `lib/challenge-plan.md` gets a `## BUDGET` section
  holding the number: 20 tool calls before the challenger's advisor call
  (calibration above; 20 chosen by the user at the validation gate). The main loop writes `BUDGET: 20` into every
  challenger brief; nothing else restates the number.
- SCOPE becomes the list of files the challenger reads first (today: files or
  dirs the plan touches). Reading beyond it is allowed inside the budget; past it, only the SCOPE files.
- `agents/plan-challenger.md`: draft the findings, then make the one advisor
  call no later than BUDGET tool calls. Past BUDGET without a call: no call,
  and the report says `ADVISOR: not called (budget)`. No `BUDGET` in the
  brief: use `lib/challenge-plan.md` § BUDGET. The exit condition
  rides every carrier the agent reads (LRN-313): agent definition, brief
  field, the `lib/effort-shift.md` effect-line grammar (sub-agent grammar
  gains `budget`, plan-challenger only), and the advisor hook text
  (`hooks/subagent-advisor.sh`: "past a stated budget → no call", locked by
  T21).
- Confirmation pass: brief = `PLAN` (the revised file), `LENS: correctness`,
  `CHANGED:` the headings or step labels of the revised sections (removed
  sections marked `(removed)`), SCOPE, BUDGET. The challenger reads those
  sections and what they reference.
  `CHANGED` carries no rationale, so the blind contract holds
  (the agent still ignores author notes). Evidence that this is where the
  defects sit: LRN-193 (all three BLOCKERs in text just rewritten) and
  EVAL-047 (r2 introduced its BLOCKER while fixing r1). The post-deferral
  reopen path uses the same shape.
- The main-loop advisor calls of the challenge step are unchanged (BDR-158:
  plan call, synthesis call, none after confirmation).

## 4. V4: implementers run their task's suite

`skills/subagent-driven-development/` and `skills/writing-plans/` are vendored
(BDR-104, BDR-106: never edited, `make update` overwrites them). The change
rides the orchestrator briefs, as the sonnet override does (BDR-066):

- /ship-feature STEP 2 (and /init-project, Q2): every plan task names its
  suite command (`make test suite=<file>` here, the project's equivalent
  elsewhere).
- /ship-feature STEP 4: every implementer and fix-round brief says "run only
  the suite your task names; never the full suite". The full suite runs once,
  at STEP 5, in GATE 0 (the contract's suite criterion). A task that names no
  suite runs the full suite; a fix-round brief that covers the whole branch
  runs the suites of the tasks its reds touch.

## 5. Advisor removed from security-auditor

- `agents/security-auditor.md`: the allowance, the `ADVISOR:` output line and
  its PROOF suffix go, in gate and audit modes; a `never call` line is added
  (LRN-303) and the agent joins the never-call carrier list.
- `lib/effort-shift.md` § Advisor sub-agent list, `CLAUDE.global.md` L87-89
  (stays 320 lines, T14 phrase on one line), README L104: security-auditor
  leaves the list. verifier keeps its call.
- BDR-158 gets an amendment through `memory.sh` (figures above).

## 6. Tests

Every new or changed sentence gets its own lock (LRN-312), single-line
phrases (LRN-166); removed sentences lose their locks and citers
(`loops-light`, `gates`, `security-auditor`, `subagent-advisor`,
`plan-challenger`, `model-routing` suites). `doctrine-citers` stays green: a
new § label is quoted (LRN-306). Full suite green.

## 7. Out of scope

Effort levels and model routing; the permissions template and rule (/feat);
extract-guard (/bugfix); verifier advisor; vendored text.

## Answered questions (user, 2026-12-21; spec approved the same turn)

- Q1: after a fix, the opus review re-runs only when it was red on the first
  pass.
- Q2: /init-project follows (gates, STEP 10 review, plan task suite,
  implementer briefs), so the two skills stay twins.
- Plugin gate deltas (disable 6 packs here): declined, profile `full` kept.
