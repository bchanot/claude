# Moments where Advisor was called, and what checks them now

| Moment | What checks it now |
|---|---|
| written plan, before the challengers | the three challengers |
| synthesis of the challenge | re-read of each rejected BLOCKER or MAJOR; confirmation challenger when the plan changed |
| inside plan-challenger, verifier, analyzer, opus code review | nothing more: each rests on its own evidence rules; escaped defects to be followed by the quality bench |
| second failure of a gate loop | nothing before the cap of 3, then the user |
| end of `/feat` and `/bugfix`, gates clean at the first pass | the gates, as before: the call was already skipped |
| end of `/feat` and `/bugfix`, gates not clean at the first pass | the gates replayed on the last diff; nobody re-reads the whole |
| end of `/ship-feature` and `/init-project` | the gates and the opus code review of the whole branch; no reading after them |
| end of `/a11y` and `/guardrails` | the gates and the scanner run again; nobody re-reads the whole |
| release gate | the release suite and the user's go; nobody re-reads the whole |
| end of `/audit-delta` and `/tour` with a fix | `/tour` audits again until clean; `/audit-delta`: the next run |
| `/hotfix` without logic (challenge skipped) | the smoke check and the security gate |
| other skills on a plan or reflect row (`/analyze`, `/refactor`, design, `/orchestrate`) | nothing, their own steps apart |
| diagnosis, commands for the user, architecture or doctrine choice outside a workflow | nothing: the user reads them |

## Measure after the merge
Two windows of the same length, at least 20 verified runs after the merge, with
`measures.sh report`: cost per run, first-pass rate, passes per run, questions,
waits. The new control apart: runs of the agent type `rejection-reviewer`, calls
of `rejections.sh`; rows per run and share upheld, read from the ledgers. A
first-pass rate that falls, or defects fixed after a merge that rise, is a loss
of quality to treat by a stronger check. No net saving is claimed before that.

## Known limits, accepted or to follow
- Counts are the main loop's own word: the script shows them, it cannot check
  them. A row added without a count can still fill the place of a counted new
  finding of the same check. Closing it needs `add` to name the finding answered.
- A security finding keeps no text: recorded twice, it cannot be seen.
- The degree of certainty of one same case varied between two runs, not its
  verdict: to measure in the quality bench (lot 5), with contradictory findings,
  missing information and partly justified rejections.
- Grouping up to five findings is provisional (user, 2026-12-31).
