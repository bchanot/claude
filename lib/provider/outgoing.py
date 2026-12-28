"""What a call takes with it: the libraries code brings in, the files a
prompt names."""
import re

# a path written in a sentence: absolute, from home, or from here
NAMED = re.compile(r'(?<![^\s"\'`(\[{=@<,])(?:~|\$HOME|\$\{HOME\}|\.{1,2})?/'
                   r'[^\s"\'`()\[\]{}<>,;:|*?]*')


def imports(code, lib):
    """Whether code brings this library in; `a.b` also as `from a import b`
    and as a call."""
    name = re.escape(lib)
    forms = [rf'(^|;)\s*(from\s+{name}\b|'
             rf'import\s+([\w.]+(\s+as\s+\w+)?\s*,\s*)*{name}\b)',
             rf'\b(from|import|require)[\s(]*["\']{name}["\']']
    if '.' in lib:
        parent, leaf = map(re.escape, lib.rsplit('.', 1))
        forms += [rf'(^|;)\s*from\s+{parent}\s+import\s*\(?\s*'
                  rf'(\w+(\s+as\s+\w+)?\s*,\s*)*{leaf}\b',
                  rf'\b{name}\s*\(']
    return bool(re.search('(?m)' + '|'.join(forms), code))


def only_asks(code, lib):
    """Whether code imports the library to say its version or its place, and
    nothing else of it: is it installed?"""
    name = re.escape(lib)
    asked = rf'\b{name}\.__(?:version|file)__\b'
    plain = rf'(^|;)[ \t]*import[ \t]+{name}[ \t]*(?=;|$)'
    rest = re.sub(rf'(?m){plain}|{asked}', r'\1', code)
    parent, _, leaf = map(re.escape, lib.rpartition('.'))
    # `from a import b` brings `a.b` in, wherever it stands on its line
    taken = parent and re.search(
        rf'\bfrom\s+{parent}\s+import\b[^;\n]*\b{leaf}\b', rest)
    return bool(re.search(asked, code)) and not taken \
        and not imports(rest, lib) \
        and not re.search(rf'\b{name}\b', rest)


def named_files(words, bodies):
    """Paths a prompt names: in a quoted text or in a heredoc."""
    texts = [w for w in words[1:] if re.search(r'[\s"\'{]', w)] + bodies
    return [m.rstrip('.') for t in texts for m in NAMED.findall(t)]
