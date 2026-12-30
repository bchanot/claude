"""The shapes lib/commit_check.py looks for, and the judges of those whose
shape alone is not enough. Text only: nothing here reads the machine."""
import re

# no-break and narrow spaces of a text copied from a page
ODD_SPACES = re.compile(r'[\xa0\u2000-\u200a\u202f\u205f\u3000]')
# where a camelCase word changes word
HUMP = re.compile(r'(?<=[^\W_A-Z])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])')
# whole hosts that reach nobody: reserved names, this machine
RESERVED = (r'(localhost(\.localdomain)?|127(\.\d{1,3}){3}'
            r'|([\w-]+\.)*example\.(com|org|net)'
            r'|([\w-]+\.)+(example|test|invalid|localhost))')
# a password that hides one, or stands for one
MASK = r'(?-i:[*xX\u2022\u2026]+|USER|PASSWORD|PASS|HOST)'
# ${...} and <...>; a user name may be one, whatever ":" it holds
VARIABLE = r'\$\{[^/\s@{}]*\}|<[^/\s@<>]*>'
# all that excuses a password, as a whole: a mask, $VAR, ${...}, <...>
STAND_IN = rf'(?:{MASK}|\$\w+|{VARIABLE})'
# space, dot, dash, slash, en dash
SEP = r'[ .\-/\u2013]'
# nothing glued before a number, a word and its dot or hyphen excepted
START = r'(?:(?<![\w.+-])|(?<=[^\W\d_][.\-]))'
# numbers the French and US authorities keep for fiction
FICTION = ('019900', '026191', '035301', '046571', '053649', '063998')
US_FICTION = re.compile(
    r'\(?\+1\)?[ .\-]?\(?[2-9]\d\d\)?[ .\-]?555[ .\-]?01\d\d(?!\d)')
# The two forms are searched apart, so that neither hides the other. French:
# with its prefix, national in pairs (one separator, not after a year), or a
# compact mobile
PHONE = (r'(?=[(+0])' + START + r'(?:'
         r'(?:\((?:\+|00)33\)|(?:\+|00)33)~?(?:\(0\)~?)?[1-9](?:~?\d\d){4}'
         r'|(?<!(?:19|20)\d\d[ .\-/])0[1-9](?P<sep>~)\d\d(?:(?P=sep)\d\d){3}'
         r'|0[67]\d{8}'
         r'|0[67]\d\d(?P<four>~)\d{3}(?P=four)\d{3}'
         r')(?!\w|[.\-]\d)').replace('~', SEP)
# a French mobile as an export holds it, without "+": a whole field only
FIELD_PHONE = r'(?<![^\t,;|"\'])33[67]\d{8}(?![^\t,;|"\'\r])'
# any other country: "+", its code, then groups counted one by one
ABROAD = re.compile(r'(?=[(+])' + START
                    + r'(\()?\+(?!33)([1-9]\d{0,2})(?(1)\))(?!\w)')
# a date is no group of a number, the ISO form neither
GROUP = re.compile(
    r'(?:~?\((\d{1,4})\))?(?:~|(?<=\)))(?!\d\d?/\d\d?/\d\d)'
    r'(?!(?:19|20)\d\d-\d\d-\d\d(?!\d))(\d+)(?!\w)'
    .replace('~', SEP))
# in groups split by spaces or by dashes, or compact, the word IBAN glued
IBAN = (r'[A-Z]{2}\d{2}(?:(?: ?[A-Z0-9]{4}){2,7}(?: ?[A-Z0-9]{1,3})?'
        r'|(?:-[A-Z0-9]{4}){2,7}(?:-[A-Z0-9]{1,3})?)\b')
# base64 around a compact number; a "=" before it ends a key, it is no padding
BEFORE = re.compile(r'[A-Za-z0-9+/]*\Z')
AFTER = re.compile(r'[A-Za-z0-9+/=]{0,41}')
# what tells an encoded blob from a second number or a BIC beside the first
SMALL = re.compile('[a-z]')
HEX = '[0-9a-f]'
HASH = re.compile(rf'(?i){HEX}{{32}}|{HEX}{{40}}')
UUID = f'{HEX}{{8}}-{HEX}{{4}}-{HEX}{{4}}-{HEX}{{4}}-{HEX}{{12}}'
# an id made of one repeated digit is a placeholder
REPEATED = re.compile(
    rf'(?i)(?<!{HEX})({HEX})\1{{7}}-\1{{4}}-\1{{4}}-\1{{4}}-\1{{12}}')
ID_WORD = '(session|transcript|resume)'
TRANSCRIPT_KEYS = re.compile(
    r'\\?"(parentUuid|isSidechain|toolUseResult|requestRef|promptId|'
    r'attributionSkill|sessionId|leafUuid|logicalParentUuid|gitBranch|'
    r'requestId)\\?"\s*:')
# keys no other format uses: one is enough, else two are asked
ALONE = {'leafUuid', 'toolUseResult'}
# a line of a conversation, whole or cut short, whatever its other keys
SPOKEN = re.compile(r'\\?"type\\?"\s*:\s*\\?"(?:user|assistant)\\?"')
MESSAGE = re.compile(r'\\?"message\\?"\s*:\s*\{')
ROLE = re.compile(r'\\?"role\\?"\s*:')
TAGS = ('system-reminder|pasted_content|task-notification|'
        'cross-session-message|agent-message|teammate-message|channel')
BLOCK = {
    'transcript-path': re.compile(r'\.claude/projects/-[A-Za-z0-9]'),
    'session-id': re.compile(
        rf'(?i){ID_WORD}[\w-]{{0,6}}[\W_].{{0,12}}{UUID}|{UUID}\.jsonl'
        rf'|{UUID}[\W_].{{0,6}}{ID_WORD}'),
    # [^\W_] is a letter or a digit: an underscore separates, as a sign does
    'agent-id': re.compile(rf'(?<![^\W_])(agent-)?a{HEX}{{16}}(?![^\W_])'),
    'pasted-conversation': re.compile(
        rf'(?:<|&lt;)({TAGS})(?![\w-])[^<>]{{0,200}}?(?<![a-zA-Z])(id|from)='),
    'url-credentials': re.compile(
        rf'://(?:{VARIABLE}|[^/\s:@"\'<>{{}}]){{0,99}}:'
        # a quote with a comma or a colon after it ends the address
        rf'(?!{STAND_IN}@)(?:(?!["\'][,:])[^/\s@]){{1,200}}@'
        rf'(?!(?i:{RESERVED})(?!\.?[\w-]))'),
    # labels up to the depth of a real host: a cut one would look reserved
    # the part before "@" takes accents, composed or not
    'email': re.compile(r'(?i)\b[\w.%+\u0300-\u036f-]{1,64}@'
                        r'((?:-|[^\W_]){1,63}\.){1,40}[^\W\d_]{2,24}'
                        r'(?![^\W_])'),
    'phone': re.compile(f'{PHONE}|{FIELD_PHONE}'),
    'known-session': re.compile(rf'(?i)(?<![^\W_]){UUID}(?![^\W_])'),
    'anthropic-key': re.compile(r'sk-ant-[A-Za-z0-9_-]{20,}'),
    # every start is tried: a false candidate must not swallow the next one
    'iban': re.compile(rf'(?i)(?=[A-Z]{{2}}\d)(?:\b|(?<=IBAN))(?=({IBAN}))'),
}
# a key that only holds the place of one: after its type ("api03-"), one
# character repeated to the end
FILLER = re.compile(r'sk-ant-(?:[a-z]+\d+-)?(.)\1+')
# the at sign as an address or a JSON string writes it
AT = re.compile(r'%40|(?<!\\)\\+u0040')
# the masked password of a login; the user name stays, it can be a mail
MASKED_LOGIN = re.compile(rf'(://[^/\s]*):(?:{MASK}|\$\w+)@')
MONTHS = ('janvier|f[eé]vrier|mars|avril|mai|juin|juillet|ao[uû]t|'
          'septembre|octobre|novembre|d[eé]cembre|january|february|march|'
          'april|may|june|july|august|september|october|november|december')
SHORT = (r'(?:jan|feb|mar|apr|may|jun|jul|aug|sept?|oct|nov|dec'
         r'|janv|f[eé]vr|avr|juill?|d[eé]c)\.?')
MONTH = f'(?:{MONTHS}|{SHORT})'
BETWEEN = r'(?:,? (?:(?:à|at) )?|,)'
HOUR = r'(?:[01]?\d|2[0-3])'
# 14:32, 14h32, 14 h 32
TIME = HOUR + r'(?::[0-5]\d(?!\d)| ?h ?[0-5]\d(?!\d))'
# "3h" alone is as often a duration: a clock after "à" or "at" only
BARE = rf',? (?:à|at) {HOUR} ?h(?![^\W_])'
# yyyy/mm/dd, and mm/dd/yyyy with a day that is no month
SLASHED = (r'(?<![\d/])(?:20\d\d/[01]\d/[0-3]\d'
           r'|(?:0?[1-9]|1[0-2])/(?:1[3-9]|2\d|3[01])/20\d\d)')
# d/m/yyyy, d.m.yyyy, d month yyyy
DAY_FIRST = (r'(?<![\d/])(?<!\d\.)(?:[0-3]?\d(?P<by>[/.])[01]?\d(?P=by)'
             rf'|(?:1er|[0-3]?\d) {MONTH} )20\d\d')
# month d, yyyy
MONTH_FIRST = (rf'(?<![^\W\d_]){MONTH} +[0-3]?\d(?:st|nd|rd|th)?,?'
               r' 20\d\d')
ISO_DATE = r'\b20\d\d-\d\d-\d\d'
# an ISO date or one of those, followed by a clock; then the forms of logs:
# access log, git, ctime, syslog and "ls -l"
CLOCK = re.compile(
    # a digit or the first letters of a month: long files stay fast
    r'(?i)(?=\d|jan|f[eé]|ma|a[pouv]|ju|sep|oct|nov|d[eé]c)(?:'
    rf'{ISO_DATE}(?:[T _]|, ?)\d\d:\d\d'
    rf'|(?:{ISO_DATE}|{DAY_FIRST}|{MONTH_FIRST}|{SLASHED})'
    rf'(?:{BETWEEN}{TIME}|{BARE})'
    rf'|(?<![\d/])[0-3]?\d/{MONTH}/20\d\d:\d\d:\d\d'
    rf'|(?<![^\W\d_]){MONTH} +[0-3]?\d (?:[01]\d|2[0-3]):[0-5]\d(?!\d))')
# seconds since 1970, from 1500000000 to 2100000000, under a key that says a
# time: "end", ts, started_at, lastSeen (camelCase words set apart first)
TEN_DIGITS = re.compile(r'\d{10}')
EPOCH = re.compile(
    r'(?i)(?<![a-z0-9])(?:ts|time|timestamp|since|until|end|start|started'
    r'|ended|at|[acm]time|seen|date|created|updated|modified|expires|exp|iat)'
    r'["\'\\]{0,3} ?[:=] ?["\'\\]{0,3}'
    r'(?:(?:1[5-9]|20)\d{8}(?:\.\d+)?|2100000000(?:\.0+)?)(?!\w|\.\w)')
# not an address of a person: reserved domains, machines, systemd units
SAFE_MAIL = re.compile(
    r'(?i)^(git|no-?reply)@|@users\.noreply\.|'
    rf'@({RESERVED}|([\w-]+\.)+local)$|\.tld$|'
    r'\.(service|timer|socket|mount|target|path|slice|scope)$|'
    r'@\d+(\.\d+)?x(\.[a-z0-9]+)*'
    r'\.(png|jpe?g|gif|webp|svg|avif|heic|bmp|tiff?|ico|pdf)$')


def plain(text):
    return ODD_SPACES.sub(' ', text)


def named(text, names):
    """A private name, as written or with its camelCase words apart."""
    return bool(names and (names.search(text)
                           or names.search(HUMP.sub(' ', text))))


def conversation_record(text):
    """Its type, and a message object that holds a role."""
    message = MESSAGE.search(text)
    return bool(message and ROLE.search(text, message.end())
                and SPOKEN.search(text))


def real_mail(text):
    # '#' belongs to no address: the host after it is read as none
    if '@' not in text and '%40' not in text and 'u0040' not in text:
        return False
    text = MASKED_LOGIN.sub(r'\1:#', AT.sub('@', text))
    return any(not SAFE_MAIL.search(x.group(0))
               for x in BLOCK['email'].finditer(text))


def real_key(text):
    """A key, unless its whole body is one repeated character."""
    return any(not FILLER.fullmatch(m.group(0))
               for m in BLOCK['anthropic-key'].finditer(text))


def mod97(said):
    digits = ''.join(str(int(c, 36)) for c in said[4:] + said[:4])
    return int(digits) % 97 == 1


def in_base64(text, m):
    """A compact number that is a piece of an encoded blob: padding after it,
    or, on a side that holds a small letter, a sign of base64 beside it or a
    run of more than 40 such characters around it."""
    word = re.split('[ -]', m.group(1))[0]
    if len(word) < 15:
        return False
    start, end = m.start(1), m.start(1) + len(word)
    head = BEFORE.search(text[max(0, start - 41):start]).group(0)
    tail = AFTER.match(text, end).group(0)
    if tail.startswith('='):
        return True
    long = len(head) + len(word) + len(tail) > 40
    return any(SMALL.search(side) and (long or sign)
               for side, sign in ((head, head.endswith(('+', '/'))),
                                  (tail, tail.startswith(('+', '/')))))


def real_iban(text, encoded=True):
    """Words read after the number are cut off before the mod-97 check.
    encoded: the text may hold base64, whose pieces are no number."""
    for m in BLOCK['iban'].finditer(text):
        if encoded and in_base64(text, m):
            continue
        parts = re.split('[ -]', m.group(1))
        heads = (''.join(parts[:k]) for k in range(len(parts), 0, -1))
        # a bare MD5 is a hash, whatever its key says (SHA-1 is too long)
        if not HASH.fullmatch(m.group(1)) and any(
                len(h) >= 15 and mod97(h) for h in heads):
            return True
    return False


def abroad(text):
    """A foreign number: 9 to 15 digits reached at the end of a group."""
    for start in ABROAD.finditer(text):
        if US_FICTION.match(text, start.start()):
            continue
        count, at = len(start[2]), start.end()
        while count < 9:
            group = GROUP.match(text, at)
            if not group:
                break
            count, at = count + len(group[1] or '') + len(group[2]), group.end()
        if 9 <= count <= 15:
            return True
    return False


def fiction(said):
    """A French number kept for fiction, written any way."""
    digits = re.sub(r'\D', '', said).removeprefix('00')
    if digits.startswith('33'):
        digits = '0' + digits[2:].removeprefix('0')
    return digits.startswith(FICTION)


def real_phone(text):
    return any(not fiction(m.group(0))
               for m in BLOCK['phone'].finditer(text)) or abroad(text)


def real_clock(text):
    """A date with its time, written out or in seconds since 1970."""
    return bool(CLOCK.search(text) or TEN_DIGITS.search(text)
                and EPOCH.search(HUMP.sub('_', text)))


def real_session(text):
    return bool(BLOCK['session-id'].search(REPEATED.sub('0', text)))
