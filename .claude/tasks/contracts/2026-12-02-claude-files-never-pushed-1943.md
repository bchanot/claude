# CONTRACT — claude-files-never-pushed
- date: 2026-12-02 | flow: feat | branch: alphalink
- status: superseded — escalated to /ship-feature 2026-12-02 after the plan challenge (3 lenses: FATAL, FATAL, CONCERNS; root commit + socle negations leak, pass A alone breaks memory/deploy commits, ~10 files)
- [gated 2026-12-02] user: /ship-feature; docs/superpowers blocked too (never committed in these repos); NO global gitignore (hooks only, keeps Claude's searches working); pre-commit + pre-push.

## REQUEST (verbatim — IMMUTABLE)
User (2026-12-02): "ou alors mieux, un .claude par repos comme normalement, mais avoir une rule qui est de ne JAMAIS mettre le .claud et les fihiers de claude dans les remotes git" — then answered ".claude par dépôt, jamais poussé", "Laisser tel quel" (network_lesson), and "le lien est celui la https://raie-manta.pornic.alphalink.tech/wiki/ fais les points qui manque".

/feat args (pass A of a split run; pass B = memory-commit.sh no-op, separate run):
2. Versioned `gitignore.global` at repo root: keep the current ~/.gitignore line `**/.claude/settings.local.json`, add `.claude/`, `CLAUDE.local.md`, `.gstack/`, `graphify-out/`, `.ctx7-cache/`, `docs/superpowers/`. Machine step for the user (not run by Claude): `git config --global core.excludesFile ~/Documents/claude/gitignore.global`.
3. pre-commit generator in lib/gitflow.sh (githooks/pre-commit is generated, "Do not hand-edit", drift test T10): in EVERY repo, block staged paths under `.claude/`, `.gstack/`, `graphify-out/`, `.ctx7-cache/`, `docs/superpowers/`, and `CLAUDE.local.md` at any depth; block `CLAUDE.md` only when ADDED (diff-filter=A), so a team-tracked CLAUDE.md stays editable. Place it BEFORE the `gitflow.protect false` opt-out so foreign clones are covered. Exemption: per-repo human-set `git config --bool claude.trackClaudeFiles true` (this config repo needs it). Add tests in lib/gitflow-test.sh; regenerate githooks/.

## CLARIFICATIONS
Q: global ignore pattern for .claude — `.claude/` or `.claude/*`? / A: delegated — `.claude/*` (BDR-003: a parent excluded with `.claude/` cannot be re-included, so repos whose own .gitignore re-includes `!.claude/tasks/` etc., this config repo first, keep working; the pre-commit is the hard stop).
Q: vendor-fork `.claude` block (BDR-159) — merge or keep? / A: delegated — keep unchanged (its semantics do not depend on the new opt-in; a vendor fork stays blocked even with claude.trackClaudeFiles=true).
Q: opt-in key name / A: `claude.trackClaudeFiles` (named in the plan shown to the user 2026-12-02, no objection).

## ACCEPTANCE CRITERIA
1. `gitignore.global` exists at repo root with `**/.claude/settings.local.json`, `.claude/*`, `CLAUDE.local.md`, `.gstack/`, `graphify-out/`, `.ctx7-cache/`, `docs/superpowers/`, and `git check-ignore --no-index` with `core.excludesFile` pointed at it reports `x/.claude/memory/a.md`, `.gstack/a`, `graphify-out/a`, `CLAUDE.local.md` ignored and `CLAUDE.md`, `src/a.c` not ignored.
   CHECK: cd ~/Documents/claude && t=$(mktemp -d) && git -C "$t" init -q && for p in .claude/memory/a.md x/.claude/memory/a.md .gstack/a graphify-out/a .ctx7-cache/a docs/superpowers/a CLAUDE.local.md sub/CLAUDE.local.md; do git -C "$t" -c core.excludesFile="$PWD/gitignore.global" check-ignore -q --no-index "$p" || { echo "NOT IGNORED $p"; exit 1; }; done && for p in CLAUDE.md src/a.c; do git -C "$t" -c core.excludesFile="$PWD/gitignore.global" check-ignore -q --no-index "$p" && { echo "WRONGLY IGNORED $p"; exit 1; }; done; echo GITIGNORE-GLOBAL-OK
   EXPECT: GITIGNORE-GLOBAL-OK
   EVIDENCE: pending
2. The emitted pre-commit blocks, in a repo with `gitflow.protect false` and no vendor marker, a staged path under `.claude/`, `sub/.claude/`, `.gstack/`, `graphify-out/`, `.ctx7-cache/`, `docs/superpowers/`, or a `CLAUDE.local.md` at any depth, on any branch.
3. The emitted pre-commit blocks a newly ADDED `CLAUDE.md` (root or nested) and allows a modification of an already tracked `CLAUDE.md`.
4. With `git config claude.trackClaudeFiles true` the new block does not fire (the main/develop allowlist of BDR-139 and the vendor-fork block of BDR-159 still apply unchanged).
5. Commits that stage none of these paths behave exactly as before on every branch (existing gitflow tests unchanged in intent; fixtures that commit `.claude/` on purpose set the opt-in).
6. `lib/gitflow-test.sh` covers criteria 2-4 and passes, T10 drift included; `githooks/pre-commit` is regenerated from the emitter and identical to its output.
   CHECK: cd ~/Documents/claude && o=$(mktemp) && bash lib/gitflow-test.sh >"$o" 2>&1; tail -2 "$o"; grep -qE "RESULT: [0-9]+ passed, 0 failed" "$o" && grep -q "claude.trackClaudeFiles" "$o" && bash lib/gitflow.sh emit-hook pre-commit | diff - githooks/pre-commit && echo GITFLOW-SUITE-GREEN
   EXPECT: GITFLOW-SUITE-GREEN
   EVIDENCE: pending
7. The BLOCKED message names the offending paths, how to unstage (`git restore --staged <path>`), and the opt-in `git config claude.trackClaudeFiles true`.

## FILE SCOPE
- gitignore.global (new)
- lib/gitflow.sh (_gitflow_emit_pre_commit only)
- githooks/pre-commit (regenerated)
- lib/gitflow-test.sh
