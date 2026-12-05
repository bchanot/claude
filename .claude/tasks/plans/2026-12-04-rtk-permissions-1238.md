# PLAN — rtk-permissions (feat, run 1 of 2)
Contract: .claude/tasks/contracts/2026-12-04-rtk-permissions-1238.md

## Facts (measured 2026-12-04)
- 40 unique rewritten commands refused by auto mode ("a hook changed this
  call's input after auto mode reviewed it"), main + sub-agent transcripts,
  quote-aware split: 20 hold an rtk segment no allow matches (`rtk read` 13,
  `rtk git` 2, `rtk jq` 2, `rtk lint` 2); 20 fully allowed yet refused (19
  faunosteo). User: land allows, re-measure, separate run for the rest.
- `rtk rewrite`: cat/head/tail → `rtk read` (rc 0), find → `rtk find`, jq →
  `rtk jq`; `git push …` rc 3 (passthrough, native ask fires), `git merge`
  rc 1 (no rewrite). Only a directly typed `rtk git push|merge` escapes the
  ask: no rtk ask twin exists.
- lib/tests/push-guard.test.sh T62 already censuses `rtk read` deny twins.
- CLAUDE.global.md has 3 lines > 80 chars today (UTF-8 count).
- Global settings.json allows `cat * / head * / tail * / find * / jq *` and
  the rtk forms `rtk cat|head|tail *`, which rtk 0.50 never emits (the hook
  rewrites cat/head/tail to `rtk read`). `rtk read` has 16 deny rules
  (+ `*/rtk` twins) mirroring the cat/head/tail secret denies, but NO allow.
- `rtk find`, `rtk jq`: no allow, no deny. Plain `find` has 5 denies
  (`-delete`, `-exec rm`, `-execdir rm`, `-exec *`, `-execdir *`).
- `*/rtk …` twins: live (absolute path when rtk is off PATH, BLK-016). Keep.
- CLAUDE.global.md is exactly 320 lines; session-start warns past 320.

## Checklist (revised r2 after challenge r1 + user re-scope, 2026-12-04)
[ ] settings.json — ONE jq program kept in a file
    (.claude/tasks/plans/2026-12-04-rtk-bench/tighten.jq, run with `jq -f`,
    so no command line spells a twin), applied once: output to a temp file
    in the repo dir (`mktemp ./settings.json.XXXXXX`); before the swap
    assert on the TEMP file: parses, `.hooks` and `.autoMode` unchanged,
    deny is a superset of the old deny, allow = old allow minus the 6;
    `chmod --reference=settings.json` it; then `mv` over settings.json.
    On any failure or refusal: `rm -f` the temp file. jq only. Program:
    a) allow: delete exactly the 6 entries `Bash(rtk cat *)`,
       `Bash(*/rtk cat *)`, `Bash(rtk head *)`, `Bash(*/rtk head *)`,
       `Bash(rtk tail *)`, `Bash(*/rtk tail *)`. Add nothing.
    b) deny: append, if absent, `Bash(rtk git push *)`, `Bash(*/rtk git
       push *)`, `Bash(rtk git merge *)`, `Bash(*/rtk git merge *)`.
    c) deny: generated twins. heads = for each remaining allow
       `Bash(rtk <rest>)` (leading `*/` variants ignored), head = first word
       of <rest>, or `git <second word>` when first word is git, with any
       trailing `*` or `)` stripped. For each plain deny `Bash(X)` (X not
       starting `rtk`, `*`, `/`) whose head (same rule) is in heads and is
       not `git push`/`git merge` (covered by b): append `Bash(rtk X)` and
       `Bash(*/rtk X)` if absent. Expected heads today: grep, ls, wc, diff,
       git status|log|diff|show|branch.
    Ask list untouched; no existing entry modified or removed besides (a).
    If the write is refused by the permission classifier: STATUS BLOCKED,
    quote the refusal verbatim, do not retry by any other route.
[ ] CLAUDE.global.md — Workflow bullet "Root causes only…" (lines 104-105)
    becomes, wording fixed:
      "- Root causes only, no temp fixes. Never assume: verify paths, APIs,
         variables before use. Output cut by `[+N hidden: rtk recall H]`:
         run `rtk recall H` before concluding on it."
    Keep the file at 320 lines: reflow the paragraph starting "Assistance
    flows (`/feat`" (lines 187-192, 6 lines) into 5 lines <= 80 cols, words
    and order unchanged.
[ ] lib/tests/push-guard.test.sh — after T63, same idiom (check(), $S real
    settings, $WORK fixtures via jq). Let the presence helper take the
    settings file as an argument (T63 `rules_present` hard-codes $S at
    ~:472: add a parameter, keep T63 calls passing $S).
    T64: the 4 denies of (b) present in $S. Flip (positive control): a
        fixture without `Bash(rtk git push *)` → T64 reports it.
    T65: twin census of (c), same head rule, computed on a settings file:
        prints missing twins; real $S → empty. Flip (positive control):
        fixture adding deny `Bash(git branch --ghost *)` → T65 lists both
        missing twins.
    Strings in the test file may spell the rules (file text is not a
    command); do not put them in any CHECK, grep one-liner or commit msg.

## Edge cases
- LRN-194 b: every leading-`*` twin (`*/rtk git push *`, `*/rtk git
  merge *`, each generated `*/rtk …` deny) denies any command containing
  its text — never spell one in a shell command, commit message or memory
  entry; tests and the jq program hold them in files.
- settings.json is live for every session: single atomic write, temp file
  in the same directory, rollback `git checkout -- settings.json`.
- T63's existing rows keep passing (helper signature change only).

## Disposition
- honors LRN-256/257: every new rule shape benched headless on the real
  matcher (2026-12-04-rtk-bench, CLI 2.1.336): push/merge denies (D1-D2n),
  twin shapes (D3/D3n branch, D4/D4n diff); 38 rows, all on want.
- honors BDR-136: rc 2|3 passthrough untouched; extends census T62/T63.
- honors BDR-090 caveat: this run only tightens (removes allows, adds
  denies); loosening (new allows) left to the user's own edit, later run.
- LRN-194: trailing ` *` matches end-of-string (bare `rtk git push`
  covered, D1e).
- BLK-016: `*/rtk` twins kept and generated.

## Out of this run
- Run 1b: allows `rtk read|jq` (+ secret denies for jq), hook-loaded bench
  first (`cat f` with/without `Bash(rtk read *)`), the user runs the jq.
  `rtk find` allow dropped (0 refusals, path-less `-delete` rc 0).
- Run 2: rtk config.toml + link.sh, grep limits, hook path exclusions,
  `.rtk-hook.sha256`, rtk-rewrite.test.sh.
- 20 allowed-yet-refused rewrites: own run (permissionDecision question).
- `rtk git -C <dir> push` / `--no-pager push` / `-c k=v push` shapes and
  push-guard.sh not recognising argv0 `rtk`: typed-only, owner = a later
  push-guard run.
- `rtk run` / `rtk proxy` (generic runners, sh -c): ask/deny + bench, later.
- Project-local broad rtk allows (user 2026-12-04): this repo's `rtk find *`
  removed by orchestrator; faunosteo `rtk git *` `rtk docker *`,
  robin_petier `rtk git *` `rtk curl *` → user replaces by read-only forms.
- `rtk lint` (can write via --fix) and `rtk git` refusals: not promoted.
- MINOR dropped: T65 parity (rtk allow → plain allow): no allows added.

## Challenge r1 (2026-12-04) — re-scope pending user
3 lenses CONCERNS (simplicity 1 MAJOR, correctness 3 MAJOR, robustness 6 MAJOR).
Bench 2026-12-04-rtk-bench: 12/12 rows on want, controls RAN, all auto.
Key findings (verified by rtk rewrite probes):
- Live holes, typed rtk form silently allowed: `rtk git branch -D x`
  (global allow `rtk git branch*`, plain denies have no rtk twin), `rtk diff
  a .env` (allow `rtk diff *`). Hook path safe (rtk rc 2 → original → deny).
- Ask twins alone make `rtk git push --force` one click away (11 plain push
  denies, no rtk twin) and push-guard.sh ignores argv0 `rtk`.
- Allows premise untested: no proof an allow on the rewritten form prevents
  the "hook changed input" refusal. `rtk jq` allow has no secret deny,
  `rtk find` path-less `-delete` rewrites rc 0.
- BDR-090 caveat: loosening = user's own edit.
- C3 CHECK spells leading-`*` twins → unspeakable once live (LRN-194 b).
Proposal to user: run 1 = tighten only (generated deny twins, rtk push/merge
deny, census), doctrine line; allows in own run after a hook-loaded bench.

## Challenge r2 (confirmation, robustness) — 2026-12-04
MAJOR (heads from global allows only; local broad rtk allows) → [deferred
2026-12-04] → user: remove the broad local allows (done here for
`rtk find *`; faunosteo/robin_petier by user). MINORs folded: temp-file
assert before swap + chmod + rm on failure; jq -f program file; widened
LRN-194 edge; D3n/D4n benched; -C push shapes and rtk run/proxy → Out.
