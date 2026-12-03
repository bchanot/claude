---
name: week-speech
effort: low
description: |
  Use when the user wants the spoken summary of the week's accomplishments
  across all projects, for the Thursday-evening / Friday-morning team point.
  Reads the weekly registry fed by every journal line
  (~/.claude/weekly/<G>-Www.md) and the week's commits, then saves the speech
  and the registry under ~/Documents/speech (never in a repo). Team-friendly day-by-day digest in
  French. NOT gstack /retro (per-repo engineering metrics).
  Triggers: "week speech", "speech de la semaine", "ce qu'on a fait cette
  semaine", "point du vendredi", "récap hebdo", "weekly speech".
argument-hint: "[last] (current ISO week by default; \"last\" or \"semaine dernière\" = the week before)"
allowed-tools:
  - Read
  - Bash
  - Grep
  - Glob
  - Write
---

# /week-speech — the week's accomplishments, as a French team digest

Sources: the live weekly registry, the week's commits (first-class), and
for days the registry does not cover yet, the on-disk journals. Output: a
day-by-day digest, saved under ~/Documents/speech, never in a repo, no git write.
This machine has BSD `date` only (no GNU flags).

## 1. Week

```bash
REF=$(date +%F)                      # last week: REF=$(date -v-7d +%F)
WEEK=$(date -j -f %F "$REF" +%G-W%V)
MON=$(date -j -v-$(( $(date -j -f %F "$REF" +%u) - 1 ))d -f %F "$REF" +%F)
FRI=$(date -j -v+4d -f %F "$MON" +%F)
SUN=$(date -j -v+6d -f %F "$MON" +%F)
```

Note the literal values of WEEK, MON, FRI, SUN and `$HOME` (`echo $HOME`):
shell variables do not survive between tool calls.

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

French, following `~/.claude/rules/writing-style.md`. Format:

- Title: `# Point de la semaine, du <lundi> au <vendredi> <mois> <année>`
  (French month name).
- One `## <Jour> : <thème court>` section per worked day, Lundi to
  Vendredi in order (a weekend day only if work happened). Each has 1 to 3
  short paragraphs, first person, conversational, for the team: what was
  done, why it matters, concrete numbers and results (counts, before/after,
  what was proven). Plain words, an acronym explained once. No commit
  hashes, file paths, PR or ticket IDs unless a number helps. Personal
  Claude tooling stays out unless it matters to the team.
- Then `## Suite`: next steps in prose (open TODO items, pending reviews
  and merges).

Assign work to the day of its journal entry or commit date; when unsure,
group by theme on the closest day. Never invent work absent from the
registry, the fallback journals and the commits. Also print the speech in
the chat.

## 5. Save (no git)

`mkdir -p ~/Documents/speech`. Write the speech with the Write tool (never
a shell heredoc or echo) to the absolute path
`<HOME literal>/Documents/speech/point-semaine-<FRI literal>.md`, never
with `~` (Write does not expand it) (overwrite on rerun). Then, for each `~/.claude/weekly/` file matching the
shell glob `[0-9][0-9][0-9][0-9]-W[0-9][0-9].md` (skip any other), copy it
to `~/Documents/speech/<same name>` when absent there, or when the existing
copy is a prefix of the live file
(`head -c "$(wc -c < copy)" live | cmp -s - copy`); otherwise do not
overwrite, and say so. Run one `cp` per file, full paths, each as its own
argument (never a space-joined list of paths: zsh does not word-split
variables). No git command in this step. Tell the user the paths written.
