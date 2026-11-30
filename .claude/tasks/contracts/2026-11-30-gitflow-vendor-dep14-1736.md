# CONTRACT — gitflow-vendor-dep14
- date: 2026-11-30 | flow: ship-feature | branch: feature/gitflow-vendor-mode
- status: active
- supersedes: .claude/tasks/contracts/2026-11-30-gitflow-vendor-mode-1339.md
- run-base: 2b8862d

## REQUEST (verbatim — IMMUTABLE)
ne pas ometre les docs d'info et les bonne maniere debian a integrer a tout ca. comme https://wiki.debian.org/PackagingWithGit?pow_referer=https%3A%2F%2Fwww.google.com%2F , GBP (git build package), ne pas faire des nom qui sortent des convention et des maniere de faire

[answer to the four questions] DEP-14 partout, gbp.conf oui, tes recommandations pour le reste . de toute facon une fois qu'on aura fais les 3 taches, on va faire des la doc de comment fair et bonne partatiques. tu peuxc le rajouter.

## CLARIFICATIONS
Q: base names / A: DEP-14 everywhere: `alphalink/latest` (integration, gbp debian-branch, vendor marker), `upstream/latest` (upstream base, outside the vendor prefix), no prod branch (a delivery is a tag), `alphalink/<NN-codename>` only when two Debian releases coexist (manual, out of the lib) (user 2026-11-30)
Q: debian/gbp.conf in each Alphalink fork / A: yes — the framework documents the template; each fork commits its own (user)
Q: patch-state tags / A: dropped (recommendation accepted): the annotated delivery tag `alphalink/<version>` already pins every patch branch's state; `build-deb.sh --series` at the tag lists the series (user: "tes recommandations")
Q: trailer / A: `Alphalink: <type>/<name>` plus `Gbp-Pq: Topic <type>/<name>` (gbp pq export groups patches by feature) (recommendation accepted)
Q: patch branches / A: kept `alphalink/{feature,bugfix,backport}/*`; release/chore/archived/deprecated under `alphalink/` (inside the DEP-14 vendor prefix; no DEP-14 name exists for them) (recommendation accepted)
Q: everything decided in contract 1339 not contradicted above / A: still holds (detection by ref only, no config key; patch branches permanent, from the upstream base, merged into integration branches on the same base; release finish refused; Claude files refused in a vendor fork; local marker releases main/develop/master; pack-refs fix; commit-msg never fails a commit; deliver refuses a base lagging origin)
Q: deliver version vs debian/changelog / A: internal (gbp tag convention): when HEAD has debian/changelog, its top version must equal <version>, else refused
Q: upstream remote name / A: internal (DEP-14): docs recommend naming the upstream remote `upstreamvcs` (a remote named `upstream` makes `upstream/latest` ambiguous)
Q: team how-to doc / A: separate task after the accel-ppp migration (tracked in accel-ppp TODO)

## ACCEPTANCE CRITERIA
1. lib/gitflow-test.sh fully green (0 failed, T19 included), and no new failure in the other `make test` suites against .superpowers/sdd/2026-11-30-gitflow-vendor-mode/baseline-make-test.log (known timing flakes aside) [gated 2026-11-30: user accepted "suite gitflow verte, aucune nouvelle panne par rapport à baseline-make-test.log"]
   CHECK: cd /Users/b.chanot/Documents/claude && make test suite=lib/gitflow-test.sh 2>&1 | tee /Users/b.chanot/.claude/jobs/029cb83f/tmp/gate-gitflow.log | grep -q '==== RESULT: [0-9]* passed, 0 failed ====' && echo GITFLOW-GREEN
   EXPECT: GITFLOW-GREEN
   EVIDENCE: pending
2. Vendor mode iff the ref `alphalink/latest` exists (local or remote-tracking); standard mode unchanged; a personal fork of a standard repo stays standard.
3. Vendor bases protected (commit + deletion): `alphalink/latest`, `upstream/latest`; upstream's main/develop/master unprotected only with a LOCAL alphalink/latest; no `alphalink/master|main|develop|upstream` name left in lib, hooks, tests or docs.
4. start/finish/delete/init --vendor use the DEP-14 names; deliver tags `alphalink/<DEP-14 mangled version>` on alphalink/latest (no merge, no patch tags), refuses a lagging base, an existing tag (local or origin), a changelog/version mismatch.
5. commit-msg writes exactly one `Alphalink: <type>/<name>` and one `Gbp-Pq: Topic <type>/<name>` on vendor patch branches, never fails a commit, does nothing elsewhere.
6. Docs (lib/gitflow-vendor.md, aiguillage, capitalize, gitflow SKILL, spec) use the DEP-14 names, give the debian/gbp.conf template and the `upstreamvcs` remote advice, cite wiki.debian.org/PackagingWithGit and the gbp manual; installed hooks regenerated (user-run install if the classifier refuses).

## FILE SCOPE
lib/gitflow.sh, lib/gitflow-test.sh, githooks/*, .githooks/*, lib/gitflow-vendor.md, lib/gitflow-aiguillage.md, lib/capitalize-commit.md, skills/capitalize/SKILL.md, skills/gitflow/SKILL.md, CLAUDE.global.md (one line max), ARCHITECTURE.md, templates/settings/SETTINGS.md, docs/superpowers/specs/2026-11-30-gitflow-vendor-mode-design.md, docs/superpowers/plans/ (new plan file)
