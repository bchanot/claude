# ANALYZE-BEFORE-PLAN — couple the memory read to the dev flow

Read-before of a dev flow: an `analyzer` sub-agent runs it BEFORE the plan forms. This is the
HEAD of analyze; `capitalize-commit.md` is the TAIL. Read-before / write-after — the two
ends of one bookend: a flow consults the decisions / blockers / learnings it will later add to.

It does NOT decide the plan. It hands the planner a DISPOSED list of prior entries that
bear on the work, so the plan cannot form blind to a decision already in force or a
blocker already solved.

## WHEN TO RUN

Always inside an `analyzer` sub-agent, never in the main loop: the index of a mature
repo passes 70 KB, over what a Bash result carries, and a raw read of a registry file is
rewritten by rtk and cut (BDR-162).

- Orchestrator that dispatches the analyzer for code (ship-feature STEP 0d): that same
  dispatch runs this. Its fresh context reads code + memory with zero redundancy against
  the main thread; only its compact digest returns. The analyzer's RELATED MEMORY output
  section IS this snippet's OUTPUT.
- Main-loop flow (feat STEP 0.6, bugfix STEP 2.5, /analyze outside DEBUG MODE): AFTER
  the related code is read, BEFORE the mini-plan / diagnosis, dispatch ONE analyzer with
  the MEMORY-ONLY brief below, then run the RETURN CHECK on what comes back. None of
  `decisions.md`, `learnings.md`, `blockers.md`, `evals.md` under `.claude/memory/` → no
  dispatch (a repo not onboarded; init-project STEP 2, which loads the analyzer inline
  before its registries exist).
- DEBUG MODE (ship-feature STEP 4b, /analyze on an error): no scan. Its output has no
  RELATED MEMORY section, and the orchestrator already holds the one from its STEP 0d.
- hotfix: not wired by default (mirror of its capitalize skip). Opt-in glance at the
  blockers only: `bash ~/.claude/lib/memory.sh index blocker` ("urgent bug déjà vu ?").

MEMORY-ONLY brief (copy it, fill the fields; `agents/analyzer.md`, section RELATED
MEMORY, says what the analyzer does with it). WEIGHT: feat `decisions-first`, bugfix
`blockers-first`; /analyze drops the `WEIGHT:` sentence (the four registries alike):

    Agent(subagent_type="analyzer", description="memory read-before", prompt="""
      MEMORY-ONLY. REQUEST: <the request, verbatim>.
      WEIGHT: <decisions-first | blockers-first>. PROJECT ROOT: <absolute path>.""")

RETURN CHECK (the dispatcher, on every MEMORY-ONLY return): the return carries a
`SELECTION: scanned <N> rows / <R> registries` line with R at least 1. Line absent, or
R = 0 → dispatch ONE fresh analyzer with the same brief. Absent again → STOP: tell the
user `memory scan failed` with what came back, and go on only on their word. Never
write "none bears" yourself, never scan in this loop.

## DO

1. PRECONDITION — nothing to select unless `.claude/memory/` holds at least one entry.
   No guard to write: `memory.sh index` prints no row, rc 0, for an absent directory, a
   missing registry or a header-only one. This is init-project's STEP 2 reality: the
   registries are created at STEP 5, so at analyze time they are ABSENT. Zero rows → no
   PASS 2; under a MEMORY-ONLY brief the return still ends with its SELECTION line
   (`scanned 0 rows / <R> registries`), the one the dispatcher's RETURN CHECK reads.

2. PASS 1 — list every entry, drift-proof, through the one reader:

       bash ~/.claude/lib/memory.sh -C <project root> index

   Run it alone: no pipe, no redirect, and no raw tool on a registry file (rtk rewrites
   those and cuts their output; it leaves this command intact). One table per registry
   file that exists (R of them), one row `| ID | date | title | status |` per entry, for
   100% of entries: rows come from the headings, and an entry IS its heading. A small
   output arrives inline. Over the Bash output limit the harness saves it to a file and
   prints the path with a 2 KB preview: Read that file from line 1 in slices of 250
   lines, each slice starting after the last line number the previous one returned,
   until a Read returns no line. A short slice is not the end (a Read can be cut by its
   own size limit) and the preview is never the scan. Do NOT read a `## Index` table (v1
   registries may still carry one; it drifted 32-40% on a mature repo; v2 has none).

3. SELECT — IDs whose title bears on $REQUEST. Judge on titles (one dense line each), not
   on bodies. Over-inclusion is SAFE: an entry that proves non-binding costs one bare ref
   in OUTPUT, not a paragraph (see DISPOSITION) — so err toward including on a dense cluster.
   A brief's `WEIGHT` names the registry to judge first and to include most widely:
   `decisions-first` → BDR (a decision may constrain or forbid the approach), then LRN;
   `blockers-first` → BLK, resolved ones included (one may name this root cause), then
   BDR. No WEIGHT → the four registries alike.

4. PASS 2 — full-read ONLY the selected entries, in one call:
   `bash ~/.claude/lib/memory.sh -C <project root> show <ID> <ID> …`. A last line
   `show: output cap reached, rerun: memory.sh show <IDs>` lists the IDs left: call
   `show` on them with the same `bash ~/.claude/lib/memory.sh -C <project root>` prefix.
   A line `show: <ID> cut at the output cap, full text in <path>` means that one entry
   alone passed the cap: Read the rest of it in that registry file (the path is relative
   to the project root).
   Recovers status / why / solution / alternatives. Unconditional for the selected set —
   see THE INVARIANT for why there is no "skip if already in context" branch.

5. DISPOSE — emit RELATED MEMORY (OUTPUT). Every surfaced ID gets a verdict.

## OUTPUT — RELATED MEMORY (disposition, not a dump)

    RELATED MEMORY (read-before):
      IN FORCE — must constrain this work (detail each — they bite):
        - BDR-026 — <title> — <how it constrains> [accepted]
        - LRN-050 — <title> — <how it applies>
      ALREADY SEEN — known cause/fix, don't re-derive (detail each):
        - BLK-009 — <title> [upstream]
      NON-BINDING — superseded / N-A, COUNTED not detailed:
        - <c> surfaced, none binding — BDR-013, LRN-022, …   (bare refs, one line)
      SELECTION: scanned <N> rows / <R> registries, last read <last ID of each> —
                 surfaced <K> = in-force <a> + seen <b> + non-binding <c>.

- Disposition rule: DETAIL what binds (IN FORCE, ALREADY SEEN); COUNT what doesn't
  (NON-BINDING) as one line + bare refs. The collective verdict still disposes each
  non-binding ID — its bare ref under "none binding" IS its disposition — but a per-entry
  paragraph on a non-binding match dilutes the in-force ones that bite. On a dense cluster
  (K up to ~14) this is what keeps the 3 that matter from drowning under 11 that don't.
- Compact even for binding ones: ID + title + one-clause bearing. Bodies were read to
  JUDGE; only the disposition persists — never paste bodies into the plan.
- a + b + c = K: every surfaced ID is accounted for. An unaccounted surfaced ID is the gap
  this prevents.
- Nothing bears → `RELATED MEMORY: none of <N> entries bears on this task`, then the
  SELECTION line with K = 0: it proves PASS 1 ran (LRN-048) and the dispatcher's RETURN
  CHECK reads it.

## THE INVARIANT — disposition, not reading

The guarantee is NOT "the agent read the memory" (an act, unverifiable after the fact).
It is "the plan disposed of every relevant prior entry" (a list, verifiable in OUTPUT).
LRN-048 one step further: the teeth are "did it STATE a verdict on each surfaced ID?",
not "did it look?".

So there is no "skip PASS 2 if already in context" branch. "Already in context" has no
deterministic oracle: self-judgment is the rejected behavioral guard (LRN-046); a session
marker records "was read", not "still present", so it false-skips after a compaction (and
is the marker cost BDR-033 priced); the agent cannot grep its own window. PASS 2 reads the
selected set unconditionally — cheap by construction — and the invariant bites on the
disposition, which holds whether a body was freshly read or recalled.

A decision WRITTEN earlier in the same conversation (ship-feature posts BDR-035, then a
bugfix runs) MUST still be surfaced and disposed as in-force: content sitting in context
is not the current flow having TREATED it as a constraint. Re-surfacing is the feature.

## HARD RULE — read-only

Touches nothing. No write, no memory mutation. Symmetric to
capitalize-commit's surgical scope (there: stage ONLY memory; here: stage NOTHING). Registry writes go through `lib/memory.sh`, never this snippet.

## ORDERING (orchestrators only)

`brainstorming` / `writing-plans` (vendored superpowers skills) are external skills — we
cannot make them read our registries. So this runs BEFORE them, pre-loading the
disposition into the plan they form. Mirror of capitalize-commit running BEFORE
`gitflow finish` (the upstream finishing-a-development-branch is not vendored): there
the memory commit must precede integration; here the memory read must precede planning.

## NO-OP / IDEMPOTENT

Empty or absent registries → silent no-op (greenfield init-project; onboard, which CREATES
memory and has none prior), except under a MEMORY-ONLY brief, whose return always ends
with the SELECTION line (`scanned 0 rows` included). Pure read → safe to run twice;
naturally idempotent.

## WHAT THIS DOES NOT DO

- Does NOT read the related CODE — the flow does that (feat STEP 0, bugfix STEP 2). Sole
  exception: ship-feature, where the analyzer subagent this runs in reads code too (Gap A).
- Does NOT decide the plan — it primes it with a disposed list of constraints.
- Does NOT write or mutate memory — read-only; capitalize (write-after) is the other bookend.
- Does NOT depend on the `## Index` table — keys off `## <PREFIX>-` headings (drift-immune).
- Does NOT skip PASS 2 on an "already in context" guess — no oracle for it; the read is cheap.
