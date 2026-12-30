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

1. **Count**, for each check that returned at least one major finding:
   `bash ~/.claude/lib/rejections.sh count <ledger> <check> <returned>
   <changed>`. Check: the agent, then its lens (`plan-challenger/robustness`),
   or `plan-challenger` for the three together. Changed: closed by a change.
2. **Write** each rejection to its own file in the session's temporary
   directory, with the Write tool, never through the shell: `FINDING:` in the
   agent's own words, `REASON:`, `PROOF:` (a file and line, a command and its
   output, or the user's words). No proof → it is not rejected, fix it. Then
   `rejections.sh add <ledger> <check> <grade> security|ordinary <file>`.
3. **Send**: `rejections.sh send <ledger> <Rn>...`. Up to five independent
   findings of one check go together. A security finding goes alone, and so
   do findings that depend on each other. rc 3 = two re-reads were used: these
   rows go to the user.
4. **Dispatch** one fresh agent, nothing else in its brief. Never the ledger:
   it holds the other rows and their verdicts.

   ```
   Agent(subagent_type="rejection-reviewer", description="re-read <rows>", prompt="""
     R1: <grade> | <check> | <absolute path of its text file>
     R2: ...
     CONTRACT: <path | none>
     SUBJECT: <plan path | git range | file list>
   """)
   ```
5. **Record**: write its report to a file as it came, then `rejections.sh
   record <ledger> <n> <file>` (`none` when the agent died).

   | Verdict | What follows |
   |---|---|
   | confirmed | closed. A BLOCKER or a security finding still goes to the user, with the verdict: the main loop never closes those alone |
   | upheld | fixed, then checked like any fix; `rejections.sh close <ledger> <Rn> fixed <commit or plan section>`. The main loop cannot reject it again |
   | undecidable | the user decides |

   The user's answer: `rejections.sh close <ledger> <Rn> keep|fix <user,
   date>`, their words in the contract. `fix` leaves the row open until fixed.
6. **Check**: `rejections.sh check <ledger>` says CLEAR before the caller's
   next step. OPEN(n) names what each row waits for, and a `count:` line each
   check whose count is off; MISSING, no ledger at that path.
   No major finding was returned → no ledger, nothing to check. Rows that wait
   for the user are asked together at the run's next stop, never past DONE.

## BOUNDS

One re-read per finding, never two. Two re-reads per run (one lot of
/orchestrate is one run), then the user decides. A report without its `PROOF:`
line, or a row without one clear verdict, is a failure: `record` prints RETRY,
one fresh agent takes the rows left; at the second failure they are upheld. A
`NEW:` line joins the findings of the check under way and follows its rule.
Grouping is provisional (user, 2026-12-28): it stays only if the quality bench
gives the same verdicts one by one.

No user to ask (a run inside a sub-agent, headless): hand the open rows back
to the dispatcher in the report. A run with an open row is not complete.

## WHAT THE USER READS

The `Rejected (re-read): …` line that `check` prints, pasted as it is in the
summary the caller shows, with the reason of each verdict. No major finding
set aside → `none`.
