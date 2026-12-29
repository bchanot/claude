"""What a command gives the programs that follow it: the variables it sets or
exports, the files it sources, a provider's address in an assignment."""
import shell

SETTING = {'export', 'declare', 'typeset'}
SOURCING = {'source', '.'}
# programs that start another one with the variables of a file
LOADERS = {'dotenv', 'node'}


def substituted(word):
    """A word a $( ) or backticks give: what it holds is not known. The top
    of the project is."""
    return word.startswith('$(') and word != shell.ROOT


def from_file(words):
    """Whether this command alone hands its program the variables of a
    file: `--env-file`, dotenv, `env $(cat .env)`."""
    names = {w.rsplit('/', 1)[-1] for w in words}
    return any(w.split('=')[0] == '--env-file' for w in words) \
        or 'dotenv' in names \
        or 'env' in names and any(map(substituted, words))


class Given:
    def __init__(self, addresses):
        """addresses: (pattern, provider) of each host of the catalogue."""
        self.addresses = addresses
        # variables set in the command, and the providers their values name
        self.names, self.held = set(), {}
        self.sourced = False

    def read(self, front, words):
        """The providers whose address this simple command gives a program.
        front: the words before the program; words: from the program on."""
        prog = words[0].rsplit('/', 1)[-1] if words else ''
        self.sourced |= prog in SOURCING
        if prog in SETTING:
            return self.exported(words[1:])
        said = [w.split('=', 1) for w in front if shell.ASSIGN.match(w)]
        if words:
            return [p for _, v in said for p in self.named(v)]
        # an assignment alone gives nothing until it is exported
        for name, value in said:
            self.names.add(name)
            self.held[name] = self.named(value)
        return []

    def exported(self, words):
        out = []
        # `export $(cat .env)` sets for good what the file holds
        self.sourced |= any(map(substituted, words))
        for word in words:
            name, _, value = word.partition('=')
            if not name.startswith('-'):
                self.names.add(name)
                out += self.named(value) if value else self.held.get(name, [])
        return out

    def named(self, value):
        return [p for rx, p in self.addresses if rx.search(value)]
