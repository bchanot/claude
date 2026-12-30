# Case study: verification loops of lots 3 and 4

For the lots on autonomy, on writing contracts (8, 9) and on capacity (12). Asked by the user on 2026-12-28 and 29. Figures updated at the end of the closing round.

## What happened
1. A criterion nobody independent could check: « gives back the frozen indicators », on private data (L4, 1). Seen at the first conformity pass, closed at the fourth by synthetic data whose expected values come from another program.
2. Absolute criteria: « an individual timestamp is refused » (L4, 6), « what it lets through is listed » (L3, 15). Each fresh verifier found one more form: 4 passes for L4, 2 for L3. A list of categories did not bound them either: a verifier generates variants of each category. Only exact notations read from the page by a test do.
3. Requirements that grew during the checks: L3's fix notes went from 25 to 41 lines while the executor worked, 3 of the 16 added lines were withdrawn, and 3 defects of the next review came from lines of that round.
4. A rule written by the orchestrator during the last round of L4 (short form of a client's name), shared by both lots and copied before any review, gave both Important findings of the final review.
5. A global rate hid a hole: 211 of 229 looked good while client names written in part were set aside as invalid. By kind: 6 of 22.
6. Lots 2, 3 and 4 waited for decisions at the same time while lot 20 stood idle for a night.

## Baseline
| | L3 | L4 |
|---|---|---|
| criteria at the plan's approval | 14 | 16 |
| added or split afterwards | 3 (15, 16, 17) | 3 (17, 18, 1 in two) |
| reworded afterwards | 3 (4, 7, 15) | 3 (1, 6 twice, 10 twice) |
| conformity passes, closing round included | 3 | 5 |
| agents after the first pass of the gates, closing round included | 9 (and 1 for the shared rule) | 15 |
| their working time | 145 min | 200 min |
| defects made by corrections of the round itself | 3 | 2 |

Important defects these cycles did find, all older than the round that found them:
- L3: private files outside every repository were not counted; the environment of a repository switched the hook off in silence; a client file named in a prompt of several lines passed.
- L4: an IBAN beside its bank code passed; client folders were left out in silence; the installed gitleaks does not know Anthropic keys (every repository of the machine).

So the cycles were worth having; their number was not. The share of findings that were variants of a class already known, against new defects, is the figure to follow.

The closing round, on lists closed at dispatch, one campaign each: every code point asked was done. What was left on both sides was the page: sentences wider than the code, 4 on one, 6 on the other. The last security pass of L3 still found two ways round the control (an extra key in the call, `$PWD/..`): reading commands is a list of forms and has no end; an authorisation needs an allowlist.
Two corrections were still sent during the round, both on a defect of the point itself (one came from the note, one from the first version of the fix).

## Reference for lots 8, 9, 12 and 13 (user, 2026-12-30)
24 agents and 345 minutes of rework, both lots together. Four quantities, never added or taken for one another:

| Quantity | Definition | Reference |
|---|---|---|
| cumulated agent time | sum of the time of each agent, parallel ones counted each | 345 min |
| real duration of the work | from the end of the first gate pass to the end of the closing round, clock time | kept privately |
| waiting time | the part of the real duration with no agent running: decisions, night, other lots | kept privately; most of the duration |
| tokens | new, read from cache and produced, told apart; the size of a context is no cost | kept privately |

345 min comes from the agents' notifications. From the first to the last request of each agent the same set gives less (their start and their end are left out): a later comparison uses one source for both sides.

## To measure in later lots
| Measure | How |
|---|---|
| criteria added after validation | entries `[gated]` and `CHANGED:` of a contract dated after its approval |
| corrections caused by these additions | each fix line names the criterion or the finding that asked for it |
| extra verification cycles | passes beyond the first, by gate, from the ledger |
| their cost and duration | agents dispatched after the first pass: working time, tokens by request (the size of the context is no cost) |
| important defects found by them | findings Critical or Important of a pass that existed before the round, apart from variants of a known class and from defects of the round |

## Ideas to weigh, not decided
- At the contract, each criterion says who can check it, on what data, and what bounds it (a list, a count, an example); an absolute word (« every », « any », « never ») without a bound is sent back.
- A fix brief is closed at dispatch; a finding made during the round goes to the next one or to a follow-up, unless it is a defect the round itself made.
- A finding is first classed: blocks the merge, blocks the activation, to plan, accepted limit.
- Whatever two lots share is reviewed before it is copied.
