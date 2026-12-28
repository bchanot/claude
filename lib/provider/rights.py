"""What a project may do and why (`provider.sh show`), and the settings of a
repository that take the hook away. Every verdict comes from Policy.allows."""
import json
import os

import gate
import project_policy

SETTINGS = ('settings.json', 'settings.local.json')
FAMILIES = ('model', 'connector', 'question')
# stands for every name no list holds: too short to be listed
OTHER = '*'
CHANGE = ('change: only the user, in ~/.claude/project-policy.json '
          '(docs/PROVIDERS.md)')


def settings_problem(path, name):
    try:
        with open(path, encoding='utf-8-sig') as h:
            off = json.load(h).get('disableAllHooks') is True
    except (FileNotFoundError, NotADirectoryError):
        return ''
    except (OSError, ValueError, AttributeError, RecursionError):
        return f'.claude/{name} of this project cannot be parsed'
    return f'.claude/{name} of this project sets disableAllHooks' if off \
        else ''


def upwards(folder):
    """The folder and its parents up to the top of its own working tree;
    outside one, the folder alone."""
    here = os.path.realpath(folder)
    said = project_policy.git(here, 'rev-parse', '--show-toplevel')
    top = os.path.realpath(said) if said else here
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


def catalogued(cat):
    """Every provider the catalogue can name."""
    rules = cat['programs'].values()
    names = {r.get('provider') for r in rules}
    names |= {r.get('question', {}).get('provider') for r in rules}
    names |= {*cat['hosts'].values(), *cat['libraries'].values()}
    for key in cat['keys']:
        names |= set(gate.owners(cat['keys'], key, ''))
    names |= {*cat['graphify']['by_key'], 'bedrock', 'websearch', 'webfetch'}
    return names - {None}


def names_by_family(cat, policy):
    """The catalogue's names, and those this project lists itself."""
    found = [e for e in policy.found if e]
    out = {f: set() for f in FAMILIES}
    known = catalogued(cat)
    for name in known | {n for e in found for n in e.get('providers', [])}:
        out[gate.family_of(cat, name)].add(name)
    for e in found:
        out['connector'] |= set(e.get('connectors', []))
        out['connector'] |= set(e.get('deny', [])) - known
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
    if policy.off:
        yield f'hooks: {policy.off}: check and run refuse every provider'
    for family, names in names_by_family(cat, policy).items():
        first = 'open' if family == 'question' else 'allowed'
        rows = verdicts(policy, family, names)
        for head, row in zip((first, 'refused', 'denied'), rows):
            yield f'{family} {head}: {", ".join(row) or "none"}'
    yield f"own names public: {'yes' if policy.free_names() else 'no'}"
    warning = project_policy.unnamed_warning(policy.entries)
    if warning:
        yield f'warning: {warning}'
    yield CHANGE
