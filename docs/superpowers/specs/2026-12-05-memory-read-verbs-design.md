# Memory read verbs — design

Contract: `.claude/tasks/contracts/2026-12-05-memory-read-verbs-1953.md`.
Source plan: `.claude/tasks/plans/2026-12-03-config-audit-plans.md`, plan 2.

## Goal

Reading the registries is faithful and cheap, inside and outside skills.
Today a raw `grep` of `.claude/memory/*.md` is rewritten by rtk and cut at
50 results per file, and `memory.sh index` prints 73 KB, over the 30 KB a
Bash result may carry. This run adds three read verbs to `lib/memory.sh`,
moves the pre-plan scan out of the main loop, points the doctrine at the
verbs, and makes the session digest skip parked TODO items.

## Decisions taken with the user (2026-12-05)

- One ranking engine: the mod switches to `memory.sh find` in a later run.
  This run ships `find` with rows the mod can consume. The mod is untouched.
- Recall triggers (keyword, idle): decided with that engine switch.
- Parked rule: an unchecked item whose text starts with `parked`.
- `/feat` and `/bugfix` dispatch the analyzer for the memory scan, as
  defined (opus), accepted cost; keep the scan as cheap as it can be.
- `find` live set: every entry except `superseded` and `deprecated`;
  resolved blockers and evals are included.

## 1. Read verbs (`lib/memory.sh`)

Common rules. Each verb takes the optional leading `-C <dir>`. Arguments
are validated before use (ID shape, kind, integer limit, ISO date); a bad
argument is rc 2 with one stderr line that names the fault. Free text
reaches awk through ENVIRON. Output stays under one shared cap, 28 000
characters (an awk that counts bytes cuts earlier), margin under the 30 KB
Bash limit; a cut is never silent: the last line says what was left
out and gives the command that prints it (`show`, `since`; `find` has no
paging and marks its cut on its coverage line, see below). A failure
inside a verb (awk, `git log`) is one stderr line, never a silent zero.
Portable code: bash 3.2,
BWK/mawk awk, pinned `/usr/bin/grep` (BDR-110). The entry parser is the
existing fence-aware awk (`_MEM_AWK`), the row source is `_mem_index_rows`.

### `show <ID>...`

Prints each named entry in full, heading to the line before the next entry
heading, in argument order, a duplicate once. Unknown ID: one stderr line,
the other entries still print, final rc 1. Cap: the entry that would pass
the cap is not printed; one trailing line `show: output cap reached,
rerun: memory.sh show <remaining IDs>`, the IDs listed up to 1400
characters and the others counted: ` (+<N> more IDs after these)`. IDs
after the cap are not looked up. A single entry larger than
the cap (none today, largest 13 KB) prints cut on a line boundary with a
line naming its registry file.

### `find <word>... [--kind <kind>] [--limit <n>]`

Ranks live entries against the words. Default limit 10, range 1 to 100.

- Terms: the arguments lowercased and split into runs of ASCII letters,
  digits and non-ASCII bytes, 2 characters or more, made unique. No stop
  list: the caller picks keywords.
- Documents: every entry of the selected registries whose status word is
  not `superseded` or `deprecated`. Text scored: the title twice, then the
  whole body (its lesson field included).
- Score: BM25, k1 1.2, b 0.75, idf `ln(1 + (N - df + 0.5) / (df + 0.5))`,
  a sum over terms (OR). Ties: registry order, then ID number.
- One awk run reads every registry: each file starts clean, so an open
  fence or a prose preamble never reaches the next file, and an ID listed
  twice (v1 tolerates it) counts once.
- Output: index rows with one more cell, best first:
  `| ID | date | title | status | score |`, then
  `scored <S>/<L> live (<C> closed skipped), <M> matched, top <K> shown`,
  then `no hit for: <terms>` when a term matches no document, the terms
  listed up to 300 characters and the others counted: ` (+<N> more)`.
- Cut: the row that would pass the cap is not printed and the coverage
  line ends with ` (output cap)`. No paging exists, so no rerun command:
  narrow with `--kind` or fewer words. The `no hit for` line may follow.
  Unreachable in practice (100 rows print about 13 KB here).
- An awk failure other than "no searchable word" is rc 2 with
  `memory: find: ranking failed` on stderr.
  `L` and `C` come from the index rows, `S` from the scoring pass: a gap
  between them shows a parse hole.
- No match is rc 0 with the two trailing lines. A registry that cannot be
  read follows `index`: named on stderr and skipped without `--kind`, rc 2
  with it.
- No claim of rank parity with the mod: portable awk lowercases ASCII only
  and a parity test needs bun, which is off make's PATH.

EVAL-062 inputs. The `overlap` miss (shared words, entry not handed back)
is answered by scoring every live entry and printing ten rows instead of
two picks. The `no-overlap` miss is not solvable by a lexical score: the
`no hit for` line tells the caller which words exist nowhere and adds
`(entries are English: try other words, or since <date>)`; `since` reaches
same-day entries without any shared word.

### `since <YYYY-MM-DD> [--until <YYYY-MM-DD>]`

A day-by-day timeline of the window, both bounds included, `--until`
defaulting to today (`MEMORY_DATE` honoured). `since` later than `until`
is rc 2.

- Journal: the lines under each `## YYYY-MM-DD` heading of the window; a
  `###` sub-heading is a line of its day, a `#` or `##` heading closes it.
- Entries: the index rows of the four registries, any status, whose date
  is in the window.
- Merges: `git log --merges --first-parent` on `develop` and `main` when
  they exist, else on `HEAD`, bounded by explicit times (`T00:00:00`,
  `T23:59:59`, LRN-283), commit date in local time. Not a git repository:
  one line says so, the rest prints. `git log` failing inside a repository:
  one stderr line `memory: since: git log failed on <refs>, merges not
  listed`, the rest prints.
- Output: one block per day that has content, oldest first, a `## <date>`
  line then journal bullets, entry rows, `merge <sha> <subject>` lines.
  Last line: `since <d>..<u>: <J> journal lines, <E> entries, <M> merges
  on <refs read>; <U> undated entries not placed`.
- Cap: nothing is shortened. The block that would pass the cap is not
  printed and the last line adds `cut before <day>, rerun: memory.sh since
  <day> --until <u>`. A single day over the cap prints cut on a line
  boundary, with the count of lines shown and where the rest is
  (`journal.md`, `memory.sh index`, `git log --merges`).

### rtk

`bash <path>/memory.sh <verb> ...` is not rewritten by the rtk hook. The
test runs the hook with the installed rtk and pairs the absence with a
positive control (a raw `grep` of a registry is rewritten). rtk absent:
the case prints a loud skip.

## 2. Pre-plan scan (`lib/analyze-before-plan.md`, PASS 1)

The full heading scan and the disposition contract stay (BDR-035). What
changes is where and how it reads.

- Where: always in an analyzer sub-agent, never in the main loop.
  ship-feature keeps its single dispatch (code and memory). A main-loop
  flow (`/feat` STEP 0.6, `/bugfix` STEP 2.5, `/analyze` outside DEBUG
  MODE) dispatches one analyzer with a memory-only brief defined once in
  this file: request, weight (decisions-first for `/feat`, blockers-first
  for `/bugfix`, none for `/analyze`), project root. `agents/analyzer.md`
  holds what the analyzer does with it: no code
  analysis, output RELATED MEMORY and the `ADVISOR:` line only. No registry
  file under `.claude/memory/`: no dispatch. DEBUG MODE (ship-feature STEP
  4b, `/analyze` on an error): no scan.
- Return check: the dispatcher requires a `SELECTION: scanned <N> rows /
  <R> registries` line with R at least 1. Absent: one fresh re-dispatch,
  then stop and tell the user `memory scan failed`. A flow never writes
  "none bears" on its own.
- How: `bash ~/.claude/lib/memory.sh index` alone, no pipe, no redirect.
  Inline output is read as is. Over the Bash limit the harness saves it to
  a file and names the path: the agent Reads that file from line 1 in
  slices of 250 lines until a Read returns no line (a short slice is not
  the end). Probed on 2026-12-05: a sub-agent reads the 73 KB index to the
  last ID of each registry in three slices.
- PASS 2: one `memory.sh show <ID> <ID> ...` for the selected entries.
- Coverage: the SELECTION line gives the row count, the registry count and
  the last ID read in each registry.
- No raw `grep`, `cat` or `head` of a registry remains in `lib/`,
  `agents/` or `skills/` prose; a test locks it with a positive control.
  `/capitalize` STEP 2 dedups through `find`, `show` and `since`.
- `/hotfix` optional glance: `bash ~/.claude/lib/memory.sh index blocker`
  (complete, 6.5 KB here).
- The "no subagent, stay-light" and "reader = planner" sentences of the
  lib, `/feat` and `/bugfix` are rewritten; their teeth stay (disposition
  in the plan, `PRIOR:` line in the diagnosis).

Cost levers kept in this run: memory-only brief, one `index` call, the
fewest Read slices, one `show` call, no dispatch without registries.

## 3. Doctrine (`CLAUDE.global.md`, Session start)

Point 2, same line count (the file sits at its 320-line limit):

    2. Registries (`.claude/memory/`) and `.claude/tasks/TODO.md`: read on need.
       Past work or choice asked → `bash ~/.claude/lib/memory.sh since|find|show`
       before git; planning flows scan per `~/.claude/lib/analyze-before-plan.md`.

Point 1 gains the parked mention, same line count. A test locks the new
sentence and the line limit. README, USAGE and ARCHITECTURE document the
three verbs; CHANGELOG gets one entry.

## 4. Session digest (`hooks/session-start.sh`)

`_digest_todo` skips an unchecked top-level item whose text starts with
`parked` (any case, followed by a non-letter), under `Actionable` and in
the fallback. Citers patched in the same commit: Session start point 1,
README, USAGE, the TODO seeds of init-project, capitalize and onboard.
This repo's TODO: the current open items move to the top of
`### Actionable`.

## 5. Tests (through `make test suite=...`)

- `lib/tests/memory.test.sh`: `show` (order, unknown ID, cap and rerun
  line), `find` (ranking on a fixture, live set, `--kind`, `--limit`,
  coverage line, `no hit for`, cap, bad arguments, nothing leaking from
  one registry file into the next), `since` (bounds included, invalid and
  reversed dates, undated count, merges with and without `develop`,
  outside git, cap and rerun line); the core of the three verbs again
  under mawk.
- `lib/tests/session-digest.test.sh`: parked skipped in the section and in
  the fallback, `parking` and an indented item not affected.
- `lib/tests/rtk-rewrite.test.sh`: the rtk case above.
- Doctrine locks: the Session start sentence, the 320 lines, no raw
  registry read in prose.

## Out of scope

- The mod calling `memory.sh find`, and the recall triggers: next run.
- Registry diet raised by the user on 2026-12-05 (long and short term
  tiers or an archive the scan skips, `/prune-memory` review, TODO history
  compaction, a size nudge): its own run. `/prune-memory` today never
  removes a row, so pruning with it does not shrink the scan.
- The advisor call inside a memory-only analyzer dispatch: unchanged
  (doctrine), a lever to measure later.
- faunosteo step 1, a `memory_search` tool in the mod, plan 3, plan 1 run 3.

## Risks

- The spooled-file read depends on harness behaviour (probed, not owned).
  A harness that cuts without saving would shorten the scan: the last-ID
  coverage line makes that visible.
- `first-parent` on `develop` lists back-merges from `main` too: real
  integration events, few.
- `lib/memory.sh` grows by three verbs in one file, by its own layout.
