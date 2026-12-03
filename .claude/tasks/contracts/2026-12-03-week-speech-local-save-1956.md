# CONTRACT — week-speech-local-save
- date: 2026-12-03 | flow: hotfix | branch: alphalink
- status: active

## REQUEST (verbatim — IMMUTABLE)
User (2026-12-03): "non mais le speech faut pas le mettre dnas le repo ni le push ni le commit, on va faire un e fichier dans le dossier documents du home ca ira tres bien . ou un dossier speech dnas le home ou dans deocuments peu importe masi pas dnas le repo"

## CLARIFICATIONS
Q: folder / A: ~/Documents/speech (user created it 2026-12-03; "peu importe") [delegated]

## ACCEPTANCE CRITERIA
1. skills/week-speech/SKILL.md step 5 saves the speech to `~/Documents/speech/$WEEK-speech.md` and copies the live weekly registry files (name `[0-9][0-9][0-9][0-9]-W[0-9][0-9].md` only, never replacing a longer copy) into `~/Documents/speech/`, each path passed as its own argument; the step runs no git command.
2. No mention left in the skill of archiving into, committing to or pushing the config repo, nor of `~/Documents/claude/weekly`; the alphalink branch warning of step 2 stays.
   CHECK: cd ~/Documents/claude && f=skills/week-speech/SKILL.md && ! grep -qiE "Documents/claude/weekly|git -C ~/Documents/claude (add|commit|push)|archive" "$f" && grep -q "Documents/speech" "$f" && grep -q "alphalink" "$f" && make test suite=lib/tests/effort-routing.test.sh >/dev/null 2>&1 && echo SKILL-LOCAL-SAVE-OK
   EXPECT: SKILL-LOCAL-SAVE-OK
   EVIDENCE: pending

## FILE SCOPE
- skills/week-speech/SKILL.md
