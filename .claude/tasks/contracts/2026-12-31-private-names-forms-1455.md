# CONTRACT: private-names-forms
- date: 2026-12-31 | flow: bugfix | branch: bugfix/private-names-forms
- status: active
- run-base: 5e8bc489e239fa6cc7b49764fc73e004bf95c669

## REQUEST (verbatim, IMMUTABLE)
Je valide les cinq recommandations du document 28.
1. Reconnaissance des acronymes collés en capitales uniquement dans le cas proposé.
2. Proposition du premier mot d'un nom composé sans ajout automatique.

## CLARIFICATIONS
- Points 3 to 5 of the same answer belong to the lot CF (confidential writing), not here.
- The joined "et" and "and" come from the table of document 28, first part, accepted with it.

- [gated 2026-12-31] Q19: "Le nom explicitement déclaré reste protégé partout. Les variantes sans forme juridique peuvent être proposées lorsqu'elles ne provoquent pas de faux positifs sur les textes ordinaires. Aucune modification automatique de ma liste privée sans validation."

- [internal 2026-12-31] Counts, per form, any three letters: the dotted form without its last dot meets 45 lines, 38 of them the version writing x.y.z: kept, it only bites a client whose initials are those very letters; said in the page. Glued capitals meet common acronyms (17,860 lines over all strings): expected from the accepted choice 1, a client whose initials are a common acronym will block, said in the page.

- [internal 2026-12-31] Counts for criterion 6 (tracked files / commit messages, any three letters, before then after bounding): dots 56, 45 / 5, 5; dash 6, 0 / 1, 0; space 39, 28 / 0, 0; space then dash 6, 4 / 0; two dashes 2, 2 / 0; glued capitals about 17,866 / 1,397. A second count by the verifier gives the same but for six lines of capitals.
- [internal 2026-12-31] Criterion 3 made exact by Q19: a candidate found in the tracked texts of this repository is not offered, it is listed apart with its count.

- CHANGED [gated 2027-01-02, Q24: "oui pour retirer l'exception concernant les noms de clients dans les adresses de leurs propres sites"]: criterion 5 becomes "the host rule of develop is unchanged by this lot: the new writings of initials free nothing in an address, the client's own site included; the page says it". Reason: two security passes and one verifier found that a list of suffixes and labels never closes (compound labels, second levels of a country). Default built meanwhile; no merge before the answer.
- [internal 2027-01-02, third check] Criterion 3, "the others are listed apart with their count": a name without its legal form that is not offered for any reason (two initials only, everyday words, parts too short, already held by this repository's texts) is listed apart with its count and the reason in a few words; the command never answers "nothing more" for it. What is offered does not change (Q19).
- [proposed 2027-01-02, told to the user with the merge question] Criterion 1, writings with ". " between the letters: only a following CAPITAL single letter ends the run, so that `A. B. C. à Paris` is found; a list in small letters `a. b. c. d.` is a false alert for a name `A.B.C.`, never a missed name. The page says it.
- CHANGED [gated 2027-01-02, Q24, read again]: the user said "oui pour retirer l'exception concernant les noms de clients dans les adresses de leurs propres sites". The branch only kept the new writings out of it, and the question had not said so. The whole exception goes: reading a page frees no protected name because its address carries it. A project marked `public_names` keeps what that flag frees. This replaces the earlier text of criterion 5.
- [internal 2027-01-02, fourth check] "Legal form" in criterion 3 means a form of the tool's fixed list, written whole or with touching dots (`SARL`, `S.A.R.L.`). Written with spaces or dashes, or out of the list (`LLP`, `AG`), it is not recognised, as on develop: the page says so and says to declare the name without it.

## ACCEPTANCE CRITERIA
1. Initials of three letters or more declared with dots are found with dots, dashes or spaces in any case, and glued in capitals only, these new writings never inside a longer run of single letters; what is written as declared is found everywhere, as today; two letters and names with "&" keep today's rule.
2. A declared name that holds "et" or "and" is found glued as a whole word when each part has two characters or more and one has three; ordinary words are not caught.
3. `check --names` offers the first word of a two-word name when that word can name somebody, and the name without its legal form when it is initials or holds a joiner, each only when no line of this repository's texts holds it; the others are listed apart with their count; it adds nothing to the list.
4. Every row of today's CASES keeps its result; in OFFERED only `Acme Shop` changes, to `['Acme']`; the three suites that read the table are green.
   CHECK: make test suite="lib/tests/project-policy.test.sh lib/tests/commit-check.test.sh lib/tests/provider.test.sh"
   EXPECT: all suites green
   EVIDENCE: MET exit=0 marker-found :: == lib/tests/project-policy.test.sh .................................... -------------------------------------------------------------------…
5. The address of a site frees no protected name, whatever its writing (`acme-shop.fr`, `joetfils.fr`, `a-b-c.fr`); only `public_names` does, for the projects at hand, as today; the page says it, and what a person can do.
6. False alerts counted before and after on the tracked files and the commit messages, per form, given in the report.
7. docs/PROVIDERS.md and docs/MEASURES.md say what the code does, limits included, no more.
8. No private name is read, printed or written: tests use invented ones.
9. A long text is searched in linear time with the new forms, shown by a test.

## FILE SCOPE
lib/project_policy.py, lib/provider/gate.py (the site exception removed: `in_host`, `host_of`, `question`), lib/tests/private_names_table.py, lib/tests/project_policy_test.py, lib/tests/provider_test.py (the cases of that exception, Q24), docs/PROVIDERS.md, docs/MEASURES.md
