"""Reader of the private project list, ~/.claude/project-policy.json.

Absent, unreadable, malformed or writable by others: PolicyError. Callers
treat an error, and a project that is not listed, as the strictest case.
A repository cannot widen anything here: the list lives outside every one.
"""
import json
import os
import re
import subprocess
import sys
import unicodedata

CLASSES = ('personal', 'client')
LISTS = ('providers', 'connectors', 'deny', 'names')
# folder names too common to be forbidden words
GENERIC = set('''admin api app apps archive archives assets back backend blog
client clients code common commun config core current dashboard demo dev docs
documents front frontend infra landing lib main misc mobile modules old perso
platform portfolio project projects projets repo repos scripts server services
shared shop site sites src static store test tests theme themes tmp tools web
webapp website websites work www'''.split())
# folders named after what they are built with
TOOLS = set('''android angular ansible astro directus django docker drupal
electron expo express firebase flask flutter gatsby golang graphql grafana
java javascript joomla kotlin kubernetes laravel magento mongodb mysql nest
nestjs next nextjs nginx node nodejs nuxt odoo php postgres postgresql
prestashop prisma python rails react redis remix ruby rust shopify spring
storybook strapi stripe supabase svelte swift symfony tailwind terraform
typescript vite vue vuejs webpack woocommerce wordpress'''.split())
# legal forms, with or without their dots: nobody says them
LEGAL = set('''earl ei eirl eurl gaec gie gmbh inc llc ltd sa sarl sas sasu scea
sci sccv scm scop scp selarl selas snc sprl srl'''.split())
# trades, articles and words of everybody: they name nobody alone. No such
# list is complete: a form left out by mistake is declared with its full name
EVERYDAY = set('''agence and associes association atelier ateliers auberge
boucherie boulangerie brasserie cabinet cafe camping clinique cloud
communication compagnie conseil conseils data design digital domaine ecole
entreprise epicerie etablissements ets et express fils formation freres
garage group groupe hotel immobilier imprimerie informatique institut
international librairie maison marketing menuiserie numerique open
patisserie pharmacie plomberie restaurant salon service societe solutions
sons source studio traiteur transport transports
d de des du l la le les the'''.split())
JOINERS = {'and', 'et'}
# initials with their dots, `J.P.` or `A.B.C`
DOTTED = r'(?<!\w)[^\W\d_](?:\.[^\W\d_](?!\w))+\.?'
# what may stand between spread initials: a sign or a pair, the same all along
SIGNS = ('.', '-', ' ', *(a + b for a in '.- ' for b in '.- '))
# a sign as typed, or as a text copied from a page writes it (no-break ones)
TYPED = {'.': r'\.', '-': '[-\u2011]', ' ': '[ \xa0\u202f]'}
FLAGS = ('public_names', 'generic_folder')
KEYS = {'path', 'class', *FLAGS, *LISTS}


class PolicyError(Exception):
    """The list cannot be trusted; the message never quotes its content."""


def default_path():
    return os.path.join(os.path.expanduser('~'), '.claude',
                        'project-policy.json')


def git(cwd, *args):
    env = {k: v for k, v in os.environ.items() if not k.startswith('GIT_')}
    try:
        r = subprocess.run(['git', '-C', cwd, *args], env=env, timeout=5,
                           capture_output=True, text=True)
    except (OSError, subprocess.SubprocessError):
        return ''
    return r.stdout.strip() if r.returncode == 0 else ''


def recorded(top):
    """Whether git lists this folder among the worktrees of its repository:
    a `.git` file can name any repository, the reverse link cannot lie."""
    rows = git(top, 'worktree', 'list', '--porcelain').split('\n')
    return os.path.realpath(top) in {
        os.path.realpath(r[9:]) for r in rows if r.startswith('worktree ')}


def same_repository(top, common):
    """`core.worktree` can name any folder: ask that folder."""
    own = git(top, 'rev-parse', '--path-format=absolute', '--git-common-dir')
    return os.path.realpath(own) == os.path.realpath(common)


def project_root(cwd):
    """Main checkout of the repository holding cwd, '' outside of one. A
    repository that lies about its place gives the folder itself: it still
    counts, as unknown or as what the list says of that folder."""
    said = git(cwd, 'rev-parse', '--path-format=absolute',
               '--git-common-dir', '--show-toplevel') if cwd else ''
    if said.count('\n') != 1:
        return ''
    common, top = said.split('\n')
    main = os.path.realpath(os.path.dirname(common))
    top = os.path.realpath(top)
    here = os.path.realpath(cwd)
    if os.path.commonpath([here, top]) != top:
        return here
    if os.path.basename(common) == '.git' and (main == top or recorded(top)):
        return main
    return top if same_repository(top, common) else here


def in_repository(folder):
    """A .git entry here or above, or a bare repository. By the disk alone:
    git can be made to fail, and a failure must not read as « none »."""
    up = [folder]
    while os.path.dirname(up[-1]) != up[-1]:
        up.append(os.path.dirname(up[-1]))
    return '.git' in folder.split(os.sep) or any(
        os.path.lexists(os.path.join(d, '.git')) or all(
            os.path.exists(os.path.join(d, n))
            for n in ('HEAD', 'objects', 'refs')) for d in up)


def check_file(path):
    try:
        st = os.stat(path)
    except FileNotFoundError:
        raise PolicyError('list absent, the user creates it with '
                          'project-policy.sh init') from None
    except OSError:
        raise PolicyError('list unreadable') from None
    if st.st_uid != os.getuid() or st.st_mode & 0o077:
        raise PolicyError('list readable or writable by others: chmod 600')
    if in_repository(os.path.dirname(os.path.realpath(path))):
        raise PolicyError('list inside a git repository')


def bare(text):
    """Small letters without their accents."""
    return ''.join(c for c in unicodedata.normalize('NFD', text.lower())
                   if not unicodedata.combining(c))


def legal_or_initials(dotted):
    """`S.A.R.L.` is one word, `J.P.` stays two."""
    glued = dotted.replace('.', '')
    return f"{glued if bare(glued) in LEGAL else dotted.replace('.', ' ')} "


def words(name):
    """Words of a name, `S.A.R.L.` read as one; "&" stays, it joins two."""
    dotted = re.sub(DOTTED, lambda m: legal_or_initials(m[0]), name)
    return re.findall(r'[^\W_]+|&', dotted)


def without_legal(name):
    """Words of a name, its legal form gone at both ends."""
    said = words(name)
    while said and bare(said[-1]) in LEGAL:
        said.pop()
    while said and bare(said[0]) in LEGAL:
        said.pop(0)
    return said


def telling(said):
    """Those of these words that can name somebody."""
    return [w for w in said if sum(map(str.isalpha, w)) > 2
            and bare(w) not in EVERYDAY | GENERIC | TOOLS]


def protected(names):
    """The declared names, and each without its legal form when two real
    words are left, one of them not everybody's: `A & B`, `8 Mai` or `Web
    Design` would forbid ordinary text. Nothing else is guessed."""
    out = dict.fromkeys(names)
    for said in map(without_legal, names):
        if telling(said) and sum(len(w) > 2 for w in said) > 1:
            out[' '.join(said)] = None
    return list(out)


def variants(name):
    """Shorter ways people may write a name: without its trade and article,
    without what follows "&"."""
    whole_name = without_legal(name)
    cut = next((k for k, w in enumerate(whole_name)
                if w == '&' or bare(w) in JOINERS), len(whole_name))
    for said in (whole_name, whole_name[:cut]):
        yield said
        while said and bare(said[0]) in EVERYDAY:
            said = said[1:]
        yield said


def initials(name):
    """Letters of a name that is three initials or more with their dots and
    nothing else, '' for any other."""
    name = unicodedata.normalize('NFC', name)
    letters = name.replace('.', '')
    return letters if len(letters) > 2 and re.fullmatch(DOTTED, name) else ''


def joined(said):
    """Whether an "et" or "and" stands between these words and they are more
    than initials: two characters or more each, three for one of them."""
    sizes = [len(w) for w in said if bare(w) not in JOINERS and w != '&']
    return any(bare(w) in JOINERS for w in said[1:-1]) \
        and min(sizes, default=0) > 1 and max(sizes) > 2


def unsaid(name):
    """What `check --names` offers beside the variants: the first of two
    words, and the name without its legal form when it is initials or holds
    a joiner."""
    said = without_legal(name)
    if len(said) == 2 and telling(said[:1]):
        yield said[:1]
    if joined(said) and any(bare(w) not in EVERYDAY | GENERIC | TOOLS
                            for w in said if w != '&'):
        yield said
    for dotted in re.findall(DOTTED, name):
        if list(initials(dotted)) == said:
            yield [dotted]


def declared_as(e):
    """Patterns of the names of an entry, each one whole."""
    return [re.compile(whole(word(n, True))) for n in e['names']]


def offered(e):
    """Shorter forms of the names of an entry that nothing protects yet:
    `check --names` lists them, the user adds to "names" those people
    write."""
    known = declared_as(e)
    out = {}
    for said in (v for n in e['names']
                 for v in (*filter(telling, variants(n)), *unsaid(n))):
        text = ' '.join(w for w in said if w != '&')
        if not any(k.fullmatch(text) for k in known):
            out[text] = None
    return list(out)


def why_not(said):
    """Why a name without its legal form is not offered, in a few words."""
    parts = [bare(w) for w in said if w != '&' and bare(w) not in JOINERS]
    if [len(w) for w in parts] == [1, 1] and len(said) == 2:
        return 'two initials'
    if set(parts) <= EVERYDAY | GENERIC | TOOLS:
        return 'everyday words'
    return 'parts too short'


def as_written(name, said):
    """These words of a name in its own writing: `J.P.` keeps its dots."""
    dotted = [d for d in re.findall(DOTTED, name)
              if list(d.replace('.', '')) == said]
    return (dotted or [' '.join(said)])[0]


def held_back(e):
    """Names without their legal form that are neither protected nor offered,
    each with why: `check --names` lists them apart."""
    more, out = set(offered(e)), {}
    for name in e['names']:
        said = without_legal(name)
        if not said or said == words(name):
            continue
        form = as_written(name, said)
        spaced = ' '.join(w for w in said if w != '&')
        if more.isdisjoint((form, spaced)) \
                and not any(k.fullmatch(form) for k in declared_as(e)):
            out[form] = why_not(said)
    return out


def own_folder():
    """Where this file really is: the repository it belongs to is the
    ordinary text `check --names` measures against."""
    return os.path.dirname(os.path.realpath(__file__))


def tracked_files(folder):
    """Files git tracks in the repository holding folder, none when git
    cannot say. A .env file and whatever goes through a link stay closed."""
    try:  # a path that is no UTF-8 leaves the repository unmeasured
        top = git(folder, 'rev-parse', '--show-toplevel')
        # core.fsmonitor may name a program of that repository: not run
        names = git(top, '-c', 'core.fsmonitor=false', 'ls-files',
                    '-z').split('\0') if top else []
    except UnicodeDecodeError:
        return []
    paths = [os.path.join(top, n) for n in names if n and '.env' not in n]
    return [p for p in paths
            if os.path.realpath(p) == p and os.path.isfile(p)]


def text_of(path):
    """Content of a text file, '' for a binary or an unreadable one."""
    try:
        with open(path, 'rb') as h:
            data = h.read()
    except OSError:
        return ''
    return '' if b'\0' in data else data.decode('utf-8', 'replace')


def count_lines(text, wanted, count):
    """Add to count the lines of a text that hold each form, read as the
    commit check reads a line. wanted: form to (its words, its pattern)."""
    import commit_shapes
    flat = bare(text)
    # the pattern is slow, and asked only where every word of the form is
    here = [f for f, (parts, _) in wanted.items()
            if all(p in flat for p in parts)]
    rows = zip(text.split('\n'), flat.split('\n')) if here else ()
    for line, low in rows:
        for f in here:
            parts, found = wanted[f]
            count[f] += all(p in low for p in parts) and commit_shapes.named(
                commit_shapes.plain(line), found)


def held(forms, folder):
    """Lines of the tracked text of a repository that hold each form; None
    when nothing could be measured."""
    files = tracked_files(folder) if forms else []
    if forms and not files:
        return None
    # `python3 -I` leaves the folder of this file out of the path
    sys.path.append(os.path.dirname(os.path.realpath(__file__)))
    wanted = {f: ([w for w in re.split(r'[\W_]+', bare(f))
                   if w and w not in JOINERS],
                  re.compile(whole(word(f, True)))) for f in forms}
    count = dict.fromkeys(forms, 0)
    for path in files:
        count_lines(text_of(path), wanted, count)
    return count


def check_entry(e, n):
    if not isinstance(e, dict) or set(e) - KEYS:
        raise PolicyError(f'entry {n}: unknown key')
    p = e.get('path')
    if not isinstance(p, str) or not p.startswith(('/', '~/')):
        raise PolicyError(f'entry {n}: path must be absolute')
    if e.get('class') not in CLASSES:
        raise PolicyError(f'entry {n}: class must be personal or client')
    for k in LISTS:
        v = e.get(k, [])
        if not isinstance(v, list) or not all(
                isinstance(x, str) and len(x) > 2 for x in v):
            raise PolicyError(f'entry {n}: {k} must be a list of names, '
                              'three characters or more each')
    for k in FLAGS:
        if not isinstance(e.get(k, False), bool):
            raise PolicyError(f'entry {n}: {k} must be true or false')
    return {**e, 'names': protected(e.get('names', [])),
            'path': os.path.realpath(os.path.expanduser(p))}


def load(path=None):
    """Validated entries. Raises PolicyError."""
    path = path or default_path()
    check_file(path)
    try:
        with open(path, encoding='utf-8') as h:
            d = json.load(h)
    except json.JSONDecodeError as e:
        raise PolicyError(f'list unparsable, line {e.lineno}') from None
    except (OSError, ValueError):
        raise PolicyError('list unparsable') from None
    if not isinstance(d, dict) or d.get('version') != 1 \
            or not isinstance(d.get('projects'), list):
        raise PolicyError('list must hold version 1 and projects')
    out = [check_entry(e, n) for n, e in enumerate(d['projects'], 1)]
    if len({e['path'] for e in out}) != len(out):
        raise PolicyError('same path listed twice')
    return out


def entry_for(entries, root):
    """Entry of a project root, or None (unknown: the strictest rules).

    A personal entry covers exactly its repository. A client entry also
    covers everything below its folder, nested repositories included.
    """
    if not root:
        return None
    exact = [e for e in entries if e['path'] == root]
    if exact:
        return exact[0]
    above = [e for e in entries if e['class'] == 'client'
             and root.startswith(e['path'].rstrip('/') + '/')]
    return max(above, key=lambda e: len(e['path'])) if above else None


def repositories(folder, depth=2):
    """The folder when it is a repository, else those found below it."""
    if os.path.exists(os.path.join(folder, '.git')):
        return [folder]
    try:
        with os.scandir(folder) as it:
            below = [e.path for e in it if not e.name.startswith('.')
                     and e.is_dir(follow_symlinks=False)] if depth else []
    except OSError:
        return []
    return [r for b in below for r in repositories(b, depth - 1)]


def folder_name(path):
    """Name of a folder, '' when it is too common to be a forbidden word."""
    name = os.path.basename(path)
    common = name.lower() in GENERIC | TOOLS \
        or not re.search(r'[^\W\d_]', name)
    return '' if common or len(name) < 3 else name


def chain(e, repository):
    """Folder names from an entry down to a repository it covers, usual ones
    (`web`, `wordpress`) left out. None at all with "generic_folder"."""
    if e.get('generic_folder'):
        return set()
    down = os.path.relpath(repository, e['path']).split(os.sep)
    return {folder_name(n) for n in [e['path'], *down]} - {''}


def covered(e, listed):
    """Repositories of a client entry, two levels down at most, those with
    an entry of their own left out; the folder itself when there is none."""
    here = e['path']
    found = repositories(here) if os.path.isdir(here) else []
    return [r for r in found if r == here or r not in listed] or [here]


def names_of(e, listed):
    """Protected names of one client entry: the declared ones, and those of
    the folders down to each repository."""
    return set(e.get('names', [])).union(
        *(chain(e, r) for r in covered(e, listed)))


def private_names(entries):
    """Names to keep out of a public text: those of the clients, and what
    the user declared for a project of their own."""
    listed = {e['path'] for e in entries}
    return sorted({n for e in entries for n in (
        names_of(e, listed) if e['class'] == 'client'
        else e.get('names', []))})


def subfolders(folder):
    try:
        with os.scandir(folder) as it:
            return sorted(d.name for d in it if not d.name.startswith('.')
                          and d.is_dir(follow_symlinks=False))
    except OSError:
        return []


def lacking(e, listed):
    """First folders of a client entry whose own name is not protected: a
    usual word, or no repository found in them, and no declared name that
    looks like theirs. For `check`, which tells them."""
    here, said = e['path'], [whole(word(n, True)) for n in e.get('names', [])]
    if os.path.exists(os.path.join(here, '.git')):
        return []
    repos = covered(e, listed)
    out = []
    for name in subfolders(here):
        top = os.path.join(here, name)
        below = [r for r in repos if r == top or r.startswith(top + os.sep)]
        kept = below and folder_name(name) and not e.get('generic_folder')
        if top in listed or kept or any(re.search(w, name) for w in said):
            continue
        out.append(name)
    return out


def unnamed(entries):
    """Rank in the list of each client entry that protects no name at all."""
    listed = {e['path'] for e in entries}
    return [n for n, e in enumerate(entries, 1)
            if e['class'] == 'client' and not names_of(e, listed)]


def unnamed_warning(entries):
    """One line, without any name or path, '' when there is nothing."""
    ranks = ', '.join(map(str, unnamed(entries)))
    if not ranks:
        return ''
    return f'client without a protected name: entry {ranks} of the ' \
        'private list, fill in its "names"'


def public_names(entries, root):
    """What "public_names" frees for a project: its own names, never those
    of another client, and nothing else than a name."""
    e = entry_for(entries, root)
    if not e or not e.get('public_names'):
        return set()
    return {*e.get('names', []), os.path.basename(root), *chain(e, root)}


ACCENTS = {'a': 'àâäáãå', 'c': 'ç', 'e': 'éèêë', 'i': 'îïíì', 'n': 'ñ',
           'o': 'ôöóòõ', 'u': 'ùûüú', 'y': 'ÿý'}
MARK = '[\u0300-\u036f]?'


def letter(c):
    """A letter as written, or its base letter with any accent. A plain one
    that takes no usual accent stays alone: the pattern must stay quick."""
    base, *rest = unicodedata.normalize('NFD', c)
    if not all(map(unicodedata.combining, rest)):
        return re.escape(c)
    if not rest and base not in ACCENTS:
        return re.escape(c)
    forms = sorted({c, base, *ACCENTS.get(base, '')})
    return f'[{"".join(forms)}]' + MARK


def spelled(part):
    """Regex text of a part of a name, with or without its accents."""
    return ''.join(map(letter, part))


# between two parts of a declared name: any sign, "and" in any spelling;
# glued, it asks three characters on each side: `B & S` is not in "bands"
BETWEEN = (r'(?:[\W_]|(?<=[\W_])(?:amp|and|et)(?=[\W_])'
           r'|(?<=[^\W_]{3})(?:and|et)(?=[^\W_]{3}))*')


def capital(c):
    """A capital letter, with any of its usual accents or none."""
    base = unicodedata.normalize('NFD', c.upper())[0]
    forms = {base, c.upper(), *ACCENTS.get(base.lower(), '').upper()}
    return f'[{"".join(sorted(forms))}]' + MARK


def spread(letters, sign):
    """These letters with this sign between them, never a part of a longer
    run of single letters written the same way."""
    single = r'[^\W\d_]'
    # after ". " a small letter is a word of the sentence
    then = r'(?-i:[A-ZÀ-ÖØ-Þ])' if sign == '. ' else single
    mark = ''.join(TYPED[c] for c in sign)
    body = mark.join(spelled(bare(c)) for c in letters)
    return (rf'(?<!(?<![^\W_]){single}{mark}){body}'
            rf'(?!{mark}{then}(?![^\W_]))')


def writings(letters):
    """The usual writings of initials: glued in capitals only, or spread out
    in any case."""
    glued = ''.join(map(capital, letters))
    # the first letter is looked at once, not once for each sign
    first = spelled(bare(letters[0]))
    apart = '|'.join(spread(letters, s) for s in SIGNS)
    return rf'(?<![^\W_])(?-i:{glued})(?![^\W_])|(?={first})(?:{apart})'


def loose(said, declared):
    """The parts of a name with what may stand between them."""
    inner = [w for w in said[1:-1] if not declared or w not in JOINERS]
    parts = map(spelled, [*said[:1], *inner, *said[1:][-1:]])
    return (BETWEEN if declared else r'[-_.]').join(parts)


def plain_words(name):
    """Words of a name in small letters, without their accents."""
    plain = ''.join(c for c in unicodedata.normalize('NFC', name.lower())
                    if not unicodedata.combining(c))
    return [w for w in re.split(r'[\W_]+', plain) if w]


def usual_word(name, declared):
    """A name as written, or its words with what may stand between them;
    initials alone as written only. A page of a site frees these writings of
    its names, and no other."""
    said = plain_words(name)
    if declared and not any(len(w) > 1 for w in said):
        return re.escape(name)
    body = loose(said, declared)
    return f'{re.escape(name)}|{body}' if body else re.escape(name)


def word(name, declared):
    """A declared name is found whatever separates its parts ("Acme Shop",
    acme-shop, acmeshop, "Acme & Shop"). A folder name keeps a sign between
    them: with a space, `easy-read` would forbid two ordinary words. What is
    written as the name is always found."""
    said = plain_words(name)
    more = []
    if declared and not any(len(w) > 1 for w in said):
        # initials: no other writing below three, or without dots
        if initials(name):
            more = [writings(initials(name))]
    elif declared and joined(said):  # `joetfils`, the "et" glued
        more = [spelled(''.join(said))]
    return '|'.join([usual_word(name, declared), *more])


def whole(body):
    """The same text as a whole word, in any case."""
    return rf'(?i)(?<![a-z0-9])({body})(?![a-z0-9])'


def names_pattern(entries, free=(), roots=()):
    """Regex text that finds a private name as a whole word, '' if none.
    roots: the projects at hand, protected even when found too deep."""
    free = {n.lower() for n in free}
    said = {n for e in entries for n in e.get('names', [])}
    own = ((entry_for(entries, r), r) for r in roots)
    here = {n for e, r in own if e and e['class'] == 'client'
            for n in chain(e, r)}
    body = '|'.join(word(n, n in said)
                    for n in sorted({*private_names(entries), *here})
                    if n.lower() not in free)
    return whole(body) if body else ''


def init():
    path = default_path()
    os.makedirs(os.path.dirname(path), exist_ok=True)
    flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL
    try:
        with open(os.open(path, flags, 0o600), 'w') as h:
            h.write('{"version": 1, "projects": []}\n')
    except FileExistsError:
        print('already there, left as it is')
        return 0
    print(f'{path} created: every project is unknown until you list it')
    return 0


def remarks(e, left):
    """(serious, sentence) about the folders left without a name. Under an
    entry with a name of its own, they may be parts of one client."""
    if chain(e, e['path']):
        kinds = [(False, left, 'covered by the name of the entry only')]
    else:
        usual = [n for n in left if not folder_name(n)]
        kinds = [(True, [n for n in left if n not in usual],
                  'without a protected name'),
                 (False, usual, 'with a usual name')]
    return [(serious, f'{len(n)} folder{"s" * (len(n) > 1)} {what}')
            for serious, n, what in kinds if n]


def apart_line(form, why, count):
    """A form set apart: why, and its lines when they could be counted."""
    if count is None:
        return f'{form} ({why})'
    return f'{form} ({why}, {count[form]} line{"s" * (count[form] != 1)})'


def tell_offers(k, more, back, count):
    """The shorter forms, for `check --names`: one that ordinary text holds
    is not proposed, and listed apart with those held back, each with why and
    its count. count: None when it could not be measured."""
    apart = {f: "already in this repository's texts"
             for f in more if count and count[f]}
    free = [f for f in more if f not in apart]
    apart.update(back)
    none = 'nothing to propose' if apart else 'nothing more'
    print(f'entry {k} does not protect: ' + (', '.join(free) or none))
    if (more or back) and count is None:
        print(f'note entry {k}: could not be measured against ordinary text '
              '(no repository or no git here)')
    if apart:
        print(f'entry {k}: not proposed: '
              + ', '.join(apart_line(f, w, count) for f, w in apart.items()))


def tell(k, e, listed, shown, count):
    """What check says of one client entry; whether something is missing."""
    names, left = sorted(names_of(e, listed)), lacking(e, listed)
    print(f'entry {k}, client: {len(names)} protected names')
    said = remarks(e, left)
    for serious, what in said:
        print(f'{"WARNING" if serious else "note"} entry {k}: {what}: a '
              'client goes to "names" (check --names lists them)')
    more = offered(e)
    if more:
        print(f'note entry {k}: {len(more)} variant{"s" * (len(more) > 1)} '
              'of its names not protected: add to "names" those people write '
              '(check --names lists them)')
    if shown:
        print(f'entry {k} protects: ' + ', '.join(names))
        print(f'entry {k} leaves out: ' + (', '.join(left) or 'nothing'))
        tell_offers(k, more, held_back(e), count)
    return any(serious for serious, _ in said)


def tell_clients(entries, shown):
    """What check says of each client entry, True for one that misses
    something. With the words (shown), the repository is read once for all."""
    listed = {e['path'] for e in entries}
    clients = [(k, e) for k, e in enumerate(entries, 1)
               if e['class'] == 'client']
    count = held({f for _, e in clients for f in (*offered(e), *held_back(e))},
                 own_folder()) if shown else None
    return [tell(k, e, listed, shown, count) for k, e in clients]


def check(shown=False):
    """For the user after an edit: is the list usable, what does it miss.
    shown: with the words themselves, which are private."""
    try:
        entries = load()
    except PolicyError as err:
        print(f'refused: {err}. Until it is fixed, every project is unknown')
        return 1
    n = sum(e['class'] == 'client' for e in entries)
    print(f'usable: {len(entries) - n} personal, {n} client')
    bad = tell_clients(entries, shown)
    said = [f'entry {k}: this folder does not exist' for k, e
            in enumerate(entries, 1) if not os.path.isdir(e['path'])]
    said += [unnamed_warning(entries)] if unnamed(entries) else []
    for line in said:
        print(f'WARNING {line}')
    return 1 if said or any(bad) else 0


def show(cwd):
    try:
        entries = load()
        e = entry_for(entries, project_root(cwd) or os.path.realpath(cwd))
    except PolicyError as err:
        print(f'unknown ({err})')
        return 1
    print(e['class'] if e else 'unknown (not listed)')
    if e and entries.index(e) + 1 in unnamed(entries):
        print('WARNING client without a protected name: fill in its "names"')
    return 0


def main(argv):
    if argv == ['init']:
        return init()
    if argv in (['check'], ['check', '--names']):
        return check(len(argv) == 2)
    if argv[:1] == ['class'] and len(argv) < 3:
        return show(argv[1] if len(argv) == 2 else os.getcwd())
    print('usage: project-policy.sh init | check [--names] |'
          ' class [folder]',
          file=sys.stderr)
    return 2


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
