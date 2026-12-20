# Memory mod engine switch Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The memory mod ranks its prompt recall candidates with `lib/memory.sh find`, never repeats an injected entry after a compaction, the recall measurement restarts on the new engine, and the four `show` / `MEM_OUT_MAX` follow-ups are closed.

**Architecture:** `mods/memory/hooks/register.ts` keeps its TS parser for the entry bodies (lesson, error index, `memory_pending`) and spawns `memory.sh find --limit 100 <words>` for the ranking; `index` is spawned only when a milestone note is due, concurrently. Each prompt log record carries `engine: 'find'`; `lib/memory-feedback` carries that field into `labels.tsv` (13th column) and counts only `find` rows in the prompt signals. `lib/memory.sh` validates `MEM_OUT_MAX` and reserves room for `show`'s last lines.

**Tech Stack:** TypeScript (Claude Code mod, tests through `claude plugin test`), bash 3.2 + POSIX awk (`lib/memory.sh`), bun (`lib/memory-feedback`).

**Spec:** `docs/superpowers/specs/2026-12-09-memory-engine-switch-design.md`
**Contract:** `.claude/tasks/contracts/2026-12-09-memory-engine-switch-0208.md`

## Global Constraints

- Branch `feature/memory-engine-switch`; never commit on `develop` or `main`.
- Tests run only through `make test suite=<file>` from the repo root. Never run a suite file, `bun test` or `claude plugin test` directly.
  - `make test suite=lib/tests/memory.test.sh` (bash and awk only).
  - `make test suite=lib/tests/mods.test.sh` (the mod's `register.test.ts`; green prints `PASS memory: plugin test passed`).
  - `PATH="$HOME/.bun/bin:$PATH" make test suite=lib/tests/memory-feedback.test.sh` (bun is off make's PATH, LRN-271).
  - A green run ends with the line `all suites green`.
- `lib/memory.sh` runs under bash 3.2 and BWK / mawk / gawk awk (BDR-110): no `mapfile`, no associative array, no gawk-only function. `shellcheck lib/memory.sh` stays clean, no new `disable`.
- `lib/memory.sh` stays the only writer and reader of the registries (BDR-129). Never edit a file under `.claude/memory/`; test fixtures live in the suite's `mktemp` dir.
- No value of `lib/memory-feedback/thresholds.ts` changes (BDR-100, BDR-146). Task 6 removes the constant `GATE1_FIX_AT`, which nothing reads after it; that removal is approved in the spec.
- Recall triggers (`fresh`, `idle`, `keyword`), `MIN_CONTENT_WORDS`, `IDLE_MIN_WORDS`, `MAX_CANDS` (30), `MAX_PICKS` (2), `RECALL_CAP` (1500), `RERANK_MS` (5000) and the rerank prompt are unchanged (BDR-146, BDR-125 amendment 2).
- A hook that fails passes the prompt through unchanged; `find` failing or running late injects nothing (contract criterion 5).
- Write like the neighbouring code. The touched files hold 80 columns, 25 logic lines per function, 5 parameters, 5 locals: keep those limits.
- The mod in the working tree is live in every new Claude Code session (LRN-212): a task commits only with its suite green.
- Commits: named files only (`git add <paths>`, never `-A`), message of 50 words at most, no attribution line. A hook may answer with a rewritten command (`rtk git commit …`): run that form once.
- A changed rule, label or wording is patched in every citer in the same commit; each task lists its citers.
- Not touched: `mods/memory/.claude-plugin/plugin.json` (its description names no engine), `ARCHITECTURE.md` (names no engine), CHANGELOG sections of released versions, `.claude/tasks/plans/2026-11-04-memory-recall-spike/recall-bench.ts` (a frozen spike that imports `bm25Rank`: it runs against the commits before this branch, no suite runs it).
- No `/memory-feedback` run from the moment Task 3's `register.ts` change is written (the working-tree mod is live) until Task 5's reader change is written: in between, new records carry `engine` and the old reader would label them as 12-column rows, out of the new sample for good.
- Rollback: once a `/memory-feedback` run has appended 13-column rows, code from before Task 5 refuses `labels.tsv`. Reverting this branch then needs `cut -f1-12` on `~/.claude/memory-feedback/labels.tsv` and its `.bak`, run by the user; the CHANGELOG text of Task 6 says so.
- Before the merge proposal (`/ship-feature` STEP 9): the user runs `bash ~/.claude/lib/memory.sh -C <a repo with registries> find memory recall` on the Mac (BWK awk has never run `find`): it must print at least one `| ID |` row and a coverage line `scored S/L` with S > 0. A failure there is a finding of this run, not a note.

## Review Focus

1. A prompt whose words all vanish under redaction (a bare JWT): no `find` spawn, outcome `none`, `cands` 0, nothing logged. Test FN7, Task 3.
2. `find` rows the mod cannot use (an EVAL row, an ID with no entry in the files it read, a closed status): dropped, never offered to the rerank. Test FN4, Task 3.
3. A session still running the old mod code writes records without `engine`, possibly dated after the switch: they stay out of the new sample whatever their date. Tests M11 (Task 6) and R19 (Task 6).
4. A `labels.tsv` created before the change: its 12-column header and rows stay, 13-column rows are appended, the whole file reads. Test L17, Task 5.
5. `MEM_OUT_MAX` set to a non-number in the user's shell (`28k`, `-5`, `0`, `007`, 8 digits, a space): rc 2 before any output for `show`, `find`, `since`; an empty value means 28000; write verbs and `index` ignore it. Tests T21m, Task 1.

---

### Task 1: `lib/memory.sh`: `show` reserve, rerun order, 5 locals, `MEM_OUT_MAX` validation

**Files:**
- Modify: `lib/memory.sh` (header comment lines 15-20, line 79, `memory_show` lines 704-730, `memory_find` line 819, `memory_since` line 942)
- Test: `lib/tests/memory.test.sh` (lines 1055-1074 and the T24 block)
- Modify: `README.md`, `USAGE.md`, `CHANGELOG.md` (citers)

**Interfaces:**
- Consumes: nothing from other tasks.
- Produces: `_mem_cap_ok` (rc 2 and the stderr line `memory: MEM_OUT_MAX must be a whole number of 1 to 7 digits, no leading zero`), called first by `memory_show`, `memory_find`, `memory_since`. Task 3 relies on `find` exiting non-zero in that case.

- [ ] **Step 1: Raise the caps of the existing `show` tests by 1600**

In `lib/tests/memory.test.sh`, the reserve makes the old small caps print cut lines only. Change exactly these five assignments (the expected outputs stay):

- line 1056: `MEM_OUT_MAX=200` → `MEM_OUT_MAX=1800`
- line 1059: `MEM_OUT_MAX=200` → `MEM_OUT_MAX=1800`
- line 1061: `MEM_OUT_MAX=100` → `MEM_OUT_MAX=1700`
- line 1064: `MEM_OUT_MAX=100` → `MEM_OUT_MAX=1700`
- line 1069: `MEM_OUT_MAX=200` → `MEM_OUT_MAX=1800`

Do not touch the `find` (420) and `since` (560, 470) caps.

- [ ] **Step 2: Write the failing tests**

Insert after the `T21i-rerun-bounded-len` check (line 1074), before the `# T22 find` comment:

```bash
# T21j-m the show / MEM_OUT_MAX follow-ups: a 1600-character reserve for the
# last lines, the rerun IDs in argument order, 5 locals, a validated cap
mkdir -p rdc/.claude/memory
(cd rdc && reg decisions.md decisions_registry BDR R)
{ printf '\n## BDR-001 — big one (2026-10-01)\n\n- **Decision**: %s\n' \
    "$(printf 'x%.0s' $(seq 1 1500))"
  printf '\n## BDR-002 — small one (2026-10-02)\n\n- **Decision**: %s\n' \
    "$(printf 'y%.0s' $(seq 1 300))"; } >> rdc/.claude/memory/decisions.md
fakes=$(seq -f 'BDR-%g' 100 400)
# cap 3400: BDR-001 (about 1550 characters) fits the 1800 of room, BDR-002
# does not, and the 302 IDs left make a full rerun line
out=$(MEM_OUT_MAX=3400 bash "$MEM" -C rdc show BDR-001 BDR-002 $fakes \
  2>/dev/null)
check T21j-reserve-fits "$([ ${#out} -le 3400 ] && echo ok)" ok
line=$(printf '%s\n' "$out" | tail -1)
check T21j-reserve-rerun "${line:0:56}" \
  'show: output cap reached, rerun: memory.sh show BDR-002 '
# cap 1800, the repro: before the reserve, BDR-001 whole plus the rerun
# line printed about 3000 characters
out=$(MEM_OUT_MAX=1800 bash "$MEM" -C rdc show BDR-001 BDR-002 $fakes \
  2>/dev/null)
check T21j-cut-and-rerun-fit "$([ ${#out} -le 1800 ] && echo ok)" ok
check T21j-no-room "$(MEM_OUT_MAX=1600 bash "$MEM" -C rd show BDR-001 BDR-003)" \
  "$(printf '%s\n' \
    'show: BDR-001 cut at the output cap, full text in .claude/memory/decisions.md' \
    'show: output cap reached, rerun: memory.sh show BDR-003')"
# BDR-003 and 92 long IDs fit the 1400 characters (8 + 92 x 15 = 1388);
# BDR-999 is shorter and comes later: counted, never appended
out=$(MEM_OUT_MAX=1800 bash "$MEM" -C rd show BDR-001 BDR-003 \
  $(seq -f 'BDR-1%09g' 1 200) BDR-999 2>/dev/null | tail -1)
check T21k-rerun-order "${out: -42}" \
  'BDR-1000000092 (+109 more IDs after these)'
# spec item 3: every local of memory_show, on any number of `local` lines
check T21l-five-locals "$(awk '/^memory_show\(\)/ { on = 1 }
  on && $1 == "local" { n += NF - 1 }
  on && /^}/ { print n + 0; exit }' "$MEM")" 5
capmsg='memory: MEM_OUT_MAX must be a whole number of 1 to 7 digits, no leading zero'
for bad in 28k -5 0 007 12345678 '1 2'; do
  check "T21m-show-$bad" \
    "$(MEM_OUT_MAX=$bad bash "$MEM" -C rd show BDR-001 2>&1; echo "rc=$?")" \
    "$(printf '%s\nrc=2' "$capmsg")"
done
check T21m-find \
  "$(MEM_OUT_MAX=28k bash "$MEM" -C rd find cache 2>&1; echo "rc=$?")" \
  "$(printf '%s\nrc=2' "$capmsg")"
check T21m-since \
  "$(MEM_OUT_MAX=28k bash "$MEM" -C rd since 2026-10-01 2>&1; echo "rc=$?")" \
  "$(printf '%s\nrc=2' "$capmsg")"
check T21m-empty-is-default \
  "$(MEM_OUT_MAX='' bash "$MEM" -C rd show BDR-003)" "$(rd show BDR-003)"
check T21m-index-ignores \
  "$(MEM_OUT_MAX=28k bash "$MEM" -C rd index blocker >/dev/null 2>&1; echo $?)" 0
mkdir -p rdw/.claude/memory
printf -- '---\ntype: journal\n---\n\n# Journal\n\n## 2026-10-26\n- old\n' \
  > rdw/.claude/memory/journal.md
check T21m-write-ignores \
  "$(MEM_OUT_MAX=28k bash "$MEM" -C rdw journal 'cap ignored' >/dev/null 2>&1; echo $?)" 0
```

The unquoted `$fakes` and `$(seq …)` are meant to split into one argument per ID, like line 1070 of the suite; the suite carries no shellcheck directive, add none.

In the T24 block, after the `T24-mawk-show` check, add:

```bash
  check T24-mawk-show-rerun \
    "$(MEM_OUT_MAX=1800 bash "$MEM" -C rd show BDR-001 BDR-003 BLK-001 | tail -1)" \
    'show: output cap reached, rerun: memory.sh show BDR-003 BLK-001'
```

- [ ] **Step 3: Run the suite to verify it fails**

Run: `make test suite=lib/tests/memory.test.sh`
Expected: red. `FAIL` lines for `T21f-cap-rerun`, `T21f-cap-first-kept`, `T21g-one-entry-over-cap`, `T21i-rerun-bounded-head`, `T21i-rerun-bounded-tail`, `T21j-reserve-rerun`, `T21j-cut-and-rerun-fit`, `T21j-no-room`, `T21k-rerun-order`, `T21l-five-locals`, every `T21m-show-*`, `T21m-find`, `T21m-since`, `T24-mawk-show-rerun` (when mawk is installed). `T21g-cut-on-a-line`, `T21j-reserve-fits`, `T21m-empty-is-default`, `T21m-index-ignores` and `T21m-write-ignores` already pass: they pin behavior the change must keep.

- [ ] **Step 4: Implement in `lib/memory.sh`**

Line 79, add the reserve under the cap:

```bash
MEM_OUT_MAX="${MEM_OUT_MAX:-28000}"  # characters a read verb prints at most
_MEM_SHOW_RESERVE=1600  # of them, kept by show for its cut and rerun lines
```

Replace `memory_show` (lines 704-730) with the two helpers and the new function:

```bash
_mem_cap_ok() {  # → rc 2 and one stderr line unless MEM_OUT_MAX is a whole
  # number of 1 to 7 digits with no leading zero (an empty value is 28000)
  [[ "$MEM_OUT_MAX" =~ ^[1-9][0-9]{0,6}$ ]] && return 0
  echo "memory: MEM_OUT_MAX must be a whole number of 1 to 7 digits," \
    "no leading zero" >&2
  return 2
}

_mem_show_rerun() {  # IDs on stdin, one per line → show's rerun line: the IDs
  # in order while they fit 1400 characters, then a count of the rest; an ID
  # after the first that does not fit is counted, never appended
  awk '!rest && length(left) + length($0) + 1 <= 1400 { left = left " " $0
                                                        next }
       { rest++ }
       END { printf "show: output cap reached, rerun: memory.sh show%s", left
             if (rest) printf " (+%d more IDs after these)", rest
             printf "\n" }'
}

memory_show() {  # <ID>… → each entry in full, argument order, under the cap
  local id text used=0 left="" rc=0
  [ $# -gt 0 ] || { echo "memory: show: no ID given" >&2; return 2; }
  _mem_cap_ok || return 2
  for id in "$@"; do _mem_id_file "$id" >/dev/null || return 2; done
  while IFS= read -r id; do
    if [ -n "$left" ]; then left+=$'\n'"$id"; continue; fi
    text=$(_mem_entry "$(_mem_id_file "$id")" "$id") \
      || { echo "memory: $id: no such entry" >&2; rc=1; continue; }
    if [ $((used + ${#text} + 2)) -le $((MEM_OUT_MAX - _MEM_SHOW_RESERVE)) ]
    then printf '%s\n\n' "$text"; used=$((used + ${#text} + 2))
    elif [ "$used" -gt 0 ]; then left=$id
    else
      _mem_cut $((MEM_OUT_MAX - _MEM_SHOW_RESERVE)) <<< "$text"
      used=$MEM_OUT_MAX
      echo "show: $id cut at the output cap, full text in" \
        "$(_mem_id_file "$id")"
    fi
  done < <(printf '%s\n' "$@" | awk '!seen[$0]++')
  [ -z "$left" ] || _mem_show_rerun <<< "$left"
  return "$rc"
}
```

`memory_find` (line 819), the cap check right after the locals:

```bash
memory_find() {  # <kind|""> <limit> <word>… → ranked live entries, coverage
  local kind=$1 limit=$2 ix file files=()
  _mem_cap_ok || return 2
  shift 2
```

`memory_since` (line 942), the same:

```bash
memory_since() {  # <from> <to> → the window day by day, under the cap
  local ix tab b refs=()
  _mem_cap_ok || return 2
  tab=$(printf '\t')
```

Header comment, replace lines 15-20 (the `show` paragraph) with:

```bash
#   show <ID>…           each entry in full, in argument order, a duplicate
#                 once; an unknown ID is a stderr line and rc 1, the others
#                 print. Read verbs print at most MEM_OUT_MAX characters
#                 (28000, under the 30 KB Bash output limit): a cut is the
#                 last line and names the verb call (keep the same `-C`) or
#                 the file, relative to the project, to read next. show
#                 keeps 1600 of them for its cut and rerun lines (a cap of
#                 1600 or less prints those lines only) and lists the IDs
#                 left in argument order. MEM_OUT_MAX is a whole number of
#                 1 to 7 digits, no leading zero (empty: 28000); any other
#                 value is one stderr line and rc 2 from show, find and
#                 since, before any output
```

- [ ] **Step 5: Run the suite and shellcheck**

Run: `make test suite=lib/tests/memory.test.sh`
Expected: `PASS=<n> FAIL=0`, last line `all suites green`.
Run: `shellcheck lib/memory.sh`
Expected: no output.

- [ ] **Step 6: Patch the citers**

`README.md`, the paragraph starting "`show`, `find` and `since` print at most":
- after the sentence ending "(28000, under the Bash tool's 30 KB output limit)." insert: "`MEM_OUT_MAX` is a whole number of 1 to 7 digits with no leading zero: with any other value the three verbs print one stderr line and exit 2 before any output. `show` keeps 1600 of those characters for its last lines, so a cap of 1600 or less prints those lines only."
- replace "past 1400 characters of IDs, the `show` line counts the others (`+N more IDs after these`)" with "the `show` line lists the IDs left in argument order and, past 1400 characters, counts the others (`+N more IDs after these`)".

`USAGE.md`, the paragraph starting "`show`, `find` et `since` impriment au plus":
- after the sentence ending "(28000, sous la limite de 30 Ko d'une sortie Bash)." insert: "`MEM_OUT_MAX` est un nombre entier de 1 à 7 chiffres, sans zéro en tête : avec une autre valeur, les trois verbes écrivent une ligne sur stderr et sortent en code 2 avant toute sortie. `show` garde 1600 de ces caractères pour ses dernières lignes, donc un plafond de 1600 ou moins n'imprime que celles-ci."
- replace "au-delà de 1400 caractères d'IDs, la ligne de `show` compte les autres (`+N more IDs after these`)" with "la ligne de `show` liste les IDs restants dans l'ordre des arguments et, au-delà de 1400 caractères, compte les autres (`+N more IDs after these`)".

`CHANGELOG.md`, `[Unreleased]` → `### Added` → the "memory read verbs" bullet: replace "Each prints at most `MEM_OUT_MAX` characters (28000); a cut `show` or `since` names the next call, a cut `find` marks its coverage line `(output cap)`." with "Each prints at most `MEM_OUT_MAX` characters (28000; a whole number of 1 to 7 digits with no leading zero, any other value is one stderr line and rc 2 before any output); a cut `show` or `since` names the next call (`show` keeps 1600 characters for that line and lists the remaining IDs in argument order), a cut `find` marks its coverage line `(output cap)`."

- [ ] **Step 7: Commit**

```bash
git add lib/memory.sh lib/tests/memory.test.sh README.md USAGE.md CHANGELOG.md
git commit -m "fix(memory): show keeps room for its last lines, MEM_OUT_MAX validated

show reserves 1600 characters, lists the rerun IDs in argument order and is back to 5 locals; show, find and since refuse a malformed MEM_OUT_MAX with rc 2 before any output."
```

---

### Task 2: mod: read `find` rows, build the query words

**Files:**
- Modify: `mods/memory/hooks/register.ts` (constants near line 452, `parseIndex` line 519, after `tokensOf` line 715)
- Test: `mods/memory/hooks/register.test.ts` (imports line 5, after the `TIMErank` test near line 2038)

**Interfaces:**
- Consumes: nothing from other tasks.
- Produces (Task 3 uses them):
  - `export function parseFind(stdout: string): StatusMap`: ID → `{ status, title }` in rank order; only BDR, LRN and BLK rows.
  - `export function queryWords(text: string): string[]`: redacted content words, each once, in order.
  - Test helpers `findOut(rows: [string, string, string?][]): string` and `WORDY_JWT: string`.

No behavior changes in this task: nothing calls the two functions yet.

- [ ] **Step 1: Write the failing tests**

In `mods/memory/hooks/register.test.ts`, add `parseFind, queryWords,` to the import list from `'./register'` (line 5-15). Then insert after the `TIMErank` test, before the `// ---- recall: switch key, injection log, per-context ledger` comment:

```ts
// ---- the rows of `memory.sh find` and the query words ------------------

/** What `memory.sh find` prints: rows best first, coverage, a no-hit line. */
const findOut = (rows: [string, string, string?][]) => [
  ...rows.map(([id, title, status]) =>
    `| ${id} | 2026-01-01 | ${title} | ${status ?? 'open'} | 1.00 |`),
  `scored 9/9 live (1 closed skipped), ${rows.length} matched, top ` +
    `${rows.length} shown`,
  'no hit for: zzz (entries are English: try other words, or since <date>)',
  '',
].join('\n')

// built at run time: no secret-shaped literal in the repo (BLK-041).
// Six content words before redaction, one JWT after it.
const WORDY_JWT = 'eyJ' + 'a'.repeat(8) + '_bb_cc_dd.eyJ' + 'e'.repeat(8) +
  '.' + 'f'.repeat(8)

test('FD1: parseFind keeps the rank order, the status word and the title',
  () => {
    const got = parseFind(findOut([
      ['LRN-002', 'design notes'], ['BLK-001', 'mod design', 'resolved'],
      ['EVAL-007', 'a check'], ['BDR-010', 'a | b', ''],
    ]))
    expect([...got.keys()]).toEqual(['LRN-002', 'BLK-001', 'BDR-010'])
    expect(got.get('BLK-001'))
      .toEqual({ status: 'resolved', title: 'mod design' })
    // a pipe in the title stays in the title; an empty status reads ''
    expect(got.get('BDR-010')).toEqual({ status: '', title: 'a | b' })
  })

test('FD1b: an index row, a header and prose are not find rows', () => {
  expect(parseFind(INDEX_OUT).size).toBe(0)
  expect(parseFind('| ID | date | title | status | score |').size).toBe(0)
  expect(parseFind('BLK-001 is open | 1.00 |').size).toBe(0)
  // the index reader misreads a 5-cell row: find needs its own
  expect(parseIndex(findOut([['BLK-001', 'x']])).get('BLK-001')?.status)
    .not.toBe('open')
})

test('FD2: queryWords are the redacted content words, each once', () => {
  expect(tokensOf('The Heredoc, a b ÉTÉ 42')).toEqual(['heredoc', 'été', '42'])
  expect(queryWords('Design the MOD design, mod suite!'))
    .toEqual(['design', 'mod', 'suite'])
  const secret = 'sk_live_' + 'a'.repeat(24)
  expect(queryWords(`rotate ${secret} in the vault`))
    .toEqual(['rotate', 'vault'])
  expect(queryWords('ab '.repeat(700) + 'omega')).toEqual(['ab'])
  expect(tokensOf(WORDY_JWT).length >= 5).toBe(true)
  expect(queryWords(WORDY_JWT)).toEqual([])
})

test('TIMEfind: parseFind on 64 KiB, under 50 ms', () => {
  const t0 = now()
  parseFind('| BLK-1 | d | ' + 'x | '.repeat(16000))
  parseFind(('| BLK-1 | d | t | open | 1.0' + ' |'.repeat(300) + '\n')
    .repeat(100))
  expect(now() - t0).toBeLessThan(50)
})

// redact alone gets 50 ms on 64 KiB of words (TIME1); the word split adds
test('TIMEwords: queryWords on 64 KiB, under 100 ms', () => {
  const t0 = now()
  queryWords('ab '.repeat(21000))
  expect(now() - t0).toBeLessThan(100)
})
```

- [ ] **Step 2: Run the suite to verify it fails**

Run: `make test suite=lib/tests/mods.test.sh`
Expected: red, `FAIL memory: plugin test rc=…` (the module has no `parseFind` export).

- [ ] **Step 3: Implement in `mods/memory/hooks/register.ts`**

After the `INDEX_ROW` constant (line 452-455), add:

```ts
// a `find` row ends with its score cell; a 4-cell index row never matches
const FIND_ROW = new RegExp(
  '^\\|[ \\t]{0,5}((?:BDR|LRN|BLK)-\\d+)[ \\t]{0,5}\\|[^|]{0,40}\\|' +
    '(.{0,900})\\|([^|]{0,100})\\|[ \\t]{0,5}\\d{1,12}\\.\\d{2}' +
    '[ \\t]{0,5}\\|[ \\t]{0,5}$',
)
```

Replace `parseIndex` (lines 514-529, docstring included) with:

```ts
/** ID -> status word and title, in print order, for the rows `row` reads. */
function tableRows(stdout: string, row: RegExp): StatusMap {
  const rows: StatusMap = new Map()
  for (const line of stdout.split('\n')) {
    const m = row.exec(line.slice(0, MAX_INDEX_ROW))
    if (m === null) continue
    const word = (m[3] ?? '').trim().match(/^[A-Za-z]+/)?.[0] ?? ''
    const title = (m[2] ?? '').trim()
    rows.set(m[1] ?? '', { status: word.toLowerCase(), title })
  }
  return rows
}

/**
 * ID -> status word and title, from the rows `memory.sh index` prints
 * (`| ID | Date | Title | Status |`); the status is its lowercased first
 * word, `''` when empty.
 */
export function parseIndex(stdout: string): StatusMap {
  return tableRows(stdout, INDEX_ROW)
}

/**
 * ID -> status word and title, best first, from the entry rows `memory.sh
 * find` prints (`| ID | date | title | status | score |`). An EVAL row, the
 * coverage line and the `no hit for:` line match nothing.
 */
export function parseFind(stdout: string): StatusMap {
  return tableRows(stdout, FIND_ROW)
}
```

After `tokensOf` (line 711-715), add:

```ts
// what `redact` leaves in place of a secret: never a query word
const REDACTED = /<redacted(?::[a-z-]{1,20})?>/g

/**
 * The words `memory.sh find` ranks on: the prompt redacted (the words leave
 * the process in an argv, BDR-057), then its content words, each once, in
 * order. [] when the redaction leaves none.
 */
export function queryWords(text: string): string[] {
  // redact first: a secret straddling the cut would escape its pattern
  const asked = cap(redact(cap(text, MAX_REGEX_INPUT)), MAX_QUERY)
  return [...new Set(tokensOf(asked.replace(REDACTED, ' ')))]
}
```

- [ ] **Step 4: Run the suite to verify it passes**

Run: `make test suite=lib/tests/mods.test.sh`
Expected: `PASS memory: plugin test passed`, last line `all suites green`.

- [ ] **Step 5: Commit**

```bash
git add mods/memory/hooks/register.ts mods/memory/hooks/register.test.ts
git commit -m "feat(memory): read memory.sh find rows and build the query words

parseFind reads find's rows in rank order with a regex of its own; queryWords gives the redacted content words of a prompt, each once. Nothing calls them yet."
```

---

### Task 3: mod: prompt recall ranks through `memory.sh find`

**Files:**
- Modify: `mods/memory/hooks/register.ts` (`statusMap` area line 666, BM25 block lines 705-757, `Registries` / `loadRegistries` lines 806-863, `LogRecord` / `isLogRecord` lines 978-1014, `noteFor` line 1614, `candidatesFor` to `additions` lines 1709-1824)
- Test: `mods/memory/hooks/register.test.ts`
- Modify: `README.md`, `USAGE.md`, `CHANGELOG.md`, `skills/prune-memory/SKILL.md` (citers)

**Interfaces:**
- Consumes: `parseFind`, `queryWords`, `findOut`, `WORDY_JWT` (Task 2); `find` exits non-zero on a malformed `MEM_OUT_MAX` (Task 1).
- Produces:
  - `LogRecord.engine?: 'find'` on prompt records; `isLogRecord` accepts an absent `engine` or `'find'` only (Task 5 reads `rec.engine`).
  - `candidatesFor(st, key, entries, ranked)`, `injectPicks(st, key, answer, cands)` (Task 4 edits both).
  - The log line `memory: memory.sh find failed or timed out; recall skipped`.
- Removed: `bm25Rank`, `docOf`, `scoreOf`, `Doc`, `BM25_K1`, `BM25_B`, and the `entries` / `status` fields of `Registries`.

- [ ] **Step 1: Give the test world a `find` process**

In `mods/memory/hooks/register.test.ts`:

After the `INDEX_OUT` constant, the default `find` answer: a well-formed run that matched nothing (an empty stdout now reads as a failed `find`, Task 3 5b):

```ts
const FIND_NONE = 'scored 0/0 live (0 closed skipped), 0 matched, ' +
  'top 0 shown\n'
```

`World` type, after the `proc` field:

```ts
  proc: Proc // what `memory.sh index` does now
  find: Proc // what `memory.sh find` does now
```

`boot`, in the `w` literal, replace `proc: { stdout: INDEX_OUT }, runs: [], home: HOME,` with:

```ts
    proc: { stdout: INDEX_OUT }, find: { stdout: FIND_NONE }, runs: [],
    home: HOME,
```

`boot`, in the `process.run` bottom hook, replace the five lines from `w.runs.push([...e.argv])` to the `const done = …` statement with:

```ts
    w.runs.push([...e.argv])
    const proc = e.argv[4] === 'find' ? w.find : w.proc
    if (proc === 'throw') throw new Error('spawn failed')
    if (proc === 'hang') return await new Promise<never>(() => undefined)
    const done = proc === 'exit2'
      ? { exitCode: 2, stdout: '' } : { exitCode: 0, stdout: proc.stdout }
```

`fakeApi`, replace its `process:` member with:

```ts
  process: { run: async (argv: string[]) => ({ exitCode: 0,
    stdout: ((argv[4] === 'find' ? w.find : w.proc) as { stdout: string })
      .stdout }) },
```

After the `REC_INDEX` constant, add:

```ts
const REC_FIND = findOut([['BLK-001', 'mod design'],
  ['LRN-002', 'design notes']])
```

`bootRecall`, add the `find` answer:

```ts
async function bootRecall($: Engine, on: On, o: Opts = {}) {
  const r = await bootNotes($, on, { files: REC_FILES, ...o })
  r.w.proc = { stdout: REC_INDEX }
  r.w.find = { stdout: REC_FIND }
  r.w.model = { text: 'BLK-001' }
  return r
}
```

- [ ] **Step 2: Move the existing recall tests to the `find` answer**

Still in `register.test.ts`:

1. Import list: remove `bm25Rank`.
2. Delete the `RB_ENTRIES` constant and the tests `RB1`, `RB1b` and `RB5` (they test `bm25Rank`; the `tokensOf` assertion of RB1 lives in FD2).
3. In `LO4`, `LF2` and `IR11d`, replace the statement that sets `w.proc = { stdout: rowsOut([...]).replace(/open/g, 'superseded') }` with:

```ts
  w.find = { stdout: findOut([['BLK-001', 'x', 'superseded'],
    ['LRN-002', 'y', 'superseded']]) }
```

4. `SP1`: replace the `w.proc = { stdout: rowsOut(ids.map(id => [id, 't'.repeat(89) + id.slice(-1)])) }` statement with:

```ts
  w.find = { stdout: findOut(ids.map((id): [string, string] =>
    [id, 't'.repeat(89) + id.slice(-1)])) }
```

5. `TE9`: keep its `w.proc = …` statement (the known-error line reads `index`) and add after it:

```ts
  w.find = { stdout: findOut([1, 2, 3, 4, 5].map((n): [string, string] =>
    [`BLK-00${n}`, 't'.repeat(89) + n])) }
```

6. `RB8`: replace its `w.proc = { stdout: rowsOut([...]) }` statement with:

```ts
    w.find = { stdout: findOut([
      ['BLK-001', 't'.repeat(89) + '1'], ['BLK-002', 'beta']]) }
```

7. `PC2` never reached the recall (no fresh context, no rule word in `GO`). Make it reach it: after `st.pending = ['commit fix: y']` add `onContextStart(st, 's1')`, and after `w.proc = { stdout: REC_INDEX }` add `w.find = { stdout: REC_FIND }`.
8. `KEYS`: add `'engine'`:

```ts
const KEYS = ['agent', 'at', 'cands', 'channel', 'engine', 'ids', 'ms',
  'outcome', 'session', 'trigger']
```

9. `IR11`: in its `toMatchObject` literal add `engine: 'find'` after `outcome: 'injected'`.
10. Replace the two `IR10` tests (the `for (const proc of ['throw', 'exit2'] as const)` loop) with:

```ts
const FIND_FAILED =
  'memory: memory.sh find failed or timed out; recall skipped'

for (const proc of ['throw', 'exit2'] as const) {
  test(`IR10: find ${proc}: no ask, prompt unchanged, one log line`, async (
    $, on,
  ) => {
    const { w, seen } = await bootRecall($, on)
    w.find = proc
    await start($)
    await say($, GO)
    await say($, DESIGN)
    expect(w.asks).toEqual([])
    expect(seen).toEqual([undefined, undefined])
    expect(await askMeta(w))
      .toEqual([['none', 0, undefined], ['none', 0, undefined]])
    expect(w.logs).toEqual([FIND_FAILED])
  })
}

test('IR10b: a find that never settles passes the prompt at 2500 ms', async (
  $, on,
) => {
  const { w, seen } = await bootRecall($, on)
  w.find = 'hang'
  await start($)
  const p = say($, GO)
  await w.clock.advance(2500)
  await p
  expect(w.asks).toEqual([])
  expect(seen).toEqual([undefined])
  expect(await askMeta(w)).toEqual([['none', 0, undefined]])
  expect(w.logs).toEqual([FIND_FAILED])
})

test('IR10c: HOME unset: no find run, no ask, one log line', async ($, on) => {
  const { w, seen } = await bootRecall($, on)
  w.home = undefined
  await start($)
  await say($, GO)
  expect(w.runs).toEqual([])
  expect(seen).toEqual([undefined])
  expect(w.logs).toEqual([FIND_FAILED])
})

test('IR10d: a find with no row asks nothing and logs nothing', async (
  $, on,
) => {
  const { w, seen } = await bootRecall($, on)
  w.find = { stdout: findOut([]) }
  await start($)
  await say($, GO)
  expect(w.asks).toEqual([])
  expect(seen).toEqual([undefined])
  expect(w.logs).toEqual([])
  // find ranked (nothing): the ask is in the find sample
  expect((await loadLog(storeApi(w), ROOT))[0]?.engine).toBe('find')
})

test('IR10e: exit 0 without a coverage line is a failed find', async (
  $, on,
) => {
  const { w, seen } = await bootRecall($, on)
  w.find = { stdout: '| BLK-001 | d | mod design | open | 1.00 | new |\n' }
  await start($)
  await say($, GO)
  expect(w.asks).toEqual([])
  expect(seen).toEqual([undefined])
  expect(w.logs).toEqual([FIND_FAILED])
})

test('IR10f: an ask find did not rank carries no engine', async ($, on) => {
  const { w } = await bootRecall($, on)
  await start($)
  w.find = 'exit2'
  await say($, GO) // a failed find
  w.find = { stdout: REC_FIND }
  // `why` triggers (keyword) yet is a stop word: no query word, no spawn
  await say($, WORDY_JWT + ' why')
  const log = await loadLog(storeApi(w), ROOT)
  expect(log).toHaveLength(2)
  expect(log.every(r => !('engine' in r))).toBe(true)
})
```

`IR11c` and `IR11d` keep `KEYS` with `engine` (a `none` answer and a no-candidate ask both had a `find` ranking).

11. Replace the test `registries load once per prompt for the note and the recall` with:

```ts
test('FN2: a note and a recall run index and find once each', async (
  $, on,
) => {
  const { w } = await bootRecall($, on)
  await start($)
  await run($, w, 'git commit -m "fix: y"')
  const before = w.runs.length
  await say($, GO)
  expect(w.runs.slice(before).map(r => r[4]).sort())
    .toEqual(['find', 'index'])
})

test('FN2b: a note without a trigger runs index alone', async ($, on) => {
  const { w } = await bootRecall($, on)
  await start($)
  await say($, GO) // spends the fresh trigger
  await run($, w, 'git commit -m "fix: y"')
  const before = w.runs.length
  await say($, NOTES)
  expect(w.runs.slice(before).map(r => r[4])).toEqual(['index'])
})
```

- [ ] **Step 3: Write the new failing tests**

Add after `FN2b`:

```ts
test('FN1: the find argv: --limit 100 first, the content words, no --kind',
  async ($, on) => {
    const { w } = await bootRecall($, on)
    await start($)
    await say($, GO)
    expect(w.runs).toEqual([['bash', `${HOME}/.claude/lib/memory.sh`, '-C',
      ROOT, 'find', '--limit', '100', 'va', 'concevoir', 'suite', 'mod',
      'memory', 'recall']])
  })

test('FN3: the candidates keep the order of the find rows', async ($, on) => {
  const { w } = await bootRecall($, on)
  w.find = { stdout: findOut([['LRN-002', 'design notes'],
    ['BLK-001', 'mod design']]) }
  await start($)
  await say($, GO)
  expect(w.asks[0]?.prompt).toContain('Candidates:\n' +
    'LRN-002 | design notes | Write design notes before coding.\n' +
    'BLK-001 | mod design | Keep the suite small and concevoir the mod ' +
    'first.\n')
})

test('FN4: EVAL, unread and closed IDs are not candidates', async ($, on) => {
  const { w } = await bootRecall($, on)
  w.find = { stdout: findOut([['EVAL-007', 'a check'], ['BDR-077', 'no file'],
    ['BLK-001', 'mod design', 'superseded'], ['LRN-002', 'design notes']]) }
  await start($)
  await say($, GO)
  const asked = w.asks[0]?.prompt ?? ''
  expect(asked).toContain('Candidates:\nLRN-002 | design notes')
  for (const id of ['BLK-001', 'BDR-077', 'EVAL-007']) {
    expect(asked).not.toContain(id)
  }
  expect((await askMeta(w))[0]?.[1]).toBe(1)
})

test('FN5: at most 30 candidates reach the rerank', async ($, on) => {
  const ids = Array.from({ length: 35 }, (_, i) => `LRN-${100 + i}`)
  const { w } = await bootRecall($, on, { files: { [LRN]:
    ids.map(id => entryText(id, 't', 'Pattern', 'Do it.')).join('\n') } })
  w.find = { stdout: findOut(ids.map((id): [string, string] => [id, 't'])) }
  w.model = { text: 'none' }
  await start($)
  await say($, GO)
  expect((await askMeta(w))[0]?.[1]).toBe(30)
  expect(w.asks[0]?.prompt).toContain('LRN-129 | t | Do it.')
  expect(w.asks[0]?.prompt).not.toContain('LRN-130')
})

test('FN6: a secret in the prompt never reaches the find argv', async (
  $, on,
) => {
  const { w } = await bootRecall($, on)
  const secret = 'sk_live_' + 'a'.repeat(24)
  await start($)
  await say($, `design the mod suite with ${secret} please`)
  const argv = w.runs[0] ?? []
  expect(argv.slice(7)).toEqual(['design', 'mod', 'suite', 'please'])
  expect(argv.join(' ')).not.toContain('aaaa')
})

test('FN7: a prompt the redaction empties runs nothing and asks nothing',
  async ($, on) => {
    const { w, seen } = await bootRecall($, on)
    await start($)
    await say($, WORDY_JWT)
    expect(w.runs).toEqual([])
    expect(w.asks).toEqual([])
    expect(seen).toEqual([undefined])
    expect(await askMeta(w)).toEqual([['none', 0, undefined]])
    expect(w.logs).toEqual([])
  })

test('FN8: the injected title is the one of the find row', async ($, on) => {
  const { w, seen } = await bootRecall($, on)
  w.find = { stdout: findOut([['BLK-001', 'ranked title']]) }
  await start($)
  await say($, GO)
  expect(seen).toEqual([['memory recall:\nBLK-001 ranked title \u2014 Keep ' +
    'the suite small and concevoir the mod first.']])
})

test('LG9: isLogRecord takes no engine or find, nothing else', () => {
  expect(isLogRecord(REC(1))).toBe(true)
  expect(isLogRecord({ ...REC(1), engine: 'find' })).toBe(true)
  expect(isLogRecord({ ...REC(1), engine: 'bm25' })).toBe(false)
  expect(isLogRecord({ ...REC(1), engine: '' })).toBe(false)
})
```

At the end of the file (after `FR4`), add:

```ts
test('TE10: a tool record carries no engine', async ($, on) => {
  const w = await bootKnown($, on)
  await failing($, w, EXIT1 + KN_SPAN)
  const [rec] = await loadLog(storeApi(w), ROOT)
  expect(rec?.channel).toBe('tool')
  expect(Object.keys(rec ?? {})).not.toContain('engine')
})
```

- [ ] **Step 4: Run the suite to verify it fails**

Run: `make test suite=lib/tests/mods.test.sh`
Expected: red, `FAIL memory: plugin test rc=…`.

- [ ] **Step 5: Implement in `mods/memory/hooks/register.ts`**

**5a. Remove the BM25 block.** Delete the constants `BM25_K1` and `BM25_B` (lines 707-708), the `Doc` type, `docOf`, `scoreOf` and `bm25Rank` (lines 717-757). `TOKEN`, `MAX_QUERY`, `MAX_DOC`, `MAX_PICKS`, `STOP_WORDS`, `tokensOf`, `REDACTED` and `queryWords` stay.

**5b. Add the `find` spawn** after `statusMap` (line 666-677):

```ts
const FIND_LIMIT = 100 // rows asked of `find`; the filters keep 30
const FIND_COVERAGE = /^scored \d+\/\d+ live /m // ends every `find` answer
const FIND_FAILED =
  'memory: memory.sh find failed or timed out; recall skipped'

/**
 * The rows `memory.sh find` ranks for `words`, best first. `undefined` when
 * it exits non-zero, runs late, HOME is unset or its output has no coverage
 * line: logged once, no recall. A changed row format with the coverage
 * line intact still reads as no match (pinned by FD1 and T22b).
 */
async function findRows(
  $: Api,
  st: State,
  root: string,
  words: string[],
): Promise<StatusMap | undefined> {
  try {
    const home = await $.env.get('HOME')
    const out = home
      ? await runWithin($, ['bash', `${home}/.claude/lib/memory.sh`, '-C',
        root, 'find', '--limit', String(FIND_LIMIT), ...words])
      : undefined
    if (out !== undefined && FIND_COVERAGE.test(out)) return parseFind(out)
  } catch {
    // an env read that throws is a failed find too
  }
  logOnce(st, $, 'find', FIND_FAILED)
  return undefined
}
```

**5c. `Registries` and `loadRegistries`** (lines 806-863). Replace the `Registries` type and `loadRegistries` with:

```ts
type Registries = { index: Map<string, string>; note: string }
```

```ts
/** The error index over the BLK and LRN ones of `entries`. */
const errorIndex = (entries: Entry[], status: StatusMap | undefined) =>
  buildIndex(entries.filter(e => FAILURE_KINDS.has(e.kind)), status)

/**
 * The error index over the BLK and LRN entries of the named registries,
 * read with their statuses. No registry read: no process run.
 */
async function loadRegistries(
  $: Api,
  root: string,
  names: string[],
): Promise<Registries> {
  const { texts, note } = await readRegistries($, root, names)
  const status = texts.length > 0 ? await statusMap($, root) : undefined
  const lost = texts.length > 0 && status === undefined
  return {
    index: errorIndex(assembleEntries(texts, status ?? new Map()), status),
    note: lost ? `${note}; status reader unavailable` : note,
  }
}
```

`errorIndex` goes after the `FAILURE_KINDS` constant (it reads it). `formatPending` and `pendingAnswer` are unchanged: they read `rx.index` and `rx.note` only.

**5d. The log record** (lines 978-1014). Replace the comment, the type and `isLogRecord`:

```ts
// `trigger` and `outcome` are absent on records written before 4c's
// review; `cands` and `ms` on records written before 4d.1; `engine` on
// prompt records ranked by the mod's own BM25, on prompt asks `find` did
// not rank (no word, `find` failed), and on every tool record.
export type LogRecord = {
  at: number
  session: string
  agent: string
  channel: 'prompt' | 'tool'
  ids: string[]
  trigger?: Trigger
  outcome?: Outcome
  cands?: number // prompt: the candidates `find` ranked, after the filters
  ms?: number // prompt: rerank wall time, when a rerank ran
  engine?: 'find' // prompt: what ranked the candidates
}
```

```ts
/** A well-formed log record; the 4d reader imports it (LRN-261). */
export function isLogRecord(v: unknown): v is LogRecord {
  const r = v as Partial<LogRecord> | null
  return typeof r === 'object' && r !== null &&
    typeof r.at === 'number' && typeof r.session === 'string' &&
    typeof r.agent === 'string' &&
    (r.channel === 'prompt' || r.channel === 'tool') &&
    Array.isArray(r.ids) && r.ids.every(i => typeof i === 'string') &&
    (r.trigger === undefined || TRIGGERS.includes(r.trigger)) &&
    (r.outcome === undefined || OUTCOMES.includes(r.outcome)) &&
    isCount(r.cands) && isCount(r.ms) &&
    (r.engine === undefined || r.engine === 'find')
}
```

**5e. `noteFor`** (line 1614) takes the index, not the registries:

```ts
/** The note for the oldest unnoted milestone; clears what it covers. */
async function noteFor(
  $: Api,
  st: State,
  at: Where,
  index: Map<string, string>,
): Promise<string> {
  const first = st.pending[0] ?? ''
  st.pending = []
  const n = await newFailureCount($, st, at, index)
  return `memory: ${first} \u2014 ${n} new failure mode(s) this session;` +
    ' /capitalize when ready.'
}
```

**5f. `candidatesFor`** (line 1709). Replace it with:

```ts
/**
 * The entries `find` ranked that the prompt may still get, best first: the
 * ones the mod read, live, and not injected in the context yet.
 */
function candidatesFor(
  st: State,
  key: string,
  entries: Entry[],
  ranked: StatusMap,
): Entry[] {
  const skip = st.seen.get(key) ?? new Set<string>()
  const byId = new Map(entries.map(e => [e.id, e]))
  const open: Entry[] = []
  for (const [id, row] of ranked) {
    const e = byId.get(id)
    // `find` already drops closed entries; isLive guards a version skew
    if (e === undefined || skip.has(id) || !isLive(ranked, id)) continue
    open.push({ ...e, title: clip(row.title, MAX_TITLE) })
  }
  return open.slice(0, MAX_CANDS)
}
```

`picksOf`, `claimPicks`, `injectPicks` and `pickRecall` are unchanged in this task.

**5g. `recallFor`, the read and `additions`** (lines 1777-1824). Replace `recallFor` and `additions` with:

```ts
const ALL_FILES = ['decisions.md', ...FAILURE_FILES]

type Need = { note: boolean; words: string[] }
type Memory = {
  entries: Entry[]
  status: StatusMap | undefined // `index`, asked when a note is due
  ranked: StatusMap | undefined // `find`, asked when there are words
}

/**
 * What a prompt reads: the registry entries, then `index` for a note and
 * `find` for a recall, run together (one 2.5 s wait at most). No registry
 * read: no process run.
 */
async function readMemory(
  $: Api,
  st: State,
  root: string,
  need: Need,
): Promise<Memory> {
  const { texts } = await readRegistries($, root, ALL_FILES)
  const read = texts.length > 0
  const [status, ranked] = await Promise.all([
    read && need.note ? statusMap($, root) : undefined,
    read && need.words.length > 0
      ? findRows($, st, root, need.words) : undefined,
  ])
  return { entries: assembleEntries(texts, new Map()), status, ranked }
}

/** `engine` names the ranking only when `find` gave one: an ask with no
 * word, no registry read or a failed `find` stays out of the find sample. */
const engineOf = (mem: Memory) =>
  mem.ranked === undefined ? {} : { engine: 'find' as const }

/**
 * The recall block for a prompt: `find`'s candidates, haiku picks, the
 * ledger claim. Every ask is logged with its outcome; '' when nothing is
 * injected. Without a ranking (no word, or `find` failed) there is no
 * candidate.
 */
async function recallFor(
  $: Api,
  st: State,
  ask: Ask,
  mem: Memory,
): Promise<string> {
  const key = contextKey(ask.at.id, undefined)
  const cands = mem.ranked === undefined
    ? [] : candidatesFor(st, key, mem.entries, mem.ranked)
  const got = cands.length === 0
    ? nothing('none')
    : await pickRecall($, st, key, ask.text, cands)
  const record = {
    at: await $.clock.now(), session: ask.at.id, agent: 'main',
    ids: got.ids, trigger: ask.trigger, outcome: got.outcome,
    cands: cands.length, ...(got.ms === undefined ? {} : { ms: got.ms }),
  }
  await appendLog($, st, ask.at.root,
    { ...record, channel: 'prompt', ...engineOf(mem) })
    .catch(() => undefined)
  return got.block
}

/** The contexts a prompt adds: the 4b note, then the recall block. */
async function additions(
  $: Api,
  st: State,
  at: Where,
  text: string,
  trigger: Ask['trigger'] | undefined,
): Promise<string[]> {
  const noting = st.pending.length > 0
  const words = trigger === undefined ? [] : queryWords(text)
  const mem = await readMemory($, st, at.root, { note: noting, words })
  // separate failures: a throw in one never drops the other
  // re-checked after the read: a racing prompt may have taken the note
  const note = noting && st.pending.length > 0
    ? await noteFor($, st, at, errorIndex(mem.entries, mem.status))
      .catch(() => {
        warnOnce(st, $, 'prompt.submit', 'note')
        return ''
      })
    : ''
  const block = trigger !== undefined
    ? await recallFor($, st, { at, text, trigger }, mem).catch(() => '')
    : ''
  return [note, block].filter(part => part !== '')
}
```

`ALL_FILES` keeps its single definition, moved above `readMemory` as shown. This block replaces everything from the old `recallFor` docstring to the end of the old `additions`.

- [ ] **Step 6: Run the suite to verify it passes**

Run: `make test suite=lib/tests/mods.test.sh`
Expected: `PASS memory: plugin test passed`, last line `all suites green`.

Then confirm nothing names the removed ranking:
Run: `command grep -n -E 'bm25|BM25' mods/memory/hooks/register.ts`
Expected: one hit, the `LogRecord` comment "ranked by the mod's own BM25".

- [ ] **Step 7: Patch the citers**

`README.md`, "Memory capture (memory mod)" section:
- "Recall" bullet: replace "BM25 ranks the live BDR, LRN and BLK entries, one haiku call keeps at most 2, bounded to 5 seconds." with "`lib/memory.sh find` ranks the live entries on the prompt's content words (redacted before they leave the mod), the mod keeps the first 30 BDR, LRN and BLK ones it has not shown yet, and one haiku call keeps at most 2, bounded to 5 seconds."
- same bullet: replace "Any failure or timeout injects nothing." with "Any failure or timeout injects nothing; a `find` that fails or runs past its 2-second timeout logs one line."
- "Recall switch" bullet: replace "a prompt ask also logs `cands` (BM25 candidates after the seen filter) and `ms` (rerank wall time, when a rerank ran)." with "a prompt ask also logs `cands` (the candidates `find` ranked, after the filters), `ms` (rerank wall time, when a rerank ran) and `engine` (`find` when `find` ranked the ask; absent on records of the earlier in-mod ranking and on asks `find` did not rank)."
- "Recall residuals" bullet: after "Each failing command that matches an entry spawns one `memory.sh index`." insert "A recall prompt spawns one `memory.sh find`, plus one `index` when a milestone note is due, run together. The `find` ranking was not compared with the earlier in-mod ranking before it shipped: `/memory-feedback` gives the first figure. The prompt's content words, redacted, reach `find` as process arguments: another local user can read them in `/proc` while it runs."

`USAGE.md`, "Capture mémoire (mod memory)" section:
- "Rappel" bullet: replace "BM25 classe les entrées BDR, LRN et BLK vivantes, un appel haiku en garde 2 au plus, borné à 5 secondes." with "`lib/memory.sh find` classe les entrées vivantes sur les mots de contenu du prompt (expurgés avant de quitter le mod), le mod garde les 30 premières BDR, LRN et BLK qu'il n'a pas encore montrées, et un appel haiku en garde 2 au plus, borné à 5 secondes."
- same bullet: replace "Un échec ou un dépassement n'injecte rien." with "Un échec ou un dépassement n'injecte rien ; un `find` qui échoue ou dépasse son délai de 2 secondes écrit une ligne dans le journal du moteur."
- "Interrupteur du rappel" bullet: replace "une demande sur prompt note aussi `cands` (candidats BM25 après le filtre des entrées déjà vues) et `ms` (durée du rerank, quand il a tourné)." with "une demande sur prompt note aussi `cands` (candidats classés par `find`, après les filtres), `ms` (durée du rerank, quand il a tourné) et `engine` (`find` quand `find` a classé la demande ; absent des enregistrements de l'ancien classement interne au mod et des demandes que `find` n'a pas classées)."
- "Limites du rappel" bullet: after "Chaque commande en échec qui correspond à une entrée lance un `memory.sh index`." insert "Un prompt avec rappel lance un `memory.sh find`, plus un `index` quand une note de jalon est due, les deux en même temps. Le classement de `find` n'a pas été comparé à l'ancien classement interne avant la livraison : `/memory-feedback` donnera le premier chiffre. Les mots de contenu du prompt, expurgés, arrivent à `find` en arguments du processus : un autre utilisateur local peut les lire dans `/proc` pendant qu'il tourne."

`skills/prune-memory/SKILL.md` (line 205): replace "narrowed to the concrete trigger so BM25 and the" with "narrowed to the concrete trigger so `memory.sh find` and the" (rewrap the paragraph at 80 columns if the line passes it).

`CHANGELOG.md`, `[Unreleased]` → `### Changed`, add as the first bullet:

```markdown
- **memory recall engine**: the memory mod ranks its prompt recall candidates with `lib/memory.sh find` on the prompt's redacted content words, in place of its own BM25: one ranking for the CLI and the mod. The haiku rerank, the triggers and the 1500-character budget are unchanged. One `find` per recall prompt, run together with `index` when a milestone note is due; a `find` that fails or runs past its 2 s timeout injects nothing and logs one line. Prompt records that `find` ranked carry `engine: find`. Not compared with the earlier ranking before shipping: `/memory-feedback` gives the first figure. Tests: `mods/memory/hooks/register.test.ts` (FN1-FN8, IR10).
```

- [ ] **Step 8: Run the mod suite again and commit**

Run: `make test suite=lib/tests/mods.test.sh`
Expected: `all suites green`.

```bash
git add mods/memory/hooks/register.ts mods/memory/hooks/register.test.ts \
  README.md USAGE.md CHANGELOG.md skills/prune-memory/SKILL.md
git commit -m "feat(memory): prompt recall ranks through memory.sh find

The mod spawns find on the redacted content words, keeps its parser for the lesson and the error index, and drops its own BM25. A failing or late find injects nothing and logs once. Prompt records find ranked carry engine find."
```

---

### Task 4: mod: no repeat after a compaction

**Files:**
- Modify: `mods/memory/hooks/register.ts` (`State` line 14, `newState` line 1163, `candidatesFor`, `injectPicks` line 1745, `endContext` line 1344, `resetContext` line 1354)
- Test: `mods/memory/hooks/register.test.ts` (`ledger` and the `CS` tests near line 2085, `IR6` near line 2570, end of file)
- Modify: `README.md`, `USAGE.md`, `CHANGELOG.md` (citers)

**Interfaces:**
- Consumes: `candidatesFor(st, key, entries, ranked)` and `injectPicks(st, key, answer, cands)` as Task 3 left them.
- Produces: `State.recalled: Map<string, Set<string>>`, keyed by the session's main context key (`contextKey(session, undefined)`, i.e. `<session>:main`).

- [ ] **Step 1: Write the failing tests**

In `register.test.ts`, replace `ledger` and the tests `CS1`, `CS2`, `CS3`, `CS5` with:

```ts
function ledger() {
  const st = newState()
  for (const key of ['s1:main', 's1:a1', 's2:main']) {
    st.seen.set(key, new Set(['BLK-001']))
    st.spent.set(key, 100)
  }
  for (const key of ['s1:main', 's2:main']) {
    st.recalled.set(key, new Set(['BLK-001']))
  }
  return st
}

test('CS1: startup, clear and compact reset the session, mark it fresh',
  () => {
    for (const source of ['startup', 'clear', 'compact']) {
      const st = ledger()
      resetContext(st, source, 's1', undefined)
      expect([...st.seen.keys()]).toEqual(['s2:main'])
      expect([...st.spent.keys()]).toEqual(['s2:main'])
      expect([...st.fresh]).toEqual(['s1'])
    }
  })

test('CS1b: startup and clear forget the recalled IDs, compact keeps them',
  () => {
    for (const source of ['startup', 'clear']) {
      const st = ledger()
      resetContext(st, source, 's1', undefined)
      expect([...st.recalled.keys()]).toEqual(['s2:main'])
    }
    const st = ledger()
    resetContext(st, 'compact', 's1', undefined)
    expect([...st.recalled.keys()]).toEqual(['s1:main', 's2:main'])
  })

test('CS2: resume and fork change nothing', () => {
  const st = ledger()
  resetContext(st, 'resume', 's1', undefined)
  resetContext(st, 'fork', 's1', undefined)
  expect([...st.seen.keys()]).toEqual(['s1:main', 's1:a1', 's2:main'])
  expect([...st.spent.values()]).toEqual([100, 100, 100])
  expect([...st.recalled.keys()]).toEqual(['s1:main', 's2:main'])
  expect(st.fresh.size).toBe(0)
})

test('CS3: an agent start resets only that agent key', () => {
  const st = ledger()
  resetContext(st, 'startup', 's1', 'a1')
  expect([...st.seen.keys()]).toEqual(['s1:main', 's2:main'])
  expect([...st.spent.keys()]).toEqual(['s1:main', 's2:main'])
  expect([...st.recalled.keys()]).toEqual(['s1:main', 's2:main'])
  expect(st.fresh.size).toBe(0)
})

test('CS5: endContext clears only the ending session', () => {
  const st = ledger()
  for (const id of ['s1', 's2']) {
    st.fresh.add(id)
    st.lastPrompt.set(id, 5)
  }
  endContext(st, 's1')
  expect([...st.seen.keys()]).toEqual(['s2:main'])
  expect([...st.spent.keys()]).toEqual(['s2:main'])
  expect([...st.recalled.keys()]).toEqual(['s2:main'])
  expect([...st.fresh]).toEqual(['s2'])
  expect([...st.lastPrompt.keys()]).toEqual(['s2'])
})
```

Leave `CS4` and `onContextStart is the one reset` as they are.

Replace the test `IR6` with:

```ts
test('IR6: a compaction asks again and never repeats an entry, a clear does',
  async ($, on) => {
    const { w, seen } = await bootRecall($, on)
    await start($)
    await say($, GO)
    await start($, 'compact')
    await say($, GO)
    expect(w.asks).toHaveLength(2)
    expect(w.asks[1]?.prompt).not.toContain('BLK-001')
    expect(w.asks[1]?.prompt).toContain('LRN-002 | design notes')
    expect(seen).toEqual([[BLOCK1], undefined])
    await start($, 'resume')
    await say($, NOTES)
    expect(w.asks).toHaveLength(2)
    await start($, 'clear')
    await say($, GO)
    expect(seen[3]).toEqual([BLOCK1])
  })
```

At the end of the file add:

```ts
test('TE11: a compaction lets the known line name the entry again', async (
  $, on,
) => {
  const w = await bootKnown($, on)
  const first = await failing($, w, EXIT1 + KN_SPAN)
  await start($, 'compact')
  const again = await failing($, w, EXIT1 + KN_SPAN)
  expect(first).toEqual({ ...(w.answer as object), context: [KN_LINE] })
  expect(again).toEqual({ ...(w.answer as object), context: [KN_LINE] })
})
```

- [ ] **Step 2: Run the suite to verify it fails**

Run: `make test suite=lib/tests/mods.test.sh`
Expected: red, `FAIL memory: plugin test rc=…` (`st.recalled` does not exist; IR6 gets `[BLOCK1]` twice).

- [ ] **Step 3: Implement in `mods/memory/hooks/register.ts`**

`State` (line 14), after the `spent` field:

```ts
  recalled: Map<string, Set<string>> // main context key -> IDs the prompt
  // recall injected in the session: kept over a compaction
```

`newState`, after `spent: new Map(),`:

```ts
    recalled: new Map(),
```

`candidatesFor`, replace its `const skip = …` statement with:

```ts
  const skip = new Set([
    ...(st.seen.get(key) ?? []), ...(st.recalled.get(key) ?? []),
  ])
```

and its docstring with:

```ts
/**
 * The entries `find` ranked that the prompt may still get, best first: the
 * ones the mod read, live, not injected in the context yet and not given by
 * the prompt recall earlier in the session (a compaction keeps that list).
 */
```

Before `injectPicks`, add:

```ts
/** Notes what the prompt recall injected under `key`, for the session. */
function remember(st: State, key: string, ids: string[]): void {
  const told = st.recalled.get(key) ?? new Set<string>()
  for (const id of ids) told.add(id)
  st.recalled.set(key, told)
}
```

`injectPicks`, right after `const taken = claimPicks(st, key, picked)`:

```ts
  remember(st, key, taken) // same tick as the claim: no racing prompt
```

`endContext`:

```ts
/** The ending session's recall state; other sessions keep theirs. */
export function endContext(st: State, session: string): void {
  forgetContexts(st, session)
  st.recalled.delete(contextKey(session, undefined))
  st.fresh.delete(session)
  st.lastPrompt.delete(session)
}
```

`resetContext`:

```ts
/**
 * A context starts on startup, clear and compact (not resume or fork).
 * An agent's start resets that agent's key only. Startup and clear also
 * forget what the prompt recall gave the session; a compaction keeps it,
 * so no entry is injected twice in one session.
 */
export function resetContext(
  st: State,
  source: string,
  session: string,
  agent: string | undefined,
): void {
  if (!CONTEXT_STARTS.has(source)) return
  if (agent !== undefined) {
    const key = contextKey(session, agent)
    st.seen.delete(key)
    st.spent.delete(key)
    return
  }
  if (source !== 'compact') st.recalled.delete(contextKey(session, undefined))
  onContextStart(st, session)
}
```

The known-error line (`knownLine`) still reads `seen` only: unchanged.

- [ ] **Step 4: Run the suite to verify it passes**

Run: `make test suite=lib/tests/mods.test.sh`
Expected: `PASS memory: plugin test passed`, last line `all suites green`.

- [ ] **Step 5: Patch the citers**

`README.md`, "Recall" bullet: replace "at most 1500 characters per turn, each entry once per context." with "at most 1500 characters per turn, each entry once per context; an entry the prompt recall already gave in the session does not come back after a `/compact` (a `/clear`, a new session or a restart of Claude Code starts over: the list lives in the running process)."

`USAGE.md`, "Rappel" bullet: replace "1500 caractères par tour au plus, chaque entrée une fois par contexte." with "1500 caractères par tour au plus, chaque entrée une fois par contexte ; une entrée déjà donnée par le rappel dans la session ne revient pas après un `/compact` (un `/clear`, une nouvelle session ou un redémarrage de Claude Code repart de zéro : la liste vit dans le processus en cours)."

`CHANGELOG.md`, `[Unreleased]` → `### Changed`, add after the "memory recall engine" bullet:

```markdown
- **memory recall after a compaction**: an entry the prompt recall already gave in a session is no longer injected again after `/compact` in the same Claude Code process; `/clear`, a new session and a restart start over. In the last labelled sample, 42 of the 94 irrelevant entries were such repeats. The fresh trigger still fires after a compaction, on other entries, and the known-error line is unchanged. Tests: `mods/memory/hooks/register.test.ts` (IR6, CS1b, TE11).
```

- [ ] **Step 6: Commit**

```bash
git add mods/memory/hooks/register.ts mods/memory/hooks/register.test.ts \
  README.md USAGE.md CHANGELOG.md
git commit -m "feat(memory): no recall repeat after a compaction

The state keeps the IDs the prompt recall injected in a session; a compact start keeps them, startup, clear and session end forget them. The known-error line is unchanged."
```

---

### Task 5: feedback: the record's engine reaches `labels.tsv`

**Files:**
- Modify: `lib/memory-feedback/labels.ts` (`Item`, `Row`, `COLS`, `toLine`, `fromLine`, `readRows`, `base`)
- Modify: `lib/memory-feedback/reader.ts` (`joinOne` line 200, `itemError` line 323)
- Test: `lib/memory-feedback/labels.test.ts`, `lib/memory-feedback/reader.test.ts`

**Interfaces:**
- Consumes: `LogRecord.engine?: 'find'` and `isLogRecord` (Task 3).
- Produces: `Item.engine?: 'find'`, `Row.engine?: 'find'` (absent: not ranked by find); `labels.tsv` lines of 13 columns, the last one `engine` (`find` or empty); 12-column lines still read. Task 6 filters on `row.engine === 'find'`.

- [ ] **Step 1: Write the failing tests**

Append to `lib/memory-feedback/labels.test.ts`:

```ts
test('L16: the engine column: 13 fields written, 12 read as the old engine',
  () => {
    const r: Row = { at: 5, root: 'r#000000', session: 's',
      channel: 'prompt', trigger: 'fresh', outcome: 'injected', cands: 1,
      ms: 2, pick: 1, id: 'BDR-001', label: 'relevant', cause: '',
      engine: 'find' }
    expect(toLine(r).split('\t')).toHaveLength(13)
    expect(toLine(r).endsWith('\tfind')).toBe(true)
    expect(fromLine(toLine(r))).toEqual(r)
    const old = toLine(r).split('\t').slice(0, 12).join('\t')
    expect(fromLine(old)).toEqual({ ...r, engine: undefined })
    expect(fromLine(`${old}\t`)?.engine).toBeUndefined()
    expect(fromLine(`${old}\tbm25`)).toBeUndefined()
    expect(fromLine(`${old}\tfind\textra`)).toBeUndefined()
  })

test('L17: an old 12-column file keeps its header and takes 13-column rows',
  () => {
    const file = path.join(tmp(), 'mf', 'labels.tsv')
    const head = ['at', 'root', 'session', 'channel', 'trigger', 'outcome',
      'cands', 'ms', 'pick', 'id', 'label', 'cause'].join('\t')
    fs.mkdirSync(path.dirname(file), { recursive: true })
    fs.writeFileSync(file, `${head}\n` +
      '7\tr#000000\ts0\tprompt\tfresh\tinjected\t3\t9\t\t\task\t\n')
    appendRows(file, rowsOf(item(1, { engine: 'find' }), []))
    expect(fs.readFileSync(file, 'utf8').split('\n')[0]).toBe(head)
    expect(readRows(file).map(r => [r.session, r.engine]))
      .toEqual([['s0', undefined], ['s1', 'find']])
  })

test('L18: a new file gets the 13-column header', () => {
  const file = path.join(tmp(), 'mf', 'labels.tsv')
  appendRows(file, rowsOf(item(1), []))
  const head = fs.readFileSync(file, 'utf8').split('\n')[0] ?? ''
  expect(head.endsWith('\tcause\tengine')).toBe(true)
  expect(readRows(file)).toHaveLength(1)
})
```

In `lib/memory-feedback/reader.test.ts`, test `R10`: add `{ engine: 'bm25' }` to the list of bad overrides (after `{ lost: 'no' }`). Then append at the end of the file:

```ts
test('R18: the engine of a record lands in items.json and labels.tsv', () => {
  const { p, work } = fixture({ 'l:/repo/x': [
    REC(T0, { engine: 'find' }),
    REC(T0 + 60000, { session: 'gone', engine: undefined })] })
  worksheet(work, p, NOW)
  expect(itemsOf(work).map(i => (i as { engine?: string }).engine))
    .toEqual(['find', undefined])
  draft(work, '1\tBDR-001\trelevant\n')
  apply(work, p, NOW)
  const lines = fs.readFileSync(path.join(p.out, 'labels.tsv'), 'utf8')
    .split('\n').filter(l => l !== '')
  expect(lines[0]?.endsWith('\tcause\tengine')).toBe(true)
  expect(lines.slice(1).map(l => l.split('\t')[12]))
    .toEqual(['find', 'find', ''])
})
```

- [ ] **Step 2: Run the suite to verify it fails**

Run: `PATH="$HOME/.bun/bin:$PATH" make test suite=lib/tests/memory-feedback.test.sh`
Expected: red; L16, L17, L18, R10 and R18 fail.

- [ ] **Step 3: Implement in `lib/memory-feedback/labels.ts`**

`Item` and `Row` gain the field:

```ts
/** One worksheet item: a log record and what the join found. */
export type Item = {
  n: number; root: string; session: string; at: number; channel: Channel
  trigger: string; outcome: string; cands?: number; ms?: number
  ids: string[]; cited: string[]; lost: boolean
  engine?: 'find' // absent: not ranked by find (no word, no registry
  // read, find failed, or the earlier engine)
}
export type Row = {
  at: number; root: string; session: string; channel: Channel
  trigger: string; outcome: string; cands?: number; ms?: number
  pick?: number; id: string; label: Label; cause: string
  engine?: 'find' // the 13th column; absent or empty: not ranked by find
}
```

`COLS`, the headers:

```ts
const COLS = ['at', 'root', 'session', 'channel', 'trigger', 'outcome',
  'cands', 'ms', 'pick', 'id', 'label', 'cause', 'engine']
const OLD_COLS = 12 // a line written before the `engine` column
const HEADER = COLS.join('\t') + '\n'
const OLD_HEADER = COLS.slice(0, OLD_COLS).join('\t')
```

`toLine`:

```ts
export function toLine(r: Row): string {
  return [r.at, r.root, r.session, r.channel, r.trigger, r.outcome,
    num(r.cands), num(r.ms), num(r.pick), r.id, r.label, r.cause,
    r.engine ?? ''].join('\t')
}
```

`fromLine`:

```ts
/** A labels.tsv line as a row; a header or a damaged line: undefined. A
 * 12-column line is a row not ranked by find. */
export function fromLine(line: string): Row | undefined {
  const f = line.split('\t')
  const engine = f[12] ?? ''
  const wide = f.length === COLS.length || f.length === OLD_COLS
  if (!wide || !sound(f) || (engine !== '' && engine !== 'find')) {
    return undefined
  }
  return {
    at: Number(f[0]), root: f[1] ?? '', session: f[2] ?? '',
    channel: f[3] as Channel, trigger: f[4] ?? '', outcome: f[5] ?? '',
    cands: opt(f[6]), ms: opt(f[7]), pick: opt(f[8]), id: f[9] ?? '',
    label: f[10] as Label, cause: f[11] ?? '',
    engine: engine === 'find' ? 'find' : undefined,
  }
}
```

`readRows`, the skip line:

```ts
    if (line === '' || line === HEADER.trimEnd() || line === OLD_HEADER) {
      return []
    }
```

`appendRows` is unchanged: a new file gets `HEADER` (13 columns), an existing file keeps its first line.

`base`:

```ts
const base = (it: Item) => ({
  at: it.at, root: it.root, session: it.session, channel: it.channel,
  trigger: it.trigger, outcome: it.outcome, cands: it.cands, ms: it.ms,
  engine: it.engine,
})
```

- [ ] **Step 4: Implement in `lib/memory-feedback/reader.ts`**

`joinOne`, the `Base` literal gains the engine:

```ts
  const b: Base = { n, root: tagOf(l.root), session: r.session, at: r.at,
    channel: r.channel, trigger: r.trigger ?? '', outcome: r.outcome ?? '',
    cands: r.cands, ms: r.ms, ids: r.ids, engine: r.engine }
```

`itemError`, add to the `checks` list after the `['outcome', …]` line:

```ts
    ['engine', i.engine === undefined || i.engine === 'find'],
```

- [ ] **Step 5: Run the suite to verify it passes**

Run: `PATH="$HOME/.bun/bin:$PATH" make test suite=lib/tests/memory-feedback.test.sh`
Expected: a ` 0 fail` line, last line `all suites green`.

- [ ] **Step 6: Commit**

```bash
git add lib/memory-feedback/labels.ts lib/memory-feedback/reader.ts \
  lib/memory-feedback/labels.test.ts lib/memory-feedback/reader.test.ts
git commit -m "feat(memory-feedback): carry the record's engine into labels.tsv

Items and rows gain an optional engine; labels.tsv gets a 13th column. A 12-column line reads as not ranked by find and an old file keeps its header."
```

---

### Task 6: feedback: the sample restarts on the `find` engine

**Files:**
- Modify: `lib/memory-feedback/metrics.ts` (imports, `Metrics` comments, `postFix` line 113, `metricsOf` docstring, `postFixLine` line 203)
- Modify: `lib/memory-feedback/labels.ts` (`State`, `readState`)
- Modify: `lib/memory-feedback/reader.ts` (`nextState` line 259)
- Modify: `lib/memory-feedback/thresholds.ts` (remove `GATE1_FIX_AT`)
- Test: `lib/memory-feedback/metrics.test.ts`, `lib/memory-feedback/reader.test.ts`, `lib/memory-feedback/labels.test.ts`
- Modify: `README.md`, `USAGE.md`, `CHANGELOG.md`, `skills/memory-feedback/SKILL.md`, `lib/memory-feedback-remind.sh`, `lib/tests/memory-feedback-remind.test.sh` (citers)

**Interfaces:**
- Consumes: `Row.engine?: 'find'`, `Item.engine` (Task 5).
- Produces: `State.findAt?: number`; `closed` = `promptAt`, `toolAt` and `findAt` all set; the FEEDBACK line `Post-fix prompt asks: k/20 (find engine), pre-fix entries excluded: N`; the output line `NEW: post-fix prompt sample reached (find engine, k/20 asks)`.

- [ ] **Step 1: Rewrite the tests that used the fix date**

`lib/memory-feedback/metrics.test.ts`:

Line 2, the import no longer takes `GATE1_FIX_AT`:

```ts
import { DAY_MS, GATE_DAYS } from './thresholds.ts'
```

Lines 9-16, the clock and the default row:

```ts
let clock = Date.parse('2026-12-01T00:00:00Z')
/** A labels.tsv row of the find engine; each call gets its own `at`
 * unless given. */
function row(over: Partial<Row> & { label: Label }): Row {
  clock += 1
  return { at: clock, root: 'r#000000', session: 's1', channel: 'prompt',
    trigger: 'fresh', outcome: 'injected', cands: 3, ms: 900,
    id: 'BDR-001', cause: '', engine: 'find', ...over }
}
```

Replace the `shift` and `PRE` constants and the tests `M11` and `M12` with:

```ts
/** The same rows as the earlier in-mod ranking wrote them: no engine. */
const old = (rs: Row[]): Row[] => rs.map(r => ({ ...r, engine: undefined }))
const asIs = (rs: Row[]): Row[] => rs

test('M11: the engine splits prompt precision, not noisy', () => {
  const before = old(ask(['irrelevant', 'irrelevant', 'irrelevant']))
  const mm = metricsOf([...before, ...ask(['relevant'])])
  expect(mm.precision).toBe(1)
  expect(mm.n.prompt).toBe(1)
  expect(mm.preFix).toBe(3)
  expect(mm.promptN).toBe(2) // the gate count reads every row
  const thrice = [1, 2, 3].flatMap(() => old(ask(['irrelevant'])))
  expect(metricsOf(thrice).noisy).toEqual(['r#000000 LRN-001'])
  // the date decides nothing: an old-engine row written later stays out
  const late = old(ask(['irrelevant'])).map(r => ({ ...r, at: clock + 9e9 }))
  const mixed = metricsOf([...ask(['relevant']), ...late])
  expect(mixed.precision).toBe(1)
  expect(mixed.n.prompt).toBe(1)
})

test('M12: the miss share reads find asks only', () => {
  const miss = (engine: (rs: Row[]) => Row[]) => {
    const at = (clock += 10)
    return engine([row({ at, id: '', label: 'ask' }),
      row({ at, id: 'BDR-009', label: 'missed', cause: 'overlap' })])
  }
  const mm = metricsOf([...miss(old), ...miss(asIs)])
  expect(mm.sampled).toBe(1)
  expect(mm.missShare).toBe(1)
})
```

Every other test of this file builds its rows through `row` or `ask`, so they now count as `find` rows. A test that builds a prompt row by hand and expects it in `precision`, `byTrigger`, `missShare` or `postAsks` gets `engine: 'find'` on that row.

`M16`, the expected line:

```ts
  expect(text).toContain('Post-fix prompt asks: 19/20 (find engine), ' +
    'pre-fix entries excluded: 0')
```

`M19`:

```ts
test('M19: an old-engine row still counts toward promote', () => {
  const was = (s: string) => old(ask(['relevant'], { session: s }))
  expect(metricsOf([...was('a'), ...was('a'), ...was('b')]).promote)
    .toEqual(['r#000000 LRN-001'])
})
```

`lib/memory-feedback/reader.test.ts`:

Remove the `GATE1_FIX_AT` import (line 6). Line 22 becomes:

```ts
const T0 = Date.parse('2026-11-13T15:53:59Z')
```

`REC` (line 49) writes find records by default:

```ts
const REC = (at: number, over = {}) => ({ at, session: 's1', agent: 'main',
  channel: 'prompt', ids: ['BDR-001'], trigger: 'fresh',
  outcome: 'injected', cands: 5, ms: 800, engine: 'find', ...over })
```

`toolRec` (line 258), a tool record carries no engine:

```ts
const toolRec = (at: number, session: string) => REC(at, { session,
  channel: 'tool', ids: ['BLK-003'], trigger: undefined,
  outcome: undefined, cands: 1, ms: undefined, engine: undefined })
```

Replace `R15`, `closedAfter`, `R16` and `R17` with:

```ts
const recsOf = (n: number, over = {}) => Array.from({ length: n }, (_, i) =>
  REC(T0 + i * 1000, { session: `s${i}`, ids: ['BDR-001'], ...over }))

/** Applies `recs`, all labelled relevant, over a stored `state` (none when
 * undefined): the apply output and the state written. */
function applyOver(state: object | undefined, recs: ReturnType<typeof REC>[]) {
  const { p, work } = fixture({ 'l:/repo/x': recs })
  if (state !== undefined) {
    fs.mkdirSync(p.out)
    fs.writeFileSync(path.join(p.out, 'state.json'), JSON.stringify(state))
  }
  recs.forEach((r, i) => put(p, r.session, jsonl(turn(i * 1000, 'f'))))
  worksheet(work, p, NOW)
  draft(work, recs.map((_, i) => `${i + 1}\tBDR-001\trelevant`).join('\n'))
  const out = apply(work, p, NOW)
  const again = () => {
    worksheet(work, p, NOW + 1)
    draft(work, '')
    return apply(work, p, NOW + 1)
  }
  return { out, again, st: JSON.parse(fs.readFileSync(
    path.join(p.out, 'state.json'), 'utf8')) }
}
const GATE1 = { lastRun: T0 - 1, promptAt: T0 - 2, toolAt: T0 - 2 }

test('R15: the find floor is NEW once, state keeps findAt', () => {
  const first = applyOver(undefined, recsOf(20))
  expect(first.out).toContain(
    'NEW: post-fix prompt sample reached (find engine, 20/20 asks)')
  expect(first.out).toContain('Post-fix prompt asks: 20/20 (find engine)')
  expect(first.st.findAt).toBe(NOW)
  expect(first.st.postFixAt).toBeUndefined()
  expect(first.again()).not.toContain('post-fix prompt sample')
})

test('R16: closed waits for the find floor, old state included', () => {
  expect(applyOver({ ...GATE1, closed: false }, recsOf(19)).st.closed)
    .toBe(false)
  expect(applyOver({ ...GATE1, closed: false }, recsOf(20)).st.closed)
    .toBe(true)
})

test('R17: a legacy closed:true without findAt is rewritten open', () => {
  expect(applyOver({ ...GATE1, closed: true }, recsOf(1)).st.closed)
    .toBe(false)
})

test('R19: the gate-1 mark neither closes nor silences the find sample',
  () => {
    const marked = { ...GATE1, postFixAt: T0 - 3, closed: true }
    const found = applyOver(marked, recsOf(20))
    expect(found.out).toContain(
      'NEW: post-fix prompt sample reached (find engine, 20/20 asks)')
    expect(found.st).toMatchObject(
      { postFixAt: T0 - 3, findAt: NOW, closed: true })
    const before = applyOver(marked, recsOf(20, { engine: undefined }))
    expect(before.out).not.toContain('NEW:')
    expect(before.out).toContain('Post-fix prompt asks: 0/20 (find ' +
      'engine), pre-fix entries excluded: 20')
    expect(before.st.closed).toBe(false)
    expect(before.st.findAt).toBeUndefined()
  })
```

`lib/memory-feedback/labels.test.ts`:

`L8b`:

```ts
test('L8b: closed is derived from the three marks, not the stored flag', () => {
  const f = path.join(tmp(), 'state.json')
  fs.writeFileSync(f, '{"lastRun":1,"promptAt":1,"toolAt":1,"closed":true}')
  expect(readState(f).closed).toBe(false)
  fs.writeFileSync(f,
    '{"lastRun":1,"promptAt":1,"toolAt":1,"postFixAt":1,"closed":true}')
  expect(readState(f).closed).toBe(false) // the gate-1 mark closes nothing
  expect(readState(f).postFixAt).toBe(1)
  fs.writeFileSync(f,
    '{"lastRun":1,"promptAt":1,"toolAt":1,"findAt":1,"closed":false}')
  expect(readState(f).closed).toBe(true)
})
```

`L14`, replace its last two statements with:

```ts
  writeState(f, { lastRun: 3, postFixAt: 3, findAt: 4, closed: false })
  expect(readState(f).postFixAt).toBe(3)
  expect(readState(f).findAt).toBe(4)
```

- [ ] **Step 2: Run the suite to verify it fails**

Run: `PATH="$HOME/.bun/bin:$PATH" make test suite=lib/tests/memory-feedback.test.sh`
Expected: red; M11, M12, M16, R15, R19, L8b and L14 fail. R16 and R17 already pass on the old code: they pin behavior the change keeps.

- [ ] **Step 3: Implement**

`lib/memory-feedback/thresholds.ts`: delete the two comment lines and the constant:

```ts
// Merge d3d5e6c of 7e87d77 (idle trigger >= 8 words, cap 2 entries): prompt
// rows before it still reflect the old triggers (BDR-146 residual).
export const GATE1_FIX_AT = Date.parse('2026-11-12T19:53:59Z')
```

Nothing else in that file changes.

`lib/memory-feedback/metrics.ts`:

The import:

```ts
import {
  DAY_MS, GATE_DAYS, PROMPT_GATE_N, T, TOOL_GATE_N,
} from './thresholds.ts'
```

The two `Metrics` field comments:

```ts
  postAsks: number // find-engine prompt asks labelled: the actions' floor
  preFix: number // earlier-engine prompt entries left out of the signals
```

The predicate (line 113) and the `metricsOf` docstring:

```ts
// The sample restarted when the mod's ranking moved to `memory.sh find`: a
// row without `engine` was not ranked by find (no word, no registry read,
// find failed, or the earlier engine, a session left open on the old code
// included), whatever its date.
const postFix = (r: Row) => r.engine === 'find'

/** Every 4d signal, from labels.tsv rows. Prompt precision, triggers and
 * the miss share read the find-engine rows (BDR-146); the rest read all
 * rows. */
```

`postFixLine`:

```ts
const postFixLine = (m: Metrics) =>
  `Post-fix prompt asks: ${m.postAsks}/${PROMPT_GATE_N} (find engine), ` +
  `pre-fix entries excluded: ${m.preFix}`
```

`lib/memory-feedback/labels.ts`, `State` and `readState`:

```ts
/** promptAt/toolAt/findAt: when each gate verdict or floor was first
 * reached. */
export type State = {
  lastRun: number; promptAt?: number; toolAt?: number; closed: boolean
  postFixAt?: number // the gate-1 floor, first crossed: kept as read
  findAt?: number // the find-engine floor, first crossed
}
```

In `readState`, replace the three statements from `const [promptAt, toolAt, postFixAt] =` to the `return` with:

```ts
    const [promptAt, toolAt, postFixAt, findAt] =
      [at(s.promptAt), at(s.toolAt), at(s.postFixAt), at(s.findAt)]
    // closed is derived: a stored flag without all three marks reads open
    const closed = promptAt !== undefined && toolAt !== undefined &&
      findAt !== undefined
    return { lastRun: Number(s.lastRun) || 0, promptAt, toolAt, postFixAt,
      findAt, closed }
```

`lib/memory-feedback/reader.ts`, `nextState`:

```ts
/** The state after this run, and a NEW line per gate or floor first
 * reached. `postFixAt` (the gate-1 floor) is carried as read. */
function nextState(st: State, m: Metrics, v: Verdict, now: number) {
  const news: string[] = []
  let { promptAt, toolAt, findAt } = st
  if (promptAt === undefined && v.prompt === 'reached') {
    promptAt = now
    news.push('NEW: prompt gate reached')
  }
  if (toolAt === undefined &&
    (v.tool === 'reached' || v.tool === 'insufficient')) {
    toolAt = now
    news.push(`NEW: tool gate ${v.tool}`)
  }
  if (findAt === undefined && m.postAsks >= PROMPT_GATE_N) {
    findAt = now
    news.push('NEW: post-fix prompt sample reached (find engine, ' +
      `${m.postAsks}/${PROMPT_GATE_N} asks)`)
  }
  const closed = promptAt !== undefined && toolAt !== undefined &&
    findAt !== undefined
  return { state: { lastRun: now, promptAt, toolAt,
    postFixAt: st.postFixAt, findAt, closed }, news }
}
```

- [ ] **Step 4: Run the suite to verify it passes**

Run: `PATH="$HOME/.bun/bin:$PATH" make test suite=lib/tests/memory-feedback.test.sh`
Expected: a ` 0 fail` line, last line `all suites green`.

Then confirm the constant has no citer left:
Run: `command grep -rn GATE1_FIX_AT lib mods skills README.md USAGE.md CHANGELOG.md`
Expected: no output.

- [ ] **Step 5: Patch the citers**

`README.md`, "Feedback" bullet:
- replace "Precision, trigger precision and the miss share count only rows after the gate-1 fix; their actions wait for 20 post-fix asks (`Post-fix prompt asks: k/20` in FEEDBACK.md, pre-fix entries excluded)." with "Precision, trigger precision and the miss share count only the asks `memory.sh find` ranked (log records carrying `engine: find`); their actions wait for 20 such asks (`Post-fix prompt asks: k/20 (find engine)` in FEEDBACK.md, earlier entries excluded)."
- replace "goes silent once the prompt gate, the tool gate and the post-fix sample are recorded" with "goes silent once the prompt gate, the tool gate and the `find` sample are recorded".

`USAGE.md`, "Retour d'usage" bullet:
- replace "La précision, la précision par trigger et la part de manqués ne comptent que les lignes postérieures au correctif du gate 1 ; leurs actions attendent 20 demandes post-correctif (`Post-fix prompt asks: k/20` dans FEEDBACK.md, entrées antérieures exclues)." with "La précision, la précision par trigger et la part de manqués ne comptent que les demandes classées par `memory.sh find` (enregistrements portant `engine: find`) ; leurs actions attendent 20 de ces demandes (`Post-fix prompt asks: k/20 (find engine)` dans FEEDBACK.md, entrées antérieures exclues)."
- replace "se tait une fois le gate prompt, le gate outil et l'échantillon post-correctif enregistrés" with "se tait une fois le gate prompt, le gate outil et l'échantillon `find` enregistrés".

`CHANGELOG.md`, `[Unreleased]`:
- intro paragraph: replace "its fixes (idle 8 words, cap 2) apply to rows after 2026-11-12T19:53:59Z and gate 2 waits for 20 post-fix asks." with "its fixes (idle 8 words, cap 2) shipped on 2026-11-12. Recall now ranks through `lib/memory.sh find`, and the next verdict waits for 20 labelled asks on that engine."
- `### Changed`, the "memory feedback" bullet: replace "precision, trigger precision and the miss share count only rows after the gate-1 fix (merge 2026-11-12T19:53:59Z); their actions wait for 20 post-fix asks (`Post-fix prompt asks: k/20` in FEEDBACK.md, one `NEW: post-fix prompt sample reached` line) and the session reminder keeps prompting until then." with "precision, trigger precision and the miss share count only the asks ranked by `memory.sh find` (log records with `engine: find`; `labels.tsv` gains an `engine` column, a 12-column line reads as the earlier engine); their actions wait for 20 such asks (`Post-fix prompt asks: k/20 (find engine)` in FEEDBACK.md, one `NEW: post-fix prompt sample reached (find engine, k/20 asks)` line, `findAt` in `state.json`) and the session reminder keeps prompting until then."

`skills/memory-feedback/SKILL.md`, STEP 5: replace

```
FEEDBACK.md: show the gate lines (`Post-fix prompt asks: k/20` included:
actions wait for 20 post-fix asks), the Actions list and the
```

with

```
FEEDBACK.md: show the gate lines (`Post-fix prompt asks: k/20 (find
engine)` included: the prompt actions wait for 20 labelled asks ranked by
`memory.sh find`), the Actions list and the
```

STEP 6 is unchanged: its `NEW: post-fix prompt sample reached` prefix still matches the new line.

`lib/memory-feedback-remind.sh`, header comment: replace "Silent once all three gate marks (prompt, tool,\n# post-fix sample) are recorded" with "Silent once all three gate marks (prompt, tool,\n# find-engine sample) are recorded" (two comment lines, same wrap).

The same file goes silent only when the find mark is there too: a state the old code closed (prompt, tool and gate-1 marks) has no `findAt`, and `apply` rewrites it open only once it runs, so the banner must keep asking for that run. Replace the line

```bash
grep -q '"closed":true' "$state" 2>/dev/null && exit 0
```

with

```bash
grep -q '"closed":true' "$state" 2>/dev/null &&
  grep -q '"findAt":' "$state" 2>/dev/null && exit 0
```

and in the header comment replace `("closed":true)` with `("closed":true and a "findAt" mark)`.

`lib/tests/memory-feedback-remind.test.sh`: replace the two `MR6` lines with

```bash
h=$(home closed); old "$h" '{"lastRun":1,"findAt":1,"closed":true}'
check MR6-closed "$(run "$h")" "rc=0"
h=$(home oldclosed); old "$h" '{"lastRun":1,"closed":true}'
check MR6b-closed-before-find "$(run "$h")" "$DUE
rc=0"
```

`CHANGELOG.md`, the same "memory feedback" bullet, append: "Rollback: code from before this change refuses a `labels.tsv` holding 13-column rows; strip the column with `cut -f1-12` on `~/.claude/memory-feedback/labels.tsv` and `labels.tsv.bak` first."

- [ ] **Step 6: Run every suite**

Run: `PATH="$HOME/.bun/bin:$PATH" make test`
Expected: last line `all suites green`.
Run: `shellcheck lib/memory.sh lib/memory-feedback-remind.sh`
Expected: no output.

- [ ] **Step 7: Commit**

```bash
git add lib/memory-feedback/metrics.ts lib/memory-feedback/labels.ts \
  lib/memory-feedback/reader.ts lib/memory-feedback/thresholds.ts \
  lib/memory-feedback/metrics.test.ts lib/memory-feedback/reader.test.ts \
  lib/memory-feedback/labels.test.ts README.md USAGE.md CHANGELOG.md \
  skills/memory-feedback/SKILL.md lib/memory-feedback-remind.sh \
  lib/tests/memory-feedback-remind.test.sh
git commit -m "feat(memory-feedback): the prompt sample restarts on the find engine

Prompt precision, triggers and the miss share read rows with engine find; the 20-ask floor is announced again and recorded as findAt. GATE1_FIX_AT, read by nothing, is removed; no threshold value changes."
```

---

## Challenge dispositions (STEP 2b)

- MINOR dropped: a pick claimed but never delivered (the hook falls into its pass-through catch after the claim) stays blocked for the session; the window is the log write after a synchronous claim, the same one `seen` has today.
- MINOR dropped: restore the fresh trigger when `find` fails; one lost fresh recall per failing session, already logged once.
- MINOR dropped: a small valid `MEM_OUT_MAX` in the user's environment trims `find`'s rows without a log; `find` keeps its own cap, and the refusal text documents the variable.
- MINOR dropped: `isLogRecord` drops a future engine value; noted for the change that adds one.
- MINOR dropped: drop `postFixAt` from the state; the spec keeps it as read.
- MINOR folded at confirmation: note re-check after the read, IR10f on a no-word ask, T24 in the red list, a Mac check that scores entries, the embargo from the working-tree write, one wording for an absent engine.

## Post-gate MINOR drops (opus review, 2026-12-19)
- MINOR dropped: FN2 proves both spawns run, not that they run together (spec § 6 pin); HEAD uses Promise.all, no failing command.
- MINOR dropped: same redact/cap line in queryWords and rerankPrompt, redaction paid twice per recall prompt.
- MINOR dropped: statusMap and findRows repeat the memory.sh spawn prefix; STATUS_* constant names now also time find.
- MINOR dropped: labels.ts readState at 7 locals (was 6).
- MINOR dropped: LogRecord comment lists two of the three absent-engine cases.
- MINOR dropped: engineOf JSDoc opens text on the `/**` line.
- MINOR dropped: labels.ts `wide` names a known column count.
