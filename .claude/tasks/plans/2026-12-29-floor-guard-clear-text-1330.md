# Fix plan: floor-guard, clear text never written to disk, then speed and memory

Lot 20 of the orchestration. Branch `bugfix/floor-guard-clear-text` off e26a2d757975272969179d40c8c4741a1566b3df.
Files: `lib/floor-guard.sh`, `lib/tests/floor-guard.test.sh`, nothing else.
Prototype, run on this machine: `2026-12-29-floor-guard-clear-text.patch`, next to this file.

## DIAGNOSIS

BUG 1: a file behind an encrypting filter (git-crypt type), changed or new and not yet added, is copied in clear text into `$TMPDIR`.
ROOT CAUSE: the shell writes the whole diff to a file (`TMPDIFF`, lines `_diff --unified=0 > "$TMPDIFF"` and `_new_diff "$f" | cat >> "$TMPDIFF"`), because the parser takes its script on stdin and so read its data from a file. The drivers are switched off on purpose (no program of the project starts), so git shows the text of the disk, which is the clear one. The EXIT trap removes the file, no trap runs after SIGKILL or a power cut. `cc` sessions set TMPDIR under the home, on ext4: the text stays.
EVIDENCE: throwaway repository, dummy filter, two witness phrases (changed file, new file), a `python3` in front of the real one that runs it, then searches TMPDIR and `.git` once the diff has been read to its end and before the script cleans up: today the phrases are in one temporary file, never in `.git`; with the prototype, in none.
BLAST RADIUS: isolated to `lib/floor-guard.sh`. The other temporary files hold names, dates and object ids. Git-crypt type tools do not hide names.

BUG 2: hours on one long line, and memory that follows the size of the diff.
ROOT CAUSE: (a) three expressions try every start inside a run they have already read: `KEYVAL_RE` (key characters), `EMPTY_CATCH_RE` (`catch (` repeated), `BARE_EXCEPT_RE` (`except ` repeated); (b) the parser keeps every added and removed line of a file as text, although outside tests and settings only a line holding a trigger word can matter; (c) the temporary diff file.
EVIDENCE (this machine, today → prototype): key of 20,000 characters 40.5 s → key of 2,000,000 characters 0.46 s; 210 KB of `catch (` 8.9 s → 0.1 s; one `except ` or `catch (` and 20 MB of filler: 0.04 s, 52 MB; 50 MB binary replaced, largest process 274 MB → under 80 MB (git itself, the parser 15 MB); 50 MB new file under `tests/` 319 MB and 4.6 s → 15 MB and 1.5 s.

PRIOR: BLK-055 (keep `DIFF_OPTS`, `newline='\n'`, the cut at `\r`, both readings), LRN-343 (never compare totals only: lines of a test and of a settings file stay kept as text), LRN-012 (the heredoc owns stdin: the diff comes on descriptor 3), LRN-220 (a clean proves it looked), LRN-341 (git's words never printed), LRN-344 (the user's index is not written), BDR-110 (bash 3.2, macOS), LRN-219 and LRN-223 (timing locks), LRN-302.

## FIX PLAN

1. `lib/floor-guard.sh`, shell part (in the patch, but for the two points marked).
   - No more `TMPDIFF`. `_whole_diff` writes to its stdout the diff of the branch, then that of each new file. `_piped_diff` runs it and adds one last line: a NUL and `end` when all went well, a NUL and `told` when it stopped after giving its reason, that is on status 3 alone (the patch writes it on any failure: to correct); on any other status, nothing. Git starts every line of a diff with a visible character, so no content can forge either line.
   - The parser reads it through `3< <(_piped_diff)`.
   - Anything that stops the writer (git refuses, a new file cannot be read, the list of new files cannot be read again, a process is killed) leaves out `end`: rc 3, no finding printed, never `clean`. One message, not two: the parser adds « the diff was cut short » only when nobody gave a reason. A parser that is gone (rc 141 of git) is not blamed on the diff.
   - The copy of the index gets a file of its own (`TMPINDEX`): it is now needed while the list of new files is read.
   - The list of names is asked first. When it fails, the diff itself is asked once more with its output thrown away: it fails too → its message, as today; it does not → `the deleted files cannot be listed`, as today.
   - A file behind a filter that is saved during the check (not in the patch). Its diff is then the text of the disk: a snippet of it could be printed and its waiver counted. Right after the tracked diff, before `OWN_INDEX=""`, `_whole_diff` asks git again which files behind a filter moved, with the pipeline of `_set_apart` (`_git diff-files --name-only -z … | _driven`), and adds the names to `TMPHELD`; a failure there refuses. The parser reads `held` only after the last line of the diff, so these files join the unsaved ones (`as_unsaved`: no text, no waiver). No date is compared, the names do not come from the list asked before the diff.
   - rc 1 (python's own failure, out of memory, or a bash before 5.1 that cannot write the script to a full temporary folder) becomes rc 3 with « the diff could not be judged »: any other code of the parser passes through, never 0; the header says so.
   - `_new_diff` gives back the status of git itself (the patch turns 141 into 1: to correct), with a test: a parser that ends early while a large new file is given blames no file.
2. `lib/floor-guard.sh`, parser (all of it in the patch).
   - `stored_findings` reads descriptor 3 to its last line before anything is printed. `check_gone` moves after it, so that the failure of the diff is told before the one of a closed folder.
   - `KEYVAL_RE` starts at the first character of a key. The two others become `closed_by`: find the ending, then the opening word back to the previous `)` or `:`; no state per character.
   - `keep`: a line is kept only when it holds one of the words a finding needs: those of every file, and in a test file those of a skip, of an assertion, of a focus, and `floor-guard:`. The number of the first added line of each reading is kept apart (ASSERT_DROP reports there). A settings file keeps every line.
3. Header of the script: what goes through the pipe; the limits left: names and dates in the temporary files; the memory of the machine (swap, crash dump) is not covered; a settings file and one giant line are still held whole; a git that ends with success after giving only some whole lines cannot be told from a shorter diff, as today; if the parser itself dies, a git still at work may leave the lock of our own copy of the index in the temporary folder: names, dates and ids, no text. A process killed by the system keeps its own code (137): never 0.
4. `lib/tests/floor-guard.test.sh`.
   Red on the script of today:
   - CLEAR_TEXT_NOWHERE: dummy filter, changed file and new file with a witness phrase each. A `python3` stub hands `-c` calls to the real one untouched; on the parser call (`-I -`) it runs the real one, then searches TMPDIR and `.git` before anything is cleaned, and marks that it searched: mark there, no hit; again after the exit. Its counterpart: the same search finds a phrase the test itself puts in a temporary file.
   - CLEAR_TEXT_KILLED, a demonstration of the sudden stop: the same stub, on the parser call, reads descriptor 3 to its end when there is one, marks, and waits; KILL to the script, then to the stub: no file of TMPDIR nor of `.git` holds a phrase.
   - FILTER_SAVED_DURING: a committed and UNCHANGED file behind a filter, a git stub that adds a trigger to it just before it gives the content diff: the finding says « on disk only », no text of the line, no waiver.
   - DIFF_CUT_IN_LINE: a git stub that gives half of the diff, cut inside a line, with rc 0: rc 3.
   - PARSER_RC_ONE: a `python3` that ends with 1 → rc 3.
   - LONG_KEY (200 KB of key characters, then another key that matches), LONG_CATCH (1 MB of `catch (`, then `) x; catch (e) {}`), LONG_EXCEPT (1 MB of `except `, then `: x`, then `except: pass`): the match is found, under 10 s, the run being killed by the test itself after that (no `timeout`). The separator makes every early start fail, else today's script finds the match at once.
   - PEAK_TEST_FILE: a 20 MB random binary under `tests/` REPLACED by another, peak under 150 MB with the suite's `peak.py` (268 MB today).
   Already green today, kept as guards: one `catch (` or `except ` then 20 MB of filler, time and peak; the cut with rc 1 and by a signal, for a tracked file and for a new one; a parser that ends early while a large new file is given: no message blames the file; a cut right after a content line made of a NUL and `end` (rc 3, no `clean`); a source file whose changed lines hold no trigger still counts as changed for the reading of the disk; the line number of ASSERT_DROP when the first added line is not kept, starts with `++`, or does not exist.
   Changed assertions, provisional until the first `make test suite=lib/tests/floor-guard.test.sh`: TMP_CUT and TMP_CUT_UNTRACKED. They limit files to 1 block and expect a refusal, the diff being cut in its temporary file. No such file any more: the diff is read whole and the finding past the limit is found (rc 2, `FLOOR SKIP`). The limit becomes 64 blocks and the diff longer than it, so that bash 3.2 can still write the script it hands to python. Any other case that turns red is a defect to fix, or a decision to bring back, never an assertion to change.
5. Proof that no detection is lost: `2026-12-29-floor-guard-clear-text-compare.py <today's script> <new script>` compares both parsers on every commit of the repository and on random texts and diffs. On the prototype: 2,308 commits, 569 findings, 0 difference; 288,000 random lines and 2,880 random diffs, 0 difference. Run again on the final file before each commit. Also as users run it, from three bases of the history: same output, byte for byte. The suite of today on the prototype, by hand: 350 pass; red are the two cases above and TMP_TERM_HELD (5 files instead of 3: this machine has filters in its global settings, which `make test` switches off; to confirm).
   NOT VERIFIED: a real bash 3.2 and macOS (`3< <(…)` beside a heredoc, `printf '\0end\n'`, both standard there by the manual); an unsaved file of 100 MB behind a filter, before and after; eight worktrees at once. The executor measures the last two.

COMMITS (two, in this order, each with its tests):
- `fix(floor-guard): the text of a file goes through a pipe, never through the disk`
- `fix(floor-guard): a long line is read once, only lines that can matter are kept`

## RISK

Medium: a verdict tool. The one way to be wrong is to answer `clean` on a diff that was not read whole, or on a line that was not kept: covered by the last line, by the comparison on every commit, and by the random diffs.

## NOT IN THIS LOT (backlog, unchanged)

The content of submodules, several merge bases, attribute-only changes, U+2028, the word `nanosecond`, the three accepted gaps of 2026-12-26.

## CHALLENGE

MINOR dropped: the order of two failures that happen together (closed new folder and unreadable tracked file) may differ — rc 3 in both cases.

The two MAJOR of the confirmation pass were deferred to the user, who accepted the proposed answers on 2026-12-29: they are written in steps 1 and 4.

## GUARANTEES ASKED BY THE USER (2026-12-29)
1. An interrupted reading never gives a false clean. 2. A partial reading is never announced as whole. 3. Tracked and untracked files stay covered. 4. An error of the treatment is told. 5. What replaces TMP_CUT and TMP_CUT_UNTRACKED has its own regression tests. Order of the aims: the clear text first, then speed, memory and concurrent worktrees. Same scenarios measured before and after.

## SCENARIOS, before (e26a2d75) and after, same machine, back to back, load noted
| | Scenario | Measured |
|---|---|---|
| S1 | whole history, last 200 and last 40 commits of this repository | time, largest process, same output byte for byte |
| S2 | a 50 MB binary replaced | time, largest process, bytes written to TMPDIR |
| S3 | a 50 MB new file under `tests/` | the same |
| S4 | a 100 MB file behind a filter, changed and not added | the same, and the witness phrase searched |
| S5 | lines of LONG_KEY (20 KB on the old script), LONG_CATCH, LONG_EXCEPT | time |
| S6 | S2 in eight worktrees at once | total time, sum of the largest processes, bytes in TMPDIR |

## MEASURES TAKEN (executor, at e8171716, 2026-12-29)
Median of three runs, old and new alternated, 16 cores, load 3.5 to 10.5. TMPDIR: peak total size, sampled every 5 ms.

| | time, before → after | largest process | TMPDIR peak |
|---|---|---|---|
| S1 whole history | 0.66 → 0.46 s | 18 → 16 MB | 9.86 MB → 151 KB |
| S1 last 200 | 0.47 → 0.35 s | 23 → 22 MB | 5.7 MB → 140 KB |
| S1 last 40 | 0.25 → 0.19 s | 19 → 19 MB | 1.8 MB → 116 KB |
| S2 50 MB binary replaced | 2.97 → 2.45 s | 423 → 150 MB | 105 MB → 220 B |
| S3 50 MB new file under tests/ | 3.88 → 1.55 s | 326 → 77 MB | 52.6 MB → 151 B |
| S4 100 MB behind a filter | 4.24 → 2.89 s | 546 → 150 MB | 105 MB → 318 B |
| S5 key, 20 KB | 11.4 → 0.09 s | 14 MB both | |
| S5 catch, 210 KB | 2.08 → 0.08 s | 15 MB both | |
| S5 except, 210 KB | 8.95 → 0.09 s | 15 MB both | |
| S5 catch, 1 MB (old: one run) | 60.8 → 0.09 s | 17 MB both | |
| S5 except, 1 MB (old: one run) | over 100 s, killed → 0.10 s | 17 MB new | |
| S6 S2 eight times at once | 5.26 → 4.15 s | sum 3,385 → 1,205 MB | 842 MB → 1,760 B |

The 150 MB of S2 and S4 are `git diff` itself (154 MB alone on S2): the "under 80 MB" hoped for S2 does not hold.

## ROUND 2 (after the first verdict: ECARTS on criteria 4 and 9). CLOSED LIST
All five defects are older than the lot. Nothing else is touched. One commit:
`fix(floor-guard): a git that dies midway is never read as clean`

1. **Base text that cannot be read.** `base_readings`: a `git cat-file` that fails is taken for "no text on the base", so a dropped assertion or a lowered threshold seen only on disk is lost and the answer is `clean`. The reading moves to its own function: success → its bytes. Failure → ask `git --literal-pathspecs ls-tree -z <base> -- <name>` through `git_out` (its failure is told). No entry, or an entry of mode 160000 (a submodule) → no text there, as today. Any other entry → `fail('the old text of <displayed name> cannot be read')`.
2. **Half a line followed by another file.** In `_whole_diff`, after the tracked diff and after each new file, a mark line `\0floor-guard part\n` (constant `DIFF_PART` in the parser). In `whole_lines`: a line equal to the mark is dropped, a line that only ends with it is a cut line → `fail('the diff was cut short')`. A mark that cannot be written because the parser is gone ends with 141 as the rest does, no file is blamed.
3. **Last new name cut.** After the loop over `$TMPNEW`, a name left in `f` without its NUL → `_fail "the new files cannot all be listed"`.
4. **`git merge-base` that dies.** Taken for "no common commit" without a word. rc 0 and 1 are answers, anything else → `_fail` (its definition moves above). A branch with no commit yet (HEAD unborn) keeps today's behaviour: compared from the base's tip.
5. **`git rev-parse --git-path index` that fails** leaves the script on the user's own index: `_own_index` returns 1, the message in place is printed.

Header: the base text of a file behind a filter is also held whole in memory; the limit on a git that ends with success becomes: only a part of its lines, the last one whole, cannot be told from a shorter diff. Lines 8-11 are then true.

New cases, red on the run base AND on e8171716, green after:
`BASE_TEXT_KILLED` (kill, then exit 128, on a dropped assertion only the disk shows; and a lowered threshold), `HALF_LINE_BEFORE_NEW` (tracked diff cut in a line, a new file after), `HALF_LINE_BETWEEN_NEW`, `NEW_NAME_CUT`, `MERGE_BASE_KILLED`, `INDEX_PATH_KILLED`.
New cases green before and after (nothing lost by the fix): `BASE_SUBMODULE` (a submodule replaced by a file under an attribute), `UNBORN_HEAD`.
Each refusal: rc 3, its message, no line starting with `FLOOR`.

Kept as a documented limit: whole lines missing from a git that says success. Git checks its own output before it ends with 0, so this needs a faulty git.
Not in this round: programs a repository setting can start (`core.fsmonitor`, `post-index-change`), backlog.

## ROUND 3 (after the second verdict at 008aad87: ECARTS on criteria 4, 7, 9). CLOSED LIST, LAST ROUND
All defects older than the lot. One commit:
`fix(floor-guard): a failed read of the base attributes gives no result`

1. **Attributes of the base.** `attribute_values(..., source)`: a failed `git check-attr --source=<base>` is taken for "a git before 2.40, base values unknown", so a trigger only the disk shows is lost and the answer is `clean`. On failure ONLY, ask `git version` through `git_out`: 2.40 or later, or a version that cannot be read → `fail('the attributes of the base cannot be read')`. Before 2.40 → None, today's fallback, unchanged.
2. **Name list cut.** `load_changes`: a list that is not empty and does not end with a NUL → `fail('the list of changed files was cut short')`. The twin of NEW_NAME_CUT.
3. **Sweep of every git call**, new case `EVERY_GIT_CALL`. A git in front of the real one numbers its calls; for each n, the n-th is killed at once, then in a second pass ends with 128. For every n: either rc is neither 0 nor 2, no line starts with FLOOR or WAIVED, and something is said on stderr; or rc and every FLOOR / WAIVED line are those of the whole run. The assertion holds whatever the order of the calls. The fixture reaches every path: a configured filter driver with a young file and a file changed and not added behind it, an attribute changed since the base on a file that holds a trigger and grows, a dropped assertion only the disk shows, a deleted test, a new file, a base that is an ancestor. The case also asserts that the calls of the whole run hold each of: `merge-base`, `config`, `diff-files`, `ls-files --debug`, `update-index`, `--name-status`, `--others`, `--unified=0`, `--no-index`, `diff-index`, `check-attr` with and without `--source`, `cat-file`. Model: the verifier's probe, `/home/bchanot/.cache/claude-tmp/claude-1000/s/361046005580/scratchpad/vf.vcn0zI/every.sh` (read it, do not run it). 30 s at most in the suite.
4. **Header.** Lines 8-12 and 86-90 made true: a git that says success after giving only a part is seen when it stops inside a line of the diff or inside a name of the two lists of files, not otherwise; the lines that hold a trigger word are kept in memory, so it grows with them; with a git before 2.40 the attributes of the base are unknown, a trigger only the disk shows can then be missed.

New cases, red on the run base AND on 008aad87, green after: `BASE_ATTR_KILLED` (kill, then 128), `NAME_LIST_CUT` (a deleted empty test whose name is cut, git ends with success), `EVERY_GIT_CALL`.
Green before and after: `OLD_GIT` (a git that answers `git version 2.39.0` and 129 to `--source`: same answer as today).

Measure, no fix: a new test file of 1,000,000 assertion lines and a new source file of `catch` lines (31 MB), script of the run base against the new one, alternated, median of three: time and largest process. Say by reading where the difference comes from.

## FINAL MEASURE, files full of watched words (orchestrator, 83b39e33 against e26a2d75, 2026-12-29)
Throwaway repository, eight linked worktrees, whole script, new file not added. Median of three. Total: sum of PSS over every process, sampled each 20 ms. Machine loaded by other sessions (load 11 to 24): times say a direction, not a value.
```
assert    32 MB x1 old: total peak    315 MB, largest process   329 MB, time   6.22 s, rc {0}
assert    32 MB x1 new: total peak    318 MB, largest process   329 MB, time   6.35 s, rc {0}
assert    32 MB x8 old: total peak   2220 MB, largest process   327 MB, time  12.83 s, rc {0}
assert    32 MB x8 new: total peak   2203 MB, largest process   329 MB, time  18.42 s, rc {0}
catch     30 MB x1 old: total peak    206 MB, largest process   211 MB, time   4.02 s, rc {0}
catch     30 MB x1 new: total peak    207 MB, largest process   211 MB, time   6.41 s, rc {0}
catch     30 MB x8 old: total peak   1638 MB, largest process   211 MB, time   6.12 s, rc {0}
catch     30 MB x8 new: total peak   1640 MB, largest process   211 MB, time   9.42 s, rc {0}
plain     32 MB x1 old: total peak    255 MB, largest process   260 MB, time   5.07 s, rc {0}
plain     32 MB x1 new: total peak    143 MB, largest process   145 MB, time   3.00 s, rc {0}
plain     32 MB x8 old: total peak   2030 MB, largest process   260 MB, time   7.00 s, rc {0}
plain     32 MB x8 new: total peak    796 MB, largest process   145 MB, time   5.09 s, rc {0}
```
