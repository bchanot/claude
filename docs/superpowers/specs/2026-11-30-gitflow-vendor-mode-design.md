# Gitflow vendor-fork mode, DEP-14 names: design

Contracts: `.claude/tasks/contracts/2026-11-30-gitflow-vendor-dep14-1736.md`
(binding), `.claude/tasks/contracts/2026-11-30-gitflow-vendor-mode-1339.md`
(holds where the first is silent). Supersedes the first design of 2026-11-30,
which used `alphalink/{master|main,develop,upstream}`.

## Goal

An Alphalink fork of an external project (accel-ppp, FRR, ifupdown2...) keeps
upstream's tree and branch names untouched and follows DEP-14, the Debian
packaging convention: Alphalink work under `alphalink/`, upstream's base in
`upstream/latest`, deliveries as tags. The gitflow lib and hooks follow that
convention in such a repo and keep the current convention everywhere else,
including a personal fork of a standard Alphalink repo. Names are the ones of
git-buildpackage (gbp) so `debian/gbp.conf` needs no translation.

## 1. Detection

- Constants in `lib/gitflow.sh`: `GITFLOW_VENDOR="alphalink"`,
  `GITFLOW_VENDOR_TRAILER="Alphalink"`, `GITFLOW_VENDOR_LATEST=alphalink/latest`,
  `GITFLOW_VENDOR_UPSTREAM=upstream/latest`, inlined into the hooks at emit
  time. No config key (BDR-111, BDR-112).
- Vendor mode iff `refs/heads/alphalink/latest` or
  `refs/remotes/<remote>/alphalink/latest` exists, matched exactly
  (`alphalink/latest/<x>` is no marker).
  `gitflow.sh model` prints `vendor` or `standard`.
- Hooks decide at runtime (one global hook set per machine, BDR-095). A
  detection failure protects both base sets (fail closed, BDR-114).
- `main` and `develop` are released only on a LOCAL `alphalink/latest`;
  `master` is never a gitflow base, in any mode. `gitflow.sh delete` never
  deletes `main`, `develop` or `master`: a legacy branch of a migrated fork is
  deleted by hand. `.claude/` and `docs/superpowers/` are refused by the
  pre-commit in a vendor fork.

## 2. Refs

| Ref | Role | Protected |
|---|---|---|
| `alphalink/latest` | integration, gbp `debian-branch`, vendor marker | yes |
| `upstream/latest` | upstream base in use, gbp `upstream-branch` | yes |
| `alphalink/feature/*`, `alphalink/bugfix/*`, `alphalink/backport/*` | permanent patch branches | no (never deleted by the lib) |
| `alphalink/release/<v>` | upstream bump preparation | no |
| `alphalink/chore/*` | maintenance off `alphalink/latest` | no |
| `alphalink/archived/*`, `alphalink/deprecated/*` | history | no |
| `alphalink/<NN-codename>` | two coexisting Debian releases; by hand, outside the lib | no |
| tag `alphalink/<version>` | delivery, annotated | n/a |

There is no production branch and there are no patch-state tags: the
annotated delivery tag pins every patch branch's state. `<version>` in a tag
name is DEP-14 mangled (`:` to `%`, `~` to `_`, `..` to `.#.`, a trailing `.`
to `.#`, a trailing `.lock` to `.#lock`), after a whole-string allowlist under
`LC_ALL=C`: `^[0-9][A-Za-z0-9.+~:-]*$` (LRN-121, LRN-198).

## 3. Lib

Standard mode: no behaviour change. Vendor mode:

- `gitflow_branch_type`: `alphalink/{feature,bugfix,backport,release,chore}/*`
  give that type; `alphalink/latest` gives `develop`, `upstream/latest` gives
  `upstream`; anything else `other`.
- `gitflow_protected_base`: `alphalink/latest` and `upstream/latest`.
- `_gitflow_main` and `_gitflow_develop` both return `alphalink/latest` (no
  prod): `gitflow_merged_into_base` and `_gitflow_checkout_containing_base` use
  the one base, messages go through `_gitflow_bases_text`.
- `gitflow_base_for`: feature, bugfix, backport, release give `upstream/latest`;
  chore gives `alphalink/latest`; hotfix is refused (rc 2).
- `gitflow_start <type> <name>`: name allowlisted (`^[A-Za-z0-9._-]+$`),
  creates `alphalink/<type>/<name>`. A missing local base gives rc 3 and names
  `git switch -c <base> --track <remote>/<base>` for the remote-tracking
  copy found (LRN-302). Checks use
  `refs/heads/...` so a remote named `upstream` cannot resolve the base.
- `gitflow_finish [<type> <name>]`: assertion accepts `<type>/<name>` or
  `alphalink/<type>/<name>` equal to HEAD (BLK-015).
  - feature, bugfix, backport: HEAD must descend from `upstream/latest` (else
    rc 2). Targets: each integration branch (`alphalink/latest`, every
    local `alphalink/release/*`) that already contains `upstream/latest`; none
    gives rc 2. `--no-ff` merge into each, back to the patch branch, kept. No transient purge.
  - chore: merge into `alphalink/latest`, then `gitflow_delete`.
  - release: rc 2 (the bump is the project runbook).
- `gitflow_delete`: a patch branch gives rc 7, a protected base rc 6.
- `gitflow_init --vendor`: needs only a commit (any branch name, detached
  allowed). Creates `alphalink/latest` and `upstream/latest` at HEAD in one
  `update-ref --stdin` transaction. No file, no commit. Prints origin's URL
  and recommends the remote name `upstreamvcs` (a remote named `upstream`
  makes `upstream/latest` ambiguous). Refuses (rc 2) when the marker or either
  base exists. Standard `init` refuses a vendor fork.
- `gitflow_deliver <version>` (CLI `deliver`), vendor only, explicit human
  signal like `finish`. In this order: version allowlist, mangling and
  check-ref-format; refuse if tag `alphalink/<v>` exists locally or on origin;
  check out `alphalink/latest`, sync from origin, refuse if it lags (its
  upstream, or `origin/alphalink/latest`, fetched first, when it tracks
  nothing; ahead of it, the note says to push the branch too); refuse if
  HEAD already carries an `alphalink/*` tag ("nothing new since the last
  delivery"); if HEAD has `debian/changelog`, its first line's version (between
  the first parentheses) must equal `<version>`, else rc 2; then annotated tag
  `alphalink/<mangled>` on HEAD, message = version. No merge, no patch tags. It
  pushes only its own tag: explicitly in auto-push mode (an annotated tag would
  ride any later `push --follow-tags`; a failed push warns, the delivery
  stands), printed as `git push origin refs/tags/alphalink/<mangled>` in
  manual-push mode. stdout = the tag name. rc 2 refused, rc 1 git failure.
- CLI usage line: `model`, `deliver <version>`, `init [--vendor]`.

## 4. Hooks

`GITFLOW_HOOKS` has five hooks. `githooks/` and `.githooks/` are regenerated
from `emit-hook` in a final rollout task (LRN-114, LRN-200).

- **pre-commit**: after the `gitflow.protect` opt-out, detect the mode. Vendor:
  block a direct commit on `alphalink/latest` and `upstream/latest` with no
  allowlist, refuse `.claude/` and `docs/superpowers/` on every branch; every
  other branch allowed. Standard: unchanged. Detection failure blocks both sets.
- **reference-transaction** (`prepared` only): a line with an all-zero new
  value on a candidate ref is a deletion, unless the ref is not a base in the
  detected mode, or the old value is non-zero and the common-dir `packed-refs`
  already holds `<old> <ref>` with no `packed-refs.lock` (the loose copy pruned
  by `pack-refs`; probe on git 2.56). stdin is drained whole first
  (`lines=$(cat)`), then read line by line, so the hook never exits before
  git's writer has finished (no EPIPE on any git version); each line is judged
  alone. In standard mode `alphalink/*` and
  `upstream/*` are not bases. Opt-out unchanged.
- **commit-msg** (after the editor): on `alphalink/(feature|bugfix|backport)/<name>`
  with a safe name, in a vendor fork, not a merge, not detached, non-empty
  message: every `Alphalink:` and `Gbp-Pq: Topic` line is replaced (`Gbp-Pq: Name`
  is kept), by `Alphalink: <type>/<name>` and `Gbp-Pq: Topic <type>/<name>` added
  in one `git interpret-trailers --in-place` call. Any failure exits 0.

## 5. Docs and doctrine

- `lib/gitflow-vendor.md`: the convention for humans, the Debian and gbp
  section (`debian/gbp.conf` template, `upstreamvcs`, `alphalink/<NN-codename>`,
  `Gbp-Pq: Topic` and `gbp pq export`, DEP-3 and DEP-14 links), upstream bump,
  rules for Claude.
- `lib/gitflow-aiguillage.md`, `skills/gitflow/SKILL.md`,
  `templates/settings/SETTINGS.md`: the new names, `deliver` rows.
- `lib/capitalize-commit.md`, `skills/capitalize/SKILL.md`: a vendor fork
  commits nothing (no ref name cited, unchanged).
- `CLAUDE.global.md` (320 lines) and `ARCHITECTURE.md` cite no vendor name.

## 6. Tests (`lib/gitflow-test.sh`)

- T26 detection (local, remote-only, personal fork with `upstream/latest` but no
  marker). T27 predicates, resolvers, no pre-DEP-14 name is a base.
- T28 start/finish/delete (bump flow, chore, release refused, rc 6/7, remote
  named `upstream` trap). T29 init (any branch, detached, refusals).
- T30 deliver (tag only, no merge, tag pushed in auto-push mode and only
  printed in manual mode, no patch tags, refusals: duplicate, already tagged,
  origin tag, lagging with and without upstream tracking, allowlist, changelog
  mismatch and match, epoch and tilde mangling).
- T31 pre-commit coherence with the lib and no old name left. T32
  reference-transaction (pack-refs, packed deletes and renames, multi-line
  transaction, migration, standard mode). T33 commit-msg (both trailers).
- T19 loops and T23k unchanged.

## Out of scope

Upstream bump automation (project runbook), Gitea/GitLab branch protection of
the vendor bases (per repo, manual), the other skills (they degrade in a fork),
`settings.json` edits (user side), the team how-to document (separate task).
