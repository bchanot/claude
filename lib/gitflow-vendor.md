# Gitflow vendor fork — alphalink/* convention

An Alphalink fork of an external project (accel-ppp, FRR, ifupdown2…) keeps
upstream's tree and branch names and puts everything Alphalink under one ref
namespace, `alphalink/` (DEP-14 vendor namespace). `lib/gitflow.sh` and the
hooks switch to this convention by themselves in such a repo; everywhere else,
a personal fork of a standard Alphalink repo included, the standard gitflow of
CLAUDE.md applies unchanged.

## Detection

A repo is a vendor fork iff the ref `alphalink/develop` exists, as a local
branch or a remote-tracking copy. No config key. Skills read it with
`bash ~/.claude/lib/gitflow.sh model` (`vendor` | `standard`). Upstream's
`main`/`develop` lose their protection only once `alphalink/develop` is a local
branch; a marker seen only on a remote keeps both base sets protected.

## Refs

| Ref | Role |
|---|---|
| `alphalink/master` or `alphalink/main` | production, named like upstream's default branch (protected) |
| `alphalink/develop` | integration (protected) |
| `alphalink/upstream` | upstream base in use, moved at each bump (protected) |
| `alphalink/feature/*`, `alphalink/bugfix/*`, `alphalink/backport/*` | permanent patch branches, forked from `alphalink/upstream`, never deleted |
| `alphalink/release/<v>` | upstream bump preparation |
| `alphalink/chore/*` | maintenance off `alphalink/develop` |
| `alphalink/archived/*`, `alphalink/deprecated/*` | history |
| tag `alphalink/<version>` | delivery (annotated; `~`→`_`, `:`→`%`, DEP-14) |
| tags `alphalink/patches/<version>/<type>/<name>` | state of each patch branch in that delivery |

## Operations

- `gitflow.sh init --vendor`: on upstream's `master` or `main`, creates the
  three bases at HEAD; no file, no commit; prints origin's URL. Standard
  `init` refuses a vendor fork.
- `gitflow.sh start feature|bugfix|backport <name>` → `alphalink/<type>/<name>`
  off `alphalink/upstream`; `start chore <name>` off `alphalink/develop`. No
  hotfix: an urgent fix is a bugfix branch, then `deliver`.
- `gitflow.sh finish` (explicit human signal): a patch branch merges `--no-ff`
  into `alphalink/develop` and every open `alphalink/release/*` already on
  `alphalink/upstream`, and is kept; a chore merges into `alphalink/develop` and
  is deleted; a release is refused (the bump is the project runbook).
- `gitflow.sh deliver <version>` (explicit human signal): fast-forwards
  develop and prod from origin, merges develop into prod, tags the delivery
  and the patch branches it contains (local or origin's copy). In auto-push
  mode the prod push carries the annotated delivery tag (`--follow-tags`);
  the patch tags stay local, the user pushes them with the printed command.
- `delete` refuses a patch branch (rc 7): archive it by hand under
  `alphalink/archived/`.

## Hooks

- pre-commit: no direct commit on the three bases, no allowlist; on every
  branch, `.claude/` and `docs/superpowers/` are refused.
- reference-transaction: the bases are never deleted or renamed (of two prod
  names, the extra one may go); legacy `develop`/`main` may, once the marker
  is local; `pack-refs`/`gc` pass.
- commit-msg: on a patch branch, sets `Alphalink: <type>/<name>` (one line,
  after the editor). `git am` and `--no-verify` skip it: the fork's build
  catches a missing trailer.

## Upstream bump

The bump stays a project runbook. Around it:
- ship urgent fixes BEFORE moving `alphalink/upstream`: once it moves, a new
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
  `docs/superpowers/`), since a commit of them is refused.
- Migrating an existing fork: create the `alphalink/*` bases at the old
  commits first (the repo becomes a vendor fork), then delete the old base
  names; never `git branch -m` a base. Non-base branches (patch, archived,
  deprecated) may be renamed into `alphalink/`. Remove a repo-local
  `.githooks/` and its local `core.hooksPath` so the global hooks apply.
- Skills other than the aiguillage, capitalize and gitflow do not know this
  convention: in a migrated fork they find no `develop` and skip branch work.
