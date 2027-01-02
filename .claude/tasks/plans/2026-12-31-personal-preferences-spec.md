# Personal preferences apart from the shared configuration: design, version 4

Status: approved by the user on 2026-12-31 with eight decisions, all folded in here. Version 2 plus:
unknown keys carried until decided, a preview, five kinds of divergence, retired permissions, an undo
that never depends on the build. The repository's `settings.json` is not edited by this lot.

## One rule
**Active file = shared base + one private file + what still waits for a decision**, named each time.
A build never stops because of a question: the refusals and hooks of the base always land. Nothing
waiting: same base and same private file give the same active file, on any machine.

| Piece | Where | Written by |
|---|---|---|
| Shared base | `settings.json` of the last commit | reviewed commits |
| Private file | `~/.claude/settings.personal.json` | the tool, or the person |
| Active file | `~/.claude/settings.json`, real | the tool, and Claude Code itself |
| Last result | `~/.claude/settings.built.json` | the tool, after the active file |
| Backups | `~/.claude/settings-backups/`: `first.json`, never replaced, and the last ten | the tool, before each replacement |
| Small state | in `settings-backups/`: `previewed`, `said` (digests) | `preview`, `start` |

Files 600, folder 700, set again at each build. An open session reads the active file again at once,
and drops every refusal and hook when it is malformed: hence one rename of a checked file, always.

## What the private file may hold (closed list)
- `model`, `modelSettings`, `autoCompactWindow`, `effortLevel`, `theme`, `switchModelsOnFlag`,
  `remoteControlAtStartup`, `inputNeededNotifEnabled`, `skipAutoPermissionPrompt`: the value, or
  `null` for "removed".
- `enabledPlugins`: entries that add or enable. One that would switch off a plugin of the base is
  not applied (its hooks may protect): named, kept in the backup.
- `permissions.allow`, `extraKnownMarketplaces`: entries added to the base, under the rules below.
- `keep`: object, key name to value, for keys the person decided to keep (below); `env.NAME` is stored as `keep.env.NAME`.

Anything else in it: refused by name, nothing written. This list wins over the protected names below
(`skipAutoPermissionPrompt` is a choice of the person, already in the base).

**No secret in it.** A value (string at any depth, permission text, marketplace address) that looks
like a credential is never written there, nor printed: it is named by its place (`permissions.allow`,
entry N). Shapes: those of `lib/provider/questions.py`, same thresholds, source named in a comment;
an address with `user:password@`; token, secret, password or api key followed by `=` or `:` (bearer
and authorization by a space too) and 8 characters or more that are not a `$NAME` (open question Q12,
default in place). Key names count too, at any depth, in every place: a word among token, secret, password, passwd, credential, or `apikey`,
`api_key`, `private_key` in any case. It recognises shapes, it proves nothing: said in MIGRATION.

## What the active file holds beyond the base and the private file
Three treatments, always named by `status`, `preview` and `build`, never a value printed, always in
the backup. Names are printed ready to paste (`@sh`).

**1. The base's own ground: the base wins, at once.** `hooks`, `autoMode`, `disableAllHooks`, all of
`permissions` but the added permissions applied below. A refusal removed by hand comes back; a hook, a
mode, an auto mode entry, an extra folder added by hand is left out. Kind `protection`. These places
are known, they are no unknown key; to add one, a commit in the base.

**2. A key that may touch a protection: carried untouched, `make doctor` fails until the decision.** `env` entries,
`statusLine`, and any other key with one of these words in its name, or in a key name at any depth of
its value: allow, deny, disable, skip, strict, blocked, force, hook, permission, sandbox, credential,
auth, mcp, helper, policy, exclude, secret, token, command, mcpjson, mode, trust, bypass (whole words of a camelCase or snake_case
name, plural included). Kind `protection` until the person decides: same choices as below. Once kept, it is
listed by `status`, `preview` and `make doctor` as "kept by your decision, may touch a protection".

**3. Any other unknown key, or an ordinary base key whose value was changed: carried untouched.** Kind
`outside`. Choices: `--keep`, `--drop`, or a commit in the base.

- **Carried** means: exactly as it was in the active file, added to the result, never written in the
  private file nor in the last result, so that it stays unknown and is asked again. The comparison
  that says "up to date" ignores it.
- `build --keep NAME --drop NAME …` (repeatable, same flags on `preview`) decides and applies in one
  step. An unknown name, a name given twice, a `--keep` that is not allowed: refused, nothing written.
- `--keep`: a top-level key or an `env.NAME`, stored under `keep` in the private file, follows later changes of the
  interface (removed there: the entry goes, said). Shown in each preview as kept by decision. It wins over
  the base, and it is said. Refused for what looks like a secret.
- One function says what `keep` may hold, for the flag and for the file read: never a key of the
  closed list, `enabledPlugins`, `extraKnownMarketplaces`, a place of treatment 1, nor a secret-looking value.
- Which treatment a place gets is decided by one function of the filter, nowhere else.
- `--drop`: once, for this build.
- For a value that looks like a secret, the base is never offered (it is public): move it to the shell
  environment, then `--drop`.
- An ordinary base key removed by hand comes back, named.
- A key the base held once and removed: gone without a question only when its value equals one the base
  held; otherwise it is an unknown key like another.

## Added permissions
Order of Claude Code: refusal, question, permission; hooks before all three. An added permission still
**skips the auto mode check**, and gets round a refusal when it allows another form of the same act.
**No added permission is applied without a decision of the person, exact or not** (user, 2026-12-31).
- One the private file does not hold is **left out**, named with its text, in the backup, kind `protection`;
  labelled "removed from the base" when the history of the base holds it. So a permission an old session
  writes back is a **security divergence**: exit 3, said at every opening, removed by the build, never taken in.
- No text is read to guess whether it is harmless: no list of spellings.
- `--keep 'TEXT'` takes any well-formed permission, seen in the active file or not, and writes it in the
  private file. `preview` prints one command that keeps all those that can be, ready to paste. Refused: a whole
  tool, a text that begins with a wildcard, one that looks like a secret (named by its place), one that covers
  a refusal or a question of the base or is covered by it, as written (a final `:*` read as ` *`).
- A permission written by hand in the private file is judged by the same function: refused ones are not
  applied, and named.
- One the person removes in the interface leaves the private file at the next build.
Every applied one is listed with its text and "skips the auto mode check" by `status`, `preview` and
`make doctor`, with the added plugins (a plugin may carry hooks; the tool does not read them). Said in
MIGRATION: other spellings of a refused act are not recognised, the decision is the person's; the permissions
of the base and of a project's own settings are not judged here.

## Rulings made during the development (2026-12-31)
- A base `env` entry or `statusLine` removed by hand comes back, kind `protection`.
- A secret-looking value of a listed place stays in the active file, is never stored nor printed, kind
  `outside`, drop only; but a place the base holds follows the base. A key name that looks like a secret is
  withheld everywhere, its place and rank are given instead.
- A name that two waiting places share decides nothing: ambiguous, refused.
- A numbered backup is made before an entry leaves `keep`, and when a build applies `--keep` or `--drop`.
- Any difference of the base's ground rebuilds; the order of a command's arguments counts.
- `--keep` of a permission is also refused when only `/`, `~` or dots stand before its first wildcard.
- `undo`: unchecked files are kept as `unchecked-N`; a linked backups folder is refused; the `cp` line of
  `undo --first` never copies carried keys or a secret into the tracked file.

- `preview` refuses what a build would refuse, a linked backups folder included, and ends 1. Each line gives
  the true reason: comes from the base, the base changed it, or changed by hand and lost; one line says it when
  something changes that no section explains. Its truth is checked in the suite against the build that follows.
- `start` keeps the digest of its message and of the values it speaks of (never the values); a build or an
  `undo` forgets it. It uses the plain words of `make doctor`, and says once that the file is still a link.

- Accepted, said in MIGRATION: no lock, so two builds started together may lose one `--keep` or `--drop`; the
  value stays in the active file and is asked again. `status`, `start` and `preview` work on a copy in a private
  folder of the temporary directory (700, files 600), removed at the end; a killed run leaves it there.
- A base plugin that is on accepts no other private value than `true`.

- A kept key whose name may touch a protection does not follow the interface: a new value waits for a new
  `--keep`, and the change is named. Other kept keys follow, and the change is named.
- `false` for a plugin the base does not list (a mod included) is no plain preference: it waits for a decision.
- A file strict JSON refuses (numbers such as `030`, `.5`, `+1`, `nan`) is `invalid`, even when jq reads it.

- A plugin or a marketplace the base once listed and no longer does, written back after the build that removed
  it, is not a plain preference: it waits for a decision. A closed-list preference (model, theme, and the others
  of that list) written back by an old session cannot be told apart from a choice: limit, said in MIGRATION.

- First build of a machine (no last result): a plugin or a marketplace that is active and that the base retired
  in its past waits for a decision, it is not dropped (default, the user decides before the merge). When the
  history of the base cannot be read, every plugin or marketplace the base does not list and the private file
  does not hold waits, and one line says that the history was not read.
- The first line of `preview` never says that nothing waits, or that nothing changes, above a line that names
  something lost.
- `undo` twice gives back, byte for byte, what was live before the first one, also without `jq`.
- Accepted limits: after a killed `build --keep` or `--drop`, the same command may answer "unknown name", a
  plain build finishes the work; a plugin the base turns from on to off, written back on by an old session,
  is taken for a choice; some invisible characters are printed raw; a killed restore leaves one temporary file.

## The five kinds of divergence
| Kind | Content | `status` | `make doctor` | Session start |
|---|---|---|---|---|
| `protection` | anything of the base's ground missing, older or added by hand; a permission the person did not keep; a carried key that may touch a protection | 3 | fails | every session |
| `invalid` | unreadable JSON, wrong root, private file with a refused key, Git failing | 1 | fails | every session |
| `outside` | carried key, unknown or changed | 5 | warns | once per content |
| `preference` | wrong type, plugin of the base turned off, kept key the base also sets | 4 | warns | once per content |
| `update` | the base moved, choices not taken in yet, still a link | 4 | warns | once per content |
Several at once: all are listed, the exit code is the first of the table that applies. `build` ends with
0, 1 (nothing written), or 5 (written, something still waits); `link.sh` then ends with 1.
"Once per content": `start` keeps the digest of its last ordinary message and stays silent while it
is the same. When it cannot keep it, it speaks.
**What the session start cannot say:** it is a hook of the very file it judges. A malformed file,
`disableAllHooks` or a lost `SessionStart` entry silence it: only `make doctor` reports them, said in
MIGRATION. When the script gives no answer (no `jq`, too slow), `session-start.sh` says one line.

## Preview
`preview [--keep NAME] [--drop NAME]` writes no setting. Sections, empty ones left out: protections
(come in, go, and why), preferences (value now, value after), permissions added (text), plugins added,
kept keys, base update (key names), to decide (with the exact command). It keeps one digest: that of
what it read (base, private file, active file, last result, keys sorted), without the flags. It says the
consequence of each line in plain words: what will be refused, asked, allowed without a check, or lost.
**A build within a day after a preview, when one of these moved since, stops, writes nothing, shows the
new preview and keeps its digest: the next build goes through.** An older preview is ignored; a build or an `undo` clears it.
It ends like the build it announces: 0, 1 (refused) or 5 (something would still wait).

## Build
1. Read the base (Git failing in a repository: stop; no repository: the file), the private file, the
   active file, the last result, once each, into a private temporary folder of `~/.claude`.
2. Take in what the interface chose: personal keys or entries that differ from the last result and
   from what the present base and private file give. No last result: the base is the reference for a
   link to the repository's file; for a real file, a key the private file holds wins.
3. Compute, with what is carried. Check: valid, one object, every refusal, question and hook of the
   base in it, permission mode and `autoMode` equal to the base's.
4. Backup of the active content with its reference, private file, active file, last result, each by one
   rename. A cut at any point: the next build gives the same result (exceptions
   in the plan).
5. The active or private file changed since it was read: "run it again", nothing written.

## Way back
`undo`: the last backup. `undo --first`: the very first content, or the link. **Neither depends on
the build, on `jq`, on Git or on a readable private file**: taking in the last choices is tried
first, its failure is said, the restore goes on. It is two plain copies of checked files: each numbered
backup has its reference beside it, written with it. The active file that cannot be checked is saved as
`unchecked-N`, never overwritten, its path said; if that save fails, nothing is replaced. After it,
`status` says which protections the restored file lacks.

## Callers
As version 2: `link.sh` builds instead of linking (no `jq`: the link when there is no real file;
otherwise said and counted as not rebuilt), goes on after a refusal and ends with 1; `install.sh`, `install-plugins.sh`, `update-all.sh` too; what `claude plugin` changes
during an install, plugins and marketplaces, is put back; `doctor`, the session start, the statusline read the active file.

## With one configuration per session, later (lot 18)
Not solved here. This design keeps the door open: the result depends on two files only, so it can be
computed for any commit; choices live in one place, outside the versions. Constraints met:
- an open session reads refusals and hooks again at once, but keeps its model: one file, two speeds;
- a session writes its whole memory of the file back: a choice it did not make can return. Seen for
  permissions and protections; for a model or a theme it cannot be told from a choice;
- several active files would each hold choices: which one is right needs a question, not a rule;
- `undo` and the backups are for one active file.

## For the user to know
- A change of the shared `settings.json` acts after `make link` only.
- An added permission waits for `--keep` once, at the first build too: the preview gives the command.
- `build --keep NAME` and `build --drop NAME` apply at once; `make link` alone decides nothing.

## Decisions of the user (2026-12-31)
1. One private file, preferences kept as they are, no secret in it. 2. A notice at the opening, no
silent rebuild, five kinds, a preview, no useless repeat. 3. The description of the user's work and
machine moves to the private part after the Advisor lot; the base keeps generic text. 4. Unknown
keys: named before, a decision proposed, never a silent removal, never let in when they may touch a protection.
5. Refusals, hooks and permission mode stay in the base; added permissions cannot get round them and
are visible; a retired one that returns is a security divergence, with its test. 6. Undo after a
failed build is due before the merge; never a partial or invalid active file; private backups.
7. Compatible with lot 18, constraints written, scope not widened. 8. Development, tests and
re-reads on the branch; no active change, no real migration, no merge, main untouched.
