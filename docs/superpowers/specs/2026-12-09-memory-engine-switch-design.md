# Memory mod engine switch — design

Contract: `.claude/tasks/contracts/2026-12-09-memory-engine-switch-0208.md`.
Follows plan 2 (memory read verbs, merged f9ed8f4, BDR-163).

## Goal

One ranking engine for the registries. The memory mod
(`mods/memory/hooks/register.ts`) ranks its prompt recall candidates with
`lib/memory.sh find` instead of its own BM25. While at it, an entry the
prompt recall already injected in a session is not injected again after a
compaction, the recall measurement restarts on the new engine, and the four
`show` / `MEM_OUT_MAX` follow-ups of plan 2 are closed.

## Decisions taken with the user (2026-12-09)

- Haiku rerank kept as is (BDR-125 amendment 2): it picks at most 2 among
  the top 30 lexical candidates, now `find`'s.
- Triggers: fresh, idle and keyword stay with their current settings. The
  repeats are stopped instead: 42 of the 94 irrelevant post-fix labels
  repeat an ID injected earlier in the same session, after a compaction.
- Measurement: a new sample. Each prompt recall record names its engine;
  `/memory-feedback` counts only the `find` records in the prompt
  precision, the triggers and the miss share, and announces the 20-ask
  floor again. No threshold value changes (BDR-100, BDR-146).
- The `show` / `MEM_OUT_MAX` follow-ups are in this run, as their own task.
- Only the ranking moves. The mod's TS parser stays: it gives the injected
  lesson (`lessonOf`), the tool channel's known-error line and
  `memory_pending`. `find` gives no entry text, and a second spawn to read
  30 entries would overrun the hook budget.

## 1. Ranking through `find` (the mod)

**Query.** The prompt text is capped, redacted (`redact`, BDR-057: the
words leave the process in an argv), capped again at `MAX_QUERY`, then cut
into content words by `tokensOf` (Unicode letter and digit runs of 2 to 40,
lowercased, function words dropped), deduplicated in order. No word is
left (the redaction ate them): no spawn, outcome `none`, `cands` 0. A
content word never starts with `-`, so no word reaches `find` as an option.

**Spawn.** `bash ~/.claude/lib/memory.sh -C <root> find --limit 100
<word>…` through `runWithin` (exit 0 within 2.5 s, else `undefined`), the
same wait `index` has today. `--limit` comes first; no `--kind` (`find`
takes one kind, the mod needs three).

**Rows.** The mod parses only the entry rows
`| ID | date | title | status | score |` with a row regex of its own,
anchored on the ID cell and the trailing score cell (`INDEX_ROW` would
misread a 5-cell row). The result is an ordered ID → status and title map,
the rank order kept. The coverage line (`scored …`) and the `no hit for:`
line are ignored.

**Candidates.** From the ranked IDs, in order: drop the kinds the mod does
not read (EVAL), the IDs whose status is closed (`isLive`, same rule as
`find`), the IDs already in the context's `seen` set, the IDs of the
session's prompt recall set (section 2), and the IDs with no entry in the
registry texts the mod read. Keep the first 30 (`MAX_CANDS`). The record's
`cands` keeps its meaning: candidates after the filters, handed to haiku.

**Titles and lessons.** The title of a candidate comes from its `find` row
(clipped to 100 like today); the lesson from `lessonOf` on the entry body
the mod read. `recallLine`, `recallBlock`, `claim`, `RECALL_CAP` and the
rerank prompt are unchanged.

**One spawn per prompt.** A recall-only prompt runs `find` and no `index`.
A prompt that only carries a milestone note runs `index` as today (the
note's error index needs the statuses of every BLK and LRN). A prompt that
needs both runs the two concurrently, so the wall time stays under one
2.5 s wait. No registry text read: no spawn at all.

**Failure.** `find` exits non-zero, times out or prints no entry row: no
recall, the prompt passes unchanged, the record says `none` with `cands` 0.
A non-zero exit or a timeout also logs one line per engine process
(`logOnce`), so a lasting failure shows in the engine log instead of
staying silent; a run with no matching entry logs nothing.

**Budget.** The worst raced waits stay at 10 000 ms, the hook budget: git
config 2.5 s, then `find` or `index` 2.5 s, then the rerank 5 s.

**Removed.** `bm25Rank`, `docOf`, `scoreOf`, the `Doc` type and the BM25
constants. `tokensOf` and `STOP_WORDS` stay (trigger floor, query words).
The tool channel (`knownLine`, `knownContext`) and `memory_pending` keep
`loadRegistries` with `index`, unchanged.

## 2. No repeat after a compaction

The state gains a per-session set of the IDs the prompt recall injected
(`recalled`). It is filled when a recall block is claimed, read by the
candidate filter, and survives a compaction. A `startup` or `clear`
context start, and the session's end (`endContext`), empty it. A
`compact` start still clears `seen` and `spent` and marks the session
fresh, so the fresh trigger still fires after a compaction, on other
entries.

The tool channel's known-error line is unchanged: it reads `seen`, which
a compaction clears, so a known error may be named again after one.

## 3. Measurement restart

**Log record.** A prompt record gains `engine: 'find'` when `find` ranked the ask (amended at the plan gate 2026-12-19: an ask with no word, no registry read or a failed `find` carries no engine, so an infrastructure failure stays out of the find sample). `isLogRecord`
accepts a record without `engine` (old) or with `engine === 'find'`; any
other value is malformed and dropped, as today. Tool records carry no
engine. A session still running the old mod code writes records without
`engine`; they count as old engine.

**labels.tsv.** A 13th column, `engine`, after `cause`: `find` or empty.
`fromLine` reads a 12-column line as an old-engine row (engine empty) and
a 13-column line as is; both header lines are skipped. `appendRows` writes
13 columns; a file created before the change keeps its 12-column header,
nothing rewrites it.

**Metrics.** The post-fix predicate becomes `engine === 'find'` (it was
the `GATE1_FIX_AT` date). Prompt precision, the per-trigger table, the
miss share and the 20-ask floor (`postAsks`) read only those rows. The
tool channel, the gate clock, `noisy` and `promote` read every row, as
today.

**FEEDBACK.md.** The line keeps its wording, only the parenthesis
changes: `Post-fix prompt asks: k/20 (find engine), pre-fix entries
excluded: N`.

**State.** `state.json` gains `findAt`, the time the `find` floor was
first crossed; that run prints `NEW: post-fix prompt sample reached (find
engine, k/20 asks)`, so STEP 6 of `/memory-feedback`, keyed on
`NEW: post-fix prompt sample reached`, fires again. `postFixAt` is kept as
read, untouched. `closed` needs `promptAt`, `toolAt` and `findAt`.

**Thresholds.** No value in `lib/memory-feedback/thresholds.ts` changes.
`GATE1_FIX_AT`, read by nothing once the predicate moves, is removed; the
tests that used it as their clock base get their own constant.

## 4. `show` and `MEM_OUT_MAX` (`lib/memory.sh`)

The four items of the TODO line of 2026-12-08, each with its repro as test.

1. **Reserve.** `show` prints entries while they fit in `MEM_OUT_MAX -
   1600` characters, like `find` (300) and `since` (400): the rerun line
   (at most about 1480 characters) and the cut line (about 80) then fit
   under the cap. A first entry too large for the room is cut to it. At a
   cap of 1600 or less there is no room: `show` prints only its cut and
   rerun lines. The existing `show` tests add 1600 to their caps (200
   becomes 1800) and keep their expected output.
2. **Order.** The rerun line takes the remaining IDs in argument order and
   stops at the first one that does not fit its 1400 characters; it counts
   the rest (`(+N more IDs after these)`), never appends a shorter ID found
   later.
3. **Locals.** The rerun line is shaped by a small awk helper (order kept,
   stop at first overflow, count the rest); `memory_show` drops `more` and
   is back to 5 locals.
4. **Validation.** `MEM_OUT_MAX` must be a whole number of 1 to 7 digits,
   no leading zero (`28k`, `-5`, `0` are refused; an empty value keeps
   meaning the default, 28000). `show`, `find` and `since` refuse with one stderr line naming
   the variable and the expected form, rc 2, before printing anything;
   today `28k` kills `show` mid-output (`integer expected`, rc 1). Small
   values stay valid: the tests use caps from 100 to 560 to cut tiny
   fixtures. Write verbs, `index` and `check` ignore the variable. The mod
   passes no `MEM_OUT_MAX`: an invalid value in the user's environment
   fails `find`, which section 1 turns into no recall and one logged line.

The header comment, README, USAGE and CHANGELOG say "at most MEM_OUT_MAX"
for every read verb; after item 1 that is true for `show` at any cap over
1600, the default included.

## 5. Docs and citers

Every citer of the recall engine, the triggers or the post-fix sample says
what the code does: README, USAGE, ARCHITECTURE, CHANGELOG, the mod's
manifest description, `skills/memory-feedback/SKILL.md` and
`skills/prune-memory/SKILL.md` where they name the mod's BM25 or the
post-fix date. The plan greps them (`bm25`, `BM25`, `post-fix`,
`GATE1_FIX_AT`, `MEM_OUT_MAX`) and patches them in the commit that changes
the behavior.

## 6. Tests

- `register.test.ts` (run by `claude plugin test` in
  `lib/tests/mods.test.sh`, contract criterion 9): the mock answers a
  `find` argv and an `index` argv with their own stdout. Pins: the `find`
  argv (`--limit 100` first, redacted words, no `--kind`); one spawn on a
  recall-only prompt; two concurrent spawns when a note is due (amended
  before the merge 2026-12-21, user: not pinned; FN2 proves both spawns
  run, not that they overlap, so a serial regression stays green and
  doubles the worst wait from 2.5 s to 5 s; a TODO line tracks it); candidate
  order from the rows; EVAL, closed, seen and recalled IDs filtered; a
  failing or late `find` gives `none`, `cands` 0, one log line, the prompt
  unchanged; no injected ID comes back after a `compact` start, one does
  after a `clear` start; `engine: 'find'` on prompt records,
  `isLogRecord` on old and new shapes and a bad engine value.
- `lib/memory-feedback` tests (bun, contract criterion 6): 12- and
  13-column lines, both headers, the `find` predicate, the FEEDBACK line,
  `findAt` and its NEW line, `closed`.
- `lib/tests/memory.test.sh`: the four `show` / `MEM_OUT_MAX` repros, run
  under `make test` (bash and awk only, no bun, LRN-271).

## Not measured before the merge

- Candidate quality of `find` against the old ranking: the 22-prompt set
  behind BDR-125 amendment 2 is gone. The first figure comes from the next
  `/memory-feedback` run on `find` records.
- macOS awk (BWK) has never run `find`. Before relying on recall there:
  `bash ~/.claude/lib/memory.sh find test` on the Mac.
- The working-tree mod is live in every session once its code is written
  (LRN-212): the run verifies through `make test`, not live recall.

## Rejected

- `find` then `show` for the candidates' text: two spawns, over the budget.
- A lesson column in `find`'s rows: duplicates `lessonOf` in awk.
- A date cutoff instead of the `engine` field: a session left open keeps
  the old code and would pollute the new sample.
- Dropping or tightening the keyword or idle trigger now: the dominant
  session skews the counts; the new sample decides.

## Out of scope

Registry diet, plan 3, plan 1 run 3, a `memory_search` tool, the two
"minors kept" of plan 2 (`no hit for:` line, merge order in `since`).
