# CONTRACT — week-speech-format
- date: 2026-12-03 | flow: hotfix | branch: alphalink
- status: active

## REQUEST (verbatim — IMMUTABLE)
User (2026-12-03): "/Users/b.chanot/Documents/point-semaine-2026-11-20.md je voyais plutot un speech de cette facon la, user friendly digest qui resue e qu'o a fait a l'equipe pour dire nos avancement en langage familier"

## CLARIFICATIONS
Q: file name / A: `~/Documents/speech/point-semaine-<Friday date YYYY-MM-DD>.md`, matching the user's own example name [delegated]
Q: security gate notes on the previous hotfix (content-to-shell sink, $WEEK not persisted, overwrite without history, glob wording) / A: fixed in the same edit [delegated]

## ACCEPTANCE CRITERIA
1. Step 4 describes the user's format (reference: ~/Documents/point-semaine-2026-11-20.md): `# Point de la semaine, du <lundi> au <vendredi> <mois> <année>`, one `## <Jour> : <thème>` section per worked day (Lundi..Vendredi, a weekend day only if work happened), first-person conversational French prose for the team (what was done, why it matters, concrete numbers, results), no hashes / paths / IDs, personal Claude tooling left out unless it matters to the team, then `## Suite` (next steps, prose).
2. Step 5 writes the speech with the Write tool (allowed-tools includes Write) to `~/Documents/speech/point-semaine-<Friday date>.md` using the LITERAL date computed in step 1 (not a shell variable carried across calls), and overwrites a registry copy only when the existing copy is a prefix of the live file (else says so); the filter is stated as a shell glob.
   CHECK: cd ~/Documents/claude && f=skills/week-speech/SKILL.md && grep -q "point-semaine-" "$f" && grep -q "## Suite" "$f" && grep -qE "^ *- Write|Write\b" <(sed -n '1,20p' "$f") && ! grep -qiE "Documents/claude/weekly|git -C ~/Documents/claude (add|commit|push)" "$f" && make test suite=lib/tests/effort-routing.test.sh >/dev/null 2>&1 && echo SKILL-FORMAT-OK
   EXPECT: SKILL-FORMAT-OK
   EVIDENCE: pending

## FILE SCOPE
- skills/week-speech/SKILL.md
