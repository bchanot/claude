# Memory Read Verbs Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give `lib/memory.sh` three capped read verbs (`show`, `find`, `since`), move the pre-plan memory scan into an analyzer sub-agent that reads through them, point the doctrine at them, and make the session digest skip parked TODO items.

**Architecture:** The verbs live in `lib/memory.sh` beside `index`, reuse its fence-aware awk parser and its index rows, and print at most `MEM_OUT_MAX` characters. `find` is one awk program (BM25 over the live rows of `index` plus the registry bodies); `since` merges three tagged streams (journal, index rows, `git log`) through `sort` into one day-by-day awk renderer. Skills and the analyzer agent stop reading registries with raw shell tools and call the verbs.

**Tech Stack:** bash 3.2, POSIX awk (BWK / mawk / gawk), git, the repo's own test scripts run by `make test`.

**Spec:** `docs/superpowers/specs/2026-12-05-memory-read-verbs-design.md`. Contract: `.claude/tasks/contracts/2026-12-05-memory-read-verbs-1953.md`.

## Global Constraints

- Branch `feature/memory-read-verbs`. Never commit on `develop` or `main`.
- Tests run only as `make test suite=<file>` from the repo root, never `bash lib/tests/...` directly. The last line must be `all suites green`.
- `shellcheck` prints nothing on `lib/memory.sh`, `hooks/session-start.sh`, `lib/tests/rtk-rewrite.test.sh` and the new `lib/tests/memory-read-doctrine.test.sh`. Two older suites carry findings from before this branch, not yours to fix: `shellcheck -f gcc lib/tests/memory.test.sh | wc -l` prints `10` (lines 220, 231, 286, 833, 838, 843, 865, 881) and the same command on `lib/tests/session-digest.test.sh` prints `1` (line 17). Your edits keep those two counts. No new `# shellcheck disable` line anywhere.
- An awk program is a literal argument of its `awk` call, inside a function (as `_mem_index_rows` does), never a single-quoted variable: shellcheck reports SC2016 on a `$1` held in a variable.
- Portable code (BDR-110): bash 3.2 (no associative array, no `mapfile` in `lib/memory.sh`; an empty array expands as `${a[@]+"${a[@]}"}`), awk without interval expressions `{n}`, without `asort`, `gensub` or `length(array)`.
- Free text reaches awk through `ENVIRON`, never `-v` (rule of `lib/memory.sh`, BDR-129).
- Never edit a file under `.claude/memory/`. Test fixtures live in the suite's own `mktemp` tree.
- Do not touch `mods/memory/`, `lib/memory-feedback/`, `hooks/rtk-rewrite.sh`, `lib/rtk-config.toml` (BDR-146, BDR-100, BDR-162).
- `CLAUDE.global.md` stays at 320 lines or fewer, and every line you write in it is 80 characters or fewer (BDR-062). Three rows of its Memory registries table (lines 137, 139, 141) are already longer: leave them.
- Lines of `lib/memory.sh` stay at 80 characters or fewer, like the rest of the file.
- Write the code blocks of this plan as they are: each was run on the fixture under gawk and mawk. A check that fails after that means a copy slip or a real difference on this machine: report it, do not edit the expected value to match.
- Commits: `git add` of the named files only, one simple command per Bash call (no `&&`). If a `git` command comes back refused after a hook rewrite, issue it again in the rewritten form it names (`rtk git add ...`, `rtk git commit ...`). Message under 50 words, no attribution line.
- Not in any task: README, USAGE, ARCHITECTURE, CHANGELOG (the orchestrator's doc-sync step writes them) and `.claude/tasks/TODO.md` (the orchestrator edits it).

## Review Focus

- A title holding `|`: `index` prints it as `/`, so a `find` row keeps its 5 cells and a `since` row its 4 (T22h, T23-window).
- A query made of punctuation or regex metacharacters: words are array keys, never patterns; nothing searchable is rc 2 (T22k, T22n-punct).
- Non-ASCII query words: no crash, the word comes back in `no hit for:` (T22j, T24 under mawk).
- A project with no registry, no journal, or outside git: each verb still answers (T21h, T22m, T23-head-fallback, T23-no-git).
- One entry or one day larger than the whole cap: printed cut on a line boundary with where the rest is, never a rerun loop (T21g, T23-one-day-over-cap).
- A registry that ends inside an open fence, opens with a prose preamble or holds a duplicate ID (v1 tolerates all three): nothing leaks from one registry file into the next, a duplicate counts once (T22p).

---

### Task 1: `show` verb and the shared output cap

**Files:**
- Modify: `lib/memory.sh` (header comment lines 12-14, settings line 56, after `memory_index` line 662, dispatcher lines 1002-1007)
- Test: `lib/tests/memory.test.sh` (insert before the line `check no-claude-calls "$(claude_stub_calls)" 0`)

**Interfaces:**
- Consumes: `_mem_id_file <ID>` (prints the registry path, rc 2 on a bad ID shape), `mem_key(line, key)` from `$_MEM_AWK`; in the test file `reg <file> <type> <PREFIX> <title>` (line 18: writes a v2 registry header into `.claude/memory/<file>` of the current directory).
- Produces: `MEM_OUT_MAX` (characters a read verb may print, default 28000, env override); `_mem_cut <room>` (stdin lines that fit in `<room>` characters); `memory_show <ID>...`; in the test file the fixture tree `rd/`, the empty project `rdx/`, and the helpers `rd()` and `rcof()` used by Tasks 2 and 3.

- [ ] **Step 1: Write the failing tests**

Insert this block in `lib/tests/memory.test.sh` immediately before the line `check no-claude-calls "$(claude_stub_calls)" 0`:

````bash
# T21-T24 read verbs (show / find / since): own subtree `rd`, entries written
# by hand so dates and statuses are fixed; `rdx` has no registry
mkdir -p rd/.claude/memory rdx/.claude/memory
(cd rd && reg decisions.md decisions_registry BDR R \
  && reg learnings.md learnings_registry LRN R \
  && reg blockers.md blockers_registry BLK R \
  && reg evals.md evals_registry EVAL R)
cat >> rd/.claude/memory/decisions.md <<'EOF'

## BDR-001 — Cache layer uses redis [accepted] (2026-10-01)

- **Decision**: redis for the cache, never memcached.
- **Why**: persistence needed.

## BDR-002 — Old cache choice [superseded] (2026-09-01)

- **Decision**: memcached cache cache cache.

## BDR-003 — Queue stays in postgres (2026-10-03)

- **Decision**: no broker.

```
## BDR-999 — fenced heading, not an entry
```
- **Why**: one cache less to run.
EOF
cat >> rd/.claude/memory/learnings.md <<'EOF'

## LRN-001 — redis eviction policy bites the cache (2026-10-02)

Pattern: set maxmemory-policy before load tests.

## LRN-002 — shell pipe | in a title (2026-10-02)

Pattern: quote it.
EOF
cat >> rd/.claude/memory/blockers.md <<'EOF'

## BLK-001 — cache stampede on deploy [resolved] (2026-10-04)

- **Cause**: all keys expire together.
- **Solution**: jitter on the TTL.

## BLK-002 — undated blocker [open]

- **Friction**: no date here.
EOF
cat >> rd/.claude/memory/evals.md <<'EOF'

## EVAL-001 — cache hit rate check (2026-10-05)

- **Method**: counted hits.
EOF
cat > rd/.claude/memory/journal.md <<'EOF'
---
type: journal
---

# Journal

## 2026-10-01
- cache decision taken

## 2026-10-04
- stampede fixed
- second line

## 2026-10-09
- out of window
### a sub-heading
- under it
EOF
rd() { bash "$MEM" -C rd "$@"; }
rcof() { "$@" >/dev/null 2>&1; echo "$?"; }  # <command…> → its rc alone

# T21 show: whole entry (a fenced `## ` line stays inside it), argument
# order, duplicates once, unknown ID rc 1, bad shape rc 2, capped output
want=$(cat <<'EOF'
## BDR-003 — Queue stays in postgres (2026-10-03)

- **Decision**: no broker.

```
## BDR-999 — fenced heading, not an entry
```
- **Why**: one cache less to run.
EOF
)
check T21-whole-entry "$(rd show BDR-003)" "$want"
check T21b-order-dedup \
  "$(rd show BLK-001 BDR-001 BLK-001 | grep '^## ' | cut -c4-10 | tr '\n' ' ')" \
  'BLK-001 BDR-001 '
out=$(rd show BDR-001 BDR-777 2>show.err); rc=$?
check T21c-unknown-rc "$rc" 1
check T21c-unknown-rest "$(printf '%s\n' "$out" | grep -c '^## BDR-001 ')" 1
check T21c-unknown-msg "$(cat show.err)" 'memory: BDR-777: no such entry'
check T21d-bad-id-rc "$(rcof rd show cache)" 2
check T21d-bad-id-prints-nothing "$(rd show BDR-001 cache 2>/dev/null)" ''
check T21e-no-arg "$(rcof rd show)" 2
check T21f-cap-rerun \
  "$(MEM_OUT_MAX=200 bash "$MEM" -C rd show BDR-001 BDR-003 BLK-001 | tail -1)" \
  'show: output cap reached, rerun: memory.sh show BDR-003 BLK-001'
check T21f-cap-first-kept \
  "$(MEM_OUT_MAX=200 bash "$MEM" -C rd show BDR-001 BDR-003 | grep -c '^## ')" 1
check T21g-one-entry-over-cap \
  "$(MEM_OUT_MAX=100 bash "$MEM" -C rd show BDR-001 | tail -1)" \
  'show: BDR-001 cut at the output cap, full text in .claude/memory/decisions.md'
check T21g-cut-on-a-line \
  "$(MEM_OUT_MAX=100 bash "$MEM" -C rd show BDR-001 | sed -n 1p)" \
  '## BDR-001 — Cache layer uses redis [accepted] (2026-10-01)'
check T21h-absent-registry \
  "$(bash "$MEM" -C rdx show EVAL-001 2>&1; echo "rc=$?")" \
  "$(printf 'memory: EVAL-001: no such entry\nrc=1')"

````

- [ ] **Step 2: Run the suite to verify the new checks fail**

Run: `make test suite=lib/tests/memory.test.sh`
Expected: `FAIL T21-whole-entry` and the other `T21*` lines, then `1 suite(s) red`. Three pass already, because the dispatcher's usage branch returns rc 2 and prints nothing on stdout: `T21d-bad-id-rc`, `T21d-bad-id-prints-nothing`, `T21e-no-arg`.

- [ ] **Step 3: Implement**

In `lib/memory.sh`, after the line `MEM_FIND="${MEM_FIND:-/usr/bin/find}"` add:

```bash
MEM_OUT_MAX="${MEM_OUT_MAX:-28000}"  # characters a read verb prints at most
```

In the header comment, after the three lines describing `index [<kind>]` (they end with `bad registry is skipped with a stderr line, rc 0`), add:

```bash
#   show <ID>…           each entry in full, in argument order, a duplicate
#                 once; an unknown ID is a stderr line and rc 1, the others
#                 print. Read verbs print at most MEM_OUT_MAX characters
#                 (28000, under the 30 KB Bash output limit): a cut is the
#                 last line and names the verb call (keep the same `-C`) or
#                 the file, relative to the project, to read next
```

After the closing `}` of `memory_index()` add:

```bash
_mem_entry() {  # <file> <ID> → the entry, heading to the line before the
  # next entry heading; rc 1 when the registry or the entry is absent
  [ -f "$1" ] || return 1
  MEM_K="$2" awk "$_MEM_AWK"'
    BEGIN { k = ENVIRON["MEM_K"] }
    /^```/ { fence = !fence }
    !fence && /^## / { if (on) exit
                       if (mem_key($0, k)) on = 1 }
    on { print }
    END { exit !on }' "$1"
}

_mem_cut() {  # <room> → the leading stdin lines that fit in <room> characters
  awk -v room="$1" '!over && (used += length($0) + 1) > room { over = 1 }
                    !over { print }'
}

memory_show() {  # <ID>… → each entry in full, argument order, under the cap
  local id text used=0 left="" rc=0
  [ $# -gt 0 ] || { echo "memory: show: no ID given" >&2; return 2; }
  for id in "$@"; do _mem_id_file "$id" >/dev/null || return 2; done
  while IFS= read -r id; do
    [ -z "$left" ] || { left+=" $id"; continue; }
    text=$(_mem_entry "$(_mem_id_file "$id")" "$id") \
      || { echo "memory: $id: no such entry" >&2; rc=1; continue; }
    if [ $((used + ${#text} + 2)) -le "$MEM_OUT_MAX" ]; then
      printf '%s\n\n' "$text"; used=$((used + ${#text} + 2))
    elif [ "$used" -gt 0 ]; then left=" $id"
    else
      _mem_cut "$MEM_OUT_MAX" <<< "$text"; used=$MEM_OUT_MAX
      echo "show: $id cut at the output cap, full text in" \
        "$(_mem_id_file "$id")"
    fi
  done < <(printf '%s\n' "$@" | awk '!seen[$0]++')
  [ -z "$left" ] \
    || echo "show: output cap reached, rerun: memory.sh show$left"
  return "$rc"
}
```

In `_memory_main`, add the dispatch line after `index:[12]) memory_index "${2:-}" ;;`:

```bash
    show:*)    shift; memory_show "$@" ;;
```

and replace the three `echo "usage: ...` lines (the `*)` branch, down to `>&2`) with:

```bash
    *) echo "usage: memory.sh [-C dir] add <kind> --title t --body-file f" \
            "[--status s] [--supersedes ID] | status <ID> <text> | journal" \
            "<line> | index [kind] | show <ID>... | check [--staged] [dir]" \
            "| upgrade [dir]" >&2
```

- [ ] **Step 4: Run the suite and shellcheck**

Run: `make test suite=lib/tests/memory.test.sh`
Expected: no `FAIL` line, `FAIL=0`, `all suites green`.
Run: `shellcheck lib/memory.sh`
Expected: no output.
Run: `shellcheck -f gcc lib/tests/memory.test.sh | wc -l`
Expected: `10` (the findings the suite carried before this branch, see Global Constraints).

- [ ] **Step 5: Commit**

```bash
git add lib/memory.sh lib/tests/memory.test.sh
```
```bash
git commit -m "feat(memory): show verb, entries in full under the output cap"
```

---

### Task 2: `find` verb

**Files:**
- Modify: `lib/memory.sh` (header comment, after `memory_show`, dispatcher)
- Test: `lib/tests/memory.test.sh` (append after the T21 block, before `check no-claude-calls`)

**Interfaces:**
- Consumes: `memory_index [<kind>]` (stdout, per registry file that exists: a path line `.claude/memory/<file>.md`, a table header, rows `| ID | date | title | status |`; rc 2 with a kind when the registry cannot be read), `_mem_kind <kind>` (rc 2 on an unknown kind; kinds are `decision`, `learning`, `blocker`, `eval`), `MEM_OUT_MAX`, and from Task 1 the fixture `rd/`, `rdx/`, `rd()`, `rcof()`, and the suite's `reg`.
- Produces: `memory_find <kind|""> <limit> <word>...`, its ranking awk in `_mem_find_rank`, and `_mem_find_cli`; in the test file the helper `ids()`, the fixture `rdf/` and the helper `rdf()`, used by Task 3.

Fixture facts the checks rely on: `rd` holds 8 entries, 7 live (BDR-002 is `superseded`), BLK-002 has no date, the title of LRN-002 holds a `|`.

- [ ] **Step 1: Write the failing tests**

Insert after the T21 block:

````bash
# T22 find: BM25 over the live entries (title twice + body), OR between
# words, superseded skipped, resolved blockers and evals kept, coverage line
ids() { grep '^| ' | cut -d' ' -f2 | tr '\n' ' '; }  # rows → "ID ID "
check T22-rank-live-only "$(rd find cache | ids)" \
  'BDR-001 EVAL-001 BLK-001 LRN-001 BDR-003 '
check T22b-row-shape "$(rd find cache | grep -cE \
  '^\| BDR-001 \| 2026-10-01 \| Cache layer uses redis \| accepted \| [0-9]+\.[0-9][0-9] \|$')" 1
check T22c-coverage "$(rd find cache | tail -1)" \
  'scored 7/7 live (1 closed skipped), 5 matched, top 5 shown'
check T22d-case "$(rd find CACHE | ids)" \
  'BDR-001 EVAL-001 BLK-001 LRN-001 BDR-003 '
check T22e-or-limit "$(rd find redis stampede --limit 2 | ids)" \
  'BLK-001 BDR-001 '
check T22e-option-first "$(rd find --limit 2 redis stampede | tail -1)" \
  'scored 7/7 live (1 closed skipped), 3 matched, top 2 shown'
check T22f-kind "$(rd find cache --kind blocker | ids)" 'BLK-001 '
check T22f-kind-coverage "$(rd find cache --kind blocker | tail -1)" \
  'scored 2/2 live (0 closed skipped), 1 matched, top 1 shown'
check T22g-eval-included "$(rd find hit rate | ids)" 'EVAL-001 '
check T22h-pipe-title "$(rd find pipe | grep -c \
  '^| LRN-002 | 2026-10-02 | shell pipe / in a title |  | ')" 1
check T22i-no-hit "$(rd find memcached zzz | tail -1)" \
  'no hit for: zzz (entries are English: try other words, or since <date>)'
check T22i-hit-kept "$(rd find memcached zzz | ids)" 'BDR-001 '
want=$(printf '%s\n' \
  'scored 7/7 live (1 closed skipped), 0 matched, top 0 shown' \
  'no hit for: zzz réécriture (entries are English: try other words, or since <date>)')
check T22j-none-non-ascii "$(rd find zzz réécriture)" "$want"
check T22j-none-rc "$(rcof rd find zzz)" 0
check T22k-metachar "$(rd find '.*' 'cache[' | ids)" \
  'BDR-001 EVAL-001 BLK-001 LRN-001 BDR-003 '
check T22l-cap "$(MEM_OUT_MAX=420 bash "$MEM" -C rd find cache | tail -1)" \
  'scored 7/7 live (1 closed skipped), 5 matched, top 1 shown (output cap)'
check T22m-empty-project "$(bash "$MEM" -C rdx find cache | sed -n 1p)" \
  'scored 0/0 live (0 closed skipped), 0 matched, top 0 shown'
check T22n-no-word "$(rcof rd find)" 2
check T22n-punct "$(rcof rd find '!!' '-')" 2
check T22n-limit-0 "$(rcof rd find cache --limit 0)" 2
check T22n-limit-101 "$(rcof rd find cache --limit 101)" 2
check T22n-limit-text "$(rcof rd find cache --limit abc)" 2
check T22n-kind-unknown "$(rcof rd find cache --kind nope)" 2
check T22n-option-unknown "$(rcof rd find cache --bogus)" 2
check T22n-option-no-value "$(rcof rd find cache --kind)" 2
# a registry that cannot be read follows `index`: rc 2 with its kind, named
# on stderr and skipped without
mkdir rdx/.claude/memory/blockers.md
check T22o-unreadable-kind "$(rcof bash "$MEM" -C rdx find cache --kind blocker)" 2
check T22o-unreadable-lax-rc "$(rcof bash "$MEM" -C rdx find cache)" 0
check T22o-unreadable-named \
  "$(bash "$MEM" -C rdx find cache 2>&1 >/dev/null | grep -c 'blockers.md: not a readable regular file')" 1
rmdir rdx/.claude/memory/blockers.md
# T22p one awk run reads every registry: nothing leaks from a file into the
# next. rdf/decisions.md holds a duplicate ID (v1 tolerates one) and ends
# inside an open fence; rdf/learnings.md opens with a prose preamble
mkdir -p rdf/.claude/memory
(cd rdf && reg decisions.md decisions_registry BDR R \
  && reg learnings.md learnings_registry LRN R)
cat >> rdf/.claude/memory/decisions.md <<'EOF'

## BDR-001 — Stray fence entry (2026-10-01)

- **Decision**: first copy.

## BDR-001 — Stray fence entry again (2026-10-01)

```
an opened fence that never closes
EOF
cat >> rdf/.claude/memory/learnings.md <<'EOF'

Zebra conventions live in this preamble, before any entry.

## LRN-001 — Quokka pattern (2026-10-02)

Pattern: one line.
EOF
rdf() { bash "$MEM" -C rdf "$@"; }
check T22p-fence-reset-per-file "$(rdf find quokka | ids)" 'LRN-001 '
check T22p-preamble-not-scored "$(rdf find zebra | sed -n 1p)" \
  'scored 2/2 live (0 closed skipped), 0 matched, top 0 shown'
check T22p-duplicate-id-one-row "$(rdf find stray | grep -c '^| ')" 1

````

- [ ] **Step 2: Run the suite to verify the new checks fail**

Run: `make test suite=lib/tests/memory.test.sh`
Expected: `FAIL T22-rank-live-only` and the other `T22*` lines, `1 suite(s) red`. The eight `T22n-*` checks and `T22o-unreadable-kind` pass already (the usage branch returns rc 2).

- [ ] **Step 3: Implement**

In the header comment of `lib/memory.sh`, after the `show` lines added by Task 1, add:

```bash
#   find <word>… [--kind <kind>] [--limit <n>]   the live entries (every
#                 status but superseded and deprecated) ranked by BM25 over
#                 the title, counted twice, and the body; words are ORed,
#                 lowercased, 2 characters or more; default 10 rows, 1-100.
#                 Rows `| ID | date | title | status | score |`, then
#                 `scored S/L live (C closed skipped), M matched, top K
#                 shown` (S from the bodies, L and C from the index rows: a
#                 gap is a parse hole) and `no hit for:` unmatched words
```

After the closing `}` of `memory_show()` add:

```bash
# find's ranking: BM25 over the title (counted twice) and the body of each
# live entry. Operands: the index tables with rows=1, then the registry
# files with rows=0. Words are array keys, never patterns. SEP is every
# ASCII character but digits and lowercase letters, so a non-ASCII
# character stays inside its word under any awk. Each file starts clean
# (FNR == 1): an open fence or the last entry of a registry never reaches
# the next one. An ID listed twice counts once. rc 3: no searchable word.
_mem_find_rank() {  # <max> <limit> <query> <awk operand>…
  local max=$1 lim=$2 query=$3
  shift 3
  MEM_Q="$query" awk -v max="$max" -v lim="$lim" '
    function trim(s) { sub(/^ +/, "", s); sub(/ +$/, "", s); return s }
    function add(id, s, k,   n, i, w, t) {
      n = split(tolower(s), w, SEP)
      for (i = 1; i <= n; i++) {
        t = w[i]
        if (length(t) < 2) continue
        len[id] += k
        if (!(t in q)) continue
        if (!((id, t) in tf)) df[t]++
        tf[id, t] += k }
    }
    function score(id,   j, f, d, s) {
      for (j = 1; j <= qn; j++) {
        if (!((id, qt[j]) in tf)) continue
        f = tf[id, qt[j]]; d = df[qt[j]]
        s += log(1 + (scored - d + 0.5) / (d + 0.5)) * f * 2.2 \
             / (f + 1.2 * (0.25 + 0.75 * len[id] / avg)) }
      return s
    }
    function best(   i, id, b) {
      for (i = 1; i <= live; i++) {
        id = ids[i]
        if (!(id in sc) || (id in out)) continue
        if (b == "" || sc[id] > sc[b]) b = id }
      return b
    }
    BEGIN {
      SEP = "[\001-\057\072-\140\173-\177]+"
      n = split(tolower(ENVIRON["MEM_Q"]), w, SEP)
      for (i = 1; i <= n; i++) {
        if (length(w[i]) < 2 || (w[i] in q)) continue
        q[w[i]] = 1; qt[++qn] = w[i] }
    }
    FNR == 1 { cur = ""; fence = 0 }
    rows {
      if (split($0, c, "|") < 6 || c[2] !~ /^ [A-Z]+-[0-9]+ $/) next
      id = trim(c[2]); st = trim(c[5])
      if (id in seen) next
      seen[id] = 1
      if (st == "superseded" || st == "deprecated") { closed++; next }
      ids[++live] = id; date[id] = trim(c[3]); title[id] = trim(c[4])
      stat[id] = st; next
    }
    /^```/ { fence = !fence }
    !fence && /^## / {
      cur = ($2 in title) ? $2 : ""
      if (cur != "" && !(cur in len)) { scored++; len[cur] = 0
                                        add(cur, title[cur], 2) }
      next
    }
    cur != "" { add(cur, $0, 1) }
    END {
      if (!qn) exit 3
      for (i = 1; i <= live; i++) total += len[ids[i]]
      avg = (scored && total) ? total / scored : 1
      for (i = 1; i <= live; i++)
        if ((s = score(ids[i])) > 0) { sc[ids[i]] = s; m++ }
      while (shown < lim && shown < m) {
        id = best()
        line = sprintf("| %s | %s | %s | %s | %.2f |", id, date[id],
                       title[id], stat[id], sc[id])
        if ((used += length(line) + 1) > max - 300) {
          cut = " (output cap)"; break }
        out[id] = 1; print line; shown++ }
      printf "scored %d/%d live (%d closed skipped), %d matched," \
        " top %d shown%s\n", scored, live, closed, m, shown, cut
      for (j = 1; j <= qn; j++) if (!(qt[j] in df)) miss = miss " " qt[j]
      if (miss != "")
        print "no hit for:" miss \
          " (entries are English: try other words, or since <date>)"
    }' "$@"
}

memory_find() {  # <kind|""> <limit> <word>… → ranked live entries, coverage
  local kind=$1 limit=$2 ix file files=()
  shift 2
  ix=$(memory_index "$kind") || return 2
  while IFS= read -r file; do
    case "$file" in .claude/memory/*.md) files+=("$file") ;; esac
  done <<< "$ix"
  _mem_find_rank "$MEM_OUT_MAX" "$limit" "$*" \
    rows=1 - rows=0 ${files[@]+"${files[@]}"} <<< "$ix"
  case $? in
    0) return 0 ;;
    3) echo "memory: find: no searchable word" >&2 ;;
  esac
  return 2
}

_mem_find_cli() {  # <word>… [--kind <kind>] [--limit <n>], in any order
  local kind="" limit=10 words=()
  while [ $# -gt 0 ]; do
    case "$1" in
      --kind|--limit)
        [ $# -ge 2 ] \
          || { echo "memory: find: $1 needs a value" >&2; return 2; }
        if [ "$1" = --kind ]; then kind=$2; else limit=$2; fi
        shift 2 ;;
      --*) echo "memory: find: unknown option: $1" >&2; return 2 ;;
      *) words+=("$1"); shift ;;
    esac
  done
  [ -z "$kind" ] || _mem_kind "$kind" >/dev/null || return 2
  { [[ "$limit" =~ ^[0-9]{1,3}$ ]] && [ "$limit" -ge 1 ] \
    && [ "$limit" -le 100 ]; } \
    || { echo "memory: find: --limit takes 1 to 100" >&2; return 2; }
  [ ${#words[@]} -gt 0 ] \
    || { echo "memory: find: no word given" >&2; return 2; }
  memory_find "$kind" "$limit" "${words[@]}"
}
```

In `_memory_main`, add after the `show:*)` line:

```bash
    find:*)    shift; _mem_find_cli "$@" ;;
```

and replace the usage `echo` with:

```bash
    *) echo "usage: memory.sh [-C dir] add <kind> --title t --body-file f" \
            "[--status s] [--supersedes ID] | status <ID> <text> | journal" \
            "<line> | index [kind] | show <ID>... | find <word>... [--kind" \
            "k] [--limit n] | check [--staged] [dir] | upgrade [dir]" >&2
```

- [ ] **Step 4: Run the suite and shellcheck**

Run: `make test suite=lib/tests/memory.test.sh`
Expected: no `FAIL` line, `FAIL=0`, `all suites green`.
Run: `shellcheck lib/memory.sh`
Expected: no output.
Run: `shellcheck -f gcc lib/tests/memory.test.sh | wc -l`
Expected: `10` (the findings the suite carried before this branch, see Global Constraints).

- [ ] **Step 5: Commit**

```bash
git add lib/memory.sh lib/tests/memory.test.sh
```
```bash
git commit -m "feat(memory): find verb, BM25 over live entries with a coverage line"
```

---

### Task 3: `since` verb

**Files:**
- Modify: `lib/memory.sh` (header comment, after `_mem_find_cli`, dispatcher)
- Test: `lib/tests/memory.test.sh` (append after the T22 block, before `check no-claude-calls`)

**Interfaces:**
- Consumes: `memory_index` (no kind: every readable registry), `_mem_date` (today, `MEMORY_DATE` honoured), `MEM_OUT_MAX`, the fixture `rd/` and `rcof()` from Task 1, `ids()` and `rdf()` from Task 2.
- Produces: `memory_since <from> <to>` and `_mem_since_cli`.

- [ ] **Step 1: Write the failing tests**

Insert after the T22 block:

```bash
# T23 since: the window day by day (journal lines, dated rows of any
# status, first-parent merges of develop and main), both bounds included
gitd() {  # <dir> <date> <git args…>: both dates at noon UTC that day
  local dir=$1 d=$2; shift 2
  (cd "$dir" && GIT_AUTHOR_DATE="${d}T12:00:00Z" \
     GIT_COMMITTER_DATE="${d}T12:00:00Z" git "$@")
}
gitnew() {  # <dir> <branch> → a repo whose first branch is <branch>
  mkdir -p "$1" && (cd "$1" && git init -q . \
    && git symbolic-ref HEAD "refs/heads/$2" \
    && git config user.email t@t && git config user.name t)
}
gitnew rd develop
gitd rd 2026-09-30 commit -q --allow-empty -m base
gitd rd 2026-10-02 checkout -q -b feature/a
gitd rd 2026-10-02 commit -q --allow-empty -m work-a
gitd rd 2026-10-04 checkout -q develop
gitd rd 2026-10-04 merge -q --no-ff -m 'Merge feature/a into develop' feature/a
gitd rd 2026-10-05 checkout -q -b feature/b
gitd rd 2026-10-05 commit -q --allow-empty -m work-b
gitd rd 2026-10-05 checkout -q develop
gitd rd 2026-10-05 commit -q --allow-empty -m dev-direct
gitd rd 2026-10-05 checkout -q feature/b
gitd rd 2026-10-05 merge -q --no-ff -m 'Merge develop into feature/b' develop
gitd rd 2026-10-06 checkout -q develop
gitd rd 2026-10-06 merge -q --no-ff -m 'Merge feature/b into develop' feature/b
gitd rd 2026-10-20 checkout -q -b feature/c
gitd rd 2026-10-20 commit -q --allow-empty -m work-c
gitd rd 2026-10-20 checkout -q develop
gitd rd 2026-10-20 merge -q --no-ff -m 'Merge feature/c into develop' feature/c
gitnew rd2 trunk
gitd rd2 2026-10-02 commit -q --allow-empty -m base
gitd rd2 2026-10-03 checkout -q -b side
gitd rd2 2026-10-03 commit -q --allow-empty -m work
gitd rd2 2026-10-03 checkout -q trunk
gitd rd2 2026-10-03 merge -q --no-ff -m 'Merge side into trunk' side
mkdir -p rd3/.claude/memory
printf '## 2026-10-02\n- lone line\n' > rd3/.claude/memory/journal.md
since() { local d=$1; shift; TZ=UTC bash "$MEM" -C "$d" since "$@"; }
sha() { sed -E 's/^merge [0-9a-f]+ /merge SHA /'; }
want=$(cat <<'EOF'
## 2026-10-01
- cache decision taken
| BDR-001 | 2026-10-01 | Cache layer uses redis | accepted |

## 2026-10-02
| LRN-001 | 2026-10-02 | redis eviction policy bites the cache |  |
| LRN-002 | 2026-10-02 | shell pipe / in a title |  |

## 2026-10-03
| BDR-003 | 2026-10-03 | Queue stays in postgres |  |

## 2026-10-04
- stampede fixed
- second line
| BLK-001 | 2026-10-04 | cache stampede on deploy | resolved |
merge SHA Merge feature/a into develop

## 2026-10-05
| EVAL-001 | 2026-10-05 | cache hit rate check |  |

## 2026-10-06
merge SHA Merge feature/b into develop

since 2026-10-01..2026-10-06: 3 journal lines, 6 entries, 2 merges on develop; 1 undated entries not placed
EOF
)
check T23-window "$(since rd 2026-10-01 --until 2026-10-06 | sha)" "$want"
check T23b-sync-merge-left-out \
  "$(since rd 2026-10-01 --until 2026-10-06 | grep -c 'into feature/b')" 0
want=$(printf '%s\n' '## 2026-10-20' \
  'merge SHA Merge feature/c into develop' '' \
  'since 2026-10-20..2026-10-27: 0 journal lines, 0 entries, 1 merges on develop; 1 undated entries not placed')
check T23c-until-defaults-to-today \
  "$(MEMORY_DATE=2026-10-27 TZ=UTC bash "$MEM" -C rd since 2026-10-20 | sha)" \
  "$want"
check T23d-any-status "$(since rd 2026-09-01 --until 2026-09-01 | sed -n 2p)" \
  '| BDR-002 | 2026-09-01 | Old cache choice | superseded |'
check T23e-empty-window "$(since rd 2026-11-01 --until 2026-11-02)" \
  'since 2026-11-01..2026-11-02: 0 journal lines, 0 entries, 0 merges on develop; 1 undated entries not placed'
# a `###` sub-heading is a line of its day, it does not close the day
want=$(printf '%s\n' '## 2026-10-09' '- out of window' '### a sub-heading' \
  '- under it' '' \
  'since 2026-10-09..2026-10-09: 3 journal lines, 0 entries, 0 merges on develop; 1 undated entries not placed')
check T23h-sub-heading-kept "$(since rd 2026-10-09 --until 2026-10-09)" "$want"
check T23-head-fallback \
  "$(since rd2 2026-10-01 --until 2026-10-06 | sha | sed -n 2p)" \
  'merge SHA Merge side into trunk'
check T23-head-fallback-named \
  "$(since rd2 2026-10-01 --until 2026-10-06 | tail -1)" \
  'since 2026-10-01..2026-10-06: 0 journal lines, 0 entries, 1 merges on HEAD; 0 undated entries not placed'
# rd3 sits inside this suite's own repo: a git that answers "not a
# repository" (rc 128) stands for a directory outside git, and for no git
mkdir -p nogit
printf '#!/bin/sh\nexit 128\n' > nogit/git
chmod +x nogit/git
want=$(printf '%s\n' '## 2026-10-02' '- lone line' '' \
  'since 2026-10-01..2026-10-06: 1 journal lines, 0 entries, merges unavailable (not a git repository); 0 undated entries not placed')
check T23-no-git \
  "$(PATH="$PWD/nogit:$PATH" TZ=UTC bash "$MEM" -C rd3 since 2026-10-01 --until 2026-10-06)" \
  "$want"
check T23f-cap-rerun \
  "$(MEM_OUT_MAX=560 TZ=UTC bash "$MEM" -C rd since 2026-10-01 --until 2026-10-06 | tail -1)" \
  'since 2026-10-01..2026-10-06: 3 journal lines, 6 entries, 2 merges on develop; 1 undated entries not placed; cut before 2026-10-02, rerun: memory.sh since 2026-10-02 --until 2026-10-06'
check T23f-cap-whole-days \
  "$(MEM_OUT_MAX=560 TZ=UTC bash "$MEM" -C rd since 2026-10-01 --until 2026-10-06 | grep -c '^## ')" 1
daycut='day 2026-10-04 cut at the output cap, 2 of 4 lines shown; the rest: .claude/memory/journal.md, memory.sh index, git log --merges'
want=$(printf '%s\n' '## 2026-10-04' '- stampede fixed' '- second line' \
  "$daycut")
check T23-one-day-over-cap \
  "$(MEM_OUT_MAX=470 TZ=UTC bash "$MEM" -C rd since 2026-10-04 --until 2026-10-04 | sed -n 1,4p)" \
  "$want"
check T23g-no-date "$(rcof rd since)" 2
check T23g-month-13 "$(rcof rd since 2026-13-01)" 2
check T23g-day-32 "$(rcof rd since 2026-10-32)" 2
check T23g-no-dashes "$(rcof rd since 20261001)" 2
check T23g-reversed "$(rcof rd since 2026-10-06 --until 2026-10-01)" 2
check T23g-wrong-flag "$(rcof rd since 2026-10-01 --til 2026-10-02)" 2
check T23g-flag-as-date "$(rcof rd since --since=2020)" 2
check T23g-until-no-value "$(rcof rd since 2026-10-01 --until)" 2
check T23g-until-bad "$(rcof rd since 2026-10-01 --until tomorrow)" 2

# T24 the read verbs under mawk (BDR-110): same entries, ranking, timeline
if [ -x /usr/bin/mawk ]; then
  mkdir -p rdmawk && ln -sf /usr/bin/mawk rdmawk/awk
  OLDPATH=$PATH; PATH="$FIX/rdmawk:$PATH"
  check T24-mawk-show \
    "$(rd show BDR-003 | grep -c '^- \*\*Why\*\*: one cache less to run\.$')" 1
  check T24-mawk-find-order "$(rd find cache | ids)" \
    'BDR-001 EVAL-001 BLK-001 LRN-001 BDR-003 '
  check T24-mawk-find-non-ascii "$(rd find zzz réécriture | tail -1)" \
    'no hit for: zzz réécriture (entries are English: try other words, or since <date>)'
  check T24-mawk-find-file-reset "$(rdf find quokka | ids)" 'LRN-001 '
  check T24-mawk-since-days \
    "$(since rd 2026-10-01 --until 2026-10-06 | grep -c '^## 2026-10-0[1-6]$')" 6
  check T24-mawk-since-last-line \
    "$(since rd 2026-10-01 --until 2026-10-06 | tail -1)" \
    'since 2026-10-01..2026-10-06: 3 journal lines, 6 entries, 2 merges on develop; 1 undated entries not placed'
  check T24-mawk-since-day-cut \
    "$(MEM_OUT_MAX=470 TZ=UTC bash "$MEM" -C rd since 2026-10-04 --until 2026-10-04 | sed -n 4p)" \
    "$daycut"
  PATH=$OLDPATH
else echo "SKIP mawk absent (T24)"; fi

```

- [ ] **Step 2: Run the suite to verify the new checks fail**

Run: `make test suite=lib/tests/memory.test.sh`
Expected: `FAIL T23-window` and the other `T23*` lines, the `T24-mawk-since-*` lines too, `1 suite(s) red`. Pass already: the nine `T23g-*` checks (the usage branch returns rc 2), `T23b-sync-merge-left-out` (an absence; `T23-window` is its positive control), `T24-mawk-show` and the `T24-mawk-find-*` lines (Tasks 1 and 2).

- [ ] **Step 3: Implement**

In the header comment of `lib/memory.sh`, after the `find` lines added by Task 2, add:

```bash
#   since <date> [--until <date>]   the window day by day, both bounds
#                 included, --until defaulting to today: journal lines (a
#                 `###` sub-heading is a line of its day), index rows of
#                 any status dated in it, first-parent merges of develop
#                 and main (HEAD when neither exists; the last line names
#                 the refs read, or says merges are unavailable outside
#                 git). Dates are YYYY-MM-DD. Whole days only: past the cap
#                 the last line gives the `since <day>` that prints the rest
```

After the closing `}` of `_mem_find_cli()` add:

```bash
_mem_iso() {  # <text> → rc 0 when it has the YYYY-MM-DD shape
  [[ "$1" =~ ^[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])$ ]]
}

_mem_since_journal() {  # <from> <to> → "<date>\t1\t<line>" per journal line
  # a `#` or `##` heading closes the day, a deeper one is a line of it
  [ -f .claude/memory/journal.md ] || return 0
  awk -v a="$1" -v b="$2" '
    /^## [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/ { d = substr($2, 1, 10)
                                                       next }
    /^##?( |$)/ { d = "" }
    d != "" && d >= a && d <= b && NF { print d "\t1\t" $0 }' \
    .claude/memory/journal.md
}

_mem_since_rows() {  # <from> <to> [undated]; index tables on stdin → the
  # rows dated in the window as "<date>\t2\t<row>"; with `undated`, the
  # count of rows that carry no ISO date instead
  awk -v a="$1" -v b="$2" -v mode="${3:-}" '
    split($0, c, "|") < 6 || c[2] !~ /^ [A-Z]+-[0-9]+ $/ { next }
    { d = c[3]; gsub(/ /, "", d); d = substr(d, 1, 10) }
    d !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/ { u++; next }
    mode == "" && d >= a && d <= b { print d "\t2\t" $0 }
    END { if (mode == "undated") print u + 0 }'
}

_mem_since_merges() {  # <from> <to> <ref>… → the first-parent merges of the
  # refs as "<date>\t3\tmerge <sha> <subject>"; explicit times: a bare date
  # takes the current time of day (LRN-283)
  local a=$1 b=$2
  shift 2
  git log --merges --first-parent --since="${a}T00:00:00" \
    --until="${b}T23:59:59" --date=short-local \
    --format='%cd%x093%x09merge %h %s' "$@" 2>/dev/null
  return 0
}

# since's renderer. Stdin: "<date>\t<rank>\t<text>" sorted by date then rank
# (1 journal, 2 entry row, 3 merge). A day prints whole or not at all; the
# first day that does not fit becomes the rerun date.
_mem_since_render() {  # <from> <to> <max> <refs, "" outside git> <undated>
  awk -v a="$1" -v b="$2" -v max="$3" -v refs="$4" -v u="$5" '
    function flush(   i, size) {
      if (!n) return
      size = length(day) + 5
      for (i = 1; i <= n; i++) size += length(buf[i]) + 1
      if (cutday != "") { n = 0; return }
      if (used + size <= max - 400) {
        if (used) print ""
        print "## " day
        for (i = 1; i <= n; i++) print buf[i]
        used += size
      } else if (used) cutday = day
      else {
        print "## " day; used = length(day) + 4
        for (i = 1; i <= n && used + length(buf[i]) + 1 <= max - 400; i++) {
          print buf[i]; used += length(buf[i]) + 1 }
        print "day " day " cut at the output cap, " (i - 1) " of " n \
          " lines shown; the rest: .claude/memory/journal.md," \
          " memory.sh index, git log --merges"
        used = max }
      n = 0
    }
    BEGIN { FS = "\t" }
    {
      if ($1 != day) { flush(); day = $1 }
      count[$2]++
      line = $0; sub(/^[^\t]*\t[^\t]*\t/, "", line); buf[++n] = line
    }
    END {
      flush()
      if (used) print ""
      printf "since %s..%s: %d journal lines, %d entries, %s; %d undated" \
        " entries not placed", a, b, count[1], count[2], \
        (refs == "" ? "merges unavailable (not a git repository)" \
                    : count[3] + 0 " merges on " refs), u
      if (cutday != "")
        printf "; cut before %s, rerun: memory.sh since %s --until %s", \
          cutday, cutday, b
      printf "\n"
    }'
}

memory_since() {  # <from> <to> → the window day by day, under the cap
  local ix tab b refs=()
  tab=$(printf '\t')
  ix=$(memory_index)
  if git rev-parse --git-dir >/dev/null 2>&1; then
    for b in develop main; do
      git rev-parse --verify --quiet "refs/heads/$b" >/dev/null 2>&1 \
        && refs+=("$b")
    done
    [ ${#refs[@]} -gt 0 ] || refs=(HEAD)
  fi
  {
    _mem_since_journal "$1" "$2"
    _mem_since_rows "$1" "$2" <<< "$ix"
    [ ${#refs[@]} -eq 0 ] || _mem_since_merges "$1" "$2" "${refs[@]}"
  } | LC_ALL=C sort -s -t "$tab" -k1,1 -k2,2n \
    | _mem_since_render "$1" "$2" "$MEM_OUT_MAX" "${refs[*]-}" \
        "$(_mem_since_rows "$1" "$2" undated <<< "$ix")"
}

_mem_since_cli() {  # <date> [--until <date>]
  local from="${1:-}" to
  to=$(_mem_date)
  case "$#:${2:-}" in
    1:) ;;
    3:--until) to=$3 ;;
    *) echo "memory: since: usage: since <date> [--until <date>]" >&2
       return 2 ;;
  esac
  { _mem_iso "$from" && _mem_iso "$to"; } \
    || { echo "memory: since: dates are YYYY-MM-DD" >&2; return 2; }
  [[ ! "$from" > "$to" ]] \
    || { echo "memory: since: $from is after $to" >&2; return 2; }
  memory_since "$from" "$to"
}
```

In `_memory_main`, add after the `find:*)` line:

```bash
    since:*)   shift; _mem_since_cli "$@" ;;
```

and replace the usage `echo` with:

```bash
    *) echo "usage: memory.sh [-C dir] add <kind> --title t --body-file f" \
            "[--status s] [--supersedes ID] | status <ID> <text> | journal" \
            "<line> | index [kind] | show <ID>... | find <word>... [--kind" \
            "k] [--limit n] | since <date> [--until <date>] | check" \
            "[--staged] [dir] | upgrade [dir]" >&2
```

- [ ] **Step 4: Run the suite and shellcheck**

Run: `make test suite=lib/tests/memory.test.sh`
Expected: no `FAIL` line, `FAIL=0`, `all suites green`.
Run: `shellcheck lib/memory.sh`
Expected: no output.
Run: `shellcheck -f gcc lib/tests/memory.test.sh | wc -l`
Expected: `10` (the findings the suite carried before this branch, see Global Constraints).

- [ ] **Step 5: Commit**

```bash
git add lib/memory.sh lib/tests/memory.test.sh
```
```bash
git commit -m "feat(memory): since verb, journal, entries and merges day by day"
```

---

### Task 4: session digest skips parked TODO items

**Files:**
- Modify: `hooks/session-start.sh:354-370` (`_digest_todo` and its comment)
- Modify: `CLAUDE.global.md:53-58` (Session start, point 1; BDR-147, BDR-144, BDR-062)
- Modify: `skills/init-project/SKILL.md:119`, `skills/capitalize/SKILL.md:87`, `skills/onboard/SKILL.md:999` (the TODO seed comment)
- Test: `lib/tests/session-digest.test.sh` (insert after the `SD5f` block)

**Interfaces:**
- Consumes: the suite's helpers `mkproj <name>`, `todos <proj> <text...>`, `todo_lines <proj>`.
- Produces: nothing other tasks use. Task 5's lock suite greps the words `ones skipped` in `CLAUDE.global.md`.

- [ ] **Step 1: Write the failing tests**

In `lib/tests/session-digest.test.sh`, insert after the `check SD5f-not-sections ...` statement (it ends with the line `- todo: y'`) and its following blank line:

```bash
# SD5g: an item whose text starts with "parked" is skipped, any case, in
# the section and in the fallback; "parkedness" is another word
p=$(mkproj sd5g)
todos "$p" '## Actionable\n- [ ] parked (LOW): later\n- [ ] Parked: also\n' \
  '- [ ] real one\n- [ ] PARKED - x\n- [ ] parkedness stays\n'
check SD5g-section "$(todo_lines "$p")" '- todo: real one
- todo: parkedness stays'
todos "$p" '- [ ] parked (x)\n- [ ] first\n- [ ] parked\n- [ ] second\n'
check SD5g-fallback "$(todo_lines "$p")" '- todo: first
- todo: second'

# SD5h: a section holding only parked items falls back to the file's first
p=$(mkproj sd5h)
todos "$p" '- [ ] early\n## Actionable\n- [ ] parked (y)\n'
check SD5h-all-parked-fallback "$(todo_lines "$p")" '- todo: early'

```

- [ ] **Step 2: Run the suite to verify the new checks fail**

Run: `make test suite=lib/tests/session-digest.test.sh`
Expected: `FAIL SD5g-section`, `FAIL SD5g-fallback`, `FAIL SD5h-all-parked-fallback`, `1 suite(s) red`.

- [ ] **Step 3: Implement the filter**

In `hooks/session-start.sh`, replace the comment and function `_digest_todo` (from the line `# <root> → first 3 unchecked Actionable items, else the file's first 3.` to the closing `}` of `_digest_todo`) with:

```bash
# <root> → first 3 unchecked Actionable items, else the file's first 3; an
# item whose text starts with "parked" is skipped in both. Comment blocks
# (as _digest_journal) hide headings and items; indented items never count.
_digest_todo() {
  awk '/^[ \t]*<!--/ { c = 1 }
    !c && /^###? Actionable([ \t\r]|$)/ { on = 1; next }
    !c && /^#/ { on = 0 }
    !c && /^- \[ \] / {
      t = substr($0, 7)
      if (tolower(t) !~ /^parked([^a-z]|$)/) {
        if (on && a < 3) A[++a] = t
        if (f < 3) F[++f] = t
      }
    }
    /-->/ { c = 0 }
    END { if (a) { n = a; for (i = 1; i <= n; i++) print "- todo: " A[i] }
      else for (i = 1; i <= f; i++) print "- todo: " F[i] }' \
    "$1/.claude/tasks/TODO.md"
}
```

- [ ] **Step 4: Patch the citers of the rule in the same commit (BDR-140)**

In `CLAUDE.global.md`, replace the six lines of point 1 of `## Session start` (lines 53-58, from `1. The banner's` to `` `.claude/tasks/TODO.md` and list the open blockers yourself. ``) with these six lines:

```markdown
1. The banner's `memory digest` lists open blockers, the first unchecked TODO
   items (`## Actionable`, else the file's first, `parked` ones skipped) and
   the last journal line: apply them before touching anything; a `- open: +N`
   line → read those entries in `blockers.md`; `- open: unknown` → read
   `blockers.md` yourself. No digest (foreign repo, memory mod off) → read
   `.claude/tasks/TODO.md` and list the open blockers yourself.
```

In each of `skills/init-project/SKILL.md`, `skills/capitalize/SKILL.md` and `skills/onboard/SKILL.md`, replace the one occurrence of

```
the session digest shows the first 3 unchecked (else the first 3 of the file)
```

with

```
the session digest shows the first 3 unchecked, parked ones skipped (else the first 3 of the file)
```

- [ ] **Step 5: Verify**

Run: `make test suite=lib/tests/session-digest.test.sh`
Expected: no `FAIL` line, `all suites green`.
Run: `make test suite=lib/tests/doctrine-citers.test.sh`
Expected: `all suites green`.
Run: `wc -l CLAUDE.global.md`
Expected: `320 CLAUDE.global.md`.
Run: `awk 'NR >= 53 && NR <= 58 && length($0) > 80 { print FNR }' CLAUDE.global.md`
Expected: no output.
Run: `shellcheck hooks/session-start.sh`
Expected: no output.
Run: `shellcheck -f gcc lib/tests/session-digest.test.sh | wc -l`
Expected: `1` (line 17, there before this branch).

- [ ] **Step 6: Commit**

```bash
git add hooks/session-start.sh lib/tests/session-digest.test.sh CLAUDE.global.md skills/init-project/SKILL.md skills/capitalize/SKILL.md skills/onboard/SKILL.md
```
```bash
git commit -m "feat(digest): skip parked TODO items in the session digest"
```

---

### Task 5: pre-plan scan through `memory.sh` in an analyzer, doctrine line, locks

**Files:**
- Create: `lib/tests/memory-read-doctrine.test.sh`
- Modify: `lib/tests/rtk-rewrite.test.sh` (insert before its last line)
- Modify: `lib/analyze-before-plan.md` (line 3, sections WHEN TO RUN, DO steps 1 to 4, OUTPUT, NO-OP / IDEMPOTENT)
- Modify: `agents/analyzer.md:82` and its `## RELATED MEMORY (read-before)` section
- Modify: `skills/feat/SKILL.md` (STEP 0.6), `skills/bugfix/SKILL.md` (STEP 2.5), `skills/hotfix/SKILL.md:57-63`, `skills/analyze/SKILL.md:6`, `skills/capitalize/SKILL.md:152-166` (STEP 2), `skills/ship-feature/SKILL.md:378`
- Modify: `CLAUDE.global.md:59-61` (Session start, point 2)

**Interfaces:**
- Consumes: the verbs of Tasks 1-3 by name only (`memory.sh index`, `show`, `find`, `since`); the words `ones skipped` written in `CLAUDE.global.md` by Task 4.
- Produces: the `MEMORY-ONLY` brief and its `RETURN CHECK` in `lib/analyze-before-plan.md` § WHEN TO RUN, cited by `/feat`, `/bugfix` and `agents/analyzer.md`.

Why: a raw `grep` of the registries is rewritten by rtk and cut at 50 results per file, and `memory.sh index` (73 KB on this repo) passes the Bash output limit. The full heading scan and the disposition contract stay (BDR-035); the scan moves into an analyzer sub-agent that reads the saved output whole, and the flow that dispatched it checks that a scan really came back.

- [ ] **Step 1: Write the lock suite (failing)**

Create `lib/tests/memory-read-doctrine.test.sh`:

```bash
#!/usr/bin/env bash
# lib/tests/memory-read-doctrine.test.sh — locks of the memory read doctrine,
# one per planned sentence (LRN-312): Session start names the read verbs,
# CLAUDE.global.md keeps its 320 lines (BDR-062), no prose tells to read a
# registry with a raw shell tool (rtk cuts those, BDR-162), the pre-plan
# scan reads through memory.sh inside an analyzer whose return is checked
# (BDR-035).
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
pass=0; fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1));
  printf 'FAIL %s: got[%s] want[%s]\n' "$1" "$2" "$3"; fi; }
G="$ROOT/CLAUDE.global.md"
has() { /usr/bin/grep -cF -- "$1" "$ROOT/$2"; }  # <text> <file> → line count

# raw_reads <file>… → "file:line:text" per line that reads a registry file
# with a raw shell tool instead of memory.sh, a quoted pattern holding `|`
# included
raw_reads() {
  /usr/bin/grep -nHE \
    '(^|[^A-Za-z])(grep|rg|cat|head|tail|sed|awk) .*\.claude/memory/[A-Za-z*]+\.md' \
    "$@" 2>/dev/null
}
count() { wc -l | tr -d ' '; }

# D1 flip-test (LRN-096): the checker bites on the three old lines (a guarded
# grep, a pattern with alternation, a glob) and stays quiet on prose that
# only names a registry
OLD=$(mktemp) || exit 1; OK=$(mktemp) || exit 1
trap 'rm -f "$OLD" "$OK"' EXIT
cat > "$OLD" <<'EOF'
      [ -d .claude/memory ] && grep -nE '^## BLK-' .claude/memory/blockers.md
grep -niE 'symlink|cd -P|BASH_SOURCE' .claude/memory/learnings.md
         && grep -nE '^## (BDR|LRN|BLK|EVAL)-[0-9]+' .claude/memory/*.md
EOF
cat > "$OK" <<'EOF'
- would catch the same bug: propose `LRN-XXX` in `.claude/memory/learnings.md`.
- Bug that cost time to locate → `BLK-XXX` in `.claude/memory/blockers.md`.
- the root cause exposed a pattern → an entry in `.claude/memory/learnings.md`.
bash ~/.claude/lib/memory.sh index blocker   # never a raw read of blockers
EOF
check D1-flip-bites "$(raw_reads "$OLD" | count)" 3
check D1b-flip-quiet "$(raw_reads "$OK" | count)" 0

# D2 census: first-party prose under skills, agents, lib and rules
mapfile -t FILES < <(cd "$ROOT" && find skills agents lib rules -type f \
  -name '*.md' -not -path 'skills/graphify/*' \
  -not -path 'skills/impeccabl[e]/*' -not -path 'skills/synced/*' \
  -not -path 'skills/.trash/*' -not -path 'agents/impeccable-*' \
  -not -path 'lib/tests/*' | sort)
check D2-census-not-empty "$([ "${#FILES[@]}" -gt 20 ] && echo yes)" yes
check D2-no-raw-registry-read "$(cd "$ROOT" && raw_reads "${FILES[@]}")" ''

# D3 Session start names the read verbs, once
check D3-session-start-verbs \
  "$(/usr/bin/grep -cF 'bash ~/.claude/lib/memory.sh since|find|show' "$G")" 1
# D4 the doctrine file keeps its density budget
check D4-320-lines "$([ "$(wc -l < "$G")" -le 320 ] && echo ok)" ok
# D5 the digest rule names parked in the doctrine
check D5-parked-in-doctrine "$(/usr/bin/grep -c 'ones skipped' "$G")" 1

# D6 the scan reads through memory.sh, in an analyzer, never in the main
# loop, and a return without its coverage line is a failed scan
L=lib/analyze-before-plan.md
check D6-pass1-index "$(has 'memory.sh -C <project root> index' "$L")" 1
check D6b-pass2-show "$(has 'memory.sh -C <project root> show' "$L")" 1
check D6c-never-main-loop "$(has 'never in the main loop' "$L")" 1
check D6d-return-check "$(has 'memory scan failed' "$L")" 1
check D6e-debug-no-scan "$(has 'DEBUG MODE → no scan' agents/analyzer.md)" 1
check D6f-no-grep-scan "$(has 'PASS 1: grep' agents/analyzer.md)" 0
for f in "$L" agents/analyzer.md skills/feat/SKILL.md skills/bugfix/SKILL.md
do
  check "D6g-memory-only $f" \
    "$([ "$(has MEMORY-ONLY "$f")" -ge 1 ] && echo yes)" yes
  check "D6h-return-check $f" \
    "$([ "$(has 'RETURN CHECK' "$f")" -ge 1 ] && echo yes)" yes
done
check D6i-hotfix-index-blocker \
  "$(has 'memory.sh index blocker' skills/hotfix/SKILL.md)" 1
check D6j-analyze-can-dispatch \
  "$(/usr/bin/grep -c '^allowed-tools: .*Agent' "$ROOT/skills/analyze/SKILL.md")" 1
check D6k-ship-feature-old-guard-gone \
  "$(has 'bare glob' skills/ship-feature/SKILL.md)" 0
# D7 capitalize dedups through the read verbs
check D7-capitalize-find \
  "$(has 'memory.sh find symlink' skills/capitalize/SKILL.md)" 1
check D7b-capitalize-since \
  "$(has 'memory.sh since <' skills/capitalize/SKILL.md)" 1

printf 'memory-read-doctrine: %d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
```

In `lib/tests/rtk-rewrite.test.sh`, insert before the last line (`printf 'PASS=%s FAIL=%s\n' ...`):

```bash
# --- T14: the registry reader is never rewritten (installed rtk, BDR-162).
#     Absence check, so its positive control runs first: a raw grep of a
#     registry IS rewritten. ---
if command -v rtk >/dev/null 2>&1; then
  check T14-control-raw-grep-rewritten \
    "$(raw 'grep -n foo .claude/memory/decisions.md' | grep -c 'rtk ')" "1"
  check T14-index "$(raw 'bash ~/.claude/lib/memory.sh index' \
    | grep -c 'rtk ')" "0"
  check T14-index-C "$(raw 'bash ~/.claude/lib/memory.sh -C /tmp/x index blocker' \
    | grep -c 'rtk ')" "0"
  check T14-show "$(raw 'bash ~/.claude/lib/memory.sh show BDR-001 LRN-002' \
    | grep -c 'rtk ')" "0"
  check T14-find "$(raw 'bash ~/.claude/lib/memory.sh find rtk grep --limit 5' \
    | grep -c 'rtk ')" "0"
  check T14-since \
    "$(raw 'bash ~/.claude/lib/memory.sh since 2026-12-01 --until 2026-12-05' \
    | grep -c 'rtk ')" "0"
  check T14-absolute "$(raw 'bash /home/u/.claude/lib/memory.sh index' \
    | grep -c 'rtk ')" "0"
else
  echo "SKIP T14-memory-sh-not-rewritten (rtk not on PATH)"
fi

```

- [ ] **Step 2: Run both suites to verify the state**

Run: `make test suite=lib/tests/memory-read-doctrine.test.sh`
Expected: `D1-flip-bites`, `D1b-flip-quiet`, `D4` and `D5` pass. `FAIL D2-no-raw-registry-read` prints five lines (`lib/analyze-before-plan.md:26` and `:35`, `skills/capitalize/SKILL.md:158` and `:165`, `skills/hotfix/SKILL.md:60`). `FAIL D3-session-start-verbs`, the `D6*` lines and the `D7*` lines. `1 suite(s) red`.
Run: `make test suite=lib/tests/rtk-rewrite.test.sh`
Expected: `all suites green` (rtk already leaves these commands alone; T14 locks it).

- [ ] **Step 3: Rewrite the scan procedure in `lib/analyze-before-plan.md`**

Replace line 3

```
Inline snippet. Include at the START of a dev flow, BEFORE the plan forms. This is the
```

with

```
Read-before of a dev flow: an `analyzer` sub-agent runs it BEFORE the plan forms. This is the
```

Replace the whole `## WHEN TO RUN` section (from its heading to the line before `## DO`) with:

```markdown
## WHEN TO RUN

Always inside an `analyzer` sub-agent, never in the main loop: the index of a mature
repo passes 70 KB, over what a Bash result carries, and a raw read of a registry file is
rewritten by rtk and cut (BDR-162).

- Orchestrator that dispatches the analyzer for code (ship-feature STEP 0d): that same
  dispatch runs this. Its fresh context reads code + memory with zero redundancy against
  the main thread; only its compact digest returns. The analyzer's RELATED MEMORY output
  section IS this snippet's OUTPUT.
- Main-loop flow (feat STEP 0.6, bugfix STEP 2.5, /analyze outside DEBUG MODE): AFTER
  the related code is read, BEFORE the mini-plan / diagnosis, dispatch ONE analyzer with
  the MEMORY-ONLY brief below, then run the RETURN CHECK on what comes back. None of
  `decisions.md`, `learnings.md`, `blockers.md`, `evals.md` under `.claude/memory/` → no
  dispatch (a repo not onboarded; init-project STEP 2, which loads the analyzer inline
  before its registries exist).
- DEBUG MODE (ship-feature STEP 4b, /analyze on an error): no scan. Its output has no
  RELATED MEMORY section, and the orchestrator already holds the one from its STEP 0d.
- hotfix: not wired by default (mirror of its capitalize skip). Opt-in glance at the
  blockers only: `bash ~/.claude/lib/memory.sh index blocker` ("urgent bug déjà vu ?").

MEMORY-ONLY brief (copy it, fill the fields; `agents/analyzer.md`, section RELATED
MEMORY, says what the analyzer does with it). WEIGHT: feat `decisions-first`, bugfix
`blockers-first`; /analyze drops the `WEIGHT:` sentence (the four registries alike):

    Agent(subagent_type="analyzer", description="memory read-before", prompt="""
      MEMORY-ONLY. REQUEST: <the request, verbatim>.
      WEIGHT: <decisions-first | blockers-first>. PROJECT ROOT: <absolute path>.""")

RETURN CHECK (the dispatcher, on every MEMORY-ONLY return): the return carries a
`SELECTION: scanned <N> rows / <R> registries` line with R at least 1. Line absent, or
R = 0 → dispatch ONE fresh analyzer with the same brief. Absent again → STOP: tell the
user `memory scan failed` with what came back, and go on only on their word. Never
write "none bears" yourself, never scan in this loop.
```

Replace steps 1 and 2 of `## DO` (from `1. PRECONDITION` to the line before `3. SELECT`) with:

```markdown
1. PRECONDITION — nothing to select unless `.claude/memory/` holds at least one entry.
   No guard to write: `memory.sh index` prints no row, rc 0, for an absent directory, a
   missing registry or a header-only one. This is init-project's STEP 2 reality: the
   registries are created at STEP 5, so at analyze time they are ABSENT. Zero rows → no
   PASS 2; under a MEMORY-ONLY brief the return still ends with its SELECTION line
   (`scanned 0 rows / <R> registries`), the one the dispatcher's RETURN CHECK reads.

2. PASS 1 — list every entry, drift-proof, through the one reader:

       bash ~/.claude/lib/memory.sh -C <project root> index

   Run it alone: no pipe, no redirect, and no raw tool on a registry file (rtk rewrites
   those and cuts their output; it leaves this command intact). One table per registry
   file that exists (R of them), one row `| ID | date | title | status |` per entry, for
   100% of entries: rows come from the headings, and an entry IS its heading. A small
   output arrives inline. Over the Bash output limit the harness saves it to a file and
   prints the path with a 2 KB preview: Read that file from line 1 in slices of 250
   lines, each slice starting after the last line number the previous one returned,
   until a Read returns no line. A short slice is not the end (a Read can be cut by its
   own size limit) and the preview is never the scan. Do NOT read a `## Index` table (v1
   registries may still carry one; it drifted 32-40% on a mature repo; v2 has none).

```

In step 3 (`3. SELECT`), after its last line (`in OUTPUT, not a paragraph (see DISPOSITION) — so err toward including on a dense cluster.`) add these four lines:

```markdown
   A brief's `WEIGHT` names the registry to judge first and to include most widely:
   `decisions-first` → BDR (a decision may constrain or forbid the approach), then LRN;
   `blockers-first` → BLK, resolved ones included (one may name this root cause), then
   BDR. No WEIGHT → the four registries alike.
```

Replace step 4 (from `4. PASS 2` to the line before `5. DISPOSE`) with:

```markdown
4. PASS 2 — full-read ONLY the selected entries, in one call:
   `bash ~/.claude/lib/memory.sh -C <project root> show <ID> <ID> …`. A last line
   `show: output cap reached, rerun: memory.sh show <IDs>` lists the IDs left: call
   `show` on them with the same `bash ~/.claude/lib/memory.sh -C <project root>` prefix.
   Recovers status / why / solution / alternatives. Unconditional for the selected set —
   see THE INVARIANT for why there is no "skip if already in context" branch.

```

In `## OUTPUT — RELATED MEMORY`, replace the line

```
      SELECTION: scanned <N> headings / 4 registries —
```

with

```
      SELECTION: scanned <N> rows / <R> registries, last read <last ID of each> —
```

and replace the two lines

```
- Nothing bears → `RELATED MEMORY: none of <N> entries bears on this task` (still proves
  PASS 1 ran — LRN-048).
```

with

```
- Nothing bears → `RELATED MEMORY: none of <N> entries bears on this task`, then the
  SELECTION line with K = 0: it proves PASS 1 ran (LRN-048) and the dispatcher's RETURN
  CHECK reads it.
```

In `## NO-OP / IDEMPOTENT`, replace the two lines of its paragraph with:

```markdown
Empty or absent registries → silent no-op (greenfield init-project; onboard, which CREATES
memory and has none prior), except under a MEMORY-ONLY brief, whose return always ends
with the SELECTION line (`scanned 0 rows` included). Pure read → safe to run twice;
naturally idempotent.
```

- [ ] **Step 4: Align the analyzer agent**

In `agents/analyzer.md`, replace line 82

```
- SELECTION: scanned <N> headings — surfaced <K> = in-force <a> + seen <b> + non-binding <c>
```

with

```
- SELECTION: scanned <N> rows / <R> registries, last read <last ID of each> — surfaced <K> = in-force <a> + seen <b> + non-binding <c>
```

In its `## RELATED MEMORY (read-before)` section, replace the first paragraph (four lines, from `` When `.claude/memory/` exists `` to `RELATED MEMORY section of OUTPUT.`) with:

```markdown
When `.claude/memory/` exists and holds entries, run the memory-relevance scan per
`$HOME/.claude/lib/analyze-before-plan.md` (PASS 1: `memory.sh index`, every row read →
select on titles → PASS 2: `memory.sh show` on the selected IDs) and populate the
RELATED MEMORY section of OUTPUT.

Where it runs: dispatched as a sub-agent → here. Loaded inline in the main loop
(/analyze, init-project STEP 2) → never here. No registry file under `.claude/memory/`
(always so at init-project STEP 2) → no memory section. Else dispatch one analyzer with
the MEMORY-ONLY brief of `$HOME/.claude/lib/analyze-before-plan.md` § "WHEN TO RUN" (no
`WEIGHT:` sentence), run its RETURN CHECK, paste the RELATED MEMORY that comes back.
DEBUG MODE → no scan, inline or dispatched.

A brief that starts with `MEMORY-ONLY`: skip TASKS and PROCESS, read no code. Scan from
its PROJECT ROOT, apply its WEIGHT, then output RELATED MEMORY and the `ADVISOR:` line,
nothing else. Always end RELATED MEMORY with the SELECTION line, `scanned 0 rows`
included: the dispatcher's RETURN CHECK reads it.
```

and replace the three lines that start with `Read-only here too:` and end with `registries → omit the section (no-op).` with:

```markdown
Read-only here too: registries are read through `memory.sh index` and `memory.sh show`
(plus Read on a saved output); the "Do not modify files" rule still forbids any write —
new entries or status lines are never your job (writes go through lib/memory.sh). Empty
or absent registries → omit the section (no-op), except under a MEMORY-ONLY brief.
```

In `skills/analyze/SKILL.md`, replace the line `allowed-tools: Read, Grep, Glob, Bash` with `allowed-tools: Read, Grep, Glob, Bash, Agent`.

- [ ] **Step 5: Align the flows**

In `skills/feat/SKILL.md`, replace the body of `## STEP 0.6 — MEMORY READ-BEFORE (decisions-first)` (the four lines from `Run the scan per` to `guarded no-op (zero overhead on a memory-less repo).`) with:

```markdown
No registry file under `.claude/memory/` → skip, no dispatch (zero overhead on a
memory-less repo). Else dispatch one analyzer with the MEMORY-ONLY brief of
`$HOME/.claude/lib/analyze-before-plan.md` § "WHEN TO RUN", `WEIGHT: decisions-first`
(a BDR may already constrain or forbid the approach; an LRN may name a gotcha to
apply), and run its RETURN CHECK on what comes back: a return without its SELECTION
line is a failed scan, never "nothing bears". The scan never runs in this loop: the
index passes the Bash output limit and rtk cuts a raw read. The checked RELATED MEMORY
feeds STEP 1 PLAN.
```

In `skills/bugfix/SKILL.md`, replace the first paragraph of `## STEP 2.5 — MEMORY READ-BEFORE (blockers-first)` (the four lines from `Run the scan per` to `diagnosis (reader = planner, no external skill to inject into).`) with:

```markdown
No registry file under `.claude/memory/` → skip, proceed. Else dispatch one analyzer
with the MEMORY-ONLY brief of `$HOME/.claude/lib/analyze-before-plan.md` § "WHEN TO RUN",
`WEIGHT: blockers-first` (a resolved BLK may already name THIS exact root cause; an
in-force BDR may constrain the fix), and run its RETURN CHECK on what comes back: a
return without its SELECTION line is a failed scan, never "nothing bears". The scan
never runs in this loop. The checked RELATED MEMORY feeds STEP 3's diagnosis.
```

and in its `TEETH` paragraph delete the last line `` `.claude/memory/` absent → guarded no-op, proceed. `` (the new first paragraph says it).

In `skills/hotfix/SKILL.md`, replace the line

```
      [ -d .claude/memory ] && grep -nE '^## BLK-' .claude/memory/blockers.md   # "déjà vu ?"
```

with

```
      bash ~/.claude/lib/memory.sh index blocker   # "déjà vu ?": every BLK, one row each
```

and the two lines that follow the blank line after it

```
If a prior BLK names this bug, jump to its solution. Not mandatory; no RELATED MEMORY
disposition required at hotfix weight.
```

with

```
If a prior BLK names this bug, `bash ~/.claude/lib/memory.sh show <BLK-ID>` and jump to
its solution. Not mandatory; no RELATED MEMORY disposition required at hotfix weight.
```

In `skills/capitalize/SKILL.md`, `## STEP 2 — DEDUP AGAINST THE REGISTRIES`, replace lines 152-166 (from `For every candidate from STEP 1 (and STEP 1B), check whether it is already` to the closing fence of the block that greps `capitalized` in the journal) with:

````markdown
For every candidate from STEP 1 (and STEP 1B), check whether it is already
captured before proposing it. Pull the distinctive keyword(s) of the candidate,
rank the relevant registry on them (titles and bodies of the live entries),
then read in full the rows that look close:

```bash
# Example: candidate is a learning about "cd -P symlink resolution"
bash ~/.claude/lib/memory.sh find symlink cd BASH_SOURCE --kind learning
bash ~/.claude/lib/memory.sh show LRN-012 LRN-140   # the close rows
```

Never read a registry file with a raw shell tool: rtk cuts that output
(BDR-162).

Also list what the session already logged, journal lines and entries dated
since its first day:

```bash
bash ~/.claude/lib/memory.sh since <YYYY-MM-DD, the session's first day>
```
````

In `skills/ship-feature/SKILL.md`, line 378 (the EDGE CASES row `STEP 0d — .claude/memory/ absent`), replace

```
analyzer's guarded scan no-ops (the `[ -d ]` guard fires — a bare glob would error); proceed
```

with

```
analyzer's scan no-ops (`memory.sh index` prints no row for an absent directory); proceed
```

- [ ] **Step 6: Doctrine line (BDR-144, BDR-062)**

In `CLAUDE.global.md`, replace the three lines of point 2 of `## Session start` (lines 59-61, from `2. Read a registry` to `` planning flows scan them per `~/.claude/lib/analyze-before-plan.md`. ``) with these three lines:

```markdown
2. Registries (`.claude/memory/`) and `.claude/tasks/TODO.md`: read on need.
   Past work or choice asked → `bash ~/.claude/lib/memory.sh since|find|show`
   before git; planning flows scan per `~/.claude/lib/analyze-before-plan.md`.
```

- [ ] **Step 7: Verify**

Run: `make test suite=lib/tests/memory-read-doctrine.test.sh`
Expected: no `FAIL` line, `all suites green`.
Run: `make test suite=lib/tests/doctrine-citers.test.sh`
Expected: `all suites green` (it resolves the three new `§ "WHEN TO RUN"` citations).
Run: `wc -l CLAUDE.global.md`
Expected: `320 CLAUDE.global.md`.
Run: `awk 'NR >= 59 && NR <= 61 && length($0) > 80 { print FNR }' CLAUDE.global.md`
Expected: no output.
Run: `shellcheck lib/tests/memory-read-doctrine.test.sh lib/tests/rtk-rewrite.test.sh`
Expected: no output.
Run: `make test`
Expected: last line `all suites green`, or `1 suite(s) red: lib/tests/memory-feedback.test.sh` when `bun` is not on make's PATH (known, LRN-271). Any other red suite is yours to fix before the commit.

- [ ] **Step 8: Commit**

```bash
git add lib/tests/memory-read-doctrine.test.sh lib/tests/rtk-rewrite.test.sh lib/analyze-before-plan.md agents/analyzer.md skills/analyze/SKILL.md skills/feat/SKILL.md skills/bugfix/SKILL.md skills/hotfix/SKILL.md skills/capitalize/SKILL.md skills/ship-feature/SKILL.md CLAUDE.global.md
```
```bash
git commit -m "feat(analyze): pre-plan scan through memory.sh in an analyzer, its return checked; doctrine names the read verbs"
```

---

## Notes

MINOR dropped: the read verbs do not print a `-C <path>` prefix or absolute paths in their cap lines; the header comment and PASS 2 tell the caller to keep its own prefix.

MINOR dropped: `/capitalize` STEP 2 dedups with `find`, which ranks live entries only; a candidate that repeats a superseded or deprecated entry is proposed as new (the raw grep it replaces matched closed entries too). The user approves every entry before the write.
