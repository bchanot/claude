---
name: week-speech
effort: low
description: |
  Use when the user wants the spoken summary of the week's accomplishments
  across all projects, for the Thursday-evening / Friday-morning team point.
  Reads the weekly registry fed by every journal line
  (~/.claude/weekly/<G>-Www.md) and the week's commits, then archives the
  registry on the config repo's alphalink branch. Short oral speech in
  French. NOT gstack /retro (per-repo engineering metrics).
  Triggers: "week speech", "speech de la semaine", "ce qu'on a fait cette
  semaine", "point du vendredi", "récap hebdo", "weekly speech".
argument-hint: "[last] (current ISO week by default; \"last\" or \"semaine dernière\" = the week before)"
allowed-tools:
  - Read
  - Bash
  - Grep
  - Glob
---

# /week-speech — the week's accomplishments, as a short French speech

Sources: the live weekly registry, the week's commits (first-class), and
for days the registry does not cover yet, the on-disk journals. Output: a
spoken-style speech, then an archive commit on alphalink. Never push.
This machine has BSD `date` only (no GNU flags).

## 1. Week

```bash
REF=$(date +%F)                      # last week: REF=$(date -v-7d +%F)
WEEK=$(date -j -f %F "$REF" +%G-W%V)
MON=$(date -j -v-$(( $(date -j -f %F "$REF" +%u) - 1 ))d -f %F "$REF" +%F)
SUN=$(date -j -v+6d -f %F "$MON" +%F)
```

## 2. Registry and fallback journals

Read `~/.claude/weekly/$WEEK.md` (lines `- <date> [<repo>] <text>`).

Fallback (bootstrap, rebased work): for the days MON..SUN before the week
file's first entry (all days when the file is absent), also read the
`## <date>` sections of every journal found by
`find ~/repos -maxdepth 5 -path '*/.claude/memory/journal.md'` (~/repos
itself included) and of `~/Documents/claude`, tagging each line with its
repo dir name.

Warn the user when `git -C ~/Documents/claude branch --show-current` is not
`alphalink`: the registry stays silent while the config repo is off it.

## 3. Commits (first-class source, read-only)

Repos: every `find ~/repos -maxdepth 4 -name .git` hit (dirs and files),
plus `~/Documents/claude` and `~/config`. Per repo `r` (the parent dir of
each `.git` hit, `r=${hit%/.git}`; works for `.git` dirs and files):

```bash
email=$(git -C "$r" config user.email)   # empty → skip the repo
git -C "$r" log --branches --remotes --no-merges --author="$email" \
  --since="$MON 00:00" --until="$SUN 23:59" \
  --format='%H %ad %s' --date=short
```

- The window is the committer date: rebased or amended work of the week
  counts. `--branches --remotes`, never `--all` (no stash commits).
- Dedupe by hash across repos, then by subject (repeated rebases).
- A commit whose author date is before MON is rework of older work
  ("reprise", "corrections de revue"), never new work.
- Cap 30 lines per repo.

## 4. Speech

French, oral, following `~/.claude/rules/writing-style.md`. Group by
subject (project or theme: accel-ppp, FRR, wiki/doc, outillage Claude…).
3 to 6 points, each 1 or 2 sentences sayable aloud: what was done, why it
matters. No hashes, no paths, no jargon dump. Then "En cours / semaine
prochaine": 1 to 3 items from the open TODO items of the touched repos and
the last journal lines.

Never invent work absent from the registry, the fallback journals and the
commits. Print the speech as plain text.

## 5. Archive (alphalink only)

Off alphalink: skip, and say why. On alphalink, catch up every live week,
not just `$WEEK`: run `mkdir -p ~/Documents/claude/weekly`, then for each
`~/.claude/weekly/` file whose name matches
`[0-9][0-9][0-9][0-9]-W[0-9][0-9].md` (skip any other), copy it to
`~/Documents/claude/weekly/<same name>` only if the archived copy is
absent, or the live file is at least as long (`wc -l`) and differs. Never
replace an archive with a shorter live file: say so instead.

Collect the copied paths. If any, build the commit message from the
validated week names only (`2026-W49`, ...), single-quoted, never through
`$(...)` or any expansion of file content:

```bash
git -C ~/Documents/claude add -- <paths> \
  && git -C ~/Documents/claude commit -m 'chore(weekly): archive <weeks>' -- <paths>
```

Never push. Tell the user: `! git -C ~/Documents/claude push`.
