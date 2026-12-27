# floor-guard: judge what runs when git stores something else

## DIAGNOSIS

BUG: with one line in `.gitattributes`, a skipped test is committed, pushed and
run while `lib/floor-guard.sh` prints `clean`. Pinned today as
`KNOWN_GAP_ENCODING` in `lib/tests/floor-guard.test.sh`.

ROOT CAUSE: the script reads `git diff`, so it reads the text git *stores*. On
the way in, git converts a file in exactly four cases (`convert.c`,
`convert_to_git`): `filter`, `working-tree-encoding`, line ends (`text`, `eol`,
`core.autocrlf`), `ident`. Line ends change no word and are already handled.
The three others can make the stored text and the file on disk two different
texts:

- `working-tree-encoding=UTF-16LE` on an ASCII file: other characters stored,
  the same ASCII given back by every checkout.
- `filter=<driver>` (LFS, git-crypt, a notebook stripper): a pointer or a
  cipher stored, the content given back by the driver.
- `ident`: the text between `$Id:` and the next `$` is dropped when stored. Not
  given back: it lives on this disk only.

EVIDENCE: `KNOWN_GAP_ENCODING` (green today, asserts the hole); in memory, the
ASCII bytes of a skipped test read as UTF-16LE hold no trigger and encode back
to the same bytes. The other two are proven by the red-first cases of step 1,
nothing is claimed before.

BLAST RADIUS: same callers as before (`agents/verifier.md` STEP 3,
`integrate.md` steps 3 and 6). Same command line, kinds, return codes.

## FIX PLAN

### The rule

Three sorts of files are looked at, when one of the three attributes is in force
on them: a new file, a file whose stored text changes in the diff, and a file
whose three values differ from those it had on the base under its old name. Two
more texts are compared: the file as it ran on the base, and the file on disk,
both read as plain UTF-8, bytes as they are: a file really in UTF-16 or UTF-32
holds a NUL beside each letter, no trigger can match in it, and today's reading
of its stored text is the right one. What the disk gains (a trigger) or loses
(an assertion, a threshold), and that the reading of today has not reported, is
a finding. The reading of today is untouched and decides first: the disk can
only add.

| Text | Where it comes from, without starting a filter |
|---|---|
| on disk | the bytes of the file |
| on the base | the blob (`git cat-file blob`), encoded back by Python when the encoding was already in force on the base (`git check-attr --source=<base>`) |
| what git stores of a line | the line decoded by Python with the declared encoding; `$Id: … $` closed to `$Id$`; for a filter, unknown |

"On disk" is the folder the guard runs in: the executor's worktree in a classic
run, a fresh checkout for a judge of `/orchestrate`, the assembly's worktree.
What an encoding or a restoring filter hides is the same in all three. What
`ident` or a stripping filter hides exists in the first one only.

`git check-attr` and `git cat-file blob` start no filter. `git hash-object`,
`cat-file --filters` and `checkout` would: never used. What `git diff` already
starts for a modified, uncommitted file is as today, neither more nor less.

### Step 1: tests first (`lib/tests/floor-guard.test.sh`)

Existing helpers. Attributes in the throwaway repository's `.gitattributes`,
drivers with `git -C "$d" config filter.<name>.clean …` there only. Exact line
asserted: `FLOOR <KIND> <path>:<line> on disk only, git stores other text`.

Existing cases that change, no other: `KNOWN_GAP_ENCODING` (reversed, renamed
`DISK_ENCODING_NEW`) and the stub of `TMP_LIST_FAILS`, whose pattern
`--name-only` becomes `--name-status` (same want: rc 3, same words).
`TMP_TERM_HELD` keeps its three files: no fourth one is created.

Must flip (red on the run base):

- `DISK_ENCODING_NEW`, `DISK_ENCODING_COMMITTED`, `DISK_ENCODING_STAGED`;
  `DISK_ENCODING_SOURCE` (a silenced checker in `src/`).
- `DISK_ENCODING_REPEATED`: the base holds the trigger line once, the branch
  turns the encoding on and adds the same line: one finding.
- `DISK_ENCODING_THRESHOLD`: `lines: 80` to 10 in the diff that turns the
  encoding on; `DISK_ENCODED_BASE_THRESHOLD`, `DISK_ENCODED_BASE_ASSERT`: the
  same loss when the base is already stored as other characters.
- `DISK_FILTER_NEW`, `DISK_FILTER_COMMITTED`: a driver whose `clean` stores a
  pointer made of the length of the file; the committed file is untouched.
- `DISK_FILTER_RENAMED`: renamed and changed in the same diff.
- `DISK_RENAMED_INTO`: the attribute is on the base for `*.test.js`; the branch
  renames `odd.txt` to `odd.test.js`, no line changed.
- `DISK_THRESHOLD_BLOCKS`: a key present in two blocks, lowered in the first.
- `DISK_OTHER_WORKTREE`: the encoding case committed, seen from a fresh linked
  worktree of the commit.
- `DISK_FILTER_NUL_TEST`: a skipped test on a line that holds a NUL, in a test
  file behind a pointer.
- `DISK_FILTER_COMPILED`: a program behind a pointer that holds a trigger text
  between NUL bytes, no test path: reported. The known false alarm, frozen; a
  NUL proves nothing about a file (user, 2026-12-26).
- Added by the first gate round: `DISK_UTF7_COMMENT`, `DISK_THRESHOLD_WAIVED`,
  `UNREADABLE_NAMED`; and as must-stay `KEEP_CODEC_BOMB`,
  `KEEP_THRESHOLD_WAIVED`, `KEEP_REPORTED_INDEXED`. Only a closed list of text
  encodings is decoded.
- `DISK_IDENT`: the skipped test between `$Id:` and `$`, on an added line.
- `DISK_WAIVED`: the disk line carries a waiver, git shows none of it: FLOOR.
- `DISK_SUBFOLDER`: run from `src/`, a tracked file of the root and a new file
  of the subfolder, each with its own path and once.
- `DISK_ODD_NAME`: a tab, an accent, a byte `\377` in the name.
- `DISK_UNREADABLE`: a committed file git holds for unchanged
  (`core.trustctime false`) with no read right → rc 3, its name said.

Must stay (green on the run base and after), each file with an *old* trigger
line and a plain change unless said otherwise:

- `KEEP_UTF16_GENUINE` (little and big endian, with the mark at the start,
  `中` and `上` on the trigger line), `KEEP_SHIFT_JIS`, `KEEP_LATIN1`: clean; and
  with a *new* trigger line: exactly one finding, today's; waived there: WAIVED
  alone, rc 0.
- `KEEP_BAD_BASE`: a base blob that is no UTF-8, a character the declared
  encoding does not have: a verdict, never rc 1.
- `KEEP_IDENT_GENUINE`: `$Id: <40 hex> $`, and an old `$Id: lib.js,v 1.2 $`,
  beside an old trigger; beside a new one: one finding, today's.
- `KEEP_CR_ENCODED`: a new trigger after a carriage return in a Latin-1 file: one
  finding.
- `KEEP_FILTER_NO_DRIVER`, `KEEP_FILTER_INDENT` (a `clean` that turns tabs into
  spaces), `KEEP_FILTER_IMAGE`.
- `KEEP_FILTER_RENAMED`, `KEEP_FILTER_MODE`: a pure rename, a mode change.
- `KEEP_LONG_LINE`: an old trigger in a line of 200 KB.
- `KEEP_FILTER_RUNS`: the driver, `clean` then `process`, notes its runs: none
  for a committed file older than the index, and for a modified one the number
  the script of 649301a gives, measured once and frozen.
- `KEEP_DELETED`, `KEEP_SYMLINK`, `KEEP_PIPE`, `KEEP_MISSING`.
- `KEEP_OTHER_FILE`: a local change in a file without the attributes, reported
  once, as today.
- `KEEP_IDENT_OTHER_WORKTREE`: the commit of `DISK_IDENT` in a fresh linked
  worktree: clean, the hidden text is not there.
- `KEEP_UTF16_ASSERTIONS`: a test file really in UTF-16, assertions kept, one
  plain line changed: no ASSERT_DROP; the same on the commit that turns a plain
  file into a UTF-16 one.
- `KNOWN_GAP_ATTR_ONLY`: the base holds a file stored as odd characters; the
  branch only adds the attribute: clean, a labelled hole, see the limits.
- `KEEP_NO_SECRET`: a token on the disk line is in no output.

A case found in the wrong family moves, it is never bent: three rest on git
behaviour not seen yet (a driver and `ident` on a never added file, and the
`trustctime` setting). Proof of red: an oracle like the one of 2026-12-25, on
the script of 649301a, with the literal list of the names above.

### Step 2: `lib/floor-guard.sh`

1. The deleted list becomes one `--name-status -z` call (same cost, same file):
   deletions as today, and for each other record the exact new and old names,
   kept as bytes.
2. Python asks `git check-attr -z --stdin working-tree-encoding filter ident`
   once, from the root, for these names and the new files (name printed, name
   from the root, kept as a pair). It fails → rc 3. No name → no call. No
   attribute in force → nothing else runs: the usual case.
3. The values on the base come from the same call with `--source=<base>`, asked
   for the old names, only when a file is left to look at. A git without that
   option (before 2.40): the base is read both ways and the lower trigger count,
   the higher assertion count are kept, so that doubt reports. A tracked file
   with neither an added nor a removed line and the same three values is not
   looked at.
4. `disk_lines(path)`: opened with `O_NOFOLLOW | O_NONBLOCK`, a regular file
   only; a link or a folder → nothing; absent (a sparse checkout) → nothing, and
   one line on stderr names it; any other failure → rc 3 with its name. Read by
   blocks of 1 MiB completed to the end of the line. A block that holds none of
   the literal texts a finding needs (pattern tables, `catch`, `except`, the four
   focus words, and for a test file the assertion words) is counted for its line
   numbers and skipped undecoded. A config file is never skipped.
5. `summary(lines)` cuts the lines through `pieces`, then gives the triggers
   (kind, line, text), for a test file the number of assertion lines, for a
   config file its lines. Made for the disk and for the base. The assertion
   count of a text under an encoding is the higher of its two readings, as it is
   and decoded: a file really in UTF-16 keeps its assertions.
   Encoding names go to Python after a short table (`UCS-2*`, `UCS-4*`,
   `UTF-16LE-BOM`, `UTF-16BE-BOM`). A name still unknown, or a text that cannot be
   converted: read as it is.
6. Triggers of the disk, less those of the base, less today's findings on that
   file, by count. Two lines are the
   same when their printable ASCII without blanks is the same; the disk line is
   tried as it is, with every `$Id: … $` closed to `$Id$`, then decoded. A
   trigger that only stands inside `$Id: … $` matches none.
   Assertions: fewer than on the base, and no ASSERT_DROP today. Thresholds: the
   lines the disk gained and lost against the base go through `lowered_keys`;
   not reported today.
7. Such a finding prints `on disk only, git stores other text`, never a text of
   the file: a filter may be there to keep a secret out of git. It is never
   WAIVED: a waiver no commit shows waives nothing.
8. Header: the limits below.

### Commit message

    fix(floor-guard): judge the file on disk when git stores another text

    An encoding, a filter or ident attribute could store a text that is not
    the one that runs. Such files are now read on disk too, without starting
    any filter.

## MEASURES, with thresholds

- 8040 commits replay, whole histories of the 8 repositories: no difference;
  time within 5 % on the histories, 10 ms at most on a small run.
- False alarms, on scratch clones of three repositories, 40 commits each,
  checked out one after the other and compared with their parent, with
  `.git/info/attributes` and drivers set in the clone:
  `* filter=none` (no driver), `* filter=indent` (blanks rewritten), `* ident`,
  `* working-tree-encoding=UTF-8`: same findings as without, threshold zero
  difference. `* filter=pointer`: the number of extra findings is the price of
  a real filter, given to the user, no threshold.
- A program of 200 MB (not random data) behind a pointer: 5 s at most, 100 MB more memory at most, no
  temporary file. 8 worktrees at once on that file.

A missed threshold comes back to the main loop.

## TRADE-OFFS AND LIMITS, to be shown before any merge

- Behind a pointer or a cipher, the old content is unknown without the filter:
  when such a file changes, its old triggers are reported with the new ones.
- A filter that strips something (notebook outputs): what it strips is read on
  this disk. A fresh worktree has none of it.
- A compiled file behind a filter can hold a trigger text: reported, the
  contract authorizes it.
- Assertions dropped, thresholds lowered while old and new versions are both
  behind a filter: not seen. Behind an encoding: seen.
- A branch that only adds the attribute over a file already on the base, whose
  stored text does not change: the file is in no list of the diff and is not
  read. Seeing it would mean asking the attributes of every tracked file, now and
  on the base, and reading each file they newly govern. Backlog.
- A file whose stored text and attributes do not change is not read, whatever its
  disk content: `ident` text edited in place on this disk.
- An encoding name neither Python nor the table knows: the base is read as
  stored, so old triggers may be reported again, and a threshold or an assertion
  lost between two versions both stored as odd characters is not seen.
- A tracked file absent from the disk (sparse checkout) is named on stderr, not
  judged.
- A line is read whole: one giant line costs its own size in memory.
- `git diff` still starts the configured driver of a modified file, as before.

## DECISIONS OF THE USER, 2026-12-26 (final)

Commit message approved. UTF-16: the simple rule, the reading of the decoded text
(today's, on the stored text) kept, no double finding. Compiled files behind a
filter: reported; a NUL is no proof that a file can be left out. Attribute-only
case: rule removed, limit and its cost written in the backlog, no analysis of the
whole repository.

## ROUND 3, after the second verdict (2026-12-26, 244f5a6: ECARTS(2))

Two gaps, both seen for real:

- Criterion 7: `_git_said` prints lines of git's error stream. A filter driver
  writes on that same stream and may quote the file on a line that starts with
  `error:`. No pattern can tell the two apart, and a translated git loses the
  name. git's words are not printed any more.
- Criterion 8: in a folder without the right to enter (mode 444), git lists its
  tracked files as deleted. A source file reads as clean, a test file as
  DELETED_TEST. A name is deleted only when `lstat` says so.

Changes, in `lib/floor-guard.sh` only:

1. `_git_said` goes, with its comment. Both `_diff` calls discard the error
   stream again. When `_diff --unified=0` fails, a function looks for the names
   itself: `git diff-index --name-only -z "$BASE" -- <pathspec>` (reads no
   content, names from the root of the repository), then for each name that is a
   regular file under `git rev-parse --show-toplevel` and that `[ -r ]` refuses,
   its name written with `printf %q`, two at most. Found → `the diff cannot be
   read: <names> cannot be opened`; none → `the diff cannot be read (pathspec
   outside the repository, a file too large to compare, or a filter that
   fails?)`.
2. Before any judgment, every name the diff gives as gone (the deleted ones, and
   the old name of a rename) gets one `lstat` under `repo.root`. Not found or
   not a directory → really gone. Any other `OSError` → `unreadable(<displayed
   name>)`, rc 3. This wins over DELETED_TEST: a verdict on what could not be
   read would be a guess.

Tests, red first on 244f5a6:

- `CLOSED_FOLDER_SOURCE`, `CLOSED_FOLDER_TEST`: a tracked file, then a tracked
  test file, in a folder of mode 444: rc 3, `<path> cannot be read`.
- `CLOSED_FOLDER_RENAMED`: the folder is closed and an identical file stands
  elsewhere, added to the index, so that git says "renamed": rc 3, the old path.
- `UNREADABLE_MUTE_GIT`: a file of mode 000 and a git whose `--unified=0` run
  fails with nothing on its error stream (stub): rc 3 and the name.
- `KEEP_DRIVER_WORDS`: a driver with `required true` that writes `error: ` and
  the first line of its input, then fails: rc 3, `the diff cannot be read`, and
  not one word of the file in the output. Green on the run base.
- The four first are skipped for root, like the cases beside them, and rights
  are given back so that the clean-up works.

The four first are added to the list of must-flip cases.

### Round 3b: the file the branch adds in a closed folder

Seen on 81258e8: a test file added and committed by the branch, its folder in
mode 444. It is in no list: `git diff <base>` drops it (not on the base, not
reachable on the disk), `ls-files --others` too (it is tracked). Verdict: clean.
Only the index knows it.

3. The pathspec goes to the Python part as arguments after the base. There, before
   any judgment, `git diff-index --cached --name-only -z --no-renames <base> --
   <pathspec>`, run from the current folder (the pathspec is relative to it, the
   names are relative to the root), gives every name whose stored text differs
   from the base. Its failure ends in rc 3: `the files of the branch cannot be
   listed`. `check_gone` gets these names with the others. A file really absent
   from the disk stays what it is today: no new word on stderr, no new verdict.

Tests: `CLOSED_FOLDER_ADDED` (red first on 81258e8, and on the run base: joins the
must-flip list), run from the root, then with a pathspec from a subfolder;
`KEEP_ADDED_GONE`: a file added by the branch, then removed from the disk only:
same output as on the run base; `INDEX_LIST_FAILS`: a git whose `--cached` run
fails (stub): rc 3 and the message. That last one is red on the run base: joins
the list.

## CHALLENGE

Confirmation pass: two MAJOR, both reopened by the user (UTF-16 keys, attributes
file out of the pathspec); its MINOR are folded in.

Three lenses, 2026-12-26, no BLOCKER. MAJOR closed: membership instead of count
(6), pure renames (3), compiled files (5), Shift-JIS and blanks (6), time
without a threshold (4, MEASURES), pieces of lines (4: whole lines), existing
cases named (Step 1), thresholds on an encoded base (table, 6), unreadable case
(Step 1). Advisor: plan: not called (error: timed out); synthesis: base read
from its own attributes, attributes file in the diff, NUL taken out before the
skip, thresholds by gained and lost lines, NUL rule left to the user.
MINOR dropped: print the name of the matched pattern (kind and line number are
enough, and nothing is WAIVED any more).

## ROUND 4 (approved by the user 2026-12-26)
"Je valide la quatrième correction de floor-guard. Aucun filtre externe du projet
ne doit être exécuté par le contrôle, y compris dans les chemins d'erreur. Ajoute
le test de non-régression correspondant."

DIAGNOSIS. Two places start a driver on cf5f5bc:
1. `_shut`, after a failed `git diff`: a non-cached `git diff-index` re-reads
   through the driver any file too young for the index. Seen (not only read in
   git's source): KEEP_ERROR_STARTS_NOTHING, 1 start.
2. `git diff` itself, twice a run, and `git diff --no-index` for a new file: any
   file whose date, size or mode moved, or too young for the index. As on the run
   base: a limit the header stated. The user's sentence ends it.

FIX, two commits, the second can be left out without the first.
1. `_shut` takes its names from `git ls-files`, which reads the index only.
2. No driver is started at all:
   - each `filter.*` key of the configuration is emptied by `-c <key>=` for the
     commands that read the disk; a key holding "=" cannot be named so: rc 3;
   - without its driver git takes for changed any file it would have asked the
     driver about. In a copy of the index these files are marked unchanged: the
     diff then shows what git holds of them (`git add`ed or committed text). The
     user's index is neither written nor marked;
   - those that moved since git read them, dates compared to the nanosecond, are
     read on disk by the reading of rounds 1 to 3. A new file behind a driver too.
   - no driver configured: the code path of before, no temporary file more.
   Whole code: `2026-12-26-floor-guard-no-driver-{1,2}.patch`, applied in that
   order on cf5f5bc and tried: suite 309/0.

TRADE-OFFS (the final report shows them):
- behind a driver, a file changed and not `git add`ed: its waivers do not count
  (WAIVED_UNSAVED), a date alone that moved brings its old triggers back
  (KNOWN_ALARM_FILTER_DATE). `git add` settles both. Never less seen than before:
  what the driver would have stored of it is judged once added.
- a merge waiting for its resolution on such a file: rc 3 (DRIVER_CONFLICT).
- a required driver that fails no longer stops the run: it is not asked.
- cost: about 25 ms per run where a driver is configured (git-lfs is, for every
  repository of this machine). In exchange, 3000 files just checked out behind a
  driver: 11.5 s before, 0.13 s now; a changed 200 MB file: 12.3 s and 204 MB
  before, 0.8 s and 21 MB now.
- rejected: comparing only size and date to the second (an edit of the same length
  within the second would pass); a message instead of a finding for such a file
  (a silence in fact); rc 3 on any unsaved file behind a driver (blocks the usual
  work); `git diff` left as it is (the user's sentence).

REPLAY: 109 ranges of 12 repositories, output and rc the same as cf5f5bc.
Advisor called twice on this round: it asked for the narrow fix or a question to
the user; overruled on the user's own sentence, its objection on the same-length
edit led to the exact dates.

### Round 4b, after the challenge (robustness: FATAL(2), 1 BLOCKER, 1 MAJOR, 9 MINOR)
BLOCKER, confirmed: a file behind a driver that keeps the text readable, changed
and not added, was judged on counts only. A `@pytest.mark.skip` moved from one test
to another, a waived drop made worse, a threshold under a waived one, UTF-16 lines
went "clean" where cf5f5bc reported them. My design of round 4 lost detections.
MAJOR: the same for a new file with an encoding.
CHANGE (third commit, `2026-12-26-floor-guard-no-driver-3.patch`, on c9fbc27): only
the files proven not to have moved are marked unchanged. The others, new ones
included, go through `git diff` with the drivers emptied, as the disk holds them,
then through the reading of the disk, as on cf5f5bc. A finding on such a file prints
"on disk only" and is never waived, since git may store neither.
MINOR closed: a driver named `set`; a correction not added yet; "nanosecond" held a
trigger of the guard itself; no index file; the message of a refused pathspec with
git-lfs configured (cases KEEP_IDLE_DRIVER run with a driver that governs nothing);
`core.splitIndex`; dates without a fraction; the return code of `git config`; the
mode of the copied index.
MINOR kept, said: a key holding "=" stops every run (rc 3, fail closed, no such key
known); `update-index` starts a project's `post-index-change` hook if there is one
(a hook, not a filter; `git diff` does so today).
Two findings of the commit review on c9fbc27 (driver named `unspecified`, a waived
drop covering a later one) and one of the executor (a link turned into a file) are
closed by the same change.
TRADE-OFFS, in place of those of round 4:
- behind a driver, a file changed and not `git add`ed: its waivers do not count, and
  a driver that rewrites lines (indent, pointer) brings its old triggers back.
  `git add` settles both. A driver that stores what it reads: same findings as before.
- a big file behind a driver, changed and not added, costs what any big file costs:
  200 MB, 8 s and 640 MB (12 s and 204 MB on cf5f5bc, 6 s and 1.1 GB for the same
  file without a filter). Above 1 GB git refuses to compare: rc 3 until `git add`.
- 3000 files just checked out behind a driver: 0.26 s, 11.5 s on cf5f5bc.
- a merge waiting for its resolution is judged on the disk, as before.
REPLAY of the third commit: 109 ranges of 12 repositories, same output as cf5f5bc.

### Round 4c, two notes of the executor (`…-no-driver-4.patch`, on 225c7cd)
- From a subfolder, a new file behind a driver bearing the name of a file of the
  root that did not move was taken for it: its waiver counted (UNSAVED_SAME_NAME,
  red on 225c7cd). The shell now hands over the names that moved, nothing to take
  away in the parser.
- The header says that a date alone counts as a change. `git status` refreshes the
  index and settles it when the driver gives the same text; `git add` always does.

### Round 4d, the gates on c0431dd (`…-no-driver-5.patch`)
Verifier ECARTS(1), criterion 6: with no driver configured, `git diff` refreshed the
dates in the user's index, as on the run base. The code follows the criterion, not
the reverse: `git diff` always works on our copy of the index (INDEX_NOT_WRITTEN).
The copy stands in TMPNEW until the names of the new files take its place: no
temporary file more without a driver.
Its note A, a driver named `set`, `unset` or `unspecified`: git answers these words
for "no driver", the two cannot be told apart once the file is added. Refused, rc 3
(DRIVER_WORD_REFUSED, in place of KEEP_DRIVER_NAMED_SET; round 4b called it closed,
it was not).
Security PASS on c0431dd, 1 MEDIUM not a regression: an attribute in force at `git
add`, then taken away, on a file that `text`, `eol` or core.autocrlf governs: git
shows the text it kept. Develop answers "clean" too. Said in the header, held by
KNOWN_GAP_ATTR_TAKEN_AWAY; closing it means reading on disk every changed file of a
repository that has `* text=auto`: for the user to decide.
LOW closed: the temporary files stay private (umask 077). LOW kept: control
characters above 0x7f in a file name, `post-index-change` hook, slow expressions.
All the names the oracle of criterion 1 waits for are those of the cases that the
five patches of rounds 4 to 4d add or rename.
Corrected figures: 3000 files behind a pointer, just checked out: 0.26 s when the
branch does not change them, 3.9 s when it does (verifier). A run on this repository:
42 ms on the run base, 73 ms now.

### Round 4e, the verifier on dcd9ee5: ECARTS(2) (`…-no-driver-6.patch`)
- Criterion 7: `git check-attr` quotes a malformed line of `.gitattributes` on its
  error stream, let through since c9fbc27. Every git command of the script now keeps
  its words to itself, the list of new files apart, which needs them (KEEP_ATTR_WORDS).
- Criterion 8: from a subfolder without a pathspec, `git ls-files` lists that folder
  only, `git diff` the whole repository: the file that cannot be read lost its name
  since ec26b51 (UNREADABLE_NAMED, second line).
- Its note N1, taken: with `diff.submodule=diff` git shows a submodule through the
  submodule's own text conversion program, on the run base too. The user's sentence
  covers it: `--submodule=short`, git's default (SUBMODULE_STARTS_NOTHING). Who sets
  `diff.submodule` no longer sees the lines of a submodule here: it is judged in its
  own repository.
- N2 (a new file with an encoding or `ident`, seen from a subfolder, is read as
  plain text, as on the run base) and N3 (rc 3 list) are written in the header.

### Round 4f, the verifier on 63025c7: ECARTS(1), criterion 7 (`…-no-driver-7.patch`)
Third red in this cycle, the cap. The advisor asked to stop and put it to the user.
Ruling: one last pass, on the user's words of 2026-12-26 ("Tu peux traiter de manière
autonome les corrections mineures nécessaires à la conformité des critères déjà
validés, dans le périmètre autorisé"); its result goes to the report as it is, no
further pass.
- A tracked file named `-`, behind a driver and not added, was not seen as unsaved
  (UNSAVED_DASH).
- Of git's words on the list of the new files, only the folder that could not be
  opened is told (NEW_LIST_WORDS). As on the run base before.
- `core.splitIndex` is off for every command on our copy (SPLIT_NOTHING_LEFT).
- Written in the header, not closed: from a subfolder, new files elsewhere are not
  listed and two files of the same name are taken for one (run it from the root); a
  mark moved from one test to another in the change that puts an encoding on the file.
  The run base answers "clean" to all three.
Corrected figure: a changed, unsaved 200 MB file behind a driver: 0.2 s and 211 MB on
the run base, 5 s and 1.2 GB now (verifier); 8 s and 640 MB in my own run.
- Found by the executor on b213a4b, before any gate: GNU grep prints nothing of a line
  that is no UTF-8, so a shut folder with such a name went "clean". `case` decides
  again, as before round 4f; grep only shapes the message (NEW_ODD_FOLDER_SHUT,
  `…-no-driver-8.patch`).

### Round 5, the user on the three gaps of 4b8f99e (`…-no-driver-9.patch`)
User 2026-12-26: close the GIT_CONFIG gap alone; the two others go to the backlog,
not satisfied, accepted (contract, ABANDON 7 and 8); no new exploration.
- Cause: `git config` reads the file GIT_CONFIG names, no other git command does (git
  help config). The list of drivers to empty was read elsewhere, `git diff` started
  the real one.
- Fix: `unset GIT_CONFIG` before the list. Reliable, since the variable has no effect
  on the commands that read the disk: no refusal needed, the verdict is the one of a
  run without the variable.
- Test DRIVER_GIT_CONFIG: an empty file, a file naming another filter, a file that is
  not there; 0 start and the finding of the disk kept. Tried: 6 red on 4b8f99e,
  353/0 with the fix. It joins the oracle of criterion 1 (55 cases).
