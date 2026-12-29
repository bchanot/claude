"""What a project may do and why (`provider.sh show`), and the settings of a
repository that take the hook away or mislead it. Every verdict comes from
Policy.allows."""
import json
import os
import pathlib
import re

import gate
import project_policy

SETTINGS = ('settings.json', 'settings.local.json')
# variables that decide which program or code the hook runs, or which list
# it reads
MISLEADING = re.compile(
    r'PATH|HOME|TMPDIR|BASH_ENV|ENV|SHELLOPTS|BASHOPTS|GCONV_PATH|BASH_FUNC_.*|'
    r'LD_\w+|DYLD_\w+|PYTHON\w*')
FAMILIES = ('model', 'connector', 'question')
# stands for every name no list holds: too short to be listed
OTHER = '*'
CHECKED = ('question text: still checked for secrets, personal paths, '
           'internal addresses, client names, length')
CHANGE = ('change: only the user, in ~/.claude/project-policy.json '
          '(docs/PROVIDERS.md)')


def settings_problem(path, name):
    try:
        with open(path, encoding='utf-8-sig') as h:
            said = json.load(h)
        off = said.get('disableAllHooks') is True
        env = said.get('env')
    except (FileNotFoundError, NotADirectoryError):
        return ''
    except (OSError, ValueError, AttributeError, RecursionError):
        return f'.claude/{name} of this project cannot be parsed'
    if off:
        return f'.claude/{name} of this project sets disableAllHooks'
    if isinstance(env, dict) and any(map(MISLEADING.fullmatch, env)):
        return f'.claude/{name} of this project sets in "env" a variable ' \
            'that can mislead the hook'
    return ''


def nearest_git(folder):
    p = pathlib.Path(folder)
    return str(next((d for d in (p, *p.parents)
                     if os.path.lexists(d / '.git')), p))


def upwards(folder):
    """The folder and its parents up to the top of its own working tree;
    outside one, the folder alone. When git does not answer, the nearest
    parent holding .git is the top."""
    here = os.path.realpath(folder)
    said = project_policy.git(here, 'rev-parse', '--show-toplevel')
    top = os.path.realpath(said) if said else nearest_git(here)
    yield here
    if os.path.commonpath([here, top]) != top:
        return
    while here != top:
        here = os.path.dirname(here)
        yield here


def hooks_off(folders):
    """Why a settings file of these folders takes the hook away, or ''."""
    for folder in folders:
        for name in SETTINGS:
            why = settings_problem(
                os.path.join(folder, '.claude', name), name)
            if why:
                return why
    return ''


class Launched(gate.Policy):
    """For check, run and show: they can still refuse where no hook runs."""

    def __init__(self, folders, path=None, unread=False):
        super().__init__(folders, path, unread)
        judged = [d for f in folders if f for d in upwards(f)]
        self.off = hooks_off(dict.fromkeys(
            [*judged, *filter(None, self.roots)]))

    def allows(self, call):
        return self.off or super().allows(call)

    def step(self, call):
        return 'hooks' if self.off else super().step(call)


def catalogue_names(cat):
    """Every provider, connector and service the catalogue names."""
    rules = cat['programs'].values()
    names = gate.models(cat) | {r.get('provider') for r in rules} | {
        r.get('question', {}).get('provider') for r in rules}
    return names - {None} | {*cat['connectors'], 'websearch', 'webfetch'}


def unknown_names(cat, entries):
    """Ranks of the entries holding a name the catalogue does not know."""
    known = set(map(gate.dashed, catalogue_names(cat)))
    return ', '.join(
        str(n) for n, e in enumerate(entries, 1) if not known.issuperset(
            gate.dashed(x) for k in ('providers', 'connectors', 'deny')
            for x in e.get(k, [])))


def names_by_family(cat, policy):
    """The catalogue's names, and those this project lists itself."""
    found = [e for e in policy.found if e]
    out = {f: set() for f in FAMILIES}
    known = catalogue_names(cat)
    for e in found:
        known |= set(map(gate.dashed, [
            *e.get('providers', []), *e.get('connectors', []),
            *e.get('deny', [])]))
    for name in known:
        out[policy.family(cat, name)].add(name)
    for names in out.values():
        names.add(OTHER)
    return out


def verdicts(policy, family, names):
    """(allowed, refused, denied) among these names, as Policy answers."""
    yes, no, denied = [], [], []
    for name in sorted(names, key=lambda n: (n == OTHER, n)):
        call = gate.Call(name, family)
        said = 'any other' if name == OTHER else name
        if not policy.allows(call):
            yes.append(said)
        else:
            (denied if policy.denied(call) else no).append(said)
    return yes, no, denied


def lines(cat, policy):
    """One fact per line, in a fixed order; no name or path of a project."""
    yield f'class: {policy.kind()}'
    if len(policy.roots) > 1:
        yield f'judged: {len(policy.roots)} projects, the strictest counts'
    if policy.broken:
        yield 'list: cannot be used, questions are refused too: ' \
            'bash ~/.claude/lib/project-policy.sh check'
    if policy.off:
        yield f'hooks: {policy.off}: check and run refuse every provider'
    for family, names in names_by_family(cat, policy).items():
        first = 'open' if family == 'question' else 'allowed'
        rows = verdicts(policy, family, names)
        for head, row in zip((first, 'refused', 'denied'), rows):
            yield f'{family} {head}: {", ".join(row) or "none"}'
    yield CHECKED
    yield f"own names public: {'yes' if policy.free_names() else 'no'}"
    warning = project_policy.unnamed_warning(policy.entries)
    if warning:
        yield f'warning: {warning}'
    yield CHANGE
