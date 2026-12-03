# CONTRACT — claude-files-local
- date: 2026-12-02 | flow: ship-feature | branch: alphalink (implemented on feature/claude-files-local off alphalink, in a worktree; merged into alphalink on the user's go)
- status: active
- supersedes: .claude/tasks/contracts/2026-12-02-claude-files-never-pushed-1943.md

## REQUEST (verbatim — IMMUTABLE)
User (2026-12-02): "on va faire un truc, il faudrait que dans le repertoire claude, on fasse une branche pour alphalink, dans le quel les rules et le claude.md sera surement un peu differents. Genre ajouter tout les endroit ou verifier la doc, ne pas mettre de .claude dnas les projet mais plutot dans le dossier repos/ du home et une hierarchie par repo qu'on veut, et que chaque repo aile lire. Ou alors mieux, un .claude par repos comme normalement, mais avoir une rule qui est de ne JAMAIS mettre le .claud et les fihiers de claude dans les remotes git"
Answers 2026-12-02: branch `alphalink` off develop (develop merged in by the user); ".claude par dépôt, jamais poussé"; network_lesson "Laisser tel quel"; "fais les points qui manque"; then: "Oui, /ship-feature"; docs/superpowers "Bloquer, jamais commités"; global gitignore "Non, seulement les hooks"; "Oui, pre-commit + pre-push".

## CLARIFICATIONS
Q: blocked paths / A: `.claude/`, `.gstack/`, `graphify-out/`, `.ctx7-cache/`, `docs/superpowers/`, `CLAUDE.local.md` at any depth; `CLAUDE.md` only when ADDED; deletions allowed (user-confirmed plan 2026-12-02).
Q: opt-in / A: `git config claude.trackClaudeFiles true`, per repo, read `--local` only; set by the user in ~/Documents/claude before the hooks go live.
Q: ignore layer / A: none (no global gitignore; hooks only).
Q: vendor-fork block (BDR-159) / A: delegated — stays independent of the opt-in.
Q: also block `.claudeignore`, `.graphifyignore`, `.superpowers/`, `.onboard-audit/`? / A: yes, all four [gated 2026-12-02]
Q: merges / A: pre-commit lets merge commits through; pre-push judges only commits not yet on the remote (and skips merge commits) [gated 2026-12-02]
Q: /deploy / A: "just stop breaking": deploy-commit commits nothing and exits clean; runbook stays local, its version = content hash; no other redesign [gated 2026-12-02]
Q: settings.json static deny on Claude setting `claude.trackClaudeFiles` + `git push --no-verify` / A: Claude adds them on the branch [gated 2026-12-02]
Q: after challenge round 2 (no ignore layer leaves every non-opted repo permanently dirty: verifier, release-candidate, tour, onboard, commit-change break; `git clean -df` would erase the registries; probe: ripgrep already skips hidden `.claude/` by default and a targeted search in it works even when ignored) — reinstate a local ignore layer? / A: yes, a global local gitignore: `gitignore.global` versioned on alphalink, wired by the user with core.excludesFile; nothing written into repos; opted-in repos re-include through their own .gitignore; the hooks stay the real barrier [gated 2026-12-03] (supersedes "no ignore layer")
Q: pre-push "already on the remote" = which refs? / A: ALL remote-tracking refs (history any remote already has passes; accepted leak: a commit held only by remote B pushed to remote A) [gated 2026-12-03]
Q: network_lesson / A: the user opts it in (`git config claude.trackClaudeFiles true` in both clones) at go-live [gated 2026-12-03]
Q: /onboard split in local mode / A: refuse it and say why [gated 2026-12-03]
Q: 3 shellcheck suppressions (lib/gitflow.sh 2x SC2016 hook text in single quotes; lib/gitflow-test.sh 1x SC2034 deferred chk eval var) / A: authorized by the user [gated 2026-12-03]
Q: untracked CLAUDE.md dirties local repos / A: gitignore.global ignores `CLAUDE.md` (tracked ones unaffected); the socle's opt-in block re-includes `!CLAUDE.md`; tested [gated 2026-12-03]
Q: child patterns (`**/.claude/*`) blind targeted ripgrep/Grep searches in `.claude`/`docs/superpowers` / A: switch gitignore.global to directory form (`.claude/`, `docs/superpowers/`, …); opted-in repos re-include with `!.claude/` heading their block plus `!docs/superpowers/`, `!.claudeignore`, `!.graphifyignore`, `!CLAUDE.md`; tested with the global file active [gated 2026-12-03] (supersedes the child-pattern part of AC10)
Q: vendor fork: imported upstream release (tarball/gbp) carrying Claude paths cannot be pushed / A: pre-push does not judge pushes to `refs/heads/upstream/latest` in a vendor fork (upstream code, not this machine's; pre-commit already forbids direct commits there); patch branches stay judged [gated 2026-12-03]
Q: security gate HIGH: unanchored re-includes let nested `sub/.claude/settings.local.json` become committable / A: socle opt-in re-includes anchored to the root (`!/.claude/`, `!/CLAUDE.md`, `!/.claudeignore`, `!/.graphifyignore`); nested ones stay ignored in opted-in repos unless the repo negates them explicitly [gated 2026-12-03]
Q: 4th shellcheck suppression (lib/gitflow-test.sh SC2034, deferred chk eval var, added by the security fix) / A: authorized by the user [gated 2026-12-03]

## ACCEPTANCE CRITERIA
1. Emitted pre-commit, without the opt-in, refuses a commit whose staged non-deletion changes touch a blocked path (any depth, case-insensitive), or ADD a `CLAUDE.md` — on any branch, with `gitflow.protect false`, and on a ROOT commit; it allows deletions and a modification of a tracked `CLAUDE.md`.
2. With `claude.trackClaudeFiles true` set LOCALLY the new checks do not fire; set only via `-c`, `--global`, or an unparseable value, they still fire.
3. New emitted `pre-push` hook (in GITFLOW_HOOKS, installed in githooks/ and .githooks/), without the opt-in (or in a vendor fork), refuses a push when a non-merge commit not yet reachable from ANY remote-tracking ref adds/modifies a blocked path or adds a `CLAUDE.md` [gated 2026-12-03]; allows ref deletions, pushes whose new commits are clean, and history a remote already has.
10. `gitignore.global` (versioned) ignores the blocked paths at any depth in directory form (`.claude/`, so targeted searches inside them still work), and an opted-in repo's own `.gitignore` re-includes them at the root with `!/.claude/` heading its block (nested ones stay ignored) [gated 2026-12-03]; it ignores an untracked `CLAUDE.md` too (tracked ones unaffected; the socle's opt-in block re-includes `!/CLAUDE.md`) [gated 2026-12-03]. In a repo without the opt-in, `git status --porcelain` is empty when only Claude's files exist. [gated 2026-12-03]
11. In a repo where Claude's files stay local, `gitflow init` / reconcile do not write the socle's `.claude` re-include block; `/onboard` split refuses with the reason; `/prune-memory` snapshots `.claude/memory/` before rewriting and checks fidelity against that snapshot. [gated 2026-12-03]
4. Detection never relies on pathspec magic (works under `GIT_LITERAL_PATHSPECS=1`) and handles non-ASCII paths.
5. `gitflow init` on a fresh repo does not stage Claude paths in the root commit unless opted in; in local mode the socle's `.claude/` re-include block is not written (opted-in repos keep it, AC11) [gated 2026-12-03: amended to match plan rev 3 #2, approved by the user 2026-12-03].
6. memory-commit.sh and deploy-commit.sh: in a repo where Claude files stay local (vendor fork or no opt-in) they commit nothing, exit 0 with one stderr line, and never leave paths staged; capitalize/aiguillage skip the branch+commit there like a vendor fork.
7. Existing behaviour unchanged for commits/pushes touching no blocked path; vendor-fork block, BDR-139 allowlist, fail-closed messages kept.
8. `make test` has no FAIL line absent from the pre-change baseline (worktree `.mt-baseline.log`, recorded before any edit); new tests cover 1-6; every hook-set citer updated (BDR-100).
   CHECK: cd ~/Documents/claude-wt-local && [ -s .mt-baseline.log ] && make test >.mt.log 2>&1; ids(){ grep -E "^FAIL" "$1" | sed -E 's/^FAIL ([^:]+).*/\1/' | LC_ALL=C sort -u; }; new=$(LC_ALL=C comm -23 <(ids .mt.log) <(ids .mt-baseline.log)); [ -z "$new" ] || { printf '%s\n' "$new"; exit 1; }; grep -q "T37" .mt.log && grep -q "T38" .mt.log && echo MAKE-TEST-NO-NEW-FAIL
   EXPECT: MAKE-TEST-NO-NEW-FAIL
   [gated 2026-12-03: oracle compares failing test IDs, not whole lines — baseline tests print volatile pids/temp paths]
   EVIDENCE: MET exit=0 marker-found :: MAKE-TEST-NO-NEW-FAIL
(ABANDON: 9 atomic hook write — pre-existing hardening, go-live goes through a git merge, not _gitflow_write_hook; deferred to TODO.md:24 after challenge round 1 2026-12-02)

## FILE SCOPE
- gitignore.global (new), .gitignore (this repo: `!docs/superpowers/*`) [gated 2026-12-03]
- skills/prune-memory/SKILL.md, skills/tour/SKILL.md, agents/onboarder.md [gated 2026-12-03]
- skills/prune-memory/tests/run-deterministic.sh (keeps RED-5 testing the edited STEP 4) [gated 2026-12-03]
- settings.json (denies of CLARIFICATIONS + `git clean` denies and soft_deny prose of plan rev 3 #12, approved 2026-12-03) [gated 2026-12-03]
- lib/gitflow.sh (emitters, GITFLOW_HOOKS, _gitflow_init_fresh, gitflow_reconcile_gitignore, push-failure lines, predicate verb)
- githooks/, .githooks/ (regenerated)
- templates/gitignore/standard.gitignore
- lib/memory-commit.sh, lib/deploy-commit.sh, lib/capitalize-commit.md, lib/gitflow-aiguillage.md
- skills: capitalize, deploy, init-project, onboard, ship-feature, gitflow (prose)
- lib/gitflow-test.sh, lib/tests/precommit-failclosed.test.sh, other lib/tests touched by the hook set
- citers: ARCHITECTURE.md, README.md, CLAUDE.global.md, templates/settings/SETTINGS.md, lib/gitflow-vendor.md, doctor.sh
