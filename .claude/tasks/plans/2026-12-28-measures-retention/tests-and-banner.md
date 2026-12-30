# Edits to existing files (lot 4)

## lib/gitflow-test.sh, block T19

`.githooks/` belongs to this repository, `githooks/` to the whole machine: the
first is compared with what the lib emits for this root, the second with the
plain hook. Same files, same `diff -q`, same executable test.

At the top of the `for dir in .githooks githooks` loop:

    root=""; [ "$dir" = .githooks ] && root="$HERE/.."

In the `chk "T19 $dir/$h installed == emitted, executable"` line, replace

    <(_gitflow_emit_hook $h)

by

    <(_gitflow_emit_hook $h \"$root\")

In the `T19s` loop, so that the longest variant is linted, replace

    _gitflow_emit_hook "$h" > "$WORK/emit-$h"

by

    _gitflow_emit_hook "$h" "$HERE/.." > "$WORK/emit-$h"

## lib/tests/run-review-guards.sh, G5

Replace `bash lib/gitflow.sh emit-hook 2>/dev/null` by
`bash lib/gitflow.sh emit-hook pre-commit . 2>/dev/null`.

## hooks/session-start.sh

Between the call `_orchestration_line` and `if [ "$_ss_digest" = 1 ]; then`:

    # Text-free measures (docs/MEASURES.md): a detached reading, inert before
    # the user ran a first `measures.sh collect`; a line when something is late.
    _ss_me="$(dirname "${BASH_SOURCE[0]}")/../lib/measures.sh"
    if [ -f "$_ss_me" ]; then
      bash "$_ss_me" auto >/dev/null 2>&1 || true
      "${_SS_TMO[@]}" bash "$_ss_me" banner 2>/dev/null || true
    fi
    unset _ss_me

`_SS_TMO` is the bound the neighbouring lines already use.

## lib/tests/session-banner.test.sh

Two cases at the end, with the runner and the `check` helper of the suite: a
HOME without `.local/share/claude-measures` stays without it after a run; a
dummy `~/.claude/projects/<project>/s.jsonl` (path built at run time) dated 9 days ago gives exactly one line
that starts with `transcripts: 1 session(s)`.
