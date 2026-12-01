# Prompt audit: claude-config (2026-12-01)

## Assumptions

- **Scope.** Covers the project `CLAUDE.md` and `CLAUDE.global.md` (= `~/.claude/CLAUDE.md`), `rules/*.md`, `.claude/rules/*.md`, 34 own-authored `skills/*/SKILL.md` plus 4 pack skills, and the 27 agent definitions in `agents/*.md`. The 8 `agents/resources/` files were read only to check facts. `~/.claude/{skills,agents,rules,CLAUDE.md}` are symlinks into this repo, so **every edit proposed below affects all projects**.
- **Skipped.** `skills/darwin-skill` (a symlink to `~/.agents`, outside the project) and `skills/synced/` (no SKILL.md).
- **No such file.** There is no `commands/`, `output-styles/`, `AGENTS.md` or managed-policy `CLAUDE.md`, and no ancestor `CLAUDE.md`.
- **Reported only, never edited:**
  - Vendored files: `skills-external/*`, `skills/gstack/{CLAUDE,AGENTS}.md`, `skills/graphify` (machine-owned), `skills/find-docs` (ctx7-managed), and `agents/impeccable-*` (installed by npx).
  - Plugin skills: `anthropic-agent-skills/example-skills` and `pr-review-toolkit`.
- **Not read.** Settings files, `.env`, `.mcp.json` and `~/.claude.json` were left unread.
- **Target model.** Claude Opus 5.5. Agents pinned `sonnet` are audited against Sonnet 5.5, and `haiku` against Haiku 5.5. The skills' `effort:` frontmatter counts as configuration.
- **Verification.** Nothing was run. I re-checked these findings myself: D1, D2, D3, D6, D11, D12, D13, D43, D46, the LRN-032 claim and the `$ARGUMENTS` usage. The rest rest on the five reviewers' reads of the files. I grepped every removed string against `lib/`, `hooks/`, `mods/` and the root scripts. Vendored and plugin files, including the nested `skills/gstack/CLAUDE.md`, got a signal grep, not a full read.

## Summary

Three problems matter most: commands and flags that don't exist, files that contradict themselves, and history stored in instruction text.

1. **Commands and flags that do not exist.**
   - `/onboard` calls `cso` with flags it doesn't define (`--report-only --output --archetype --context-file`, and a bare `comprehensive`).
   - It also calls `browse --lighthouse/--axe` and `design-review --audit-only`, and points at a file nothing writes (`.onboard-audit/archetype-warnings.md`).
   - validator-analyzer's axe tags (`wcag2a,wcag2aa`) skip the WCAG 2.1 rules it claims to audit.
2. **Contradictions inside a single file.**
   - code-cleaner forbids writing `.claude/**` but is told to append to `.claude/audits/BUGS-FOUND.md`.
   - seo-analyzer says "LOCAL skips 3-7", but STEP 5 is `[both]`.
   - GEO.md uses §13/§14 where SEO.md uses §14/§15.
   - doc-syncer says "14 sections", but the template has 15.
   - client-handover-writer cites a "STEP 0" that doesn't exist.
3. **History stored in instruction text.** Dated "TDD note" sections (capitalize, tour, audit-delta, deploy) and incident stories load on every run and change no behavior. So does migration-relative phrasing ("now", "legacy", "used to", "moved here from"). One case reaches a client deliverable: handover-doc-writer has the client document say sections "ont été déplacés".

Counts:

| Group | Count | Notes |
|---|---|---|
| G1 (dated text) | 9 | Mostly 1d migration-relative phrasing, plus 1f line caps and 1b hand arithmetic |
| G2 (brittle config) | ~45 | Stale facts, contradictions, history |
| G3 (tool descriptions) | 0 | |
| G4 (request config) | not applicable | No request-building code |

The G4 sub-agent roster check is clean. feater, bugfixer and hotfixer differ in input contract, gates and tests, so they are not redundant.

---

## Findings, highest confidence first

### High

| Location | Evidence | Pattern | Why | Action |
|---|---|---|---|---|
| skills/onboard/SKILL.md:433-435 | `Skill(skill="cso", args="comprehensive --report-only --output … --archetype … --context-file …")` | G2 volatile specifics | cso defines only `--comprehensive` (pack-gstack-dev/skills/cso/SKILL.md:802-816). The other flags don't exist. | rewrite (D1) |
| skills/onboard/SKILL.md:674 | `.onboard-audit/archetype-warnings.md` | G2 dangling path | Nothing writes this file. The warning lives in `lib/project-archetypes/<name>.md`. | rewrite (D2) |
| skills/onboard/SKILL.md:680-683, 727-729, 770-776 | `browse --lighthouse`, `--axe`, `design-review --audit-only` | G2 volatile specifics | None of these flags exist. Fixing it means choosing a tool (lighthouse or axe CLI, or the static fallback only). | flag (your call) |
| agents/code-cleaner.md:47-48 vs 63-65 | append to `.claude/audits/BUGS-FOUND.md` vs "FORBIDDEN: … editing `.claude/**`" | G2 within-file contradiction | `/code-clean` expects the write (SKILL.md:11, 210, 229). | rewrite (D3) |
| agents/seo-analyzer.md:1457 | "LOCAL skips STEPs 3-7" | G2 contradiction | STEP 5 is `[both]` (:509), and collect mode runs STEPs 0-5. | rewrite (D6) |
| agents/geo-analyzer.md:239 | "STEPs 7-8 degrade to code-only" | G2 stale reference | STEP 8 is `[both]`. The WebSearch steps are 7 and 9. | rewrite (D7) |
| agents/geo-analyzer.md:240, 500, 524, 638 vs 1006-1007 | "gaps flagged in §14", "Report them in §14" vs `## 13. Annexe` / `## 14. Log` | G2 contradiction | Four citations send annex content to §14, which is the change log in GEO.md. Fixing the citations avoids renumbering headings. | rewrite (D8) |
| agents/geo-analyzer.md:71-77 | worked example: "QAPage missing on FAQ pages" | 1c example + G2 conflict | The file's own rule (:397, :427) is FAQPage for /faq. The model copies examples. | rewrite (D9) |
| agents/geo-analyzer.md:688-768 | weighted /20 per axis and projections computed by hand | 1b arithmetic rubric | seo-analyzer already sends scoring to `fetch.sh score` ("same findings in, same score out"). `/client-handover` gates on both scores at 17/20. | move to `lib/seo-data/score.py`. No prompt hunk until the code exists. |
| agents/handover-doc-writer.md:200-202, 214-215, 232 | `[§5.1](#51-choix-…)`, `[§6](#6-annexe-…)`, "§6.9 calendar" | G2 stale fact | The structure is now §6.1 and §7. The example teaches anchors that the STEP 16 gate (:776) later rejects. | rewrite (D10) |
| agents/client-handover-writer.md:1137 | "(STEP 0 flag parse)" | G2 stale reference | There is no STEP 0. Flags are parsed in `## REQUEST` (:83). | rewrite (D11) |
| agents/doc-syncer.md:401, 409, 594, 887 | "14 sections"; ":401 surface missing" vs ":594 only if 3+ missing" | G2 contradiction | The template has 15 `##` sections (verified). The two thresholds disagree. | rewrite (D12). The hunk keeps the 3+ threshold. |
| skills/gitflow/SKILL.md:31 | "chore = memory/doc maintenance" | G2 contradiction with CLAUDE.global.md:172-173 | The global line is newer (d82c06f, 2026-09-24) and broader: cleanup, `/refactor`, `/tour` fixes. | rewrite (D13) |

### Medium

The always-loaded files (CLAUDE.global.md, rules/) have no Medium or High finding. Three Low items are listed under flags.

| Location | Evidence | Pattern | Why | Action |
|---|---|---|---|---|
| agents/validator-analyzer.md:284, 308 | `--tags wcag2a,wcag2aa` | G2 volatile fact | These tags select WCAG 2.0 rules only. The 2.1 rules are `wcag21a` and `wcag21aa`. This comes from axe's tag scheme, not from the repo. | rewrite (D5) |

**Skills: history and migration-relative phrasing**

| Location | Evidence | Why | Action |
|---|---|---|---|
| capitalize:454-458 | "STEP 3 gate STOP has never been exercised in test … currently unverified" | Stale: 14 real capitalize/close commits exist since. Keep the halt rule. | rewrite (D17) |
| capitalize:471-491, tour:341-365, audit-delta:333-345 | `## TDD note … 2026-06-19` and similar | Dated RED/GREEN logs. Their counters already sit in Rules, Common mistakes and Red flags. | remove (D18-D20) |
| deploy:514-531 | `## Note on this skill (authoring)` … "RED/GREEN tested on 2026-09-17" | Authoring provenance loaded on every /deploy run. | remove (D21) |
| deploy:331-332 | "(observed live — a checklist printed above an AskUserQuestion was invisible…)" | The reason is already stated in the clause before it. | rewrite (D22) |
| capitalize:149-150, close:36-38 | "difference from / upgrade over the legacy `/close`" | Diff against a version the model never saw. | remove (D23, D24) |
| capitalize:288-290 | "This closes a wiring gap … (BDR-037)" | Archaeology. | rewrite (D25) |
| tour:178-179, feat:205-206 | "which is now a fix executor", "it is now a propose/apply executor" | 1d "now". | rewrite (D26, D27) |
| init-project:105-107, 273-275, 353 | "plus jamais inline", "previously lacked", "(moved here from post-FINISH)" | 1d. D29 needs `lib/tests/loops-heavy.test.sh:41` (which asserts "previously lacked") updated in the same commit. | rewrite (D28-D30) |
| ship-feature:258-259 | "This replaces the old informal 'analyze for regressions'" | 1d. | rewrite (D31) |
| commit-change:26-27 | "gates that used to live inside the subagent" | 1d. | rewrite (D32) |
| code-clean:39-40, 215 | "unchanged across both halves", "has never auto-committed" | 1d. | rewrite (D33) |
| client-handover:67 | "All previous flags still supported" | 1d. | rewrite (D34) |
| prune-memory:441-442 | "No hard delete in v1 … may arrive in v2" | Speculative versions dilute a firm rule. | rewrite (D35) |
| onboard:174-176 | "(sous-chantier B) — pas faite ici" | Points at a plan the model never sees. | rewrite (D36) |
| seo:178-180, 202-203, 235, 282-284, 360, 423 | "see LRN-032 zenquality …", "LRN-025/026: the 2026-05-06 Sorank pass", "Option B resolution (chosen by user)" | Incident stories and IDs from *another project's* registry (zenquality). They can't resolve from any other repo. The rule text sits beside them. | rewrite or remove (D38-D41) |

**Skills: other**

| Location | Evidence | Pattern | Why | Action |
|---|---|---|---|---|
| audit-delta:286-289 | "against those norms. This repo's: ≤25 logic lines…" | G2 contradiction | The skill runs in every project, where "this repo" is wrong. Global CLAUDE.md:7 says repo instructions override. | rewrite (D43) |
| audit-delta:220-221 | "this repo's Health Stack: `shellcheck *.sh hooks/*.sh lib/*.sh`" | G2 volatile | claude-config's own command, inside a skill that runs everywhere. | rewrite (D44) |
| init-project:34-36, 112-113 | "liveness ping every ~30 s", "THIS loop's job while waiting" | 1f fixed cadence + impossible instruction | The model can't time 30 s, and a foreground Agent dispatch blocks the loop. | rewrite and remove (D45, D46) |
| onboard (9 sites), harden:457 | "Max 500 lignes." / "Max 600 lines." | 1f numeric ceilings | 1f removes clamps even when they come with a reason. "Cite file:line, evidence first" carries the goal. | rewrite (D47) |
| onboard:1065 | "NO skipping STEP 0, 1, 2 — ils sont obligatoires" | 1a, no reason | | rewrite (D48) |
| refactor:33 | "🔴 **No-tests gate**" | 1a | The alarm glyph adds nothing to a gate whose reason is already given. | rewrite (D49) |

**Agents**

| Location | Evidence | Pattern | Why | Action |
|---|---|---|---|---|
| validator-analyzer.md:116-117 | "MUST go through `fetch_validate` … replace the inline `curl` lines" | 1d patch accretion | The file tells the model to rewrite its own snippets, and shell functions don't persist between Bash calls. | rewrite (D50) |
| validator-analyzer.md:40-43 | "Standalone invocation … ask ONCE" | G2 tool contract | A dispatched subagent can't ask. | rewrite (D51) |
| validator-analyzer.md:500 | "**Do NOT apply any Edit/Write.**" | G2 contradiction | STEP 4 writes VALIDATE.md. | rewrite (D52) |
| release-executor.md:51-55 | "never let a release proceed on red" vs "a failing suite is still `STATUS: DONE`" | G2 contradiction | The two halves conflict. | rewrite (D53) |
| code-cleaner.md:42-43 | "the refactor finally runs on sonnet (the refactorer pin was inert under the old inline-load…)" | 1d | | remove (D54) |
| commit-changer.md:15-18 | "> MODEL (BDR-077): …" | G2 maintainer note | The agent doesn't choose its model. `lib/tests/model-routing.test.sh` still passes without it, since `MODE: propose` appears 5 times. | remove (D55) |
| plan-challenger.md:123-130 | "MODEL (BDR-076, supersedes the BDR-066 inherit)…" | G2 history | | rewrite (D56) |
| plugin-advisor.md:168 | "covers the gap where lightweight skills previously had…" | 1d | | rewrite (D57) |
| status-reporter.md:32 | "Check `~/.claude.json` for active MCP servers." | G1d unenforced + secret exposure | No output field uses it, and the file can hold MCP tokens. | remove (D58) |
| status-reporter.md:97-100 | "`.gsd/ROADMAP.md` no longer exists (state moved to…)" | 1d | | rewrite (D59) |
| analyzer.md:3 | "Use proactively before any refactoring, design, or implementation." | G2 conflict with CLAUDE.global.md:69-70 | An opus trigger on *any* change, older than the global "sizeable tracks only" rule. Trigger text may stay urgent, but not in conflict. | rewrite (D60) |
| analyzer.md:123-127 | "ask user to confirm…" | G2 tool contract | It can't ask when dispatched (/ship-feature, /onboard). | rewrite (D61) |
| refactorer.md:96-162 | Worked Examples 1-2 (split, rename) | 1c examples of judgment the model owns | Example 1's own counts are wrong (12 lines, not 32). The counter-example stays. | remove (D62) |
| feater.md:66 (sonnet) | "Do not stop at the first version that runs." | 1a, named Sonnet 5.5 fossil | | remove (D63) |
| scaffolder.md:60 | `.eslintrc` | G2 volatile | ESLint 9 uses flat config. | rewrite (D64) |
| geo-analyzer.md:63-69 | example "[HIGH] llms.txt … Anthropic / Perplexity rely on llms.txt" | 1c + G2 conflict | Contradicts the file's own "hedge, not guaranteed win" (:337, :1072). | rewrite (D65) |
| geo-analyzer.md:658, 663-666, 678 | "brand mentioned in AI-generated summary (Google AI Overview)?" | G2 tool claim | WebSearch returns ranked results, not AIO text. | rewrite (D66) |
| geo-analyzer.md:22-28 | "[UNVERIFIED — 2026-07-16] AI Overviews trigger on ~48%…" | G2 volatile | The file itself says it doesn't need the numbers. | remove (D67) |
| geo-analyzer.md:477, 836-838, 1098-1101 | "nothing did", "removes the old … branch", "the 2026-07-16 audit found" | 1d / history | | remove (D68) |
| seo-analyzer.md:337-342, 953-956, 1021-1040 | "VSI line lived here until 2026-07-16", "Until now every axis was felt", "B1 killed, 2026-07-17 … 17.3 GB" | history | Keep each conclusion in one line. | rewrite (D69-D71) |
| seo-analyzer.md:1065-1067 | "Projected global — same weighted formula" | 1b arithmetic | The scoring engine exists. | rewrite (D72) |
| seo-analyzer.md:733-748 | pillar/cluster tutorial, "2024+ Helpful Content" | G2 verbose | Generic SEO knowledge. Only the "Flag:" list is contract. | rewrite (D73) |
| handover-doc-writer.md:217-227 | link check in synthesize mode against `$OUTPUT_HTML` | G2 conflict | Synthesize mode never renders, and STEP 16 already gates this. | rewrite (D74) |
| handover-doc-writer.md:459-464, 528-530, 592-595 | "ont été déplacés au §2", "a été déplacé en tête" | 1d leaking into the client deliverable | | rewrite (D75) |
| handover-doc-writer.md:634, 854, 897 | "2026 pricing", "2026 signup URLs" | G2 time-sensitive | | rewrite (D76) |
| client-handover-writer.md:912-915 | "no longer produced here. That work moved to the sonnet `handover-doc-writer`" | 1d + wrong fact | Synthesis is dispatched as opus (:1156). | rewrite (D77) |
| doc-syncer.md:414-416 | "env vars from `.env.example` or `.env`" | G2 conflict with the secrets rule | Values from `.env` could land in a public doc. | rewrite (D78) |

### Low and flags (no edit proposed)

- **`$ARGUMENTS` in agent bodies.** seo-analyzer:28, geo-analyzer:98, client-handover-writer:85, doc-syncer:23 and validator-analyzer:23 all read `$ARGUMENTS`. A reviewer says Claude Code substitutes it only in skills and commands, never in a subagent body. I did not verify that. If it's true, all five agents parse a literal token and get by on the dispatch prompt. Treat all five the same way: test once, then fix all or none.
- **CLAUDE.global.md:239-242 (all projects).** The dated incident story ("Written after 2026-09-21 … 90 seconds later…") matches the history-narrative row. It also carries the mechanism (a reviewer tracing a tool against a local tree) that grounds two of the bullets below it. It is a safety section, so flag only.
- **CLAUDE.global.md:98-99.** "Bug received → fix directly" sits among the ask-versus-proceed rules and reads as "don't ask first". Read alone, it could also mean "write inline", which :71 forbids. That reading is ambiguous, not a contradiction.
- **rules/web-building.md:19-31.** Opus 5.5 has known frontend defaults that this list doesn't name: cream background, italic accent words, "01/02/03" labels, monospace eyebrows, pill buttons. The repo's only cream evidence is a client brand token, so it doesn't show the model default. Add them if you see them in your own output.
- **hotfix:173, feat:192 cite LRN-083.** The ID is used the same way in lib/verify-secure-loop.md:7 ("subagents = execution + report"), so it's a deliberate citation. It stays.

- **Your decision: is `chore/*` allowed to carry code?** commit-change:58-59 says pending code never lands on `chore/*`. refactor:14 and CLAUDE.global.md:172-173 make `/refactor` a `chore`. All three come from one commit, so history can't say which is current. Aligning them would loosen a prohibition, so you decide.
- **Registry IDs in skills that run everywhere.** BDR-077, LRN-069, BLK-018 and others appear in about 25 places. In another project they name that project's entries. They resolve here, and `lib/tests/model-routing.test.sh` and doctrine-citers grep some of them, so changing the convention is a decision for you. Same for the `(BDR-125 phase 1)` pointers in rules/supabase.md:7 and cloud-functions.md:7.
- **harden:472-485.** The SSL Labs poll can run 180-360 s, but Bash defaults to 120 s and no `timeout` is passed. Either pass `timeout` or move the poll to Monitor. Separately, Qualys is retiring the v3 API used at :66 (not verified offline).
- **deploy:93-96, 414, 419-421.** Persisting `step_reached` back to `awaiting-user` after a learn makes a cold resume re-emit steps that already ran. You decide whether X persists.
- **seo-analyzer:1176-1177, 1312.** /seo still bundles security-header fixes that /harden owns, so `/client-handover` applies them twice.
- **verifier, security-auditor and plan-challenger "ORCHESTRATOR PROTOCOL" sections.** These are main-loop text that loads into every gate dispatch. They duplicate lib/verify-secure-loop.md and lib/challenge-plan.md and agree with them for now. Consider moving them.
- **Smaller flags.**
  - plugin-advisor:69-92 computes a complexity % that nothing parses.
  - validator-analyzer: WCAG 2.1 vs 2.2 is a scope choice. Its audit mode also appends to `.gitignore`, which contradicts "no modifications".
  - status-reporter:160 suggests `/health`, which is dead when gstack is off.
  - prune-memory:137 has a 5% ratio rubric.
  - init-project:186, 370 cite BLK-010.
  - ship-feature:6 has `allowed-tools` without Agent or Skill.
  - reconcile:54 and deepseek-delegate:56 have dates.
  - a11y:10 and site-motion use repo-relative paths.
  - handover-doc-writer has word caps, but they are a client-document spec with a wc gate, so keep-list 1 applies.
- **Unverified external facts in seo/geo.**
  - "2 years imprisonment for legal entity" (seo:908): legal persons cannot be imprisoned.
  - "deprecated June 2025 → auto-remove": the schema types are still valid.
  - "2025 studies" with no source.
  - "RankMath 2026" is stamped with a year.
- **web-building.md:70.** "`impeccable detect` (61 rules)" is an installed tool's count and may drift.
- **Vendored and plugin files (report only).** `find-docs:65-67` uses CAPS pressure ("IMPORTANT: Do not run these commands more than 3 times"); fix it upstream at ctx7. In `skills-external/writing-skills`, 7 CAPS markers; in `skills/gstack/CLAUDE.md`, 14 (gstack's own development notes, which load only when working inside that directory). The plugin skills (Anthropic example-skills, pr-review-toolkit) have no dated-idiom signals.

### Judged clean

- **Always-loaded files.** The project `CLAUDE.md`, `rules/secure-by-default.md` and `rules/writing-style.md`. writing-style's banned list is your stated quality bar, so 1e does not apply: it is not a fossil of a model's habit. `rules/{a11y,rest-api,supabase,cloud-functions,web-security,README}.md` and `.claude/rules/*` are clean too.
- **Skills.** bugfix, guardrails, a11y, pdf-translate, explain-diff, disk-clean, skills-perso, profile, doc, modern-web-guidance, plugin-check, status, analyze, geo, web-validate.
- **Agents.** bugfixer, hotfixer, interviewer, onboarder, plugin-probe, security-auditor, verifier.

---

## Proposed diff

One finding per hunk. Nothing has been applied. Before taking a removal, grep `lib/tests` for the removed string. I already checked the commit-changer MODEL note against `model-routing.test.sh`, and it still passes.

```diff
# D1 skills/onboard/SKILL.md:433-435
-  Skill(skill="cso", args="comprehensive --report-only --output .onboard-audit/cso.md --archetype <archetype> --context-file .onboard-audit/archetype-context.md")
+  Skill(skill="cso", args="--comprehensive")
-  Note : le skill cso écrit son rapport lui-même ; on redirige via `--output` si supporté, sinon on capture la sortie et on écrit `.onboard-audit/cso.md` dans le skill parent. Les flags `--archetype` / `--context-file` informent le skill même s'il ne les consomme pas nativement (lisibilité + compat future).
+  Note : cso écrit son propre rapport ; capturer sa sortie et l'écrire dans `.onboard-audit/cso.md`, puis filtrer ses findings selon `.onboard-audit/archetype-context.md`.
```
```diff
# D2 skills/onboard/SKILL.md:674
-…signaler en haut du rapport : "⚠️ SPA détectée — SEO intrinsèquement limité, voir archetype warning dans .onboard-audit/archetype-warnings.md".
+…signaler en haut du rapport : "⚠️ SPA détectée — SEO intrinsèquement limité, voir le bloc Avertissement SEO de l'archétype (affiché en STEP 1)".
```
```diff
# D3 agents/code-cleaner.md:63-65
 - FORBIDDEN: `git commit`, branch ops, push, merge, new dependencies, user
-  questions (report instead), editing `.claude/**` or memory registries,
+  questions (report instead), editing `.claude/**` (sole exception: appending
+  to `.claude/audits/BUGS-FOUND.md`, step 3) or memory registries,
   attribution trailers of any kind.
```
```diff
# D5 agents/validator-analyzer.md:284, 308
-  npx @axe-core/cli "$TARGET_URL" --tags wcag2a,wcag2aa --exit \
+  npx @axe-core/cli "$TARGET_URL" --tags wcag2a,wcag2aa,wcag21a,wcag21aa --exit \
-  npx @axe-core/cli "$BUILD_DIR" --dir --tags wcag2a,wcag2aa \
+  npx @axe-core/cli "$BUILD_DIR" --dir --tags wcag2a,wcag2aa,wcag21a,wcag21aa \
```
```diff
# D6 agents/seo-analyzer.md:1457
-- **Depth-aware.** LOCAL skips STEPs 3-7. Same rigor on what does run.
+- **Depth-aware.** LOCAL skips STEPs 3, 4, 6, 7. Same rigor on what does run.
```
```diff
# D7 agents/geo-analyzer.md:239
-  Wikidata lookup. Without it, STEPs 7-8 degrade to code-only."
+  Wikidata lookup. Without it, STEPs 7 and 9 degrade to code-only."
```
```diff
# D8 agents/geo-analyzer.md:240, 500, 524, 638 (headings unchanged; §14 stays the log)
-- Offer downgrade to LOCAL, or continue with gaps flagged in §14.
+- Offer downgrade to LOCAL, or continue with gaps flagged in §13.
-machine. Report them in §14 with the raw value: a `sameAs` carrying shell
+machine. Report them in §13 with the raw value: a `sameAs` carrying shell
-no signal. Unverified entries → §14, naming the platform and the code.
+no signal. Unverified entries → §13, naming the platform and the code.
-**Skip if LOCAL.** Note in §14: "AI visibility not tested — requires
+**Skip if LOCAL.** Note in §13: "AI visibility not tested — requires
```
```diff
# D9 agents/geo-analyzer.md:72-75
-[MED] [schema] QAPage missing on FAQ pages
+[MED] [schema] FAQPage missing on /faq
   evidence : src/pages/faq.astro emits no JSON-LD
   impact   : AI engines cannot extract Q→A pairs as citation candidates for AI Overviews.
-  fix      : inject {"@type":"QAPage","mainEntity":[{...}]} per Q.
+  fix      : inject {"@type":"FAQPage","mainEntity":[{"@type":"Question",...}]}.
```
```diff
# D10 agents/handover-doc-writer.md:200-202, 214-215 (:232 "§6.x / §6.9 calendar" → "§7.x")
-   [§5.1](#51-choix-techniques-importants)
-   [§6](#6-annexe-plateformes-externes-visibilite)
-   [§6.2](#62-plateformes-prioritaires-semaine-1)
+   [§6.1](#61-choix-techniques-importants)
+   [§7](#7-annexe-plateformes-externes-web)
+   [§4](#4-vos-informations-officielles-a-utiliser-partout-nap)
-   - example: `### 6.2 Plateformes prioritaires (Semaine 1)` →
-     `id="62-plateformes-prioritaires-semaine-1"`
+   - example: `### 6.1 Choix techniques importants` →
+     `id="61-choix-techniques-importants"`
```
```diff
# D11 agents/client-handover-writer.md:1137
-- `SKIP_SEO` — `yes` if `$ARGUMENTS` contained `--skip-seo` (STEP 0 flag
+- `SKIP_SEO` — `yes` if `$ARGUMENTS` contained `--skip-seo` (REQUEST flag
```
```diff
# D12 agents/doc-syncer.md:401, 409, 594 (:887 "14-section" → "15-section")
-… Verify it covers the 14 sections below; surface missing sections as drift items. |
+… Verify it against the template sections below (threshold after the template). |
-#### DEPLOY.md template — 14 sections (NON_TRIVIAL)
+#### DEPLOY.md template — 15 sections (NON_TRIVIAL)
-but is missing 3+ of these 14 sections, surface each missing section
+but is missing 3+ applicable template sections, surface each missing section
```
```diff
# D13 skills/gitflow/SKILL.md:31
-`chore/*` (off develop → develop; chore = memory/doc maintenance) · `release/*`
+`chore/*` (off develop → develop; chore = maintenance without new behaviour:
+memory, docs, cleanup, `/refactor`, `/tour` fixes) · `release/*`
```
```diff
# D17 skills/capitalize/SKILL.md:454-458
-- **The STEP 3 gate STOP has never been exercised in test** (the build harness
-  was non-interactive — it printed the gate then proceeded as "all approved").
-  On the FIRST real run, confirm STEP 3 halts and waits for approval BEFORE any
-  file write. If anything is written before you answer, the gate is broken —
-  stop and fix it. This is the skill's #1 guarantee; it is currently unverified.
+- About to write a registry entry or TODO line before the user answered the
+  STEP 3 gate → the gate is the skill's #1 guarantee: stop and wait.
```
```text
# D18 skills/capitalize/SKILL.md:471-491  delete "## TDD note (skill itself)" through its last line
# D19 skills/tour/SKILL.md:341-365         delete "## TDD note (skill itself)" section
# D20 skills/audit-delta/SKILL.md:333-345  delete "## TDD note (skill itself)" section
# D21 skills/deploy/SKILL.md:514-531       delete "## Note on this skill (authoring)" section
```
```diff
# D22 skills/deploy/SKILL.md:330-333
-question tool: text printed before a tool call may never reach the user
-(observed live — a checklist printed above an AskUserQuestion was invisible;
-the user had to open the file this rule exists to make unnecessary). The report
-arrives as the user's next message; `PENDING.json` on disk marks the wait.
+question tool: text printed before a tool call may never reach the user. The
+report arrives as the user's next message; `PENDING.json` on disk marks the wait.
```
```diff
# D23 skills/capitalize/SKILL.md:148-150
-`<ID>` is shown in the footer** — same as any other dup, never re-logged. This
-is the key difference from the legacy `/close`, which wrote ritual answers fresh
-with no dedup.
+`<ID>` is shown in the footer** — same as any other dup, never re-logged.
```
```diff
# D24 skills/close/SKILL.md:36-38
-existing ID shown, not re-logged. This is the upgrade over the legacy `/close`,
-which wrote ritual answers fresh with no dedup.
+existing ID shown, not re-logged.
```
```diff
# D25 skills/capitalize/SKILL.md:288-291
-This closes a wiring gap: `/capitalize` and `/close` predate
-`lib/capitalize-commit.md` and never called it, so a flush left memory written
-but **uncommitted** (BDR-037). STEP 3 already approved the CONTENT; only the
-COMMIT of those approved entries is automated here (the BDR-034 contract).
+STEP 3 already approved the CONTENT; only the COMMIT of those approved entries
+is automated here (the BDR-034 contract).
```
```diff
# D26 skills/tour/SKILL.md:178-179
-   saying never call the `advisor` tool; NOT the sonnet code-cleaner,
-   which is now a fix executor): dead code, unused imports/exports,
+   saying never call the `advisor` tool; NOT code-cleaner, a sonnet fix
+   executor): dead code, unused imports/exports,
```
```diff
# D27 skills/feat/SKILL.md:205-206
-…never inline-load the bare agent, it is now a
-propose/apply executor).
+…never inline-load the bare agent, it is a
+propose/apply executor).
```
```diff
# D28 skills/init-project/SKILL.md:105-107
-BDR-077 : le design est CLOS au gate #1, le scaffold est de l'exécution,
-plus jamais inline sur le modèle de session). Pass IN THE PROMPT (LRN-126 —
+BDR-077: the design is closed at gate #1 and scaffolding is execution, so it
+is dispatched, not run on the session model). Pass IN THE PROMPT (LRN-126 —
```
```diff
# D29 skills/init-project/SKILL.md:273-275  (also update lib/tests/loops-heavy.test.sh:41, which asserts the removed sentence)
-This adds the security gate init-project previously lacked (security was only
-deferred to a later /onboard) and turns the informal analyze into a verdict
-against the founding contract. Distinct axis from STEP 10 code review
+This is a verdict against the founding contract. Distinct axis from STEP 10 code review
```
```diff
# D30 skills/init-project/SKILL.md:353
-Run BEFORE STEP 11 FINISH (moved here from post-FINISH). doc-syncer PATCHES public docs but
+Run BEFORE STEP 11 FINISH. doc-syncer PATCHES public docs but
```
```diff
# D31 skills/ship-feature/SKILL.md:258-259
-This replaces the old informal "analyze for regressions" with a verdict
-against the contract. It is a DISTINCT axis from STEP 6 code review (contract
+This is a verdict against the contract, a DISTINCT axis from STEP 6 code review (contract
```
```diff
# D32 skills/commit-change/SKILL.md:27
-owns the two approval gates that used to live inside the subagent:
+owns the two approval gates:
```
```diff
# D33 skills/code-clean/SKILL.md:39, 215
-(STEP 5). The iron law is unchanged across both halves: zero behavior
+(STEP 5). The iron law holds across both halves: zero behavior
-No commit here — code-clean has never auto-committed. Leave the working
+No commit here — code-clean does not commit. Leave the working
```
```diff
# D34 skills/client-handover/SKILL.md:67
-- All previous flags still supported (see argument-hint).
+- Other flags: see argument-hint.
```
```diff
# D35 skills/prune-memory/SKILL.md:441-442
-- No hard delete in v1 — only mark superseded. (Hard delete opt-in may
-  arrive in v2 if explicit demand surfaces.)
+- No hard delete — only mark superseded or deprecated.
```
```diff
# D36 skills/onboard/SKILL.md:174-176
-sur `main`/`develop` est une étape de migration séparée (sous-chantier B) — pas
-faite ici. Pré-condition : working tree raisonnablement propre (le commit
+sur `main`/`develop` reste à faire par l'utilisateur, hors de ce skill.
+Pré-condition : working tree raisonnablement propre (le commit
```
```diff
# D38 skills/pack-seo/skills/seo/SKILL.md:178-180
-substitute for user confirmation (duplicated-seed trap — see LRN-032
-zenquality: 3 on-site sources shared one wrong seeded phone; the single
-diverging source was the only correct one).
+substitute for user confirmation (duplicated-seed trap: on-site sources
+often share one seeded value, so the majority can be wrong and the lone
+diverging source right).
```
```diff
# D39 skills/pack-seo/skills/seo/SKILL.md:202-203
-`<strong>`/`<em>` emphasis — see LRN-025/026: the 2026-05-06 Sorank
-pass produced real fixes). Any equivalent tool's export is accepted.
+`<strong>`/`<em>` emphasis). Any equivalent tool's export is accepted.
```
```diff
# D40 skills/pack-seo/skills/seo/SKILL.md:235, 360, 423
-  an on-site source (same family as LRN-032: no blind trust).
+  an on-site source (no blind trust).
-NAP RULE (LRN-032): the Canonical NAP above (user-confirmed) is the only
+NAP RULE: the Canonical NAP above (user-confirmed) is the only
-NAP RULE (LRN-032): same as seo-analyzer — the user-confirmed Canonical
+NAP RULE: same as seo-analyzer — the user-confirmed Canonical
```
```diff
# D41 skills/pack-seo/skills/seo/SKILL.md:281-284
-`automation-catalog.md`. This is the Option B resolution (chosen by
-user): simpler than a coordinator agent, aligns with the "every user
-action lists automation" rule, and avoids architectural complexity.
+`automation-catalog.md`.
```
```diff
# D43 skills/audit-delta/SKILL.md:286-287
-  against those norms. This repo's:
-  ≤25 logic lines/function, ≤80 chars/line, ≤5 params, ≤5 locals, no
+  against those norms; the project file wins where they differ. Global
+  defaults: ≤25 logic lines/function, ≤80 chars/line, ≤5 params, ≤5 locals, no
```
```diff
# D44 skills/audit-delta/SKILL.md:220-221
-2. Project checks if available: tests, lint, build, type-check (e.g. this
-   repo's Health Stack: `shellcheck *.sh hooks/*.sh lib/*.sh`).
+2. Project checks if available: tests, lint, build, type-check (e.g. the
+   Health Stack commands of the project CLAUDE.md).
```
```diff
# D45 skills/init-project/SKILL.md:34-36
-Long-running steps (5 SCAFFOLD, 8 IMPLEMENT) must print a 1-line
-liveness ping every ~30 s of agent work — `… still working: <last action>` —
-so the user does not assume Claude has hung.
+Long-running steps (5 SCAFFOLD, 8 IMPLEMENT): before each dispatch and as
+each one returns, print one line saying what runs or what came back, so the
+user does not assume Claude has hung.
```
```diff
# D46 skills/init-project/SKILL.md:112-113
-resolve here, re-dispatch. The ~30s liveness pings are THIS loop's job
-while waiting.
+resolve here, re-dispatch.
```
```diff
# D47 skills/onboard/SKILL.md (364, 418, 526, 585, 648, 667, 713, 762, 805), skills/harden/SKILL.md:457
-  Max 500 lignes. Priorise les éléments avec preuve concrète (fichier:ligne).
+  Priorise les éléments avec preuve concrète (fichier:ligne) ; pas de remplissage.
-  Max 500 lignes. Do NOT spawn sub-subagents (refactorer). Pure audit.
+  Do NOT spawn sub-subagents (refactorer). Pure audit.
-    Max 600 lignes (plus large que default pour accommoder les checks archetype-spécifiques).
-  Max 500 lignes.                      # at 585, 648, 762
-  Max 500 lignes. Cite fichier:ligne, sévérité.
+  Cite fichier:ligne, sévérité.
-  Max 500 lignes. Cite fichier:ligne.  # at 713, 805
+  Cite fichier:ligne.
# harden:457
-  Max 600 lines. Cite file:line or curl output for every finding.
+  Cite file:line or curl output for every finding.
```
```diff
# D48 skills/onboard/SKILL.md:1065
-- NO skipping STEP 0, 1, 2 — ils sont obligatoires (split mode runs its own steps, § SPLIT MODE).
+- STEP 0, 1, 2 run on every default-flow run: later steps consume the plugin state, the archetype and the baseline config (split mode runs its own steps, § SPLIT MODE).
```
```diff
# D49 skills/refactor/SKILL.md:33
-🔴 **No-tests gate**: when the agent returns `TESTS PRESENT: no` and stopped
+**No-tests gate**: when the agent returns `TESTS PRESENT: no` and stopped
```
```diff
# D50 agents/validator-analyzer.md:116-117
-All STEP 1/2/3 external calls below MUST go through `fetch_validate` rather
-than calling `curl` directly — replace the inline `curl -sL --max-time 60` lines.
+Use `fetch_validate` in place of the `curl` lines in STEPS 1-3. Define it in
+the same Bash call as the request: shell functions do not persist between calls.
```
```diff
# D51 agents/validator-analyzer.md:40-43
-Standalone invocation (no dispatcher): ask ONCE as a bundled block:
-- LOCAL or FULL ?
-- audit or fix ?
-- URL (if FULL) ?
+No DEPTH/MODE in the prompt: run LOCAL + audit and state that assumption in §0.
```
```diff
# D52 agents/validator-analyzer.md:500
-**Do NOT apply any Edit/Write.** Dispatcher handles STEP 3 of `/web-validate`.
+Do not edit project source files. The dispatcher applies the bundle (STEP 3 of `/web-validate`).
```
```diff
# D53 agents/release-executor.md:51-55
-   the stack's normal suite. This is the RC gate — never let a release
-   proceed on red. Record the verbatim result line for the report; a
-   failing suite is still `STATUS: DONE` for this span (the dispatcher, not
-   you, decides what a red suite means for the release) — just report it
-   truthfully.
+   the stack's normal suite. This is the RC gate the dispatcher reads:
+   record the verbatim result line. A failing suite is still `STATUS: DONE`
+   for this span; the dispatcher decides what red means for the release.
```
```diff
# D54 agents/code-cleaner.md:42-43
-Running inside this sonnet executor, the refactor finally runs on sonnet (the
-refactorer pin was inert under the old inline-load on the session model).
```
```diff
# D55 agents/commit-changer.md:15-19
-> MODEL (BDR-077): `MODE: propose` is dispatched with `model="opus"` (the
-> call-site override — narrative reconstruction + capitalize routing are
-> judgment); `MODE: apply` runs on its sonnet row (frontmatter = off-state floor; mechanical
-> staging/committing of an approved plan).
-
```
```diff
# D56 agents/plan-challenger.md:123-130
-- MODEL (BDR-076, supersedes the BDR-066 inherit): plan critique is AUDIT
-  JUDGMENT, not a procedural gate — the challenger is routed to the `judge`
-  row (opus) by the model-router, the `model: opus` frontmatter being the
-  off-state floor (big tier; the main loop, on opus through its best-tier
-  row, stays inline).
-  Never `model: "sonnet"` — a silent judgment downgrade. (Contrast the
-  executors on their `implement` row, sonnet, oracle-anchored to a contract;
-  the verifier and security-auditor sit on the `audit` row, opus.)
+- MODEL: plan critique is judgment. The model-router routes the challenger
+  to the `judge` row (opus); frontmatter `model: opus` is the floor when the
+  router is off. Never dispatch it with `model: "sonnet"`.
```
```diff
# D57 agents/plugin-advisor.md:168
-…points the user at the remedy line it printed. This covers the gap where lightweight skills previously had no plugin awareness for design tasks.
+…points the user at the remedy line it printed.
```
```diff
# D58 agents/status-reporter.md:32
-Check `~/.claude.json` for active MCP servers.
```
```diff
# D59 agents/status-reporter.md:97-100
-gsd-pi ≥3.0.0 (ADR-013 cutover): the DB is authoritative, `.gsd/ROADMAP.md`
-no longer exists (state moved to `.gsd/STATE.md`, `.gsd/gsd.db`, and one
-`.gsd/milestones/<ID>/<ID>-ROADMAP.md` per milestone). Read state through the
-CLI's own structured snapshot instead of scraping markdown.
+GSD state lives in `.gsd/gsd.db` (authoritative), `.gsd/STATE.md` and one
+`.gsd/milestones/<ID>/<ID>-ROADMAP.md` per milestone. Read it through the
+CLI's structured snapshot, not by scraping markdown.
```
```diff
# D60 agents/analyzer.md:3
-description: Analyze code, codebase, or problem before any modification. Produces a factual report without proposing solutions. Use proactively before any refactoring, design, or implementation.
+description: Read-only factual analysis of code, a codebase, or a failure before a sizeable change. Produces a report without proposing solutions. Use for wide read-before work, not for a lookup doable in a few tool calls.
```
```diff
# D61 agents/analyzer.md:123-127
-| Stack trace references a path that does not exist | State the assumption ("path may be from a generated/dist build") and ask user to confirm the source-tree equivalent before tracing |
-| Target is a directory or pattern matching >50 files | Switch to scoped sweep: list components first, ask user which subset to deep-analyze |
+| Stack trace references a path that does not exist | State the assumption ("path may be from a generated/dist build"); inline, ask the user for the source-tree equivalent; dispatched, trace the likeliest one and list it under OPEN QUESTIONS |
+| Target is a directory or pattern matching >50 files | Switch to scoped sweep: list components first; inline, ask which subset to deep-analyze; dispatched, pick the brief's focus and list the rest under OPEN QUESTIONS |
-| DEBUG MODE input incomplete (no stack/no file) | Ask once for the missing piece; if still absent, fall back to standard analysis with a "DEBUG MODE DOWNGRADED" header |
+| DEBUG MODE input incomplete (no stack/no file) | Inline, ask once for the missing piece; dispatched or still absent, fall back to standard analysis with a "DEBUG MODE DOWNGRADED" header |
```
```text
# D62 agents/refactorer.md:98-162  delete "### Example 1" and "### Example 2"; keep "## WORKED EXAMPLES" heading and the counter-example
```
```diff
# D63 agents/feater.md:66
-Do not stop at the first version that runs. Loop these until a full pass
-finds nothing:
+Loop these until a full pass finds nothing:
```
```diff
# D64 agents/scaffolder.md:60
-…`tsconfig.json` if TS, `.eslintrc`, `src/index.ts` (empty).
+…`tsconfig.json` if TS, `eslint.config.js` (flat config), `src/index.ts` (empty).
```
```diff
# D65 agents/geo-analyzer.md:64-68
-[HIGH] [llms.txt] llms.txt missing
+[LOW] [llms.txt] llms.txt missing (docs/dev site)
   evidence : GET https://example.com/llms.txt → 404
-  impact   : Anthropic / Perplexity rely on llms.txt to discover canonical content URLs.
+  impact   : AI coding tools that read llms.txt get no curated entry point; low-cost hedge, no proven ranking effect.
   fix      : create /llms.txt with sections # Site, ## Pages (one URL per line + 1-line description).
-  effort   : M   weight: 4
+  effort   : M   weight: 2
```
```diff
# D66 agents/geo-analyzer.md:658, 663-666 (:678 → "ENGINES TESTED : none directly (web results only)")
-- Is brand mentioned in AI-generated summary (Google AI Overview)?
+- Is the brand in the top results for the query?
-Note: WebSearch hits general Google results, not ChatGPT/Perplexity/
-Claude/Gemini APIs directly. For those, recommend the user test
-manually or use a monitoring tool (see ai-visibility-tools.md).
+Note: WebSearch returns ranked web results, not any AI engine's answer
+(AI Overviews included). It measures classical presence only; AI-engine
+mentions need manual tests or a monitoring tool (ai-visibility-tools.md).
```
```text
# D67 agents/geo-analyzer.md:22-28  delete the "[UNVERIFIED — 2026-07-16] AI Overviews trigger on ~48%…" bullet
```
```diff
# D68a agents/geo-analyzer.md:477
-`entity-seo.md:148` says "validate each URL resolves" and nothing did.
 A `sameAs` pointing at a dead profile is worse than a missing one: it
```
```diff
# D68b agents/geo-analyzer.md:836-838
-it as a report (headless/CI run, or an audit-only flow like /onboard). This
-removes the old analyzer-side "reachable?" branch — the decision now lives
-one level up, where the plan is printed and the user can interrupt.
+it as a report (headless/CI run, or an audit-only flow like /onboard).
```
```diff
# D68c agents/geo-analyzer.md:1098-1101
-  re-subjected version of it — the 2026-07-16 audit found every stat in
-  that directory real but attached to the wrong claim, and this rule is
-  what pushed them into client deliverables as research-backed.
+  re-subjected version of it.
```
```diff
# D69 agents/seo-analyzer.md:337-342, replace the paragraph
-**WebSearch is not confirmation.** SEO blogs cross-cite each other into fake
-[… lines 338-341 …]
-threshold list, in client-facing audits.
+**WebSearch is not confirmation.** SEO blogs cross-cite each other into false
+consensus; a metric absent from the CrUX API list and web.dev does not exist.
```
```diff
# D70 agents/seo-analyzer.md:953-956
-judgement — irreducible. The addition is not: same findings in, same score
-out. Until now every axis was felt, so two runs over identical code could
-disagree, and `/client-handover` gates on 17/20.
+judgement. The addition is not: same findings in, same score out, because
+`/client-handover` gates on 17/20.
```
```diff
# D71 agents/seo-analyzer.md:1021-1040, replace the block
-**This is the final state, not a placeholder (B1 killed, 2026-07-17.)** The
-[… lines 1022-1039 …]
-scores for nothing.
+**This is the final state.** No free backlink source is viable: GSC has no
+links endpoint, Common Crawl's link graph is too large to scan per audit
+(and a capped slice is a random sample, not a profile), and Bing's
+`GetUrlLinks` covers only the client's verified properties. Weight unchanged.
```
```diff
# D72 agents/seo-analyzer.md:1065-1067
-- **Projected axis score** — what each axis reaches if every
-  `fixable: code` finding is applied (bundle fully executed).
-- **Projected global** — same weighted formula over projected axes.
+- **Projected scores** — re-run `fetch.sh score` with the `fixable: code`
+  findings removed; its axes and `global_20` are the projection.
```
```diff
# D73 agents/seo-analyzer.md:733-748, replace the tutorial (the "Flag:" list that follows stays)
-**Topic clusters (silos sémantiques)** — beyond basic navigation,
-[… lines 734-747 …]
-  — a well-linked cluster gets cited more often than isolated pages.
+**Topic clusters (silos sémantiques).** Assess whether content forms
+pillar + cluster silos (cluster pages link to their pillar and back);
+this matters for classical ranking and for AI citation alike.
```
```diff
# D74 agents/handover-doc-writer.md:217-227, replace the link-check block
-   After writing the doc, **verify links resolve**:
-[… lines 218-226 …]
-   ```
+   Links are verified by the anchor-resolution gate after the STEP 16 render.
```
```diff
# D75 agents/handover-doc-writer.md:462-464 (same at 528-530, 592-595)
-back: "Les scores avant / après ont été déplacés au §2 pour
-visibilité."]
+back: "Les scores avant / après sont au [§2]."]
-> Le NAP a été déplacé en tête au [§4](#4-vos-informations-officielles-a-utiliser-partout-nap)
-> pour que vous l'ayez sous les yeux **avant** d'attaquer les
+> Le NAP est au [§4](#4-vos-informations-officielles-a-utiliser-partout-nap),
+> à avoir sous les yeux **avant** d'attaquer les
```
```diff
# D76 agents/handover-doc-writer.md:634, 854, 897
-   2026 pricing if not in repo).
+   current pricing if not in repo).
-Local-business priority order with 2026 signup URLs:
+Local-business priority order with signup URLs (verify before listing):
-If you need 2026-current pricing, signup steps, or a platform you're
+If you need current pricing, signup steps, or a platform you're
```
```diff
# D77 agents/client-handover-writer.md:912-915
-three content gates, and the branded HTML/PDF render — is no longer
-produced here. That work moved to the sonnet `handover-doc-writer`
-subagent. This step's job is narrower: resolve every interactive
+three content gates, and the branded HTML/PDF render — is produced by
+`handover-doc-writer` (synthesize, then render). This step resolves every interactive
```
```diff
# D78 agents/doc-syncer.md:414-416
-Each section uses real project data (env vars from `.env.example` or
-`.env`, container names from `docker-compose.yml`, scripts from
+Each section uses real project data (env var NAMES from `.env.example`,
+never `.env` and never values; container names from `docker-compose.yml`, scripts from
```
