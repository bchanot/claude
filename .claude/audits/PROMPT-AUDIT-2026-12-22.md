# Prompt audit: claude-config, target Opus 5.6 (2026-12-22)

## Assumptions

- **Project root.** `/home/bchanot/Documents/claude`. `~/.claude/{CLAUDE.md,rules,agents,skills}` are symlinks into it, so they were audited at their project paths. **Every edit below affects all projects.**
- **Target model.** `claude-opus-5-6`, the model running this session. Agents pinned `sonnet` are judged against Sonnet 5.6, `haiku` against Haiku 5.5.
- **Baseline.** `PROMPT-AUDIT-2026-12-01.md` audited the same files against Opus 5.5 and its High/Medium fixes were applied in 2c22a73. This audit ran the pattern searches over every own file, read every line written since 2 December, and applied the rules specific to 5.6. It did not re-read every unchanged file end to end.
- **Inventory.** Project `CLAUDE.md`, `CLAUDE.global.md`, 10 files in `rules/`, 4 in `.claude/rules/`, 23 own agents, own skills and pack skills (95 tracked Markdown files, test fixtures and `agents/resources/` included). No `commands/`, `output-styles/`, `CLAUDE.local.md`, managed-policy file or session memory directory.
- **Signal search only, no edits proposed.** `skills/synced/` (from the claude.ai account), `skills/graphify`, `skills/find-docs`, `agents/impeccable-*`, and the plugin cache.
- **Not read.** Skills reached through a symbolic link: the vendored superpowers skills, `darwin-skill`, `chrome-extensions`, the gstack packs, all of pack-scroll3d and all of pack-design except `site-motion`. Also `skills-external/gstack/{CLAUDE,AGENTS}.md`. Exception: the `effort:` line of some linked skills was read, and F1 quotes it.
- **Outside the requested scope.** `lib/*.md`, although the skills load it. It was only checked for section names and hardcoded model ids (none found in the five routing files).
- **Departure from the guide.** Besides its git commands, `git ls-files`, `git check-ignore` and `git status` were run to build the file list and check the working tree.
- .env files, credential files, private keys, and a coding agent's settings and MCP files are outside this audit, so a prompt or model ID kept in one may not have been checked.

## Summary

The configuration fits Opus 5.6. No own file names a retired model, asks for step-by-step thinking, or suppresses progress updates, and the caveman rule is already limited to the memory registries, the case 5.6 handles safely. **None of the five proposed edits is specific to 5.6**: they are leftovers on older lines. What 5.6 changes is in flags F1, F3 and F4.

1. **Effort levels were never re-measured for 5.6.** This matters most and is not a text edit. All 7 own Opus agents and 9 own skills (12 with the vendored ones) are set to `xhigh`. The migration guide says to start at `medium` and to test, because a level does not mean the same amount of thinking as on 5.5.
2. **Delegation and review gates were designed on earlier models (F3).** The guide names standing delegation rules as something to re-test on 5.6. Yours are deliberate, so they are flagged, not rewritten.
3. **Sub-agents have run without their advisor call since the 5.6 switch (F4).**

| Group | Findings | Notes |
|---|---|---|
| G1 dated text | 3 edits, 3 flags | F1, F3, F4 |
| G2 brittle config | 2 edits, 1 flag, 3 carried-over flags | F2 |
| G3 tool descriptions | 0 | |
| G4 request config | not applicable | Sub-agent roster: no redundant pair |

This audit did not run your code or prompts, so it has not measured what any change does on your project. Test each change before you rely on it.

## Findings with an edit (all medium confidence)

| Id | Location | Evidence | Pattern | Why | Action |
|---|---|---|---|---|---|
| E1 | `CLAUDE.global.md:49` | "Non-trivial change: ask "more elegant solution exists?"" | 1c, strategy coaching | It tells the model how to deliberate, not what the result must satisfy. The requirement is the next sentence ("no over-engineering"), and the ladder at lines 26-29 already covers the choice of approach. The weakest of the five. | rewrite |
| E2 | `agents/status-reporter.md:164` | "Keep output under 40 lines." | 1f, numeric ceiling | The agent runs on Haiku 5.5. The template above the line already fixes the content, and with many plugins or blockers a line cap can only be met by dropping facts. | rewrite |
| E3 | `agents/validator-analyzer.md:458` | "Max 600 lines." | 1f, numeric ceiling | Same clamp that the previous audit removed from `/harden` and `/onboard`. `skills/onboard/SKILL.md:908` ("max 800 lignes") is not the same case: it says to split a file, never to cut content. | remove |
| E4 | `skills/bugfix/SKILL.md:230,236` | "amend last" offered on every run | G2, conflict with the auto-push rule in `CLAUDE.global.md` | Outside manual-push mode each commit is pushed as it lands, so the option's own condition ("unpushed") is almost never met, and amending would need a force push, which is denied. | rewrite |
| E5 | `skills/prune-memory/SKILL.md:447-455` | "## TDD note (skill itself)" | G2, history narrative | Authoring history loaded on every run. The same section was removed from three other skills on 1 December. It is the skill text's only pointer to its tests, but `Makefile:31` runs them without it and no test reads the section. | remove |

## Flags, no edit proposed

**New or specific to 5.6**

- **F1, effort (1b, configuration).** `effort: xhigh` on `analyzer`, `geo-analyzer`, `plan-challenger`, `plugin-advisor`, `security-auditor`, `seo-analyzer`, `verifier`, and on the skills `analyze`, `audit-delta`, `client-handover`, `code-clean`, `deploy`, `init-project`, `onboard`, `ship-feature`, `tour` (own) plus `brainstorming`, `writing-plans`, `requesting-code-review` (vendored). No new value is proposed without a measurement. The model-router phase table sets effort too (`plan` gave `xhigh` in this session), so measure both together. This is the open TODO item "Model generation 5.6 follow-up".
- **F2, `CLAUDE.global.md:92-97` (G2, Blanket approval requirements).** "A choice visible in the result (placement, wording, order, behavior) … → ask" covers a category, not named actions. This is not a 5.6 matter. You set it on purpose, and BDR-091 lists chattiness as its watched risk. A narrower form, if you find it asks too much: ask when the possible answers would lead to materially different work, otherwise choose and say which choice was made. Public names and scope would stay as they are.
- **F3, delegation and review gates (1d, standing delegation mandates).**
  - `CLAUDE.global.md:72-75` ("always dispatch as written, even small") and `feat:294`, `bugfix:320`, `hotfix:266` ("execution NEVER stays in it"). The model-router guard only stops code written outside a skill run. Once a skill is loaded, dispatching the executor rests on prose alone. The cost is one sub-agent start-up and re-read per run, even for a two-line fix. The gain is Sonnet-priced execution. BDR-066 chose this trade, so measure it before changing it, starting with `/hotfix`.
  - The verifier, the three plan challengers and the Opus review are gates you set up, so they stay. Worth measuring for each: how often it finds something the earlier step missed.
  - The security auditor is a safety control and is not up for removal.
- **F4, advisor in sub-agents.** `CLAUDE.global.md:88-91` asks `analyzer`, `plan-challenger`, `verifier` and the Opus review for one advisor call. Since the 5.6 switch, the sub-agents of the last run reported the tool absent. The instruction handles that case, so nothing breaks, but those verdicts run without the second opinion. The API accepts an Opus 5.6 advisor for an Opus 5.6 executor, so the pairing itself does not explain it.

**Caveman rule, checked and kept.** `CLAUDE.global.md:147` and its repeats in the skills cover registry entries only, and `rules/writing-style.md` and `/capitalize` both exclude everything else. Opus 5.6 applies such a rule more literally than 5.5, so new entries may come out more clipped. If they become hard to read back, loosen the rule there.

**Still open from 1 December (rechecked in the files)**

- `skills/onboard/SKILL.md:679, 725, 769` pass `--audit-only`, `--lighthouse` and `--axe`. The previous audit found that the target skills define none of them. Those skills sit behind symbolic links and were not reopened. Fixing it means choosing a tool.
- `skills/commit-change/SKILL.md:59` says pending code never lands on `chore/*`, while `skills/refactor/SKILL.md:14` and `CLAUDE.global.md` put `/refactor` on `chore`. Aligning them loosens a prohibition, so it is your decision.
- Five agents (`seo-analyzer`, `geo-analyzer`, `client-handover-writer`, `doc-syncer`, `validator-analyzer`) read `$ARGUMENTS`. Whether Claude Code substitutes it in an agent body is still untested.
- The other low items of the previous report were not rechecked.

**Third-party text.** The only marked signals are capitals in `example-skills` (`algorithmic-art` 12 lines, `canvas-design` 10). Nothing to edit here.

## Proposed diff

Applied 2026-12-22 on `chore/audit-5-6-followup` after the user's go. Every hunk affects all projects.

```diff
# E1 CLAUDE.global.md:49-50
-- Non-trivial change: ask "more elegant solution exists?"
-  Hacky fix → rebuild clean, no over-engineering.
+- Hacky fix → rebuild clean, no over-engineering.
```
```diff
# E2 agents/status-reporter.md:164
-- Keep output under 40 lines.
+- Print the template only: one line per field or item, no commentary.
```
```diff
# E3 agents/validator-analyzer.md:458
-Max 600 lines. Cite file:line or tool output for every finding.
+Cite file:line or tool output for every finding.
```
```diff
# E4 skills/bugfix/SKILL.md:230, 236
-   Commit now? (yes / edit message / skip / amend last)
+   Commit now? (yes / edit message / skip)
-   - `amend last` → the fix should fold into the previous commit (use only when prior commit is unpushed).
+   - Add `amend last` (fold the fix into the previous commit) to the choices
+     only when that commit is unpushed, which means manual-push mode.
```
```text
# E5 skills/prune-memory/SKILL.md:447-455
delete the section "## TDD note (skill itself)" through its last line
```

## Checks to run after applying

- `make test` (the doctrine-citers and routing suites read several of these files).
- For F1, `lib/effort-audit.py` on real sessions, then one level change at a time.
