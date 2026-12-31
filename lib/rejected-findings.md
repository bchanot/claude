# Rejected findings: one independent re-read

Shared include, for the main loop of any workflow. The main loop commissioned
the work, so it may not set a major finding aside alone: it writes why, then a
fresh agent re-reads, once. `lib/rejections.sh` keeps the trace and the bounds.

## WHAT COUNTS

- **Major**: the grade the checking agent gave (BLOCKER, MAJOR, CRITICAL,
  Important), never one the main loop lowered.
- **Rejected**: any answer other than a fix. Refused, deferred, called out of
  scope, downgraded, parked: all the same.
- **Not a rejection**: a finding closed by a named change to the plan or the
  code, even another change than the one it proposed.
- **Never rejected here**: a gap of GATE 1 or a BLOCKING item of GATE 2
  (`lib/verify-secure-loop.md` § DONE). It is fixed, or the user decides.
- **Already the user's**: a point a rule hands to the user as it stands (a
  finding deferred by the confirmation challenge, an ABANDON, an
  UNVERIFIABLE, a scope exception, a row left `open` in an audit report). The
  user answers, nothing is re-read.
- **Not a finding yet**: a raw scanner hit. /guardrails, /a11y and /tour sort
  theirs in their report, each false positive with its reason.

## PROCEDURE

One ledger per run, `.claude/tasks/rejections/<date>-<slug>-<HHMM>.md`, the
slug of the run's contract or plan. As soon as the run has a contract, its
header carries `- rejections: <path>`: a path found again by guess would hide
the open rows. It is committed like the plan file of the same step. The text
of a security finding never reaches the ledger. The script keeps nothing of
it, so it cannot see the same one recorded twice.

1. **Write** each rejection to its own file in the session's temporary
   directory, with the Write tool, never through the shell: `FINDING:` in the
   agent's own words, `REASON:`, `PROOF:` (a file and line, a command and its
   output, or the user's words). No proof → it is not rejected, fix it.
2. **Add** each one: `bash ~/.claude/lib/rejections.sh add <ledger> <check>
   <grade> security|ordinary <file>`. Check: the agent, then its lens
   (`plan-challenger/robustness`), or `plan-challenger` for the three together.
3. **Count**, once the rejections are written, for each check that returned at
   least one major finding, those without a rejection too:
   `rejections.sh count <ledger> <check> <returned> <changed>`, where
   returned = closed by a change + rows written. A finding fixed for want of a
   proof is changed. Not counted: a finding handed to the user as it stands
   (§ WHAT COUNTS), a repeat of a row already written. Counts add up: a later
   pass of the same check gives its own figures, not the total.
4. **Send**: `rejections.sh send <ledger> <Rn>...`. Up to five independent
   findings of one check go together. A security finding goes alone, and so
   do findings that depend on each other. rc 3 = two re-reads were used: these
   rows go to the user.
5. **Dispatch** one fresh agent, nothing else in its brief. Never the ledger:
   it holds the other rows and their verdicts. Neither a re-read nor a code
   review reads one: `SUBJECT` leaves `.claude/tasks/rejections/` out, and so
   does the range given to a code review.

   ```
   Agent(subagent_type="rejection-reviewer", description="re-read <rows>", prompt="""
     R1: <grade> | <check> | <absolute path of its text file>
     R2: ...
     CONTRACT: <path | none>
     SUBJECT: <plan path | git range | file list>
   """)
   ```
6. **Record**: write its report to a file as it came, then `rejections.sh
   record <ledger> <n> <file>` (`none` when the agent died). It keeps, row by
   row, the verdict, its reason and its certainty (`high`, `medium`, `low`,
   else `not given`); of a security finding, the verdict and the certainty.
   `record` refuses while a row of that check is not counted ("count first"):
   a `NEW:` finding would fill its place and nothing would show.
   A line of the report it cannot read is printed as `UNREAD: …` and kept
   nowhere: read it, a major finding in it follows this whole procedure.

   | Verdict | What follows |
   |---|---|
   | confirmed | closed. A BLOCKER or a security finding still goes to the user, with the verdict: the main loop never closes those alone |
   | upheld | fixed, then checked like any fix; `rejections.sh close <ledger> <Rn> fixed <commit or plan section>`. The main loop cannot reject it again |
   | undecidable | the user decides |

   The user's answer: `rejections.sh close <ledger> <Rn> keep|fix <user date>`
   (`user 2027-01-05`), their words in the contract. `fix` leaves the row open
   until fixed. A reference is one plain line, without comma, quote or `$`.
   A `NEW:` line it prints is a major finding of that check, its grade the
   agent's (`grade not given` → major). `record` has already counted it as
   returned, and nothing keeps its text: note it at once. It is closed by
   - a change: `count <ledger> <check> 0 1`;
   - a rejection: steps 1, 2 and 4, no count;
   - the user or an earlier row, when it goes to the user as it stands or
     repeats one: `count <ledger> <check> 0 0 1`, one left out, which `check`
     shows. Same for a `NEW:` line
     reported again by the second agent after it was closed, for
     a line that says there is none, and for a count typed too high. Never
     used for another reason.
7. **Check**: `rejections.sh check <ledger>` says CLEAR before the caller's
   next step. OPEN(n) names what each row waits for, and a `count:` line each
   check whose count is off (above 0, findings not closed yet; below 0, rows
   never counted as returned); MISSING, no ledger at that path.
   No major finding was returned → no ledger, nothing to check. Rows that wait
   for the user are asked together at the run's next stop, never past DONE.

## BOUNDS

One re-read per finding, never two. Two re-reads per run (one lot of
/orchestrate is one run), then the user decides. A report without its `PROOF:`
line, or a row without one clear verdict and its reason, is a failure: `record`
prints RETRY, one fresh agent takes the rows left; at the second failure they
are upheld. A reason that goes on over a second line is a failure too: it may be
cut. A certainty left out is none. A `NEW:` line follows the same rule as any
finding of the check it came with. Grouping is provisional (user, 2026-12-28):
it stays only if the quality bench gives the same verdicts one by one.

No user to ask (a run inside a sub-agent, headless): hand the open rows back
to the dispatcher in the report. A run with an open row is not complete.

## WHAT THE USER READS

What `check` prints, pasted as it is where the caller's summary says
`Rejected (re-read)`: one line per row, each with
its own verdict, its reason and its certainty, then how it ended or what it
waits for. No major finding set aside → `none`. Rows are never merged, and a
verdict is never replaced by the ending. Then one `counted:` line per check: a
check that returned a major finding and has none was never counted.
