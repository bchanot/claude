#!/usr/bin/env bash
# lib/tests/model-routing.test.sh — census: gate wiring + pins + executor shape (BDR-066, BDR-076)
set -u
R="$(cd "$(dirname "$0")/../.." && pwd)"
skdir() { ls -d "$R"/skills/"$1" "$R"/skills/pack-*/skills/"$1" 2>/dev/null | head -1 | sed "s#^$R/##"; }
pass=0; fail=0
ok() { pass=$((pass+1)); }
ko() { fail=$((fail+1)); printf 'FAIL %s\n' "$1"; }
has()   { if grep -qF "$2" "$R/$1"; then ok; else ko "$1 missing: $2"; fi; }
lacks() { if grep -qF "$2" "$R/$1"; then ko "$1 must NOT contain: $2"; else ok; fi; }
fm_lacks() { if awk 'NR<=10' "$R/$1" | grep -qF "$2"; then ko "$1 frontmatter must NOT contain: $2"; else ok; fi; }

# 1) gate wired in the 18 reflection skills (orchestrators, /orchestrate, /analyze, /guardrails, /a11y)
for s in ship-feature init-project feat bugfix onboard seo geo web-validate harden audit-delta tour code-clean hotfix client-handover analyze guardrails a11y orchestrate; do
  has "$(skdir "$s")/SKILL.md" 'lib/model-gate.md'
done
# 2) gate NOT wired in the pure-execution/read-only skills (exclusion list)
for s in commit-change doc status release-candidate refactor; do
  lacks "$(skdir "$s")/SKILL.md" 'lib/model-gate.md'
done
# 3) executor + gate pins
has "agents/feater.md"          'model: sonnet'
has "agents/hotfixer.md"        'model: sonnet'
has "agents/verifier.md"        'model: opus'  # audit row (best tier, opus = outage floor; BLK-032 policy 2026-10-21)
has "agents/security-auditor.md" 'model: opus'  # audit row since 2026-10-21 (was judge since 2026-10-11)
has "agents/analyzer.md"        'model: opus'
# 4) /feat executor shape
has "skills/feat/SKILL.md" 'subagent_type="feater"'
has "skills/feat/SKILL.md" 'verify-secure-loop.md'
lacks "agents/feater.md" 'AskUserQuestion'
# 5) SDD execution pinned
has "skills/ship-feature/SKILL.md" 'model: "sonnet"'
has "skills/init-project/SKILL.md" 'model: "sonnet"'
# 6) web-validate applies via L1 applier
has "skills/pack-web-validate/skills/web-validate/SKILL.md" 'subagent_type="hotfixer"'
# 7) wave-2 — pure-execution skills dispatch their agent (pin takes effect, off the big session model)
has "skills/doc/SKILL.md"               'subagent_type="doc-syncer"'
has "skills/status/SKILL.md"            'subagent_type="status-reporter"'
has "skills/commit-change/SKILL.md"     'subagent_type="commit-changer"'
has "skills/release-candidate/SKILL.md" 'subagent_type="release-executor"'
has "skills/hotfix/SKILL.md"            'subagent_type="hotfixer"'
has "agents/commit-changer.md"          'model: sonnet'
has "agents/release-executor.md"        'model: sonnet'
lacks "agents/commit-changer.md"        'AskUserQuestion'
# 8) wave-3 — bugfix/code-clean reflection-split executors (skills stay gated)
has "skills/bugfix/SKILL.md"     'subagent_type="bugfixer"'
has "agents/bugfixer.md"         'model: sonnet'
lacks "agents/bugfixer.md"       'AskUserQuestion'
has "skills/code-clean/SKILL.md" 'subagent_type="code-cleaner"'
has "agents/code-cleaner.md"     'model: sonnet'
lacks "agents/code-cleaner.md"   'AskUserQuestion'
# 9) wave-4 — client-handover: pipeline (big) inline + gated, doc-gen dispatched to sonnet
has "agents/handover-doc-writer.md"     'model: sonnet'
lacks "agents/handover-doc-writer.md"   'AskUserQuestion'
lacks "agents/handover-doc-writer.md"   'Agent('
has "agents/client-handover-writer.md"  'subagent_type="handover-doc-writer"'
# 10) post-merge edge fixes (ronde): F1 feater applier carve-out, F2 /refactor
#     dispatch + pin, F3 /analyze gated (in loop 1)
has "agents/feater.md"                       'Applier path'
has "skills/refactor/SKILL.md"               'subagent_type="refactorer"'
has "agents/refactorer.md"                   'model: sonnet'
# 11) BDR-076/077 — session model = orchestration + inline reflection ONLY.
#     Dispatched judgment agents pinned OPUS. validator-analyzer TIERED DOWN
#     to sonnet (W3 — deterministic validator-runner + fixed deduction
#     tables, no deep judgment; approved plan). Inline-load-only agents
#     (interviewer, client-handover-writer) STAY unpinned: they run IN the
#     main loop, a frontmatter pin there is inert and misleads.
has "agents/seo-analyzer.md"                 'model: opus'
has "agents/geo-analyzer.md"                 'model: opus'
has "agents/validator-analyzer.md"           'model: sonnet'
has "agents/plan-challenger.md"              'model: opus'
fm_lacks "agents/client-handover-writer.md"  'model:'
fm_lacks "agents/interviewer.md"             'model:'
# 12) tour multi-project fan-out (BDR-084) — runner INHERITS the session
#     model (no pin: it carries reflection), inner agents keep their tiers,
#     dispatch is single-message, capitalize stays in the main loop.
has "skills/tour/SKILL.md" 'STEP 0b — MULTI-PROJECT FAN-OUT'
# shellcheck disable=SC2016  # literal backticks — no expansion intended
has "skills/tour/SKILL.md" 'NO `model` override'
has "skills/tour/SKILL.md" 'ALL in a SINGLE message'
has "skills/tour/SKILL.md" 'MAIN LOOP ONLY, never inside a'
has "skills/tour/SKILL.md" 'RUNNER FAILED'
lacks "skills/tour/SKILL.md" 'description="tour runner", model='

has "skills/onboard/SKILL.md"                'model="opus"'
has "skills/tour/SKILL.md"                   'model="opus"'
has "lib/challenge-plan.md"                  'BDR-076'
# 12) BDR-077 W1 — no-inherit: skill-runner children pinned opus since
#     BDR-150 (Fable is a hand pick, never a dispatch target); code-review
#     dispatches carry opus; doctrine in model-gate.
has "agents/client-handover-writer.md"       'model: "opus"'
has "skills/ship-feature/SKILL.md"           'model: "opus"'
has "skills/init-project/SKILL.md"           'model: "opus"'
has "lib/model-gate.md"                      'model: "opus"'
has "lib/model-gate.md"                      'fixed at spawn'
hits="$(git -C "$R" grep -nE 'model ?[:=] ?"fable"' -- agents skills lib ':!lib/tests')"
[ -z "$hits" ] && ok || ko "fable dispatch pin left: $hits"
lacks "lib/model-gate.md"                    'model: "sonnet" in the Agent call'
# 13) BDR-077 W2 — plugin split: probe (sonnet, facts only) + advisor
#     reasoner (opus, PROBE REPORT is ground truth, fail-closed); gate
#     include owns checkpoint + apply; 4 consumers run the include, none
#     inline-loads the advisor anymore
has "agents/plugin-probe.md"                 'model: sonnet'
lacks "agents/plugin-probe.md"               'AskUserQuestion'
has "agents/plugin-advisor.md"               'model: opus'
has "agents/plugin-advisor.md"               'PROBE REPORT'
lacks "agents/plugin-advisor.md"             'PHASE 1 — DETECT'
has "lib/plugin-gate.md"                     'subagent_type="plugin-probe"'
has "lib/plugin-gate.md"                     'subagent_type="plugin-advisor"'
for s in plugin-check onboard init-project ship-feature; do
  has "$(skdir "$s")/SKILL.md" 'lib/plugin-gate.md'
  # shellcheck disable=SC2016 # literal $HOME wanted: matching the exact inline-load string
  lacks "$(skdir "$s")/SKILL.md" 'Load `$HOME/.claude/agents/plugin-advisor.md`'
done
# 14) BDR-077 W2/S2 — doc pipeline: ONE agent, TWO modes around the
#     dispatcher's gate (audit = opus via call-site override — documented
#     precedence over the sonnet pin; patch = sonnet pin). Gate hoisted out
#     of the agent (a dispatched agent cannot ask); CHANGE SUMMARY crosses
#     the dispatch boundary into doc-commit (LRN-126); scaffolder carries no
#     doc step; no consumer inline-loads doc-syncer anymore.
has "agents/doc-syncer.md"                   'MODE: audit'
has "agents/doc-syncer.md"                   'MODE: patch'
has "agents/doc-syncer.md"                   'CHANGE SUMMARY'
has "agents/doc-syncer.md"                   'DISPATCHER PROTOCOL'
has "lib/doc-commit.md"                      'CHANGE SUMMARY'
has "skills/doc/SKILL.md"                    'model="opus"'
has "skills/doc/SKILL.md"                    'MODE: patch'
lacks "agents/scaffolder.md"                 'INLINE-LOAD'
for s in bugfix hotfix feat ship-feature init-project; do
  has "$(skdir "$s")/SKILL.md" 'MODE: audit'
  has "$(skdir "$s")/SKILL.md" 'doc-syncer", model="opus"'
  # shellcheck disable=SC2016 # literal $HOME wanted: matching the exact inline-load string
  lacks "$(skdir "$s")/SKILL.md" 'Load `$HOME/.claude/agents/doc-syncer.md`'
done
# 15) BDR-077 W2 — last inline execution converted: scaffolder + onboarder
#     are DISPATCHED (pins live); their gates/arbitration stay in the
#     orchestrator loop
has "skills/init-project/SKILL.md"           'subagent_type="scaffolder"'
has "skills/onboard/SKILL.md"                'subagent_type="onboarder"'
# shellcheck disable=SC2016
lacks "skills/init-project/SKILL.md"         'Load `$HOME/.claude/agents/scaffolder.md`'
# shellcheck disable=SC2016
lacks "skills/onboard/SKILL.md"              'Load `$HOME/.claude/agents/onboarder.md`'
# 16) BDR-077 W3 — commit-changer per-mode override: propose = opus at the
#     call site (documented precedence over the sonnet pin), apply = pin
has "skills/commit-change/SKILL.md"          'model="opus"'
has "agents/commit-changer.md"               'MODE: propose'
has "agents/commit-changer.md"               'model: sonnet'
# 17) BDR-077 W4 — handover two-mode: synthesize = opus at the call site
#     (STEP 9/10/12 → run-scoped .audit/ draft + DRAFT COMPLETE sentinel),
#     render = sonnet pin (STEP 13-16, fail-closed on absent/mismatched
#     draft). Name + dispatch-string locks of §9 survive untouched.
has "agents/handover-doc-writer.md"          'MODE: synthesize'
has "agents/handover-doc-writer.md"          'MODE: render'
has "agents/handover-doc-writer.md"          'DRAFT COMPLETE'
has "agents/client-handover-writer.md"       'MODE: synthesize'
has "agents/client-handover-writer.md"       'handover-doc-writer", model="opus"'
# 18) BDR-077 W5 — seo/geo 3-mode pipelines: collect/template = sonnet at
#     the call site, judge = opus PIN (fail-safe direction: a forgotten
#     override over-tiers, never downgrades judgment). Run-scoped signals
#     handoff + completeness sentinel + fail-closed judge + dispatcher
#     ERROR contract (mute/ERROR judge never carried into templating).
#     Body text unmoved — seo-data.test.sh fetch-wiring locks survive.
has "agents/seo-analyzer.md"                 'MODE: collect'
has "agents/seo-analyzer.md"                 'MODE: judge'
has "agents/seo-analyzer.md"                 'MODE: template'
has "agents/seo-analyzer.md"                 'COLLECTION COMPLETE'
has "agents/geo-analyzer.md"                 'MODE: collect'
has "agents/geo-analyzer.md"                 'MODE: judge'
has "agents/geo-analyzer.md"                 'MODE: template'
has "agents/geo-analyzer.md"                 'COLLECTION COMPLETE'
has "skills/pack-seo/skills/seo/SKILL.md"                    'MODE: collect'
has "skills/pack-seo/skills/seo/SKILL.md"                    'seo-analyzer", model="sonnet"'
has "skills/pack-seo/skills/seo/SKILL.md"                    'never re-derive a score'
has "skills/pack-seo/skills/seo/SKILL.md"                    'DISPATCHER ERROR CONTRACT'
has "skills/pack-seo/skills/geo/SKILL.md"                    'MODE: collect'
has "skills/pack-seo/skills/geo/SKILL.md"                    'geo-analyzer", model="sonnet"'
has "skills/pack-seo/skills/geo/SKILL.md"                    'ERROR CONTRACT'
has "skills/pack-seo/skills/geo/SKILL.md"                    'never re-derive a score'
has "agents/handover-doc-writer.md"          'SYNTH REPORT'

# 14) untyped dispatch by nature; SDD final review on sonnet under an
#     orchestrator (user decisions 2026-11-26; BDR-084 exception kept)
has "lib/model-gate.md" 'chosen by the nature of the work, never by the session model'
has "lib/model-gate.md" 'fixes, HTML mockups, writing, plan drafting'
has "lib/model-gate.md" 'the tour multi-project runner carries no model'
has "CLAUDE.global.md" "Untyped dispatch (general-purpose, bar /tour's runner): explicit"
has "CLAUDE.global.md" 'judgment opus; fixes, mockups, writing, collection sonnet; probes haiku'
has "skills/audit-delta/SKILL.md" "else general-purpose with \`model: \"opus\"\`"
for s in ship-feature init-project; do
  has "skills/$s/SKILL.md" "This includes SDD's final whole-branch review"
done
has "skills/ship-feature/SKILL.md" 'draft or prototype of plan tasks is a general-purpose dispatch'
has "lib/effort-shift.md" 'under ship-feature and init-project the final whole-branch review is one'
has "CLAUDE.global.md" 'subagent-driven-development standalone: workers sonnet'
has "lib/effort-shift.md" 'subagent-driven-development, whoever runs it'

printf 'model-routing census: %d pass, %d fail\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
