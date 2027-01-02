"""One table for the rule of protected names, read by the tests of the list,
of the commit check and of the provider gate. Every name is invented."""

# (names declared for a client, text, found or not)
CASES = [
    # as declared: case, accents, signs, glued words
    ('Boulangerie Marchetti', 'la boulangerie marchetti', True),
    ('Boulangerie Marchetti', 'boulangerie-marchetti.fr', True),
    ('Boulangerie Marchetti', 'theme BoulangerieMarchetti', True),
    ('Boulangerie Marchetti', 'BOULANGERIE_MARCHETTI=1', True),
    ('Garage Lefèvre-Marchand', 'garage lefevre marchand', True),
    ('Garage Lefèvre-Marchand', 'une boulangerie marchande', False),
    # the legal form is left out by everybody
    ('SARL Boulangerie Marchetti', 'site de Boulangerie Marchetti', True),
    ('SARL Boulangerie Marchetti', 'sarl boulangerie marchetti', True),
    ('S.A.R.L. Duval Frères', 'chez Duval Freres', True),
    ('S.A.R.L. Duval Frères', 'sarl duval frères', True),
    ('S.A.R.L Duval Frères', 'duval freres', True),
    ('Duval Frères S.A.S.', 'duval-freres', True),
    ('J.-P. Morel Conseil', 'jp morel conseil', True),
    ('J.-P. Morel Conseil', 'J-P Morel Conseil', True),
    ('EARL Duval Frères', 'duval frères', True),
    ('SCI Les Trois Chênes', 'relancer les trois chênes', True),
    # "and", however it is written
    ('Cabinet Verdier & Associés', 'cabinet verdier et associes', True),
    ('Cabinet Verdier & Associés', 'Cabinet Verdier &amp; Associés', True),
    ('Verdier et Fils', 'verdier & fils', True),
    ('Verdier and Sons', 'verdier-sons', True),
    ('Verdier et Fils', 'verdieretfils.fr', True),
    ('SARL Verdier et Fils', 'https://www.verdieretfils.fr/x', True),
    ('Cabinet Verdier & Associés', 'cabinetverdieretassocies.fr', True),
    ('Marks and Spencer', 'marksandspencer.com', True),
    # initials stay apart, they are no legal form
    ('J.P. Morel', 'J. P. Morel', True),
    ('J.P. Morel', 'J.-P. Morel', True),
    ('J.P. Morel', 'J.P.Morel', True),
    ('SARL J.P. Morel Conseil', 'J.P. Morel Conseil', True),
    # never on its own: initials, dates, everybody's words
    ('SARL A & B', 'def add(a, b):', False),
    ('SARL A & B', 'devis SARL A & B', True),
    ('SCI J & M', 'for j, m in rows:', False),
    ('SARL 3 D', 'une 3D view', False),
    ('SCI du 8 Mai', 'le 8 mai 2026', False),
    ('SARL Web Design', 'notre web design', False),
    ('SAS Open Source', 'un projet open source', False),
    ('Agence Web Design', 'notre web design', False),
    ('Agence Web Design', 'agence web design', True),
    ('Boulangerie Martin', 'chez Martin', False),
    ('SARL Martin', 'chez Martin', False),
    ('Et Cetera Studio', 'et cetera', False),
    ('SARL Marketing Digital', 'le marketing digital', False),
    ('SARL Data Services', 'import data_services', False),
    ('SAS Formation Conseil', 'formation, conseil et suivi', False),
    ('SARL Transport Express', 'transport express', False),
    ('S.A. Duval Frères', 'duval freres', True),
    # initials of three or more, declared with dots: the usual writings
    ('A.B.C.', 'devis A.B.C. reçu', True),
    ('A.B.C.', 'a.b.c', True),
    ('A.B.C.', 'A-B-C', True),
    ('A.B.C.', 'a b c', True),
    ('A.B.C.', 'A. B. C.', True),
    ('A.B.C.', 'ABC', True),
    ('A.B.C.', 'devis ABC-2', True),
    ('A.B.C.', 'envoyé à ABC', True),
    # another sign than the one inside refuses nothing
    ('A.B.C.', 'envoyé à A.B.C', True),
    ('A.B.C.', 'A.B.C à Paris', True),
    ('A.B.C.', 'il y a A-B-C', True),
    ('A.B.C.', 'A. B. C. à Paris', True),
    # glued in capitals only
    ('A.B.C.', 'abc', False),
    ('A.B.C.', 'Abc', False),
    ('A.B.C.', 'ABCD', False),
    ('A.B.C.', 'XABCX', False),
    ('A.B.C.', 'ABCÉ', False),
    # never inside a longer run of the same writing, one writing at a time
    ('A.B.C.', 'A.B.C.D.', False),
    ('A.B.C.', 'a b c d', False),
    ('A.B.C.', 'x.a.b.c', False),
    ('A.B.C.', 'A-B-C-D', False),
    ('A.B.C.', 'A. B. C. D.', False),
    ('A.B.C.', 'A.B-C', False),
    ('A.B.C.', 'envoyé à A B C', False),  # the hole of the spaces
    ('S.A.R.', 'S.A.R.L.', False),
    # no-break spaces and hyphens of a text copied from a page
    ('A.B.C.', 'A\xa0B\xa0C', True),
    ('A.B.C.', 'a.\u202fb.\u202fc.', True),
    ('A.B.C.', 'A\u2011B\u2011C', True),
    ('A.B.C.', 'A\xa0B\xa0C\xa0D', False),
    ('A.B.C.', 'A\u2011B\u2011C\u2011D', False),
    ('A.B.C.', 'A.\xa0B.\xa0C.\xa0D.', False),
    # what is written as declared is found everywhere, as before
    ('A.B.C', 'A.B.C.D.', True),
    ('A.B.C', 'x.a.b.c', True),
    ('A.B.C', 'ABC', True),
    ('É.D.F.', 'ÉDF', True),
    ('É.D.F.', 'EDF', True),
    ('É.D.F.', 'e.d.f', True),
    ('É.D.F.', 'édf', False),
    ('C.A.F.', 'CAFÉ', False),
    # two letters, spaces in the declaration: as written only
    ('J.P.', 'JP', False),
    ('A B C', 'ABC', False),
    # a joined "et" or "and", as a whole word
    ('Jo et Fils', 'joetfils.fr', True),
    ('Jo et Fils', 'JOETFILS', True),
    ('Jo et Fils', 'banjoetfils', False),
    ('Jo et Fils', 'joetfilsx', False),
    ('Li et Wu', 'lietwu', False),
    ('A et Bertrand', 'aetbertrand', False),
    # initials joined by "&" are found as written, no other way
    ('C&A', 'ça va', False),
    ('C&A', 'boutique C&A', True),
    ('A & B', 'def add(a, b):', False),
    ('A & B', 'devis A & B', True),
    # an alias is one more declared name
    (('SARL Martin', 'Martin'), 'chez Martin', True),
    (('SCI Les Trois Chênes', 'Trois Chênes'), 'projet trois-chenes', True),
]

# (names declared, variants `check --names` offers, none of them protected)
OFFERED = [
    ('SARL Boulangerie Marchetti', ['Marchetti']),
    ('SCI Les Trois Chênes', ['Trois Chênes']),
    ('Cabinet Verdier & Associés',
     ['Verdier Associés', 'Cabinet Verdier', 'Verdier']),
    ('Menuiserie Duval Frères', ['Duval Frères']),
    ('SARL Martin', ['Martin']),
    (('SARL Martin', 'Martin'), []),
    ('Acme Shop', ['Acme']),
    ('Nortek Conseil', ['Nortek']),
    ('Nortek Duval Conseil', []),  # the first of two words only
    ('Duval Frères', ['Duval']),
    ('Garage Lefèvre-Marchand', ['Lefèvre Marchand']),
    ('SARL A.B.C.', ['A.B.C.']),
    ('SARL Jo et Fils', ['Jo et Fils']),
    ('SARL A et B', []),
    ('SARL Web et Design', []),
    ('SARL Formation et Conseil', []),
    ('SARL J.P.', []),
    ('Nortek', []),
    ('SARL A & B', []),
    ('SARL Web Design', []),
    ('Agence Web Design', []),
]

# (name declared, without its legal form and not offered, why): listed apart
NOT_OFFERED = [
    ('SARL Zu et Vo', 'Zu et Vo', 'parts too short'),
    ('SARL Groupe et Services', 'Groupe et Services', 'everyday words'),
    ('SARL Formation et Conseil', 'Formation et Conseil', 'everyday words'),
    ('SARL J.P.', 'J.P.', 'two initials'),
]


def declared(names):
    return [names] if isinstance(names, str) else list(names)
