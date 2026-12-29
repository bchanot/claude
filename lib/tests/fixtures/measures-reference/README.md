# Synthetic reference of the measures

It proves that extraction and computation of `lib/measures` give, on dummy records, the indicators that other programs give.
It does not prove that the private figures of the first measure (lot 1) are right.

- `build.py <home>` writes the dummy transcripts under `<home>/.claude/projects/`, always the same bytes.
- `expected.json` was computed on those files by the lot 1 programs, not by the code under test, on 2026-12-29.
- `lib/tests/measures_reference_test.py` (run by `measures.test.sh`) compares both windows, relative tolerance 2e-6.
  `requetes_sans_prix` has no lot 1 counterpart and is expected to be 0.
- A change of a record in `build.py` makes `expected.json` stale. It cannot be recomputed from this repository, since the
  lot 1 programs are private.

## Not covered

- Unknown models, fast mode and the other price rows: covered by the other tests (`measures_test.py`), not by this reference.
- Sessions under a temporary folder: their requests and tools are left out. Routed phases, compactions and reports of such a
  session are not covered by this reference.

## What can no longer be checked

- The lot 1 reference (82 indicators: 41 over two periods, cut-off 28 December 2026) is private and stays on the machine it was
  made on. Its check is local, made by the main loop, and accepted by the user as such; no independent reader can repeat it.
- The computation can still be repeated there in full, from the stored rows of the reference: 82 of 82 identical on
  29 December 2026.
- The extraction can only be repeated for transcripts still on disk. The first check, on 28 December, was identical, one
  session being already gone. The native sweep (7 days) then took more files: about 95 % of the requests and 94 % of the
  tool calls of the first check could still be read again the next day, all identical. This part shrinks every day and
  ends when the sweep has taken every session of the period.
- One known difference, explained: one agent and two events more, a sub-agent started before the cut-off whose requests all
  ended after it. No indicator changes.
- A session already swept is lost for good: its stored rows remain, their extraction can no longer be checked.
