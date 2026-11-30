# Gitflow vendor-fork mode — design

Contract: `.claude/tasks/contracts/2026-11-30-gitflow-vendor-mode-1339.md`
(request verbatim, settled clarifications). Approved in chat on 2026-11-30.

## Goal

An Alphalink fork of an external project (accel-ppp, FRR, ifupdown2…) keeps
upstream's tree and branch names untouched and puts everything Alphalink
under one ref namespace, `alphalink/` (DEP-14 vendor namespace). The
gitflow lib and hooks follow that convention in such a repo and keep the
current convention everywhere else, including a personal fork of a standard
Alphalink repo.

## 1. Detection

- Vendor name: constant `GITFLOW_VENDOR="alphalink"` in `lib/gitflow.sh`,
  inlined into the hooks at emit time. Trailer key: `Alphalink`
  (`GITFLOW_VENDOR_TRAILER`). No config key (BDR-111, BDR-112).
- A repo is in vendor mode iff `refs/heads/alphalink/develop` or
  `refs/remotes/*/alphalink/develop` exists
  (`git for-each-ref --count=1`). The ref travels with every clone; a
  standard Alphalink repo never has it.
- New lib verb `gitflow.sh model` → prints `vendor` or `standard`, rc 0.
  The one reader for skills.
- Hooks decide at runtime (one global hook set per machine, BDR-095).
  A detection failure (for-each-ref non-zero) protects the union of both
  base sets (fail closed, BDR-114).
- `main`/`develop` are released only on a LOCAL `alphalink/develop`
  marker; `.claude/` and `docs/superpowers/` are refused by the pre-commit
  in a vendor fork.

## 2. Refs in vendor mode

| Ref | Role | Protected |
|---|---|---|
| `alphalink/master` or `alphalink/main` | production, named like upstream's default branch | yes |
| `alphalink/develop` | integration | yes |
| `alphalink/upstream` | upstream base in use, moved at each bump | yes |
| `alphalink/feature/*`, `alphalink/bugfix/*`, `alphalink/backport/*` | permanent patch branches | no (never deleted by the lib) |
| `alphalink/release/<v>` | upstream bump preparation | no |
| `alphalink/chore/*` | maintenance off develop | no |
| `alphalink/archived/*`, `alphalink/deprecated/*` | history | no |
| tag `alphalink/<version>` | delivery (annotated) | — |
| tags `alphalink/patches/<version>/<type>/<name>` | patch branch state at a delivery (lightweight) | — |

`<version>` in a tag name is DEP-14 mangled: `:`→`%`, `~`→`_`, `..`→`.#.`,
a trailing `.`→`.#`, a trailing `.lock`→`.#lock`. The raw version is first
validated whole-string, `LC_ALL=C`, against `^[0-9][A-Za-z0-9.+~:-]*$`
(Debian version charset, LRN-121/LRN-198). Prod name resolution: whichever
of `alphalink/master` / `alphalink/main` exists (local first, then
remote-tracking); both or neither → error naming them.

In vendor mode `main`, `master` and `develop` are not protected: they are
upstream's names or legacy ones, and the migration of an existing fork
deletes them after creating the `alphalink/*` names.

## 3. Lib (`lib/gitflow.sh`)

Standard mode: no behaviour change. Vendor mode, per function:

- `gitflow_branch_type`: `alphalink/feature|bugfix|backport|release|chore/*`
  → that type (`backport` is new, vendor only); the three bases → `main`,
  `develop`, `upstream`; anything else → `other`.
- `gitflow_protected_base`: the three vendor bases.
- `gitflow_base_for`: feature, bugfix, backport, release →
  `alphalink/upstream`; chore → `alphalink/develop`; hotfix → rc 2,
  "no hotfix in a vendor fork: urgent fix = bugfix branch, then deliver".
- `gitflow_start <type> <name>`: name validated `^[A-Za-z0-9._-]+$`
  (vendor); creates `alphalink/<type>/<name>` from the base; missing local
  base → rc 3, message names the base and, when a remote-tracking copy
  exists, `git switch <base>` (LRN-302). Echoes the branch, pushes as today.
- `gitflow_finish [<type> <name>]`: the assertion accepts `<type>/<name>`
  or `alphalink/<type>/<name>` equal to HEAD (BLK-015).
  - feature, bugfix, backport: HEAD must descend from `alphalink/upstream`
    (else rc 2, "rebase it on alphalink/upstream"). Candidates =
    `alphalink/develop` and every local `alphalink/release/*`; a candidate
    is a target only if it already contains `alphalink/upstream`; no
    target → rc 2. `--no-ff` merge into each
    (existing `_gitflow_merge_into`, push as today), then checkout back to
    the patch branch. No transient purge (BDR-065 is standard-only), no
    delete. Effect: during a bump, a branch rebased on the new upstream
    goes into the release, never into a develop still on the old base.
  - chore: merge into `alphalink/develop`, then `gitflow_delete`.
  - release: rc 2, "vendor release = upstream bump: integrate it with the
    project runbook (pseudomerge), not finish".
- `gitflow_merged_into_base`, `_gitflow_checkout_containing_base`,
  `_gitflow_delete_remote` messages: vendor bases.
- `gitflow_delete`: a patch branch (feature, bugfix, backport) → rc 7,
  "permanent patch branch, never deleted (archive it by hand under
  alphalink/archived/)". New rc, documented in skills/gitflow/SKILL.md.
- `gitflow_init`: in vendor mode → rc 2, "vendor fork: gitflow init would
  rename master and commit into upstream's tree; use init --vendor".
  `gitflow_init --vendor`: HEAD must be on `master` or `main` (that name
  becomes the prod name), no `alphalink/*` base may exist; creates
  `alphalink/<prod>`, `alphalink/develop`, `alphalink/upstream` at HEAD in
  one `update-ref --stdin` transaction (create). No commit, no `.gitignore`,
  no `.githooks/` (the global hooks cover the repo). Prints next steps.
- New `gitflow_deliver <version>` (CLI `deliver`), vendor only, runs on an
  explicit human signal like `finish` (doctrine; the ask rule for it is a
  user-side settings.json addition, named in the final report):
  validate + mangle the version; refuse if tag `alphalink/<v>` exists or
  `alphalink/develop` holds nothing new for prod; checkout prod, sync,
  `merge --no-ff alphalink/develop -m "Deliver <version>"`; annotated tag
  `alphalink/<v>` (message `<version>`); for each local patch branch whose
  tip is an ancestor of the delivered commit, lightweight tag
  `alphalink/patches/<v>/<type>/<name>`. Pushes the prod merge like finish
  in auto-push mode, the annotated delivery tag follows via
  `--follow-tags`; patch tags stay local (BDR-113), their push command is
  printed. Refuses (rc 2) when develop or prod lags origin. Conflict →
  rc 4 like finish.
- CLI usage line gains `model`, `deliver <version>`, `init [--vendor]`.

## 4. Hooks

`GITFLOW_HOOKS` gains `commit-msg` (5 hooks). All copies
(`githooks/`, `.githooks/`) regenerated with `emit-hook > file` in the same
commit (LRN-114, LRN-200).

- **pre-commit**: after the `gitflow.protect` opt-out, detect the mode.
  Vendor: block a direct commit on the three vendor bases, with no
  allowlist (anything committed on a base of a fork is exported as a
  patch); every other branch allowed. Standard: unchanged (allowlist kept,
  BDR-139). Detection failure → block on either set.
- **reference-transaction** (`prepared` phase only, as today): a line with
  an all-zero new value on a candidate ref (standard or vendor base names)
  is a deletion unless (a) the ref is not a base in the detected mode, or
  (b) the old value is non-zero and the common-dir `packed-refs` already
  holds exactly `<old> <ref>` — the loose copy pruned by `pack-refs`
  after packing (probe on git 2.56: a real deletion or rename always also
  emits a `0000 0000` line for a packed ref, and a loose-only deletion has
  no packed entry). Opt-out unchanged. Messages name the mode's bases.
- **commit-msg** (new, runs after the editor): exit 0 at once unless `$2` is empty,
  `message`, `template` or `commit`; HEAD is a branch
  `alphalink/(feature|bugfix|backport)/<name>` with `<name>` matching
  `^[A-Za-z0-9._-]+$`; the repo is in vendor mode. Then
  `git interpret-trailers --in-place --if-exists replace --trailer
  "Alphalink: <type>/<name>" "$1"`. Any failure → exit 0 (never blocks a
  commit). Detached HEAD (rebase picks) → nothing.

## 5. Skills and doctrine

- New `lib/gitflow-vendor.md`: the convention (sections 1-4 for humans),
  `origin` must be the Alphalink repo (push hooks push to origin),
  migration of an existing fork (create the `alphalink/*` names, then
  delete the old ones; never `branch -m`), Claude memory never committed
  in a vendor fork.
- `CLAUDE.global.md` gitflow section: "`master` → `main` everywhere" →
  standard repos only, a vendor fork follows `lib/gitflow-vendor.md`;
  "four hooks" → five; stays at or under 320 lines (BDR-062).
- `lib/gitflow-aiguillage.md`: vendor rows (`gitflow.sh model`, bases from
  `base-for`; memory/doc skills in a vendor fork make no commit).
- `lib/capitalize-commit.md` and `skills/capitalize/SKILL.md` 5C: vendor
  fork → write the registries, commit nothing, no branch, no finish.
- `skills/gitflow/SKILL.md`: vendor section pointer, `deliver`, rc 7.
- `ARCHITECTURE.md`, `templates/settings/SETTINGS.md`: five hooks.
- Other skills (decision (a)): unchanged; in a migrated fork `develop` no
  longer exists, so they see a repo without gitflow and skip branch
  operations. A test locks that no lib path merges into a plain `develop`
  in vendor mode.
- `settings.json` is user-maintained and has an unrelated uncommitted
  change: not touched. The final report lists the user-side edits (ask
  rule on `gitflow.sh deliver`, classifier prose naming four hooks and the
  standard bases).

## 6. Tests (`lib/gitflow-test.sh`, new sections)

- Detection: local ref, remote-tracking only, absent, personal fork of a
  standard repo (has `develop`, no `alphalink/develop`) → standard.
- Predicates: types, protected bases, base-for (incl. hotfix refusal).
- T10-style coherence: lib predicate = pre-commit verdict for vendor and
  standard branch lists.
- pre-commit: commit refused on each vendor base (no allowlist), allowed on
  patch branches and on legacy `develop`/`main` in vendor mode.
- reference-transaction: `pack-refs --all` with loose and packed
  protected bases passes (both modes); `branch -D`, `update-ref -d` (with
  and without old value) and rename of a packed and of a loose base are
  still blocked; legacy `develop` deletable in vendor mode; vendor base
  deletion blocked.
- start/finish: patch branch from upstream; finish merges into develop and
  into a release on the same base only, keeps the branch, refuses a branch
  not on upstream; never touches a legacy `develop`; chore deleted;
  release refused; assertion short and long forms; delete rc 7.
- init: standard init refused in vendor mode; `init --vendor` creates the
  three refs, master and main variants, refuses when bases exist, writes
  no file.
- deliver: merge + tags, mangling cases (`~`, `:`, `..`), version refusal
  (space, `^`, leading letter), existing tag refused, patch tags only for
  included branches.
- commit-msg: adds, replaces without duplicate (another trailer
  after it), skips merge and detached HEAD and standard repos, never fails.
- Locks updated: T23k hook list, T19 drift (5 hooks), shellcheck `-s sh`
  on the new hook (T18q5), portability census.

## Out of scope

Upstream bump automation (stays a project runbook), Gitea/GitLab branch
protection of the vendor bases (manual, per repo), sweep of the other
skills (decision (a)), settings.json edits.
