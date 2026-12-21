# CONTRACT — pipeline-speed
- date: 2026-12-21 | flow: ship-feature | branch: feature/pipeline-speed
- run-base: 4517a382c781d052afc6a375904407412e4b3b88
- status: active

## REQUEST (verbatim — IMMUTABLE)
v2 et v3 et v4 + les faire en sorte de plus attendre les limite sans rien rendre, il faut rendre. et si ca rendra rien alors on coupe directe si inutile. Ne plus faire d'etapes inutiles tout simplement. et pour les permission, faire en sorte de les retirer deja dans claude et la config global, et faire en sorte de ne plus les remettre par defaut. donne moi quoi enlever. sinon fais p1 p2 et p3 aussi

(AskUserQuestion answers, same turn: advisor = "Security seulement (Recommandé)"; extract-guard = "Lire les chemins temp (Recommandé)"; template = "Règle + template (Recommandé)".)

## CLARIFICATIONS
Q: Scope of this run? / A: the speed part only: V2 (verifier, security-auditor and the ship-feature opus code review in parallel on the first pass), V3 (confirmation challenger reads only the changed sections; challengers get a file list and a reading budget), V4 (implementers run their task's suite, the full suite once at the end), advisor (no more waits that end in a timeout with nothing returned: challengers call it before their context grows, skip it past the budget; removed from security-auditor only, kept for verifier). Permissions (template, rule) and extract-guard are separate runs (/feat, /bugfix). Effort levels and model routing stay out (user, earlier turn).
Q: What is measured? / A: 7 days to 2026-12-21: 19 of 19 sub-agent advisor timeouts (execution_time_exceeded, ~360 s, nothing returned) were plan-challengers; 1 of 266 calls with under 150k tokens of context before the call, 12 of 19 from 250k. security-auditor 62 of 69 calls "no change"; verifier 62 of 75 "no change", 13 changed a verdict row. Nothing client-side aborts an advisor call in flight: the only lever is not starting the calls that will time out.
Q: Opus review after a fix, when it was green on the first pass? / A: re-runs only when it was red on the first pass. [gated 2026-12-21]
Q: /init-project (twin)? / A: follows: gates, STEP 10 review, plan task suite, implementer briefs. [gated 2026-12-21]
Q: Plugin gate deltas (disable 6 packs here)? / A: declined, profile full kept. [gated 2026-12-21]
Q: Spec docs/superpowers/specs/2026-12-21-pipeline-speed-design.md? / A: approved by the user with the answers above; V4 rides the orchestrator briefs, the vendored skills (subagent-driven-development, writing-plans) are not edited (BDR-104, BDR-106). Criterion 8 and FILE SCOPE amended to match. [gated 2026-12-21]

Q: Challenger BUDGET value? / A: 20 tool calls (user at the STEP 3 gate, after 2 timeouts today at 20 and 28 calls; history 314 calls, 37 timeouts, 1 before the 20th, 3 before the 30th). [gated 2026-12-21]
Q: Gate order at this run's own STEP 5? / A: old sequential order (verifier, then security, then opus review); the new rule does not judge its own diff. [gated 2026-12-21]
Q: Plan approved? / A: yes, execute (STEP 3 gate). [gated 2026-12-21]

## ACCEPTANCE CRITERIA
1. lib/verify-secure-loop.md: once GATE 0 is MET on the first pass, GATE 1 (verifier) and GATE 2 (security-auditor) are dispatched together on the same diff; every re-loop after a fix still replays GATE 0 → GATE 1 → GATE 2 in that order (Order invariant kept for re-loops).
2. skills/ship-feature/SKILL.md: on the first pass the verifier, the security-auditor and the STEP 6 opus code review are dispatched together on the same branch diff; a failure in any of them goes through the existing fix and re-loop rules.
3. [gated 2026-12-21, amended to the approved spec] lib/challenge-plan.md: the confirmation challenger is briefed with PLAN plus a CHANGED list of the revised sections (headings or step labels, removed ones marked), and reads those first.
4. lib/challenge-plan.md: every challenger brief carries the list of files to read and a reading budget; the budget value is defined in exactly one lib file and every other mention cites that file.
5. agents/plan-challenger.md: the challenger makes its one advisor call before passing its reading budget; past the budget it makes no call and its report says `ADVISOR: not called (budget)`.
6. agents/security-auditor.md makes no advisor call and carries no ADVISOR output line; agents/verifier.md keeps its call; lib/effort-shift.md § Advisor and CLAUDE.global.md name the same set of sub-agents that call the advisor.
7. CLAUDE.global.md stays at or under 320 lines (BDR-062).
   CHECK: n=$(wc -l < CLAUDE.global.md); [ "$n" -le 320 ] && echo C7-OK
   EXPECT: C7-OK
   EVIDENCE: MET exit=0 marker-found :: C7-OK
8. [gated 2026-12-21, amended: vendored files untouched; amended after the STEP 6 review, user at the GATE 1 escalation] skills/ship-feature/SKILL.md and skills/init-project/SKILL.md: the plan step makes every task name its suite; every implementer and fix-round brief names the suites to run and says to run only those, never the full suite (exceptions in criterion 15); the full suite runs at the gate step, in GATE 0 (the contract's suite criterion); skills/subagent-driven-development/ and skills/writing-plans/ are unchanged.
11. [gated 2026-12-21] skills/init-project/SKILL.md carries the same first-pass rule as ship-feature: GATE 1, GATE 2 and its STEP 10 opus review in one message; after a fix the review re-runs only when it was red on the first pass (same rule in ship-feature STEP 6).
12. [gated 2026-12-21] skills/feat, bugfix, guardrails and a11y, agents/verifier.md and agents/security-auditor.md restate the first-pass rule where they restate the gate order; /hotfix is unchanged; README.md and USAGE.md list the same advisor callers as CLAUDE.global.md.
13. [gated 2026-12-21] lib/verify-secure-loop.md § FIRST PASS: first-pass verdicts are read together (the per-gate bullets route re-loops only); human-routed verdicts (ABANDONED, UNVERIFIABLE-only) are handled first; an out-of-scope file's removal rides the fix dispatch and only a dev justification goes to the human micro-gate [amended after the STEP 6 review, user at the GATE 1 escalation]; the one fix dispatch carries only dev-fixable reds; a structural failure of any first-pass member re-dispatches only that member; GATE 0 ran the suite, the review and the auditor run none in the pass.
14. [gated 2026-12-21] lib/challenge-plan.md § BUDGET holds 20 (user choice at the STEP 3 gate); agents/plan-challenger.md falls back to § BUDGET when the brief carries none; hooks/subagent-advisor.sh carries the budget exit ("past a stated budget → no call").
15. [gated 2026-12-21] skills/ship-feature and init-project: a task naming no suite, and a fix round for a red suite criterion, run the full suite [amended after the STEP 6 review, user at the GATE 1 escalation]; any other branch-wide fix round runs the suites of the tasks its reds touch; the review's findings are triaged per STEP 6/10 before "all green".
9. Every new or changed doctrine sentence above has its own lock in lib/tests that fails when the sentence is removed (LRN-312), and no removed sentence keeps a stale lock or citer.
10. The full suite is green.
    CHECK: f=$(mktemp); make test > "$f" 2>&1; r=$(tail -1 "$f"); rm -f "$f"; [ "$r" = "all suites green" ] && echo C10-OK
    EXPECT: C10-OK
    EVIDENCE: MET exit=0 marker-found :: C10-OK

## FILE SCOPE
lib/verify-secure-loop.md, lib/challenge-plan.md, lib/effort-shift.md, agents/verifier.md, agents/security-auditor.md, agents/plan-challenger.md, skills/{ship-feature,init-project,feat,bugfix,guardrails,a11y}/SKILL.md, CLAUDE.global.md, README.md, USAGE.md, hooks/subagent-advisor.sh, lib/tests/ (locks), .claude/tasks/TODO.md (run queue lines, [gated 2026-12-21]: user authorized after GATE 1 ECARTS). docs/superpowers/specs/2026-12-21-pipeline-speed-design.md (the approved spec, run artifact purged at finish; [gated 2026-12-21]: user authorized after the second GATE 1 ECARTS). [gated 2026-12-21: vendored skills removed, citers and the advisor hook added]
