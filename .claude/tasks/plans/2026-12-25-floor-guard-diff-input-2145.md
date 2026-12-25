# floor-guard: the diff it reads is shaped by the repository, and a carriage return cuts a line

## DIAGNOSIS

BUG: on some branches `lib/floor-guard.sh` prints `clean` while the branch
adds a skipped test, a silenced checker, a dropped assertion.

ROOT CAUSE, two independent ones, both older than `/orchestrate`:

1. `git diff` is a display command. Its text depends on what the branch or the
   machine says: `.gitattributes` (`-diff`, `binary`, `diff=<driver>`), a NUL
   byte in the first 8000 bytes, `diff.external`, a driver's `textconv`,
   `command` or `binary`, `color.ui` / `color.diff` = `always`,
   `diff.relative`, `diff.renames=copies`, `diff.ignoreSubmodules` or `ignore = all` in
   `.gitmodules`. Each one replaces the added lines by nothing, by
   `Binary files differ`, or by lines that no longer start with `+`. Others
   only spoil the report (prefixes, line numbers). `_diff` and `_new_diff`
   pin `core.quotePath` and nothing else.
2. `main()` opens the diff in Python text mode with universal newlines: a
   `\r` inside an added line becomes a line end. What follows it no longer
   starts with `+`, so it is dropped, or it is read as a header
   (`diff --git`, `+++ b/<other name>`).

EVIDENCE: security review of 2026-12-25 (TODO, `### Actionable`, two MEDIUM
lines); code read at `_diff`, `_new_diff`, `main`; `hooks/code-limits.sh:42`
and `lib/memory.sh:624` already pin part of these options for the same
reason. Red-first tests are step 1.

BLAST RADIUS: every GATE 1 (`agents/verifier.md` STEP 3) of `/feat`, `/bugfix`,
`/ship-feature`, and `/orchestrate`'s `integrate.md` steps. Same command line,
same output format, same return codes (0, 2, 3).

## FIX PLAN

### Step 1: tests first (`lib/tests/floor-guard.test.sh`)

New sections, same helpers (`mk_repo`, `check_kind`), settings written with
`git -C "$d" config diff.…` in the throwaway repository only. Unless said
otherwise a case adds the same skipped test and asserts rc 2 and the exact
`FLOOR SKIP <path>:<line>`.

Must flip, red on the script of the run base, green on the new one:

- `SHAPE_ATTR_NODIFF`, `SHAPE_ATTR_BINARY`: `*.test.js -diff` / `binary`;
  `SHAPE_ATTR_NEW`: the same on a new, never added file.
- `SHAPE_NUL_TRACKED`, `SHAPE_NUL_NEW`; `SHAPE_BIG_FILE`
  (`core.bigFileThreshold=1`).
- `SHAPE_EXTERNAL`, `SHAPE_ENV_EXTERNAL` (`GIT_EXTERNAL_DIFF` on the call),
  `SHAPE_TEXTCONV`, `SHAPE_COMMAND`, `SHAPE_DRIVER_BINARY`.
- `SHAPE_COLOR`, `SHAPE_COLOR_NEW`; `SHAPE_RELATIVE` (run from `src/`).
- `SHAPE_COPIES`: `diff.renames=copies`, a new test file copied from a file
  changed in the same diff, the skipped test in the copied lines.
- `SHAPE_SUBMODULE`: `diff.ignoreSubmodules=all`, a submodule under a test
  path removed → `FLOOR DELETED_TEST`.
- Report only: `SHAPE_PREFIX` (`diff.mnemonicPrefix`, exact path),
  `SHAPE_LINE_NO` (`diff.interHunkContext=50`) and `SHAPE_ENV_OPTS`
  (`GIT_DIFF_OPTS=-u3`), exact line number.
- `CR_AFTER_WAIVER`: `// floor-guard: allow x\r<skipped test>` is FLOOR, not
  WAIVED: JavaScript ends a comment at `\r`.
- `CR_THEN_SKIP`, `CR_FORGED_HEADER`, `CR_NEW_FILE`, `CR_HEADING` (the `\r`
  stands in the function name git copies after `@@`).
- `CR_PLUS_PLUS`: `++i;\r<skipped test>`; `PLUS_PLUS`: a line starting with
  `++` that holds the skipped test itself; `MINUS_MINUS`: removed assertion
  lines starting with `--` count in ASSERT_DROP.
- `CR_THRESHOLD`: `x: 1,\rlines: 60,` replacing `lines: 80,`.
- `CR_WAIVED_THRESHOLD`: `lines: 79, // floor-guard: allow x\rlines: 10,`
  replacing `lines: 80,` is FLOOR on 10: a waived hit hides no unwaived one.
- `SNIPPET_CONTROL`: an escape character, a NUL, a U+009B in a reported line
  come out as text.
- `BINARY_REBUILT`: a binary under a test path that holds assertion words, now
  fewer: ASSERT_DROP. The known new false alarm, frozen so that it is no
  surprise.

Must stay, green on both scripts: every older test; `KEEP_LS_CATCH` (an empty
catch split by U+2028 is a STUB); `CRLF_CLEAN` (a CRLF file
gains one plain assertion); `CRLF_WAIVED` (waiver at the end of a CRLF line);
`KNOWN_GAP_ENCODING` (`working-tree-encoding=UTF-16LE` on an ASCII test file:
still clean today and after, a labelled hole, see the limits);
`KEEP_CR_TS_EXPECT`; `KEEP_TAB` (a tab inside a snippet stays a tab);
`BINARY_CLEAN` (image-like file under a test path, added then changed);
`KEEP_CR_THRESHOLD`, `KEEP_CR_ASSERT`, `KEEP_CR_ASSERT_WAIVER`,
`KEEP_PLUS_THRESHOLD`, `KEEP_PLUS_ASSERT` (a later piece or a `++` line
offsets no weakening and waives none).

A case found in the wrong family moves, it is never bent. Proof of red: an
oracle script puts the run base's `lib/floor-guard.sh` and the new suite in a
fresh `mktemp -d` tree and runs it through `make test suite=<that file>` (the
suite finds the script beside itself, so it needs no switch), then compares
the set of FAIL names with the must-flip list.

### Step 2: `lib/floor-guard.sh`

1. `unset GIT_DIFF_OPTS` (it wins over `--unified`), and one array used by
   both `_diff` and `_new_diff`:

       # The content git holds, whatever an attribute, a setting, a NUL byte or
       # a .gitmodules line would have the diff show instead.
       DIFF_OPTS=(--text --no-ext-diff --no-textconv --no-color --no-relative
         --find-renames --inter-hunk-context=0 --ignore-submodules=dirty
         --src-prefix=a/ --dst-prefix=b/)

2. `main()`: `open(..., newline='\n')`, lines streamed (their `\n` removed) to
   `parse_diff`, which becomes a generator: a file is yielded, classified and
   released when the next `diff --git` comes. The peak is the largest file,
   no longer the whole diff.
3. `parse_diff`: an added or removed line is cut at `\r` (`split('\r')`, never
   `splitlines()`, which cuts at a form feed, U+0085 and others) into pieces
   that share its line number. U+2028 and U+2029 are not cut (user decision
   2026-12-25): the current script matches across them. THRESHOLD_DOWN and
   ASSERT_DROP compare a whole file, so they are judged on two readings (text
   before the first `\r` without the `++` / `--` lines, then every piece) and
   a weakening seen by either is reported, the first one's finding winning.
4. `parse_diff`: the tests `not raw.startswith('+++')` and `'---'` go. Headers
   are already recognized by the two branches above, before the first hunk
   only. Without this a line `++i;\r…` still hides all that follows. Its own
   commit, with `CR_PLUS_PLUS`, `PLUS_PLUS`, `MINUS_MINUS`: an extension of the
   request, the user can decline it alone.
5. `snippet_of` writes control characters as text, U+0000 to U+001F except the
   tab, U+007F to U+009F. Its own expression: `shown()` serves paths and is
   not touched.
6. The `_fail` text of the first diff also names a file too large to compare.
7. Header comment: what is read, and the limits below.

Pattern tables, file classes, waiver syntax, kinds and return codes do not
change.

### Step 3: docs and backlog

- `CHANGELOG.md` one line; `docs/ORCHESTRATE.md` only if a line becomes false.
- TODO: closed: the two MEDIUM lines and the `++` / `--` LOW line. New: `bun`;
  the other readers of raw diff text; `integrate.md` and an authorized
  finding; a test renamed to a name that is no test's; storage conversions
  (`working-tree-encoding`, `filter`); U+2028 / U+2029.

## CONSTRAINTS FROM MEMORY

- LRN-333: a blocklist of forms is never complete. The options pin the
  settings that can take an added or removed line out of the diff, and those
  that spoil a path or a line number. Left alone: `diff.submodule` and
  `diff.renameLimit`, which can only show more. Not claimed, here or in the report: that no attribute can hide a
  finding. Conversions done when a file is stored still can (limits).
- LRN-048, LRN-196: a diff git cannot produce is rc 3.
- LRN-047, LRN-234, LRN-261: false alarms measured on real data, old against
  new.
- LRN-338, LRN-187: each test asserts the rc and one exact line.
- LRN-304, LRN-070: the subfolder case; `ignore = dirty` on the gstack
  submodule keeps its meaning.
- BDR-110: bash 3.2 syntax, git options of 2.41 or older.
- LRN-328, LRN-221: fixture lines with a trigger carry the waiver, as the
  existing ones do.
- LRN-164: other readers of raw diff text: `hooks/code-limits.sh:42`,
  `lib/doc-shape.sh:71`, `lib/memory.sh:624`: no weakening detectors, not in
  the request, one backlog line.

## MEASURED BEFORE THE FIX (prototype, read-only)

- 1025 tracked binary files, 165 MB, 14 types, in the user's repositories: no
  pattern of any table matches, assertion words included.
- 8 real repositories, whole history as one diff (mostly additions):
  identical findings. Slowest 3.5 s → 6.2 s.
- No local repository marks a text file `-diff` or `binary`.

## MEASURED AFTER THE FIX (final script), with thresholds

- Commit by commit on the same repositories: `git diff <parent> <commit>`,
  read-only, nothing checked out, fed to the old options and parser and to the
  new ones taken from the committed script (its hash is recorded). Every difference listed and explained. Threshold: no new finding
  that is a false alarm, no finding lost.
- Whole history, as above: under 10 s each, memory not above the old script.
- One repository of 20 000 files, a real 50 MB program replaced by another
  build, 8 linked worktrees at once: each under 30 s, summed peak under 4 GB,
  temporary files gone at the end. Nothing on `/tmp` (BLK-021).
- One hostile line: 1 MB of `catch (` with no closing parenthesis, old script
  and new one. The two unbounded expressions are older; a run that lasts is no
  silent pass. Recorded, no threshold.

RESULTS, replay done on 61f1160 and again on 79afdf6 (sha256 df0158bf…), same
findings; timings of the last script:

- 8040 commits of 12 repositories replayed, 1668 findings before and after.
  5 commits differ, by the line number only: the old script lost count after a
  dropped `++` line. Over their 49 findings the right line is given 49 times,
  27 before.
- Whole history: slowest 6.4 s and 83 MB (3.5 s and 434 MB before).
- 20 000 files, 50 MB program replaced, before → after: alone 1.3 s, 133 MB →
  2.3 s, 276 MB; 8 worktrees at once 1.9 s, 1.1 GB summed, no temporary file
  → 4.6 s, 2.2 GB, 566 MB of temporary files, none left.
- Hostile line: 200 KB of `catch (` 1.6 s, before and after, four times more
  at each doubling. The key-value one now runs twice per line.

A missed threshold, a lost finding or a new false alarm stops the run and
comes back to the main loop. For memory alone the remedy is known: count the
removed lines of files that are no config, instead of keeping them. Never an
exemption by size or by NUL.

## ACCEPTED LIMITS

- A compiled program committed to the repository can hold a trigger text
  (113 of 1477 programs of `/usr/bin` for STUB and SUPPRESS, about 40 % hold an
  assertion word, which counts only under a test path when the file changes).
  It has no line to waive: the contract authorizes it, like any other
  finding. No exemption by extension or by NUL: a new place to hide.
- The old script also took a piece after a `\r` that starts with `+`, `-`, `@@`
  or `diff --git` for a line of the diff: that is the second defect itself. A
  finding that existed only through such a forged line is not kept.
- A text file marked `-diff` on purpose (generated bundle) is now read, as it
  would be without the mark.
- A changed file above about 1 GB: git refuses, rc 3 instead of a verdict.
- Losses, on purpose: a machine with a text converter for UTF-16 files, or
  with `diff.renames=false` (a moved test read as deleted), reads what every
  other machine reads.
- Conversions at storage: `filter=lfs` keeps a pointer in the repository;
  `working-tree-encoding=UTF-16LE` on a plain ASCII file stores other
  characters than the ones that run. The diff holds what git holds. One line
  of `.gitattributes` on the branch is enough for the second, so this part of
  the first defect stays open: said in the report, backlog.
- A test file stored in UTF-16 never matches, today or after.
- U+2028 and U+2029 end a JavaScript line: code after one that follows a waiver
  shows as WAIVED, code after a bare expect-error comment reads as its reason.
  Today's behaviour. Backlog.
- `/orchestrate` `integrate.md` steps 3 and 6 call a red guard red, without a
  word on a finding a lot's contract authorizes. True today for every kind.
- A test renamed to a name that is no test's: silent today, silent after.

MINOR dropped: `sys.stdout.reconfigure` (a locale crash is no rc 0, it exists
today, and no test can hold it on every machine).

## `bun` ABSENT FROM PATH (asked with this fix)

`~/.bun/bin/bun` exists; no shell start file (`.bashrc`, `.profile`) adds that
folder, so no terminal, no session and no agent, isolated or not, finds it by
name. Affected:

- `make test` here: red on `memory-feedback.test.sh` in every session and
  every worktree; two checks skipped with a SKIP line, suite still green.
- gstack: 13 tools start with `env bun`, 26 scripts call `bun` by name
  (reviews log, learnings, decisions, version numbers). They fail, often
  without a word: `gstack-review-log` calls valid JSON invalid.
- `update-all.sh:300` never upgrades it, `install-plugins.sh:330` installs it
  again on each run.

Not affected: `/memory-feedback` and `lib/gstack-playwright.sh`, which look in
`~/.bun/bin` themselves; `/orchestrate` and the classic workflows do not use
it. Seen four times before (LRN-271, LRN-281, LRN-305, EVAL-061), worked
around by a per-run prefix, never fixed. Same class as BLK-016, solved by a
link into `~/.local/bin`, which is on the PATH. Separate fix, backlog line.
