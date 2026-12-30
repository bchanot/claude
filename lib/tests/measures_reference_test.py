"""lib/measures against a reference anyone can rebuild: the dummy transcripts
of fixtures/measures-reference/build.py, and the indicators that other programs
computed on them (see the README there)."""
import json
import math
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.dirname(HERE)
REFERENCE = HERE + '/fixtures/measures-reference'
WINDOWS = {'periode_entiere': (),
           'depuis_22_decembre': ('--since', '2026-12-22')}
# indicators the reference has no counterpart of: the only value expected
ADDED = {'requetes_sans_prix': 0}


def differences(got, want):
    """(name, got, expected) of each indicator off by more than 2e-6."""
    return [(k, got.get(k), want.get(k)) for k in sorted({*got, *want})
            if k not in got or k not in want
            or not math.isclose(got[k], want[k], rel_tol=2e-6)]


class Reference(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = tmp.name
        self.run_in_home(sys.executable, REFERENCE + '/build.py', self.home)
        with open(REFERENCE + '/expected.json') as h:
            self.expected = json.load(h)

    def run_in_home(self, *command):
        env = {'PATH': os.environ['PATH'], 'HOME': self.home}
        r = subprocess.run(command, env=env, capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        return r.stdout

    def measured(self):
        """{window: differences} after a reading of the transcripts."""
        measures = ('bash', LIB + '/measures.sh')
        self.run_in_home(*measures, 'collect')
        return {name: differences(
            json.loads(self.run_in_home(*measures, 'report', '--json', *since)),
            {**self.expected[name], **ADDED})
            for name, since in WINDOWS.items()}

    def test_both_windows_give_the_reference(self):
        self.assertEqual(sorted(self.expected), sorted(WINDOWS))
        self.assertEqual(self.measured(), dict.fromkeys(WINDOWS, []))

    def test_a_changed_token_count_is_seen(self):
        path = os.path.join(self.home, '.claude/projects', '-srv-demo-alpha',
                            'demo-session-01.jsonl')
        with open(path) as h:
            text = h.read()
        changed = text.replace('"input_tokens":900,', '"input_tokens":1900,')
        self.assertNotEqual(changed, text)
        with open(path, 'w') as h:
            h.write(changed)
        off = [name for name, _, _ in self.measured()['periode_entiere']]
        self.assertIn('cout_notionnel', off)


if __name__ == '__main__':
    unittest.main()
