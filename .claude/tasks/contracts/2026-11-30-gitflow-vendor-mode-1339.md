# CONTRACT — gitflow-vendor-mode
- date: 2026-11-30 | flow: ship-feature | branch: develop (feature branch at STEP 4)
- status: active
- run-base: 2a6c960

## REQUEST (verbatim — IMMUTABLE)
oui fais le repo accel-ppp comme ca. Utilise le vendor alphalink. Il faudra adapter effectivement le gitflow claude pour que quand il detecte que c'est un fork, alors il doit utiliser cette convention plutot que l'autre. Et quand c'est pas un fork alors il utilise la convention actuelle. (fork alphalink d'un autre projet, pas quand moi je fork un repo alphalink qui reste un repo alphalink et donc convention actuelle).

[2026-11-30, second message] bah si le repo original c'est master, faire master, si c'est main faire main. Et oui fans dans cet ordre la, ajoute le vendor au framework, on refait accel-ppp sur le model qu'on viens de convenir, en cleanant le repo et les ancien model (garde les deprecated et archived etc, mais on refait les autre pour convenir a ce nouveau model) puis je verifie et je push

## CLARIFICATIONS
Q: vendor name / A: alphalink (user)
Q: prod branch name in a vendor fork / A: same as upstream's default branch: alphalink/master if upstream uses master, alphalink/main if main (user)
Q: integration branch / A: alphalink/develop (user)
Q: upstream base ref / A: alphalink/upstream (user)
Q: patch-state tags / A: alphalink/patches/<version>/<branch> at each delivery (DEP-14 <vendor>/patches/<version>), kept
Q: prepare-commit-msg hook adding the trailer / A: yes (user, 2026-11-30)
Q: upstream bump as a gitflow command / A: no, stays a manual project runbook (user, 2026-11-30)
Q: order / A: framework first, then accel-ppp migration, then user verifies and pushes (user)
Q: pack-refs false positive of the reference-transaction hook / A: fix in the same change (agreed plan)
Q: design sections A-F (detection by ref alphalink/develop only, vendor name constant, no gitflow.model key; protected bases; pack-refs discriminator; start/finish/delete/init rules; prepare-commit-msg; deliver; doctrine in lib/gitflow-vendor.md) / A: approved [gated 2026-11-30]
Q: other ~30 skills / A: (a) only branch-creating/merging paths (aiguillage, capitalize, gitflow skill) read vendor mode via the lib; others degrade (no develop after migration); a test guards that nothing merges into develop in vendor mode [gated 2026-11-30]
Q: Claude memory in a vendor fork / A: never committed, local only [gated 2026-11-30]
Q: delivery verb / A: `gitflow.sh deliver <version>`, now [gated 2026-11-30]
Q: plugin gate / A: dev profile applied to the framework repo [gated 2026-11-30]
Q: validation gate (STEP 3) — plan approved with the confirmation-pass fixes reopened (SC1007, T30o order, discriminating pack-refs tests, buffered ref-tx stdin, exact red lists, T29g/T30h, grep pathspec); trailer hook = commit-msg (runs after the editor) instead of prepare-commit-msg; main/develop released only on a local marker; .claude/ and docs/superpowers/ refused in a vendor fork; extra prod name deletable; deliver syncs from origin; hooks installed in a final checked rollout task / A: user "ok continue" [gated 2026-11-30]

## ACCEPTANCE CRITERIA
1. Standard mode unchanged: every existing test passes (`make test`).
   CHECK: cd /Users/b.chanot/Documents/claude && make test >/tmp/gf-vendor-maketest.log 2>&1 && echo MAKE-TEST-GREEN
   EXPECT: MAKE-TEST-GREEN
   EVIDENCE: pending
2. A repo is in vendor mode iff the ref alphalink/develop exists (local branch or remote-tracking); a personal fork of a standard Alphalink repo stays standard.
3. In vendor mode: commits and deletions are refused on alphalink/<master|main>, alphalink/develop, alphalink/upstream; main/develop/master are not protected.
4. The reference-transaction hook no longer blocks `git pack-refs` (loose ref pruned after packing), and still blocks branch -D, update-ref -d and rename of a protected base (packed or loose).
5. Vendor start/finish follow the convention (patch branches from alphalink/upstream, never deleted, merged --no-ff only into integration branches on the same upstream base); delivery tags alphalink/<version> + alphalink/patches/<version>/<branch>.
6. [amended, gated 2026-11-30] commit-msg sets `Alphalink: <type>/<name>` on alphalink/(feature|bugfix|backport)/* in vendor mode, never duplicates it, never fails a commit, does nothing elsewhere.
7. Doctrine and every citer updated in the same change; installed hook copies regenerated (T19, G5, doctor).

## FILE SCOPE
lib/gitflow.sh, lib/gitflow-test.sh, githooks/*, .githooks/*, lib/gitflow-aiguillage.md, lib/capitalize-commit.md, skills/gitflow/SKILL.md, CLAUDE.global.md, ARCHITECTURE.md, templates/settings/SETTINGS.md, new lib/gitflow-vendor.md; other citers found by the sweep [to be listed at STEP 3].
