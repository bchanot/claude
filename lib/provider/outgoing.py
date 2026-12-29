"""What a call takes with it: the libraries code brings in, the files a
prompt names."""
import re

# a path written in a sentence: absolute, from home, or from here
NAMED = re.compile(r'(?<![^\s"\'`(\[{=@<,])(?:~|\$HOME|\$\{HOME\}|\.{1,2})?/'
                   r'[^\s"\'`()\[\]{}<>,;:|*?]*')
# a newline or a tab written as an escape, which printf turns into one
ESCAPE = re.compile(r'\\[nt]')


def imports(code, lib):
    """Whether code brings this library in; `a.b` also as `from a import b`
    and as a call."""
    name = re.escape(lib)
    forms = [rf'(^|;)\s*(from\s+{name}\b|'
             rf'import\s+([\w.]+(\s+as\s+\w+)?\s*,\s*)*{name}\b)',
             rf'\b(from|import|require)[\s(]*["\']{name}["\']',
             rf'\b(__import__|import_module)\s*\(\s*["\']{name}["\'.]',
             # deno
             rf'["\']npm:{name}(@[^"\'/]*)?["\'/]']
    if '.' in lib:
        parent, leaf = map(re.escape, lib.rsplit('.', 1))
        forms += [rf'(^|;)\s*from\s+{parent}\s+import\s*\(?\s*'
                  rf'(\w+(\s+as\s+\w+)?\s*,\s*)*{leaf}\b',
                  rf'\b{name}\s*\(']
    return bool(re.search('(?m)' + '|'.join(forms), code))


def required(words, lib):
    """`ruby -r <lib>`, glued or not, loads it before any code."""
    if words[0].rsplit('/', 1)[-1] != 'ruby':
        return False
    said = [w[2:] or ''.join(words[k + 1:k + 2])
            for k, w in enumerate(words) if w.startswith('-r')]
    return any(w == lib or w.startswith(lib + '/') for w in said)


def only_asks(code, lib):
    """Whether code imports the library to say its version or its place, and
    nothing else of it: is it installed?"""
    if not all(map(str.isidentifier, lib.split('.'))):
        return False  # no Python module: there is no such question
    name = re.escape(lib)
    asked = rf'\b{name}\.__(?:version|file)__\b'
    plain = rf'(^|;)[ \t]*import[ \t]+{name}[ \t]*(?=;|$)'
    rest = re.sub(rf'(?m){plain}|{asked}', r'\1', code)
    parent = re.escape(lib.rpartition('.')[0]) or name
    # `from` the library or its parent brings it in, however it is laid out
    taken = rf'\bfrom[\s\\]+({name}|{parent})[\s\\]+import\b'
    return bool(re.search(asked, code)) and not imports(rest, lib) \
        and not re.search(rf'\b{name}\b|{taken}', rest)


def named_files(words, bodies):
    """Paths a text names: in a quoted word or in a heredoc. Each is read as
    written and with its escapes replaced by a space."""
    said, bodies = [
        [*some, *(ESCAPE.sub(' ', t) for t in some)]
        for some in (words[1:], bodies)]
    texts = [w for w in said if re.search(r'[\s"\'{]', w)] + bodies
    return [m.rstrip('.') for t in texts for m in NAMED.findall(t)]
