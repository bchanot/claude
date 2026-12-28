"""What may be written in clear: names this configuration publishes itself.
Every other name (a client's skill, agent, connector, command) is 'autre'."""
import functools
import os
import re

import project_policy

OTHER = 'autre'
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(
    os.path.abspath(__file__))))
AGENTS = {'general-purpose', 'Explore', 'Plan', 'claude', 'web-fetch',
          'claude-code-guide', 'statusline-setup', 'fork', ''}
TOOLS = set('''Bash Read Edit Write Grep Glob Agent Task Skill Monitor
WebFetch WebSearch ToolSearch SendMessage SendUserFile AskUserQuestion
SubagentHandback TaskStop ListAgents ReadNotifications EnterWorktree
ExitWorktree EnterPlanMode ExitPlanMode PushNotification Artifact
ArtifactData NotebookEdit ScheduleWakeup CronCreate CronDelete CronList
Workflow ReportFindings advisor bash'''.split())
# published elsewhere and linked here by the installer, so not tracked
VENDORED = set('''brainstorming chrome-extensions ci-cd-and-automation
darwin-skill deprecation-and-migration find-docs graphify
observability-and-instrumentation requesting-code-review
subagent-driven-development test-driven-development using-git-worktrees
writing-plans writing-skills'''.split())
SERVERS = {'model-router', 'memory', 'easel'}
WORDS = set('''awk bash bun cat chmod cp curl cut date diff docker echo env
export false find for gh git gitleaks grep head if jq kill ls make mkdir mv
node npm npx pip pnpm printf ps pwd pytest python python3 read rg rm rtk
sed set shellcheck sleep sort stat tail tar tee test timeout touch tr true
type uniq wc while xargs'''.split())
VERDICTS = set('''CONFORME ECARTS PASS BLOCK DEGRADED SOLID CONCERN CONCERNS
FATAL SOUND ERROR BLOCKER MAJOR MINOR ALL_REFUTED VERIFIED DONE'''.split())
PHASES = set('''plan reflect orchestrate escalate judge audit implement write
verify explore apply mechanical clear effort=low effort=medium effort=high
effort=xhigh effort=max'''.split())
EVENTS = set('''PreToolUse PostToolUse PostToolUseFailure UserPromptSubmit
SessionStart SessionEnd Stop SubagentStart SubagentStop Notification
PreCompact PostCompact PermissionRequest InstructionsLoaded'''.split())
ENUM = re.compile(r'[A-Za-z][A-Za-z0-9_ -]{0,39}')
MODEL = re.compile(r'claude-(fable|mythos|opus|sonnet|haiku)-[0-9][0-9.-]{0,14}'
                   r'(\[1m\])?|<synthetic>|')
VERSION = re.compile(r'\d{1,3}(\.\d{1,4}){1,3}|')


@functools.lru_cache
def published(root=ROOT):
    """(agents, skills, packs) names this repository tracks: a folder dropped
    here and never committed may carry a client's name."""
    out = project_policy.git(root, 'ls-files', '--', 'agents', 'skills')
    rows = [p.split('/') for p in out.split('\n') if '/' in p]
    agents = {r[1][:-3] for r in rows
              if r[0] == 'agents' and len(r) == 2 and r[1].endswith('.md')}
    packed = [r for r in rows if len(r) > 3 and r[1].startswith('pack-')
              and r[2] == 'skills']
    skills = {r[1] for r in rows if r[0] == 'skills' and r[2:] == ['SKILL.md']}
    return (agents, skills | {r[3] for r in packed},
            {r[1] for r in packed})


class Names:
    """Maps a name to itself when published, else to OTHER."""

    def __init__(self, root=ROOT):
        agents, skills, self.packs = published(root)
        self.agents, self.skills = AGENTS | agents, skills | VENDORED

    def agent(self, x):
        return x if x in self.agents else OTHER

    def skill(self, x):
        pack, _, name = str(x or '').rpartition(':')
        if not name:
            return ''
        known = name in self.skills and (not pack or pack in self.packs)
        return str(x) if known else OTHER

    def tool(self, x):
        x = str(x or '')
        if not x.startswith('mcp__'):
            return x if x in TOOLS else OTHER
        parts = x.split('__')
        return x if len(parts) == 3 and parts[1] in SERVERS else 'mcp:autre'

    def hook(self, x):
        event, _, what = str(x or '').partition(':')
        if not event:
            return ''
        what = what if what in ('startup', 'resume', 'clear', 'compact') \
            else self.tool(what) if what else ''
        return f'{event if event in EVENTS else OTHER}:{what}'

    def source(self, x):
        kind, _, name = str(x or '').rpartition(':')
        if kind in ('agent:builtin', 'agent:custom'):
            return f'{kind}:{self.agent(name)}'
        return x if x in ('', 'repl_main_thread', 'sdk') else OTHER


def pick(x, allowed):
    x = str(x or '')
    return x if not x or x in allowed else OTHER


def shape(x, rx):
    """Program-written values: kept only when they have the known form."""
    x = str(x or '')
    return x if not x or rx.fullmatch(x) else OTHER


def verdict(x):
    word, _, n = str(x or '').partition('(')
    word = word.strip()
    if not word:
        return ''
    digits = re.match(r'\s*(\d{1,4})', n)
    return pick(word, VERDICTS) + (f'({digits.group(1)})' if digits else '')
