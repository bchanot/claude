"""What a call takes with it: the address a request goes to, the libraries
code brings in, the files a prompt names."""
import re

# curl options whose word is the body of the request, alone or attached
BODY = r'(-[sSkLfvigGN]*[dF]|--(data[\w-]*|form(-string)?|json))'
ALONE = re.compile(BODY)
ATTACHED = re.compile(r'(-[sSkLfvigGN]*[dF]|--(data[\w-]*|form(-string)?|'
                      r'json)=).+', re.S)
# a path written in a sentence: absolute, from home, or from here
NAMED = re.compile(r'(?<![^\s"\'`(\[{=@<,])(?:~|\.{1,2})?/'
                   r'[^\s"\'`()\[\]{}<>,;:|*?]*')


def request_texts(prog, words, bodies):
    """What says where a fetcher goes. The body of a curl to a written
    address says where nothing goes."""
    if prog == 'curl':
        kept = [w for k, w in enumerate(words) if k
                and not ALONE.fullmatch(w) and not ATTACHED.fullmatch(w)
                and not ALONE.fullmatch(words[k - 1])]
        if any(re.match(r'(--url=)?https?://', w) for w in kept):
            return kept
    return words[1:] + bodies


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


def named_files(words, bodies):
    """Paths a prompt names: in a quoted text or in a heredoc."""
    texts = [w for w in words[1:] if re.search(r'[\s"\'{]', w)] + bodies
    return [m.rstrip('.') for t in texts for m in NAMED.findall(t)]
