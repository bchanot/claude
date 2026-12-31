# Gitflow vendor fork: DEP-14 names

An Alphalink fork of an external project (accel-ppp, FRR, ifupdown2...) keeps
upstream's tree and branch names untouched and follows DEP-14, the Debian
convention for packaging branches and tags. Everything Alphalink lives under
the `alphalink/` namespace. Upstream's pristine state lives in `upstream/latest`,
outside that namespace. `lib/gitflow.sh` and the hooks switch to this
convention by themselves in such a repo. Everywhere else, a personal fork of a
standard Alphalink repo included, the standard gitflow of CLAUDE.md applies
unchanged.

## Detection

A repo is a vendor fork iff the ref `alphalink/latest` exists, as a local
branch or a remote-tracking copy. No config key. Skills read it with
`bash ~/.claude/lib/gitflow.sh model` (`vendor` or `standard`). Upstream's
`main` and `develop` lose their protection only once `alphalink/latest` is a
local branch. `master` is never a gitflow base, in any mode (the standard
base is `main`). A marker seen only on a remote, or a detection failure, keeps
both base sets protected. The match is exact: a branch below the name
(`alphalink/latest/x`) is not the marker.

## Refs

| Ref | Role |
|---|---|
| `alphalink/latest` | integration branch, gbp `debian-branch`, vendor marker (protected) |
| `upstream/latest` | upstream base in use, gbp `upstream-branch`, moved at each bump (protected) |
| `alphalink/feature/*`, `alphalink/bugfix/*`, `alphalink/backport/*` | permanent patch branches, forked from `upstream/latest`, never deleted |
| `alphalink/release/<v>` | upstream bump preparation |
| `alphalink/chore/*` | maintenance off `alphalink/latest` |
| `alphalink/archived/*`, `alphalink/deprecated/*` | history |
| `alphalink/<NN-codename>` (e.g. `alphalink/12-bookworm`) | only when two Debian releases coexist; created by hand, outside the lib |
| tag `alphalink/<version>` | delivery, annotated, DEP-14 mangled (`:` to `%`, `~` to `_`) |

There is no production branch. A delivery is a tag on `alphalink/latest`.
Because the tag pins the whole tree, it pins every patch branch's state too:
no per-branch tag is needed, and `build-deb.sh --series` run at the tag lists
the series.

## Operations

- `gitflow.sh init --vendor`: needs only a commit (any branch name, detached
  HEAD allowed). Creates `alphalink/latest` and `upstream/latest` at HEAD in one
  ref transaction. No file, no commit. Prints origin's URL and recommends
  naming upstream's remote `upstreamvcs`. Refuses when the marker (local or
  remote) or either base exists. Standard `init` refuses a vendor fork.
- `gitflow.sh start feature|bugfix|backport|release <name>` creates
  `alphalink/<type>/<name>` off `upstream/latest`. `start chore <name>` goes
  off `alphalink/latest`. No hotfix: an urgent fix is a bugfix branch, then
  `deliver`.
- `gitflow.sh finish` (explicit human signal): a patch branch must descend
  from `upstream/latest`. It merges `--no-ff` into each integration branch
  that already contains `upstream/latest` (`alphalink/latest`, every local
  `alphalink/release/*`; during a bump, only the release on the new base) and
  is kept. A chore merges into `alphalink/latest` and is deleted. A release is
  refused: the bump is the project runbook.
- `gitflow.sh deliver <version>` (explicit human signal): puts the annotated
  tag `alphalink/<mangled version>` on the tip of `alphalink/latest`, message
  = the version. No merge, no patch tags. It pushes only its own tag: an
  annotated tag rides any later `git push --follow-tags` of any branch, so in
  auto-push mode `deliver` pushes it explicitly (a failed push only warns), and
  in manual-push mode it prints
  `git push origin refs/tags/alphalink/<mangled version>` for you to run.
  Push `alphalink/latest` too when `deliver` says it is ahead of origin.
  Refused (rc 2, nothing tagged) when the tag exists here or on origin, when
  `alphalink/latest` lags origin (its upstream, or `origin/alphalink/latest`,
  fetched first, when it tracks nothing), when its tip already carries an
  `alphalink/*` tag ("nothing new since the last delivery"), or when
  `debian/changelog` exists at the tip and its first line names another
  version.
- `gitflow.sh delete` refuses a patch branch (rc 7): archive it by hand under
  `alphalink/archived/`. It never deletes `main`, `develop` or `master` (rc 6,
  any mode): a legacy branch of a migrated fork is deleted by hand.

## Hooks

- pre-commit: no direct commit on `alphalink/latest` or `upstream/latest`, no
  allowlist. On every branch, `.claude/` and `docs/superpowers/` are refused.
- reference-transaction: the two bases are never deleted or renamed. Legacy
  `develop` and `main` may go once the marker is local (by hand, not through
  `gitflow.sh delete`). `pack-refs` and `gc` pass.
- commit-msg: on a patch branch, sets `Alphalink: <type>/<name>` and
  `Gbp-Pq: Topic <type>/<name>` (one line each, after the editor). Every
  `Alphalink:` and `Gbp-Pq: Topic` line of the last paragraph is replaced
  (keys case-insensitive, never the subject); `Gbp-Pq: Name` is kept
  (`gbp pq import` writes it, `gbp pq export` reuses it). `git am`,
  `git cherry-pick`, `git revert` and `--no-verify` skip it: after a pick on
  a patch branch, run `git commit --amend --no-edit` to add the trailers. The
  fork's build catches a missing trailer.

## Debian and gbp

The names follow DEP-14 and git-buildpackage (gbp), so the Debian tooling
works without translation. Minimal `debian/gbp.conf`, committed in each fork:

```
[DEFAULT]
debian-branch = alphalink/latest
upstream-branch = upstream/latest
debian-tag = alphalink/%(version)s
upstream-tag = <upstream's tag format, e.g. %(version)s or v%(version)s>
```

- Name upstream's remote `upstreamvcs`. A remote named `upstream` makes
  `upstream/latest` ambiguous (git resolves it to the remote-tracking ref).
- `gitflow.sh deliver` produces the same tag name gbp would (`debian-tag`),
  and checks the changelog version first, as gbp does when it tags.
- Delivery recipe: `gitflow.sh start chore release-<v>`, where `<v>` has
  every character outside `A-Za-z0-9._-` replaced by `-` (a Debian version
  with `~`, `:` or `+` is not a valid name for `start`); then
  `gbp dch --ignore-branch -R -N <v>` (`--ignore-branch`: the chore is not
  gbp's `debian-branch`), or `dch -v <v>` then `dch -r`; commit
  `debian/changelog` on the chore, `gitflow.sh finish`, then
  `gitflow.sh deliver <v>`. The top of `debian/changelog` must equal `<v>`.
- In a fork whose build generates `debian/patches` (accel-ppp's `build-deb.sh`
  does), never commit the output of `gbp pq export`: the generated series and
  the committed one would collide. The `Gbp-Pq: Topic` trailer is metadata for
  local `gbp pq` use.
- `alphalink/<NN-codename>` is only for the day two Debian releases coexist
  (`alphalink/12-bookworm`). Create it by hand from `alphalink/latest`. The lib
  does not manage it.
- The `Gbp-Pq: Topic` trailer lets a local `gbp pq export` group the patches
  by feature: they land under `debian/patches/<type>/<name>/`. The
  `Alphalink:` trailer is the fork's own marker.
- Reading list: https://wiki.debian.org/PackagingWithGit,
  https://honk.sigxcpu.org/projects/git-buildpackage/manual-html/gbp.branch.naming.html,
  https://dep-team.pages.debian.net/deps/dep14/ (branch and tag names),
  https://dep-team.pages.debian.net/deps/dep3/ (patch headers).

## Upstream bump

The bump stays a project runbook. Around it:
- ship urgent fixes BEFORE moving `upstream/latest`: once it moves, a new
  bugfix merges only into the bump release;
- a patch branch is permanent and pushed: carry it to the new base under the
  runbook's rebase-and-force-push step (team warned), never by hand;
- once the release is integrated, delete `alphalink/release/<v>` by hand, or
  every later finish keeps merging into it.

## Rules for Claude

- `origin` must be the Alphalink repo: the push hooks push to `origin`.
- Claude's files (`.claude/`, `docs/superpowers/`) are never committed in a
  vendor fork (pre-commit refuses them): memory, specs and plans stay local.
  Keep them out of `git status` with `.git/info/exclude` (`.claude/` and
  `docs/superpowers/`).
- Migrating an existing fork: the user runs every step by hand (deleting
  branches, lifting server-side protection, removing hooks and config are
  refused to Claude); Claude writes the commands. In this order. (1) Create
  `alphalink/latest` at the right commit: the repo becomes a vendor fork. (2)
  A branch named `upstream`, local or on a remote, blocks `upstream/latest` (a
  ref cannot be both a file and a directory): delete or rename it locally and
  on each remote (lift the server-side protection first), then run `git fetch
  --prune` in every clone. (3) Create and push `upstream/latest`. (4) Delete
  the other old base names. Never `git branch -m` a base. Non-base branches
  (patch, archived, deprecated) may be renamed into `alphalink/`. Remove a
  repo-local `.githooks/`, but first the clone's own `core.hooksPath` if it has
  one (`git config --local core.hooksPath`), by hand (`git config --local
  --unset core.hooksPath`): once the folder is gone the lib may no longer
  recognise the setting as its own, and it stays. The machine-wide hooks then
  apply. Rename upstream's remote to `upstreamvcs` (`git remote rename
  upstream upstreamvcs`), DEP-14's name.
- Skills other than the aiguillage, capitalize and gitflow do not know this
  convention: in a migrated fork they find no `develop` and skip branch work.
