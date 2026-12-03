# PLAN — claude-files-local (ship-feature) — rev 3 (after challenge rounds 1+2 and the user's 2026-12-03 answers)

## Rev 3 changes (bind over anything below that disagrees)
1. **Ignore layer reinstated (user 2026-12-03):** new versioned `gitignore.global` at repo root; the USER wires it at go-live with `git config --global core.excludesFile ~/Documents/claude/gitignore.global` (replaces `~/.gitignore`, whose one line it carries). Content (child patterns so an opted-in repo's own `.gitignore` negations re-include, BDR-003; never `CLAUDE.md`):
   ```
   # Global git excludes — alphalink branch (Claude's files stay local). Wired by
   # the user: git config --global core.excludesFile ~/Documents/claude/gitignore.global
   # Child patterns (dir/*), never the dir itself: a repo that tracks them on
   # purpose (claude.trackClaudeFiles true) re-includes them in its own .gitignore.
   # The gitflow pre-commit/pre-push hooks are the real barrier.
   **/.claude/settings.local.json
   **/.claude/*
   **/.gstack/*
   **/graphify-out/*
   **/.ctx7-cache/*
   **/.superpowers/*
   **/.onboard-audit/*
   **/docs/superpowers/*
   CLAUDE.local.md
   .claudeignore
   .graphifyignore
   ```
   Test (T41): with `core.excludesFile` pointed at it in a scratch repo, `.claude/memory/a`, `x/.claude/memory/a`, `.gstack/a`, `docs/superpowers/specs/a`, `sub/CLAUDE.local.md`, `.claudeignore` are ignored; `CLAUDE.md`, `src/a.c` are not; with a repo `.gitignore` holding `!.claude/memory/` the memory file is NOT ignored.
   This repo (opted in) keeps committing its docs/superpowers specs/plans (BDR-065): add `!docs/superpowers/*` to this repo's `.gitignore` (its `.claude/*` + negations block already re-includes memory/tasks/audits/rules/deploy/settings.json).
   Consequence: the "permanently dirty tree" findings (verifier STEP 4, floor-guard, release-candidate, tour 1.2, onboard S1, commit-change, unpushed-guard) need NO change — they see a clean tree.
2. **Socle (supersedes § Socle below):** the template keeps its Claude block as is (tracked mode unchanged, T2/T9 pins hold with the opt-in set in their fixtures); `gitflow_reconcile_gitignore` (and so `gitflow init`) SKIPS the template lines of the Claude block (from the `# ── Claude config` heading through `.claude/rules/` negation, i.e. the `.claude/*` line and the six `!` lines) when `gitflow_claude_files_local`; the transient re-ignores (settings.local.json, agent-memory/, gstack/, deploy/PENDING.json, deploy/NEXT.sh) are always written. Mark the block's bounds in the template with the existing heading comment + a closing comment `# ── end Claude re-includes ──` so the skip is exact. T39 pins both modes.
3. **pre-push listing (fixes the `--` bug):** LISTING = `git -c core.quotepath=off log --root --no-merges --format= --name-only --no-renames "$lsha" $ex --not --remotes`; the shared template appends `--diff-filter="$f" --` AFTER it for both hooks (pre-commit LISTING also gets the trailing `--`). T38a pins a refusal.
4. **All remotes** kept (`--not --remotes`), now matching contract AC3 [gated 2026-12-03]; T38h stays.
5. **network_lesson:** go-live step 0 includes the USER running `git config claude.trackClaudeFiles true` in both clones (~/repos/network_lesson, ~/repos/b.chanot/network_lesson).
6. **/onboard split in local mode: refused** — skills/onboard/SKILL.md split entry + agents/onboarder.md S0: when `claude-files` prints `local`, stop with "split refused: Claude's files stay local in this repo, the extracted rules would never reach the team" (supersedes the onboarder bullet in § Prose).
7. **/prune-memory in local mode:** before STEP 1, copy `.claude/memory/` to `.claude/memory.bak-<YYYYMMDD-HHMM>/` (literal path printed); STEP 4 fidelity/census compares against that snapshot instead of `HEAD`/`git diff`; the revert line becomes "restore from the snapshot (cp -R back)"; the final review lists `diff -ru <snapshot> .claude/memory`; the DIRTY stop is skipped; `/commit-change` skipped.
8. **/tour STEP 3.3 (commit of `.claude/audits/TOUR.md`, ~238):** skipped when local (report stays on disk).
9. **memory-commit / deploy-commit verb read is three-way:** `local` → rc 0 + "stay local" line; `tracked` → proceed; anything else (verb failed) → loud stderr "cannot tell whether Claude's files are tracked here (gitflow.sh claude-files failed) — nothing committed" and rc 5 (memory) / rc 6 (deploy): never a silent "kept local" in an opted-in repo.
10. **Rollback adds a user step:** remove the generated `.githooks/pre-push` in every repo whose local core.hooksPath is `.githooks` (go-live scan lists them; today ~/repos/network_lesson and ~/config); Claude may not delete generated hooks.
11. **Go-live scan:** depth 4 under ~/repos plus ~/config and ~/Documents; lists (a) unpushed Claude-path commits, (b) repos tracking blocked paths, (c) repos with local hooksPath=.githooks.
12. **settings.json denies (adds to § Citers):** also `Bash(git clean *)` and `Bash(git clean)` (any form: ignored registries die under `-x`, untracked under `-d`); soft_deny prose ~666 "Discarding uncommitted work" names `git clean` and `git stash -u|--include-untracked|--all`.
13. Contract AC9 abandoned (atomic write deferred); AC8 oracle subtracts the P3 baseline.
Contract: .claude/tasks/contracts/2026-12-02-claude-files-local-2015.md (read it first; REQUEST + CLARIFICATIONS bind).
Supersedes: .claude/tasks/plans/2026-12-02-claude-files-never-pushed-1943.md.

## Where the work happens (rollout safety)
`~/.claude/{lib,githooks,skills,settings.json,CLAUDE.md}` symlink into `~/Documents/claude`: an edit there is live for every session/repo at once.
- **P0 (user, now):** `git config claude.trackClaudeFiles true` run by the user in ~/Documents/claude (old hooks ignore it; the doctrine already live forbids Claude committing Claude files in a repo without it).
- **P1 precursor (main loop):** on `alphalink`, the doctrine line gains the exception "(a repo the user opted in with `git config claude.trackClaudeFiles true` excepted)"; commit with explicit paths: CLAUDE.global.md, .claude/tasks/TODO.md, the 1943 + 2015 contracts and plans.
- **P2 worktree:** `git -C ~/Documents/claude worktree add ~/Documents/claude-wt-local -b feature/claude-files-local alphalink`. All edits there. The worktree has no local hooksPath, so its own commits run the LIVE (old) global hooks — fine (old hooks do not block Claude paths on a feature branch).
- **P3 baseline:** before any edit, `make test` in the worktree (background, ~35 min, LRN-320) → `.mt-baseline.log`; the list of red suites/test IDs there is the baseline the AC8 oracle subtracts.
- **Go-live (STEP 9, only on the user's explicit go), from cwd ~/Documents/claude:**
  0. Pre-flight scan (main loop, read-only) of every git repo under ~/repos (depth 3): (a) local commits not on any remote that touch a blocked path (`git log --root --no-merges --branches --not --remotes --name-only` vs the RE); (b) repos tracking blocked paths (`git ls-files` vs the RE). The user decides per repo (push first / opt in / untrack with `git rm -r --cached`). Known now: network_lesson (both clones) tracks `.claude/memory`+`.claude/tasks`; branch `feature/maj-novembre-frr-accel` (0dd0d88) is unpushed and modifies `.claude/tasks/TODO.md`.
  1. `git merge --no-ff feature/claude-files-local` (plain form from that cwd, so the ask rule fires); the merged githooks/ is live from then on.
  2. Main loop diffs `githooks/*` and `.githooks/*` against `bash lib/gitflow.sh emit-hook <name>` for every `gitflow.sh hooks` entry.
  3. Rollback, if anything breaks: `git revert -m 1 <merge sha>` on alphalink, then step 2 again.
  4. The user removes the worktree.
- gitflow lib has no type for a variant base: the feature branch is created/merged with plain git (stated deviation, as for `alphalink` itself).

## Design (settled)
Single source in lib/gitflow.sh, interpolated into the self-contained hooks:
```bash
# Claude's files never reach a remote (alphalink branch, user 2026-12-02): any
# depth, case-insensitive (grep -i), matched on `--name-only` output with
# core.quotepath=off — never pathspec magic (fails open under
# GIT_LITERAL_PATHSPECS, LRN-318). `"?` absorbs the quote git still puts
# around a name holding `"`, `\` or a control character. A CLAUDE.md is refused
# only when ADDED.
GITFLOW_CLAUDE_RE='(^"?|/)(\.claude|\.gstack|graphify-out|\.ctx7-cache|\.superpowers|\.onboard-audit)/|(^"?|/)docs/superpowers/|(^"?|/)(claude\.local\.md|\.claudeignore|\.graphifyignore)"?$'
GITFLOW_CLAUDE_ADD_RE='(^"?|/)claude\.md"?$'
```
**One gate, everywhere: Claude's files stay local ⇔ vendor fork (marker `$GITFLOW_VENDOR_LATEST`, local or remote, or detection error — BDR-159, opt-in ignored there) OR no LOCAL `claude.trackClaudeFiles=true`.** Opt-in read as `git config --local --bool claude.trackClaudeFiles` = `true` (probe: `--local` ignores `-c`; includes off; unparseable → refuse).

### Predicate + verb (lib/gitflow.sh, near gitflow_model)
```bash
# gitflow_claude_files_local → 0 when Claude's files must stay local in this
# repo: a vendor fork (BDR-159, always), or no LOCAL claude.trackClaudeFiles=true
# (human-set; -c, global, system and include files are not read). Single reader
# for memory-commit, deploy-commit and the skills (`gitflow.sh claude-files`,
# prints local|tracked). Mirrors the gate the hooks inline.
gitflow_claude_files_local() {
  [ "$(gitflow_model)" = vendor ] && return 0
  [ "$(git config --local --bool claude.trackClaudeFiles 2>/dev/null)" != true ]
}
```
CLI verb `claude-files`: prints `local` or `tracked` (+ usage string). Callers test `!= tracked` (a failing verb ⇒ local: fail closed).

### Shared emitted scan (new bash helper `_gitflow_emit_claude_scan <hook> <git-listing-args…>`)
Emits, for both hooks, the same POSIX-sh fragment: vendor-marker detection (the existing ml/mr code, MOVED here from the pre-commit, unchanged semantics incl. `error`), the gate, and the two-pass scan:
```sh
<ml/mr marker detection, as today>
vend=; case "$ml$mr" in *x*|*error*) vend=1 ;; esac
if [ -n "$vend" ] || [ "$(git config --local --bool claude.trackClaudeFiles 2>/dev/null)" != true ]; then
  hit=
  # vendor fork: deletions refused too (BDR-159 as before); elsewhere they pass
  df=d; [ -n "$vend" ] && df=
  for f in "$df" A; do
    re='<GITFLOW_CLAUDE_RE>'; [ "$f" = A ] && re='<GITFLOW_CLAUDE_ADD_RE>'
    l=$(<LISTING> --diff-filter="$f") || { echo "gitflow <hook>: cannot check Claude's files: BLOCKED" >&2; exit 1; }
    m=$(printf '%s\n' "$l" | LC_ALL=C grep -iE "$re")
    case $? in 0) hit="$hit$m
" ;; 1) ;; *) echo "gitflow <hook>: cannot check Claude's files: BLOCKED" >&2; exit 1 ;; esac
  done
  <hook-specific report on non-empty $hit, exit 1>
fi
```
(`--diff-filter=` with an empty value = no filter; executor: verify, else branch on `$df`. shellcheck -s sh clean, dash -n clean.)
- pre-commit LISTING: `git -c core.quotepath=off diff --cached --name-only --no-renames`.
- pre-push LISTING (inside the `while read lsha … rsha` loop, deletions skipped, `ex=^$rsha` when that commit exists locally): `git -c core.quotepath=off log --root --no-merges --format= --name-only --no-renames "$lsha" $ex --not --remotes --` — `--not --remotes` = ALL remote-tracking refs (history any remote already has is not new Claude content: vendor upstream bumps, forks); `--root` = root commits listed even under log.showRoot=false.

### pre-commit (`_gitflow_emit_pre_commit`)
Order: `gd=`, `br=`, MERGE_HEAD exit (moved up: merges pass, clarification), the shared scan (pre-commit flavour), root-commit exit, gitleaks, `gitflow.protect` exit, vendor BASE protection (today's 822-831, using `$ml$mr` already computed), main/develop allowlist (BDR-139) unchanged. The old vendor pathspec guard (`':(icase).claude' ':(icase)docs/superpowers'`, 811-821) is DELETED: the shared scan covers it with no pathspec magic (closes TODO.md:24 item 1, LRN-318).
Report:
```
gitflow pre-commit: BLOCKED — Claude's files stay local in this repo, never committed:
  <paths>
  Unstage: git restore --staged <path>. A repo that tracks them on purpose: git config claude.trackClaudeFiles true (set by you, never by Claude; ignored in a vendor fork).
```
### pre-push (new `_gitflow_emit_pre_push`, appended to GITFLOW_HOOKS after commit-msg, arm in `_gitflow_emit_hook`, usage strings)
Header comment: what it refuses, history any remote has passes, deletions pass, what it catches that pre-commit cannot (hooks-off root commits, rebase, cherry-pick, am, amend, merge resolutions), opt-in. Report: paths `sort -u`, then "Rewrite those commits without them (git rebase -i, then git rm --cached), or — repo that tracks them on purpose — git config claude.trackClaudeFiles true (set by you, never by Claude; ignored in a vendor fork)."; exit 1.

### Push-failure messages (BDR-095 push sites)
`_gitflow_emit_push_hook` (~886) and `_gitflow_push_branch` (~202): the FAILED line gains "(refused by the remote or by the pre-push hook: run git push to see why)". Keep the word `FAILED` (T18e).

### Fresh init (`_gitflow_init_fresh`)
After `git add -A`, when `gitflow_claude_files_local`: `mapfile -d '' -t` the staged names from `git diff --cached --name-only -z`, keep those matching either RE (`grep -iE` on each name — no quoting with -z, so match the RE without the `"?`; anchors still fine), `git --literal-pathspecs rm -q --cached -- "${hits[@]}"`. Files stay on disk, untracked. If the commit then fails because nothing is left: message "gitflow_init: only Claude's files were staged — they stay local; scaffold project files first".

### Socle (templates/gitignore/standard.gitignore)
Delete lines 14-21 (the "Claude config: local by default, project-memory versioned" heading, `.claude/*`, the six `!` negations). Keep lines 23-27 (transient re-ignores) under a new comment line `# ── Claude transients (never committed, even where Claude's files are tracked) ──` (line 22 replaced by it). gitflow_reconcile_gitignore skips comment lines (gitflow.sh:750, confirmed).

### memory-commit.sh / deploy-commit.sh
- memory-commit `commit_memory`, after the git-repo/unsafe checks: `[ "$(bash "<lib dir>/gitflow.sh" claude-files 2>/dev/null)" != tracked ]` → `echo "memory-commit: Claude's files stay local in this repo — nothing committed" >&2; return 0` (stdout empty). No other change (no reset additions).
- deploy-commit `commit`, after usage/allowlist checks and BEFORE the ignored-path check: same test → `deploy-commit: Claude's files stay local in this repo — nothing committed`, exit 0, empty stdout.

### Prose, keyed on `bash ~/.claude/lib/gitflow.sh claude-files` printing `local`, in each file's style
- lib/capitalize-commit.md (vendor paragraph → generalized; rc table: rc 0 + empty stdout + that line = kept local), lib/gitflow-aiguillage.md (~57-61), skills/capitalize/SKILL.md (~60-62, ~339).
- skills/prune-memory/SKILL.md: PRECHECK (~55-58) — local: an untracked or modified `.claude/memory/` is the normal state, so skip the DIRTY stop; say the curation is not git-backed there and ask for confirmation once; final `/commit-change` step (~398) skipped.
- agents/onboarder.md split mode (S0/S3, ~279-289): local → rules written, no commit, verification reads the files on disk instead of `HEAD:`; skills/onboard/SKILL.md one line: Claude's files it creates stay untracked when local.
- skills/deploy/SKILL.md: local → bootstrap steps 3-5 skipped (no `.gitignore` edit, no check-ignore abort, no commit; runbook stays local); `runbook_rev` = `git hash-object .claude/deploy/PROCEDURE.md` at EVERY site (~90/97, ~149, ~322, ~412); the `deploy/<date>` tag stays local — report it with the push command for the user; rc table adds "0 + empty stdout = kept local".
- skills/init-project/SKILL.md STEP 5f (~176-186): root commit without Claude's files when local; STEP 4/6 and skills/ship-feature/SKILL.md (~141 and STEP 4): when local, spec/plan are written but NOT committed, the brainstorming/writing-plans commit step is skipped (say so in the injected input), and SDD works IN PLACE (no worktree: tell it so) with the plan/spec passed as absolute paths of this checkout.

### Citers + guards (BDR-100)
- "five hooks" → six (name pre-push) + one clause on the pre-push/opt-in: CLAUDE.global.md (~203-204, ≤2 lines added), ARCHITECTURE.md:24, README.md:19-23, templates/settings/SETTINGS.md:164-173, skills/gitflow/SKILL.md:71, lib/gitflow-vendor.md (76-81, 144-147: the vendor Claude-file refusal now lives in the shared scan, deletions included).
- settings.json `permissions.deny`: `Bash(git *config *claude.trackClaudeFiles*)`, `Bash(git *config *claude.trackclaudefiles*)`, `Bash(git push *--no-verify*)`. soft_deny prose (~680): hook list → all six (pre-commit, post-commit, post-merge, reference-transaction, commit-msg, pre-push); add "setting `claude.trackClaudeFiles` (any case, any scope or file)". `git commit -n` is already denied (settings.json:329).

### Tests (worktree; GATE 0 oracle subtracts the P3 baseline)
- lib/gitflow-test.sh fixtures that commit/push blocked paths ON PURPOSE through an active hook: set the LOCAL opt-in in that fixture repo — T3 (~110), T6b (~137), T17a/c/d (~327/352/360), T21d-h (~499-516), T14a (~258). T31b/g/h (vendor): NO opt-in change needed, they must still be BLOCKED; their message greps (if any) move to the new text; ADD T31i: vendor fork + opt-in → `.claude/x` and `.gstack/x` still refused (pre-commit) and a push of a commit adding `.claude/x` refused (pre-push); T31j: vendor fork → deletion of a tracked `.claude/x` refused.
- T23k hook-name string + pre-push; T2/T2c/T9 socle pins: assert `.env` present, `.claude/deploy/PENDING.json` present, NO `!.claude/` line.
- NEW T37 pre-commit (no opt-in; `gitflow.protect false` set to prove it runs before that exit): a `.claude/memory/a.md` refused + message names `claude.trackClaudeFiles`; b `sub/.claude/x`; c loop `.gstack/x graphify-out/x .ctx7-cache/x .superpowers/x .onboard-audit/x docs/superpowers/specs/x` refused; d `CLAUDE.local.md a/CLAUDE.local.md .claudeignore .graphifyignore` refused; e new `CLAUDE.md`, `pkg/CLAUDE.md` refused; f tracked CLAUDE.md modified → allowed; g `.Claude/x` refused; h `.claude/décision.md` refused; i `GIT_LITERAL_PATHSPECS=1` → `.claude/x` still refused; j `.claude/a"b.md` (quote in name) refused; k deletion of tracked `.claude/x` → allowed; l rename `src/y`→`.claude/y` refused, rename `.claude/x`→`src/x` allowed; m ROOT commit with `.claude/x` refused; n local opt-in → allowed; o `git -c claude.trackClaudeFiles=true commit` → refused; p value `maybe` → refused; q `src/a.c` allowed; r merge commit (branch added CLAUDE.md, committed hooks-off) → allowed.
- NEW T38 pre-push (bare origin; commits seeded with `-c core.hooksPath=/dev/null` where needed; pushes run with hooks active, GITFLOW_NO_PUSH for auto-push): a commit adding `.claude/x` → refused, path listed; b clean commit on a branch whose origin history has `.claude/x` → allowed; c new branch (zero remote sha) off origin history with tracked `.claude/` + clean commits → allowed; d `git push origin --delete b` → allowed; e local opt-in → allowed; f added CLAUDE.md → refused, modified tracked CLAUDE.md → allowed; g merge commit whose 2nd parent is on origin → allowed; h commits reachable from ANOTHER remote's tracking ref (second bare "upstream", fetched) that add `.claude/x` → allowed; i root commit with `.claude/x` under `-c log.showRoot=false` → refused.
- NEW T39: `gitflow.sh claude-files` → `local` (none), `tracked` (local opt-in), `local` (vendor + opt-in); fresh `gitflow_init` with `.claude/memory/x`, `CLAUDE.md`, `.claude/settings.local.json`, `src/a` → root commit has `src/a` only, the others still on disk; with opt-in → has `.claude/memory/x` and `CLAUDE.md` but NOT `.claude/settings.local.json` (socle re-ignore).
- lib/tests/precommit-failclosed.test.sh: LOCAL opt-in in its repo (PC1-PC4 unchanged in intent); NEW PC5 on a feature branch without opt-in: grep shim exit 2 → "cannot check Claude's files: BLOCKED".
- memory-commit / deploy-commit tests (lib/tests/run-deterministic.sh, lib/tests/deploy-commit.test.sh, and any other found by grep): fixtures expecting a real commit set the LOCAL opt-in; add per helper: no opt-in → rc 0, empty stdout, stderr "stay local", nothing staged.
- Regenerate the worktree's `githooks/` and `.githooks/` with `bash lib/gitflow.sh emit-hook <name> > <dir>/<name>` + `chmod +x` for every `gitflow.sh hooks` entry (T19/G5/doctor).
- `make test` in the background; nothing edits lib/, tests or hook dirs while it runs.

## Edge cases (accepted, documented in lib/gitflow-vendor.md / commit message)
- Push to a URL or to a never-fetched remote: history no remote-tracking ref holds is judged → may refuse where Claude files were tracked before; push via a fetched named remote.
- Merge commits are judged by neither hook (clarification); an evil merge resolution adding a Claude file slips.
- Paths with a newline in the name: not matched (accepted).
- `--no-verify` / `commit -n`: denied to Claude; the user can always bypass by hand.
- Auto-push sites hide git's stderr: the FAILED line now names the pre-push as a cause.

## Deferred (out of scope, to TODO.md:24 hardening list)
- Atomic `_gitflow_write_hook` (temp + mv) — pre-existing, go-live goes through a git merge (contract AC9 → ABANDON).
- Session-banner warning for repos tracking Claude paths while `local` (go-live pre-flight scan covers today's state).

## Disposition (RELATED MEMORY)
- BDR-003: socle `.claude/*`+negations removed on alphalink (no ignore layer, user decision); transient re-ignores kept.
- BDR-065 / LRN-138: where Claude files stay local, specs/plans are not committed and SDD runs in place with absolute paths; unchanged where opted in.
- BDR-095 / LRN-114 / LRN-200: hooks generated from the lib; regenerated with emit-hook; push-failure line names the pre-push.
- BDR-100: every hook-set citer + soft_deny prose + static denies patched together.
- BDR-139: allowlist byte-identical; tests re-pinned with the local opt-in.
- BDR-159: vendor fork ⇒ always local, opt-in ignored, deletions refused; the pathspec guard replaced by the shared scan (closes LRN-318 item for it).
- BDR-034/045/068: memory flows skip branch+commit where files stay local, like a vendor fork.
- LRN-104: existing fail-closed messages unchanged; new ones pinned (PC5). LRN-266 renames tested. LRN-320 suite in background.
