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
    # a name made of initials alone is found as written, no other way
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
    ('Acme Shop', []),
    ('Nortek', []),
    ('SARL A & B', []),
    ('SARL Web Design', []),
    ('Agence Web Design', []),
]


def declared(names):
    return [names] if isinstance(names, str) else list(names)
