"""What the text of a question holds that must not leave: a secret, a
personal path, an internal address, a client name."""
import re
import urllib.parse

# token shapes that need no context
SECRET = re.compile(
    r'\b(sk-[A-Za-z0-9_-]{20,}|[rs]k_live_\w{16,}|gh[oprsu]_\w{30,}|'
    r'sb_secret_\w{20,}|SG\.[\w-]{16,}\.[\w-]{16,}|'
    r'github_pat_\w{30,}|glpat-[\w-]{18,}|AKIA[0-9A-Z]{16}|'
    r'xox[abprs]-[\w-]{10,}|AIza[\w-]{30,}|'
    r'eyJ[\w-]{10,}\.eyJ[\w-]{10,}\.)|-----BEGIN [A-Z ]*PRIVATE KEY')
# the password of a connection string, the token of a header
IN_PLACE = re.compile(
    r'(?i)(?:\b[a-z][a-z0-9+.-]*://(?P<user>[^\s/:@"\']*):'
    r'(?P<password>[^\s/@?#"\']{3,})@(?=[\w\[])|'
    r'(?:\bbearer\s+|\bauthorization\s*:\s*(?:(?:bearer|token|basic)\s+)?)'
    r'(?P<token>[\w.~+/=-]{24,}))')
# what follows "bearer" in a sentence: words joined by hyphens
SLUG = re.compile(r'[a-z]+(-[a-z]+)+')
# a value given to a name that says what it is
ASSIGNED = re.compile(
    r'(?i)(?<![a-z])(?:password|passwd|secret|api_key)["\']?\s*[:=](?![=>])'
    r'\s*(?:"([^"\n]*)"|\'([^\'\n]*)\'|([^\s"\',;&]+))')
PLACEHOLDER = re.compile(
    r'(?i)[<$].*|\{.*|\*+|\.{3}.*|x{4,}.*|change[-_]?me.*|your[-_].*|'
    r'pass|password|argon2(id|i|d)?|pbkdf2\w*|sha(256|512)\w*')
# a value that is code, a type, a list of rules or a path, not the value
CODE = re.compile(
    r'[A-Za-z_]\w*(\.\w+)*[\[(].*|'
    r'[A-Za-z_]\w*(\??\.[A-Za-z_]\w*)+!?|(\.{0,2}|~)/.*|'
    r'(String|Boolean|SecretStr|SecureString|ArrayBuffer|CryptoKey|KeyObject|'
    r'(Ui|I)nt(8|16|32)Array)!?|'
    r'(required|nullable|sometimes|bail|string|confirmed|present)'
    r'(\|\w+(:[\w,.]+)?)+|'
    r'[a-z-]+(\.[a-z-]+)+/[a-z-]+(\.v\d+)?')
HOME = re.compile(
    r'(?:/home/|/Users/|C:\\+Users\\+)'
    r'(?!(?:user|username|you|me|runner|node|ubuntu|vscode|circleci|app)'
    r'(?![\w-]|\.\w)|<)[\w.-]+')
PRIVATE_IP = (r'(?:10(?:\.\d{1,3}){3}|192\.168(?:\.\d{1,3}){2}|'
              r'172\.(?:1[6-9]|2\d|3[01])(?:\.\d{1,3}){2})')
# hosts every project names
PUBLIC = r'(?!(?:host\.docker|metadata\.google)\.internal(?![\w-]))'
# behind a scheme: any internal name
INSIDE = re.compile(
    rf'(?i)\w+://(?:[^/\s@]*@)?{PUBLIC}(?:{PRIVATE_IP}|'
    r'[\w.-]+\.(?:local|lan|internal|corp|intranet|home\.arpa))(?![\w.-])')
# without one: an address that is no network, a name no file or code takes
BARE = re.compile(
    rf'(?i)(?<![\w.-])(?:{PRIVATE_IP}(?!\w|\.\d|/\d{{1,2}}(?![\w/]))|'
    rf'{PUBLIC}(?:[\w-]+\.)+(?:internal|corp|lan)(?![\w-]|\.\w))')
LONGEST = 1000


def told(value):
    """Whether a value is one: long, mixed, neither placeholder nor code."""
    value = value.rstrip(')].:')
    kinds = sum(bool(re.search(rx, value))
                for rx in (r'[A-Za-z]', r'\d', r'[^\w.\s-]'))
    return len(value) >= 8 and kinds > 1 and not re.search(r'\s', value) \
        and not PLACEHOLDER.fullmatch(value) and not CODE.fullmatch(value)


def placed(m):
    """Whether what stands where a password or a token goes is one."""
    value = m['password'] or m['token']
    if PLACEHOLDER.fullmatch(value) or value == m['user']:
        return False
    return not (m['token'] and SLUG.fullmatch(value))


def secret(text):
    if SECRET.search(text) or any(map(placed, IN_PLACE.finditer(text))):
        return True
    return any(told(''.join(m.groups(''))) for m in ASSIGNED.finditer(text))


def private_part(text, bare, names, clients):
    """What this reading of a question holds that must stay, or ''. bare: the
    same without the address of its URLs."""
    if secret(text):
        return 'it holds a secret'
    if HOME.search(bare):
        return 'it holds a personal path'
    if INSIDE.search(text) or BARE.search(bare):
        return 'it holds an internal address'
    hit = re.search(names, text) if names else None
    if hit:
        rank = len(text[:hit.start()].split()) + 1
        theirs = clients()
        said = 'names a client project' if theirs and re.fullmatch(
            theirs, hit.group(0)) else 'holds a protected name'
        return f'it {said} (word {rank})'
    return ''


def problem(text, names, clients, sized=True):
    """Why this question must not leave as it is, '' when it may. Read as
    written and as a URL decodes it. names: pattern of every protected name;
    clients: gives that of the clients' own. sized: a long text is refused."""
    if sized and len(text) > LONGEST:
        return f'longer than {LONGEST} characters, probably code or a file'
    # URLs come off first: decoding would cut them short
    bare = re.sub(r'https?://[^\s?#]+', ' ', text)
    decode = urllib.parse.unquote_plus
    return private_part(text, bare, names, clients) or private_part(
        decode(text), decode(bare), names, clients)
