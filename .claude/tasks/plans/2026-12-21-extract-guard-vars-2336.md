# PLAN — extract-guard resolves guarded variables `${NAME:?}` (/bugfix run 3, revision 3)

> STATUS: REJECTED, NOT BUILT (2026-12-22). Revisions 1 (statement-level state tracking), 2 (header-prefix tracking) and 3 (`${NAME:?}` plus a write census) were each judged FATAL by plan challengers, because copies into `/` or `/usr` got through. Revision 3 still let through `then . ./.env` and `export $(cat .env)`: a text hook cannot close the set of variable writers. The user chose "Arrêter, message seul". What shipped is only the kind-2 refusal wording (7fac9fc). Do not implement this file.

## Diagnosis
- Symptom: 131 unique extract-guard refusals in the transcript census (2026-12-21). Almost all are `cp -r … $S/x/` with `S=/tmp/…` or `S=$(mktemp -d …)` earlier in the same command, plus loops, `tar -x -C "$T"`, `unzip -d $S`, `cd $S && …`.
- Root cause: hooks/extract-guard.sh `norm()` (l.274) returns "$" (unresolvable) for any path holding `$`. BDR-138: "unresolvable destination refused".
- Prior: BDR-138 (narrow awk text hook, deny), BLK-042 (system targets refused), LRN-160 (an unset variable is one step from `/`), LRN-121 (after bypasses, narrow the mechanism), LRN-262/LRN-201/LRN-196 (caps, linear work, timeout lets the command run), BDR-110 (POSIX awk: gawk, mawk, busybox), BLK-021 (TMPDIR = ~/.cache/claude-tmp).

## User decisions
- 2026-12-21 "Lire les chemins temp" and "Comme un chemin écrit": a resolved value is judged like the same literal path.
- 2026-12-22, after revisions 1 and 2 were judged FATAL four times (a variable assigned in the text but empty where it is used, so the copy went to `/`): "${S:?} + ligne doctrine". Only `${NAME:?}` resolves. The doctrine gains this form in place of the 2026-12-21 choice "Garder la doctrine stricte". The kind-2 message names it.

## Why `${NAME:?}`
Bash aborts the command when NAME is unset or empty at the point of use. This was probed on 2026-12-22 for an else branch, a backgrounded list, a failed `$(…)` followed by `;`, a newline after `&&`, and a nested `bash -c`. The hook therefore never decides whether an assignment ran; it only proves that every value NAME can hold is a checked path. Control flow, branches, subshells, pipes and order of writes no longer matter.

## Mechanism (awk; additions to the existing scanner)
A. Prepared text. `RAW` = the command text with every backslash-newline removed. Every check below works on `RAW` with linear passes: no regex is anchored at `$` against a long piece, and there is no per-name regex.
B. Global OFF (nothing resolves; every variable destination is refused as today) when `RAW` holds any of the following. These are found with one alternation regex with word boundaries: the character before is not `[A-Za-z0-9_.-]` and the one after is not `[A-Za-z0-9_-]`.
   - a word `read mapfile readarray getopts declare typeset local eval source let select coproc`;
   - `printf` anywhere together with a word starting `-v`;
   - `IFS`;
   - `((`;
   - `${` + name + `=`, `:=`, `+=` or `:+=` (an expansion that assigns);
   - `{` + name + `}` followed by a redirection (`exec {S}>f`);
   - a `.` word in command position: after the start, `;`, `&`, `|`, `(`, `{` or a newline, then optional blanks, then `.` and a blank.
   It is matched on all of `RAW` (heredoc bodies and quoted scripts included). A false refusal is accepted; a missed writer is not.
C. Write census, linear, over `RAW`. `split(RAW, P, "=")`. For each piece but the last, walk back from its end with `substr`:
   - an optional `+` (append, so the write is invalid);
   - an optional `[…]` index (the walk stops at the matching `[`);
   - then `[A-Za-z0-9_]+`, starting with a letter or `_`.
   The character before the name must be a non-identifier character or the start of the text. Record WRITE(NAME, value).
   - value = the text of the next piece from its start up to the first blank, `;`, `&`, `|`, `)`, `<`, `>` or newline that is outside quotes. Over-collection, such as `--opt=x` recording a write of `opt` or `$S==x` recording a write of `S` with value `=x`, only adds checked values and can only refuse.
   - `for` writes: split `RAW` on `(^|[^A-Za-z0-9_])for[ \t\n]+`. In each later piece, the leading name is NAME and the words after `in` up to `;` or a newline are its values. A piece without `in` gives an invalid write (`for S; do`).
D. Valid value. Every value of NAME must be valid, else NAME never resolves.
   - Literal: optionally wrapped in one matching pair of `'` or `"`, a non-empty run of `[A-Za-z0-9_./+@%,:=-]` that does not start with `-` or `~`, at most 4096 bytes. No `$`, backtick, glob, brace, blank, backslash or `~` (accepted false positives: `$HOME/x`, `~/x`).
   - mktemp: the whole value is `$(mktemp -d)` or `$(mktemp -d T)`, optionally wrapped in `"…"`, where T is a literal as above (no `$`, no quote).
     - Invalid when `RAW` contains `TMPDIR`.
     - Without T, the value stands for `<base>/tmp.X`. The base is `ENVIRON["TMPDIR"]` when that is non-empty, else `/tmp`.
     - With T, the value is T itself (relative T = relative to the cwd at use time, as GNU mktemp does).
     - mktemp failing leaves NAME empty, and `${NAME:?}` aborts.
   - `+=` writes and array `NAME[i]=` writes are invalid. A value starting with `-` is invalid.
E. Resolvable NAME. NAME resolves when all of these hold:
   - B is off;
   - NAME has at least 1 and at most 16 recorded writes, all valid;
   - NAME is absent from `ENVIRON`, so an inherited value is unknown;
   - NAME is not in `PWD OLDPWD HOME TMPDIR CDPATH REPLY IFS PATH SHELL _ FUNCNAME GROUPS DIRSTACK SECONDS RANDOM SRANDOM LINENO UID EUID PPID OPTARG OPTIND` and does not start with `BASH` or `EPOCH`.
F. Literal-dollar flag WLIT, per word:
   - set when a `$` in the word comes from `'…'`, `$'…'`, `\$` or `"\$"`;
   - `subst()` and `bq()` append the marker `$(` instead of `$`, so that `$(pre){S:?}` is never read as `${S:?}`;
   - a word with WLIT never resolves.
G. `expand(p)`, called only at cdep == 0 when OFF is not set and WLIT is not set:
   - each exact `${NAME:?}`, with nothing between `?` and `}`, whose NAME resolves is replaced by each of its values;
   - at most 4 references per word, and the product of value counts at most 64, else "$";
   - any other `$` stays in place, so `norm()` gives "$". `$S`, `${S}`, `${S:-x}` and `${S:?msg}` stay refused.
   - Nested scans (cdep > 0: `bash -c`, `ssh`, heredoc scripts) never resolve, because the far shell's variables are unknown.
H. Use sites:
   - `verdict()` runs `is_system()` (through `norm()` with the current DIR) on every expansion. Each one adds 1 to `work`, under the existing 300000 cap.
   - `track_cd()` takes DIR from a single expansion, else "$".
   - A relative value is judged against DIR at the use site, like the literal.
I. Kind-2 message (l.392): `extract-guard: refused: <b> destination <dest> cannot be checked; write the literal path, or a variable as ${d:?} where every write of d is a checked path (d=/tmp/… or d=$(mktemp -d)) (CLAUDE.md § Destructive tools & data loss); a real install is the user's: ! <command>`.
J. Header comment:
   - l.7: only `${NAME:?}` resolves, under rules B-E.
   - MISSES adds: a name set by the shell profile snapshot and absent from ENVIRON; a `cd` that fails, after `;`; a writer not in list B.
   - ACCEPTED FALSE POSITIVES adds: unguarded `$S`; `$HOME`/`~` values; any text holding `read`, `declare`, `eval`, `IFS`…; variables in nested texts.
   - Functions stay ≤25 logic lines.

## Doctrine (CLAUDE.global.md l.250-253, same line count, budget 320)
Replace "extract into a literal `mktemp -d` path and use PATH or PYTHONPATH" with "extract into a `mktemp -d` path, written literally or as `${d:?}`, and use PATH or PYTHONPATH". Rewrap within 80 columns and keep the 4 lines. templates/settings/SETTINGS.md l.151: in "refuses a destination it cannot resolve", add "(a variable resolves only as `${d:?}`)". Citer check: `make test` (doctrine-citers).

## Development isolation (the hook is live in every session)
- `lib/tests/extract-guard.test.sh` takes `H="${EXTRACT_GUARD:-$ROOT/hooks/extract-guard.sh}"`.
- The executor builds the new hook as a copy in the scratchpad with the Write tool and runs `EXTRACT_GUARD=<copy> make test suite=lib/tests/extract-guard.test.sh` until it is green.
- It then writes the final file into hooks/ in one Write and reruns the suite on the real path.

## Tests (lib/tests/extract-guard.test.sh; red first: allows fail on the current hook)
Allow:
- `S=/tmp/w; mkdir -p "${S:?}/m" && cp -r src "${S:?}/m/"`
- `D=$(mktemp -d) && cp -r src "${D:?}"/`
- `D=$(mktemp -d); cp -r src ${D:?}/`
- `T=$(mktemp -d /home/u/.cache/claude-tmp/p.XXXXXX) && git archive HEAD | tar -x -C "${T:?}"`
- `S=/tmp/w; for d in a b c; do cp -r public ${S:?}/${d:?}/; done`
- `S=/tmp/w && cd ${S:?} && tar xf a.tar`
- `if c; then S=/tmp/x; fi; cp -r a ${S:?}/`
- `S=/tmp/a; S=/tmp/b; unzip -q z.zip -d ${S:?}`
- `S=sub; cp -r a ${S:?}/`
- `cat <<'EOF' > f.py` with a body of `open(p).read()`, then `S=/tmp/x; cp -r a ${S:?}/` (`.read(` does not trigger B)
Deny:
- `S=/tmp/x; cp -r a $S/`; `${S}/`; `${S:-/usr}`; `${S:?msg}`
- `S=/usr; cp -r a ${S:?}/`; `S=/tmp/../usr; …`; `S=/tmp/x; S=/usr; …`; `S=/tmp/x; cp -r a ${S:?}/; S=/usr`
- `S=sub; cd /usr; cp -r a ${S:?}/`, which matches the verdict of the literal `cd /usr; cp -r a sub/`
- `S+=x`; `S[1]=/tmp/x`; `S=$(pwd)`; `S=$HOME/x`; `S=~/x`; `S="/tmp/a /usr"`; `S=/u*`; `S=--target-directory=/usr; cp -r a b ${S:?}`
- each B trigger: `read S`, `declare -n S=X`, `mapfile`, `printf -vS`, `eval`, `. f`, `source f`, `IFS=/`, `${S:=/usr}`, `exec {S}>f`, `((`
- `S=/tmp/x; S\<newline>=/usr; …`
- `for S; do …`; `for d in *; …`; `for d in $X; …`; `for d in /usr; do cp -r a ${d:?}; done`
- `ssh vm cp -r b '${S:?}/'`; `\${S:?}`; `bash -c 'cp -r a ${S:?}/'` with S set outside
- `S=/tmp/x; cp -r a $(pre){S:?}/`
- a name present in ENVIRON (the test exports `EGTEST=/tmp/x` for the hook process)
- `PWD=/tmp/x; cd /usr; cp -r a ${PWD:?}/`
- `TMPDIR=/usr; D=$(mktemp -d) && …`; `D=$(mktemp -d -p /usr) && …`; `D=$(mktemp -d /usr/x.XXXX) && …`; `D=$(mktemp -d "/usr/x") && …`
- a heredoc body holding `S=/usr`, plus an outer `S=/tmp/x; cp -r a ${S:?}/`
- the existing deny cases 65 and 70 stay deny
Timed floods (≤2 s with gawk, also run with mawk and busybox awk when present, skipping cleanly otherwise; the hook's awk is chosen by PATH):
- a 56 KB identifier word followed by an assignment and a use;
- a 60 KB line of repeated `read vN to` (B regex);
- 4000 `X<n>=/tmp/a` lines and one use (allow);
- 16 valid writes × 4 references per word × 3000 `-t ${d:?}` pairs (stopped by `work`);
- doubling values `A=/tmp/a; B=…` (any value with `$` is invalid, fast refusal).
Run `make test suite=lib/tests/extract-guard.test.sh`, then the full suite at GATE 0.

## Acceptance replay (main loop, after GATE 0, from files on stdin)
- The 131 census commands go through the new hook unchanged. Expected: 0 newly allowed, since the old form stays refused.
- Then a rewritten copy (each `$X`/`${X}` used as a destination becomes `${X:?}`) goes through it. Report the count that flips and read each flipped command for a system target.

## Disposition
- Honors BDR-138: one POSIX awk scanner, deny, caps. The "unresolvable refused" clause is amended for `${NAME:?}` only, recorded as a BDR amendment at CAPITALIZE.
- Honors BLK-042 (system targets refused).
- Honors LRN-160: the shell itself refuses emptiness.
- Honors LRN-121: the mechanism is replaced, not patched.
- Honors LRN-201/LRN-196/LRN-262: linear passes, product and `work` caps, floods on three awks.
- Honors BDR-110.
- BDR-100: the doctrine line and the SETTINGS.md row are patched in the same commit.
- LRN-194: no refused form in contract CHECK lines.
- BLK-039: root settings.json and routing.json stay out of the commit.
