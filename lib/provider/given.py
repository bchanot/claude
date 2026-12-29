"""What a command gives the programs that follow it: the variables it sets or
exports, the files it sources, a provider's address in an assignment."""
import shell

SETTING = {'export', 'declare', 'typeset'}
SOURCING = {'source', '.'}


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
        for word in words:
            name, _, value = word.partition('=')
            if not name.startswith('-'):
                self.names.add(name)
                out += self.named(value) if value else self.held.get(name, [])
        return out

    def named(self, value):
        return [p for rx, p in self.addresses if rx.search(value)]
