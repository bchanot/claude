# Challenge the plan — shared orchestrator include

Runs in the ORCHESTRATOR MAIN LOOP after a plan / reflection is elaborated and
BEFORE it is executed. Turns a fresh plan into a hardened one by attacking it
from three independent angles, then RE-THINKING every aspect a challenger lands.
Loop + synthesis decisions live here, in the main loop (BDR-066: reflection runs
on the big model; `verify-secure-loop.md`: fresh blind gates, decisions in the
loop). It never merges, executes, or edits code — it hardens the plan and hands
it to the orchestrator's existing human gate.

The challenge is ADVISORY into that gate (its one hard stop is the deferred
stop of OUTPUT below), but a BLOCKER is never silently carried past: it is
either closed by a NAMED plan change or explicitly deferred for the human.

## Inputs the caller must have ready

- `PLAN`: path to the plan ON DISK. If your plan is still inline (a printed
  checklist / diagnosis / fix plan), FIRST persist it to
  `.claude/tasks/plans/<date>-<slug>-<HHMM>.md` — the challengers read from disk
  and judge blind, exactly like the verifier reads the contract.
- `KIND`: `build-plan` | `proposals` | `fix-bundle` — tunes the lens framing
  below; the mechanism is identical.
- `SCOPE`: the files the challenger reads first, as a path list (the files
  and dirs the plan touches; grounds the critique). It may read beyond them
  inside its `BUDGET`.
- `CONSTRAINTS` (optional): the decided trade-offs / rejected alternatives from
  the design step, so a lens does not re-litigate a settled choice.

Nominal path is cheap for a small, clean plan: three parallel challengers return
SOLID, synthesis is a no-op. It only costs more when a lens lands a real finding
— which is the point.

## SKIP: a placed decision

A run that only places a decision the user already made skips this phase:
no challengers. Three conditions, all required: the exact text or change is
dictated by that decision (no new design); the decision's text is the user's
own words, or was challenged in the run that wrote it; and the caller runs
`lib/verify-secure-loop.md` after its dispatch, so the gates still run. The
test is whether the run settles an open choice of its own (a mechanism, a
condition, a threshold, wording the user did not dictate), never code versus
text; in doubt, challenge. The skip is this include's own path (user decision
2026-11-20): a skill's challenge step that reads this section runs as
written. The caller prints
`Challenge: skipped (placed decision: <the user's decision, date>)` in
place of its CHALLENGE SUMMARY.

Challenged or skipped: when the flow wrote a contract with `CHECK:` lines,
before the executor dispatch the main loop records `- run-base:` in the
contract and runs `gates.sh run` on a `mktemp -d` copy of it
(`lib/verify-secure-loop.md` § BEFORE THE FIRST DISPATCH).

## BUDGET

A challenger reads freely up to its 20th tool call. Past it, it reads only the
`SCOPE` files, then renders its verdict. The number bounds what one pass costs.
The main loop writes `BUDGET: 20` into every challenger brief. This section is the
only place the number is written; every other file cites this section.

## DISPATCH — three fresh challengers, in parallel, blind

Dispatch THREE fresh `plan-challenger` subagents IN PARALLEL, one per LENS, each
blind to the others and to this conversation:

```
Agent(subagent_type="plan-challenger", description="challenge:<lens>", prompt="""
  PLAN: <the PLAN path>
  LENS: <correctness | robustness | simplicity>   # one per agent — all three
  SCOPE: <SCOPE>
  CONSTRAINTS: <CONSTRAINTS, if any>
  BUDGET: <the number in § BUDGET>
""")
```

**MODEL (BDR-076, supersedes the BDR-066 inherit):** plan critique is AUDIT
JUDGMENT — the challengers are routed to the `judge` row (opus) by the model-router,
the `model: opus` frontmatter being the off-state floor: a big tier, off
the main loop. The main loop (opus through its best-tier row)
keeps only this loop — synthesis, RE-THINK, gate. Never sonnet: that would
silently downgrade the judgment. (The executors stay sonnet; the two merge
gates sit on the `audit` row, opus.)

**Lens framing by `KIND`** (the agent's three lenses, read against the artifact):
- `build-plan` — will it WORK / will it BREAK / is it needlessly COMPLEX.
- `proposals` — are these the RIGHT items & priorities / what did the audit MISS
  or under-rate as risk / is the backlog over- or under-scoped.
- `fix-bundle` — will each fix ACHIEVE its goal / could it BREAK or regress the
  page / is there a simpler fix, or an unnecessary one.

## FAIL-SAFE — never fail open

A challenger that returns a malformed/empty verdict, a missing `PROOF`, or dies →
retry ONCE with a fresh challenger; a 2nd failure on that lens → STOP and escalate
(the STOP text names the level reached, `$CLAUDE_EFFORT`, and suggests relaunching with
`ultrathink` in the prompt (turn floor) or `/route effort=max` (sticky,
`/route clear` after); no shift here: a mute challenger is an infrastructure failure)
to the human, NAMING the lens. Never carry "plan challenged" into the gate on a
silently dropped lens (`verify-secure-loop.md`: "a mute verifier is NEVER a PASS").

## SYNTHESIZE + RE-THINK (main loop, big model)

Parse each `CHALLENGE — LENS: … — VERDICT:` line and merge the FINDINGS:

- **Severity-driven, not consensus.** Any `[BLOCKER]` from ANY single lens is
  must-address — the lenses are orthogonal, so a lone security/rollback finding
  is real, never outvoted by lens-count. Cross-lens agreement only RANKS the MINORs.
  Each MINOR is folded into the plan now or dropped: a drop is one
  `MINOR dropped: <finding>` line in the report and the plan file, nothing
  in TODO.md or a registry; a security finding goes to the user
  (`lib/verify-secure-loop.md` § MINOR triage).
- **RE-THINK the aspect the challenge pointed at.** For each BLOCKER and each MAJOR:
  revise the plan on THAT aspect — a NAMED, diffable change to the plan, never a
  self-authored "addressed" line — or write why not: any other answer is a rejection, a deferral included,
  and goes through `lib/rejected-findings.md` before the confirmation
  challenger. An upheld finding revises the plan. A BLOCKER kept after its
  re-read is tagged `[deferred <date>]`: it still stops for the human at the
  stop below, with the re-read's verdict.
- **Re-challenge once if the plan materially changed** — a fix can open a new
  flaw.
  A revision is plain plan text: no note of who asked, no "changes after review" section.
  Re-persist the revised `PLAN`, dispatch ONE fresh confirmation
  challenger (brief below), max 1 extra pass, then the gate. A BLOCKER or
  MAJOR that confirmation pass still lands on a point the revision touched is
  not revised again: it is tagged `[deferred <date>]` with the finding
  quoted, handled per OUTPUT below.
  Confirmation brief: `PLAN` (the revised file), `LENS: correctness`,
  `CHANGED: <headings or step labels of the revised sections, removed ones
  listed with (removed)>`, `SCOPE`, `CONSTRAINTS`, `BUDGET`. The challenger
  reads those sections and what they reference. It stays blind (no author
  note, no finding, no re-read verdict).

The synthesis is this loop's own work. Which finding is accepted, dropped
or deferred, and the named change that closes it, are never handed to
another agent. Applying changes already decided to a long plan file may be
dispatched as drafting: general-purpose, `model: "sonnet"`, a brief that
lists each decided change (`lib/model-gate.md`, dispatch tiers); the loop
then re-reads each decided change in the file before the next step.
The re-read judges a rejection this loop already wrote; it never chooses for it.

## OUTPUT — into the existing human gate

Feed the orchestrator's gate:
- the REVISED plan, and
- a CHALLENGE SUMMARY: the count first (BLOCKER and MAJOR returned, changed the plan, rejected);
  each one → the named change that closed it, or its line under
  `Rejected (re-read)` (`lib/rejected-findings.md` § WHAT THE USER READS); anything
  `[deferred]`; any lens that failed to return. When a BLOCKER or a MAJOR was
  returned, the count is written after the rejections, and `rejections.sh check <ledger>`
  says CLEAR before the caller's next step (after the deferred stop below).

The human remains the decider.

Every `[deferred]` point, from any pass, stops the run once, at the end of
the challenge step (after any confirmation pass) and before the caller's
next step, whatever gate the caller holds later: one batched question to
the human, each finding quoted and each option's effect stated. Per
point: keep (the plan runs as written), cut (the item leaves the plan,
and the report or envelope the caller applies from when it applies from
one) or reopen (the main loop revises it). After a cut or a reopen the run
goes on with no further challenge unless the human asks for one (then one
confirmation challenger, briefed as in the re-challenge above, whose
deferred points are asked once, with no challenger after them). A keep or
cut answer binds the rest of the run:
it is appended to the contract's CLARIFICATIONS as `[gated <date>]`, with
every criterion that requires a cut item amended in the same entry, and
it joins the CONSTRAINTS of every later challenge, so it is never
re-asked. /hotfix asks the same question itself, with no escalation. No
human reachable (a sub-agent run, headless): stop and hand the points
back. No `[deferred]` point, no extra stop.
