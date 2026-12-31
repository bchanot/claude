#!/usr/bin/env bash
# lib/tests/orchestrate-skill.test.sh — skills/orchestrate: the eight verbs,
# the user's rules (one lock each), the workflows it runs and never copies,
# the bans carried by the lot block, the LOT MODE and relay texts it relies
# on, every lib, agent and reference named exists, and the state template is
# read without a gap by lib/orchestration.sh.
# shellcheck disable=SC2016  # every lock is a literal text with backticks
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/orchestrate"
R="$S/references"
WORK="$(mktemp -d)" || exit 1; trap 'rm -rf "$WORK"' EXIT
pass=0; fail=0
check() {
  if [ "$2" = 1 ]; then pass=$((pass+1)); echo "PASS $1"
  else fail=$((fail+1)); echo "FAIL $1"; fi
}
# flat <file>: the text on one line, so a lock survives a rewrap
flat() { tr -s ' \n' ' ' < "$1"; }
# has <name> <file> <text>: <text> is in <file>, line breaks ignored
has() {
  check "$1" "$(flat "$2" | grep -qF -- "$3" && echo 1)"
}
fm() { awk '/^---$/{n++; next} n==1' "$S/SKILL.md"; }

# ── frontmatter ───────────────────────────────────────────────────────────
check name "$(fm | grep -qx 'name: orchestrate' && echo 1)"
check tools-agent "$(fm | grep -qx '  - Agent' && echo 1)"
check tools-skill "$(fm | grep -qx '  - Skill' && echo 1)"
for phrase in "travaille en parallèle" "orchestre la suite du projet" \
  "reprends les développements parallèles" "lance les prochaines tâches" \
  "organise les travaux indépendants" "continue l'orchestration" \
  "état des lieux des agents" "plusieurs agents" \
  "reprends là où nous en étions" "parallélise ce plan"; do
  check "trigger: $phrase" \
    "$(fm | tr -s ' \n' ' ' | grep -qF "$phrase" && echo 1)"
done

# ── one section and one table row per verb ────────────────────────────────
for v in plan start status resume pause review integrate cleanup; do
  check "section $v" "$(grep -qx "## $v" "$S/SKILL.md" && echo 1)"
  check "row $v" "$(grep -q "^| \`$v\` | " "$S/SKILL.md" && echo 1)"
done

# ── the user's rules ──────────────────────────────────────────────────────
M="$S/SKILL.md"
has flat-dispatch "$M" 'An agent never spawns another, never runs a workflow'
has one-orchestration "$M" '`orch claim` before any dispatch.'
has one-writer "$M" 'Only you write `.claude/tasks/orchestration.md`'
has facts "$M" 'on a check run on the recorded commit'
has stale-checks "$M" 'a new commit makes the earlier checks stale.'
has no-executor-merge "$M" 'No executor merges into it.'
has merge-on-go "$M" 'only for the branches the user named in their go.'
has never-deploy "$M" 'Never deploy.'
has main-on-develop "$M" '**The main checkout stays on develop**'
has refusal "$M" 'Nobody runs it in another form, you included.'
has no-relay "$M" 'An agent cannot check an approval you relay'
has no-polling "$M" '**No polling, no blind retry.**'
has isolation-of-block "$M" '**One blocked lot blocks only itself**'
has grouped "$M" 'Group the questions of all the lots'
has not-asked-again "$M" 'and is never asked again.'
has after-merge "$M" '**Written after the merge.**'
has real-data "$M" 'a real database, a secret, or another lot'
has ceilings "$M" '4 executors, 8 agents of all kinds, 1 heavy suite at a time.'
has ceilings-no-goal "$M" 'They are not goals: as many executors as there are'
has speed-on-request "$M" \
  'The user asks for parallel work in so many words → speed first'
has speed-no-agent "$M" 'Speed adds no agent: a lot gets those its workflow'
has new-step-runs "$M" 'A step the workflow gained since is run as written'
has ledger-whole-title "$M" 'a proof belongs to a step, not to a number'
has moved-step "$M" '`moved` too unless it writes outside the lot (`steps.md`)'
has moved-writes "$R/steps.md" \
  'unless it writes to develop, the main checkout or the registries'
has edit-new-line "$M" \
  'a step that only changed number or title gets a new ledger line'
has edit-after-merge "$M" 'is `central` and needs a row in `steps.md`'
has speed-memory "$M" 'up to the ceilings and to what the memory allows'
has agent-executor "$R/state-template.md" \
  '`agent` holds the executor only, never a challenger'
# rows and their cross-references name a step by title: numbers move
check refs-by-title "$(awk -F '|' \
  '$4 ~ /(feat|bugfix|hotfix|feature|project)\/[0-9]/ { n++ }
   END { exit n > 0 }' "$R/steps.md" && echo 1)"
has ready-held "$M" '`orch hold <worktree> <lot>`, so that the harness does not'
has data-first "$M" 'The data comes before the tidiness'
has single-owner "$M" 'has a single owner, or the lots run one after the other.'
has words-apart "$M" 'Never merge these words: developed'
has no-percentage "$M" 'No percentage.'
has plan-saved-early "$M" 'Write the state file now'
has plan-approved "$M" 'a plan without that line is not approved.'
has go-excludes-merge "$M" 'It does not cover any merge,'
has never-force "$M" 'show it, never force, never delete the folder by hand.'
has classic "$M" 'Going back to classic work'
has no-second-plan "$M" 'never a second plan.'
has question-kept "$M" \
  'No question a workflow requires is dropped or answered for the user.'
has answer-names-lot "$M" \
  'an answer that names no lot while several wait is asked again'
has deny-stays "$M" 'and never lifts a deny rule'
has step-blocks "$M" \
  'A step that cannot run blocks the lot; it is never skipped.'
has reread-workflow "$M" \
  'Read `~/.claude/skills/<workflow>/SKILL.md` again before the step.'
has reread-after-compaction "$M" 'After a compaction, or when the text'
has part-not-alone "$M" 'No part is ever merged into develop alone.'
has part-final-review "$M" 'the final whole-branch review (base START)'

# ── the workflows of a lot ────────────────────────────────────────────────
table="$(awk '/^## /{f=($0=="## The workflow of a lot")} f && /^\|/' "$M")"
for w in hotfix bugfix feat ship-feature; do
  check "workflow $w" \
    "$(printf '%s\n' "$table" | grep -qF "| \`$w\` |" && echo 1)"
done
missing=""; n=0
for w in $(printf '%s\n' "$table" | grep -oE '`[a-z0-9-]+` \|$' \
             | tr -d '`| '); do
  n=$((n+1))
  [ -f "$ROOT/skills/$w/SKILL.md" ] || missing="$missing $w"
done
check "workflows exist:$missing" \
  "$([ -z "$missing" ] && [ "$n" -gt 0 ] && echo 1)"

# ── the lot block carries its own bans ────────────────────────────────────
B="$R/lot-brief.md"
has brief-start "$B" 'gitflow.sh start <type> <slug> --at <START>'
has brief-read "$B" 'not already in your context, with the Read tool.'
has brief-no-merge "$B" \
  'No merge (except the one this brief orders), rebase, stash, push by hand,'
has brief-no-force "$B" 'branch deletion, forced operation or --no-verify.'
has brief-no-config "$B" 'No `git config`, not even to read it.'
has brief-git-here "$B" 'git aimed at <ROOT> is refused'
has sweeps-alone "$M" \
  '`guardrails` and `a11y` (they scan and fix the whole project'
has parts-clean-main "$M" 'the main checkout is clean again.'
has series-recorded "$R/integrate.md" \
  '`next: merge series <branches>, develop was <sha>'
has failed-back-on-branch "$R/integrate.md" \
  '`git checkout develop`, `git -C <worktree> switch <branch>`'
has overlap-assembly "$R/integrate.md" 'or says `BASE_MOVED` alone'
has series-line-goes "$R/integrate.md" \
  'or at once when the series stops before any merge'
has merge-rejected-line "$R/integrate.md" 'rejected findings of each lot that has any'
has off-branch-keeps "$R/resume.md" \
  'write its full commit id in the state file first'
has resume-series "$R/resume.md" 'then `integrate.md` from step 6 for those'
has resume-user-branch "$R/resume.md" \
  'the user works there → show it, move nothing'
has parts-merge-subshell "$M" '`( cd <worktree> && git merge --no-ff -q <part>'
has parts-worktrees-first "$M" 'their worktrees go first'
has classic-frees-branch "$M" 'free each branch, which its worktree still holds'
has review-knows-at "$B" 'It replaces any `git worktree add`'
has resume-own-changes "$R/resume.md" "the user's own work"
has resume-active-again "$R/resume.md" '`status: active` again'
has start-subshell "$B" '`( cd <it> && <command> )`'
has resume-no-cd "$R/resume.md" 'never with a `cd`: the session would stay there'
has shell-stays "$S/SKILL.md" "Your own shell never leaves the main checkout"
has brief-data "$B" 'No real data, production service, secret'
has brief-destructive "$B" 'No destructive tool'
has brief-refusal "$B" 'is reported with the rule that stopped it.'
has brief-shared "$B" 'Owned by another lot, never touched:'
has brief-docker "$B" 'no docker compose'
has brief-discard "$B" 'Discard nothing'
has brief-no-spawn "$B" 'Spawn no agent.'
has brief-ask-rule "$B" 'never replaced by an equivalent that no rule covers.'

# ── review, integration, resume ───────────────────────────────────────────
has review-commit "$B" \
  'A report that does not name the commit it judged is not a verdict.'
has review-criteria "$B" 'never change a criterion'
I="$R/integrate.md"
has assemble "$I" 'gitflow.sh assemble <branch>...'
has go-list "$I" 'The go covers this list only.'
has rollback "$I" 'rollback point'
has post-floor "$I" 'floor-guard.sh <develop before the series>'
has part-parent "$I" 'A part is never integrated alone: its parent is.'
has one-command-finish "$I" \
  '`git checkout -q <branch> && bash ~/.claude/lib/gitflow.sh finish`.'
has failed-back-to-develop "$I" \
  '| failed, no merge open | `git checkout develop`'
has snapshot-first "$R/resume.md" \
  'orchestration.sh snapshot <worktree> <lot>` first'
has no-auto-commit "$R/resume.md" 'Never an automatic commit'
has live-agent "$R/resume.md" 'leave the lot alone.'
has held-proves-nothing "$R/resume.md" 'HELD (your own lock proves nothing)'

# ── the texts outside the skill that it relies on ─────────────────────────
for w in ship-feature:5 init-project:8b; do
  f="$ROOT/skills/${w%:*}/SKILL.md"
  has "relay ${w%:*}" "$f" "Only when the user asks to parallelise this \
plan: instead of the branch above, load \`/orchestrate\` (its § Parts) with \
the contract and the approved plan."
  has "relay return ${w%:*}" "$f" "comes back here for STEP ${w#*:}."
done
for a in feater bugfixer hotfixer; do
  has "lot mode $a" "$ROOT/agents/$a.md" \
    '## LOT MODE — only when the brief carries `LOT:`'
  has "lot block $a" "$ROOT/agents/$a.md" \
    "The brief's lot block replaces the"
done
has bugfixer-no-stash "$ROOT/agents/bugfixer.md" 'Never `git stash`'

# ── run, never copied ─────────────────────────────────────────────────────
copied=""
for t in 'Max 3' plan-challenger challenge-plan.md contract-interview.md \
  verify-secure-loop.md FEAT-EXEC BUGFIX-EXEC HOTFIX-EXEC; do
  grep -rqF -- "$t" "$S" && copied="$copied $t"
done
check "no workflow copy:$copied" "$([ -z "$copied" ] && echo 1)"
refs="$(cd "$R" && printf '%s ' *)"
check "references set: $refs" "$([ "$refs" = \
  "integrate.md lot-brief.md resume.md state-template.md steps.md " ] \
  && echo 1)"

# ── everything named exists ───────────────────────────────────────────────
DOCS=("$M" "$R"/*.md)
missing=""
# shellcheck disable=SC2013  # one word per line, no blank inside
for f in $(grep -ohE '(~|\$HOME)/\.claude/lib/[a-z0-9.-]+\.(sh|md)' \
             "${DOCS[@]}" | sed 's|.*/lib/|lib/|' | sort -u); do
  [ -f "$ROOT/$f" ] || missing="$missing $f"
done
check "libs exist:$missing" "$([ -z "$missing" ] && echo 1)"
missing=""
# shellcheck disable=SC2013  # one word per line, no blank inside
for f in $(grep -ohE 'references/[a-z-]+\.md' "$M" | sort -u); do
  [ -f "$S/$f" ] || missing="$missing $f"
done
check "references exist:$missing" "$([ -z "$missing" ] && echo 1)"
missing=""
for a in feater verifier security-auditor; do
  cat "${DOCS[@]}" | grep -qwF "$a" && [ -f "$ROOT/agents/$a.md" ] \
    || missing="$missing $a"
done
check "agents exist:$missing" "$([ -z "$missing" ] && echo 1)"
missing=""
# shellcheck disable=SC2013  # one word per line, no blank inside
for v in $(grep -ohE '(`orch|orchestration\.sh) [a-z]+' "${DOCS[@]}" \
             | awk '{print $NF}' | sort -u); do
  grep -qE "^ +$v\)" "$ROOT/lib/orchestration.sh" 2>/dev/null \
    || missing="$missing $v"
done
check "state verbs exist:$missing" "$([ -z "$missing" ] && echo 1)"
missing=""
# shellcheck disable=SC2013  # one word per line, no blank inside
for v in $(grep -ohE 'gitflow\.sh [a-z-]+' "${DOCS[@]}" \
             | awk '{print $NF}' | sort -u); do
  grep -qE "^ +$v\)" "$ROOT/lib/gitflow.sh" || missing="$missing $v"
done
check "gitflow verbs exist:$missing" "$([ -z "$missing" ] && echo 1)"
check routing-row "$(python3 -I -c "import json,sys
skills = json.load(open(sys.argv[1]))['skills']
sys.exit(skills.get('orchestrate') != 'orchestrate')" \
  "$ROOT/mods/model-router/routing.json" && echo 1)"

# ── the template is a state file the script reads without a gap ───────────
d="$WORK/repo"
git init -q -b main "$d"
git -C "$d" config user.email t@t; git -C "$d" config user.name t
git -C "$d" config core.hooksPath /dev/null
git -C "$d" commit -q --allow-empty -m base
git -C "$d" checkout -q -b develop
mkdir -p "$d/.claude/tasks"
awk '/^```markdown$/{p=1; next} /^```$/{p=0} p' "$R/state-template.md" \
  > "$d/.claude/tasks/orchestration.md"
out="$(cd "$d" && bash "$ROOT/lib/orchestration.sh" check 2>&1)"; rc=$?
[ "$rc" -eq 0 ] || printf '%s\n' "$out" | tail -5
check template-reads "$([ "$rc" -eq 0 ] && echo 1)"

echo "PASS=$pass FAIL=$fail"
[ "$fail" -eq 0 ]
