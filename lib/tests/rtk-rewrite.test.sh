#!/usr/bin/env bash
# lib/tests/rtk-rewrite.test.sh
# job7 — printenv/env dump redaction pass in hooks/rtk-rewrite.sh.
set -u
H="$(cd "$(dirname "$0")/../.." && pwd)/hooks/rtk-rewrite.sh"
pass=0; fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1));
  printf 'FAIL %s: got[%s] want[%s]\n' "$1" "$2" "$3"; fi; }

# raw(cmd) -> the hook's stdout for a simulated PreToolUse Bash command.
raw() {
  local input
  input=$(jq -n --arg cmd "$1" '{tool_input:{command:$cmd}}')
  printf '%s' "$input" | bash "$H"
}

# fire(cmd) -> "redacted" if the hook appended the sed redaction pipe,
# "intact" if the command comes back unchanged/untouched.
fire() {
  if raw "$1" | grep -q 'sed -E'; then echo redacted; else echo intact; fi
}

# --- Env/printenv dumps must be redacted ---
check T1-bare-printenv   "$(fire 'printenv')"        redacted
check T2-bare-env        "$(fire 'env')"              redacted
check T3-env-pipe-grep   "$(fire 'env | grep FOO')"   redacted

# --- `env VAR=x cmd` launches a subprocess — legitimate, left intact ---
check T4-env-legit       "$(fire 'env FOO=bar cmd')"  intact
check T5-env-legit-2vars "$(fire 'env A=1 B=2 cmd')"  intact

# --- Compound commands bail untouched (never attach the pipe to the wrong
#     segment) ---
check T6-bail-and        "$(fire 'env && true')"      intact
check T7-bail-semi       "$(fire 'env; true')"        intact
check T8-bail-or         "$(fire 'env || true')"       intact

# --- Regression: unrelated rtk-eligible commands still rewrite, untouched
#     by the redaction pass ---
check T9-unrelated-still-rewrites \
  "$(raw 'cat /etc/hostname' | grep -c 'rtk ')" "1"
check T10-unrelated-not-redacted \
  "$(raw 'cat /etc/hostname' | grep -c 'sed -E')" "0"

# --- T11-T13: rtk exit-code protocol, hermetic (a PATH shim plays rtk) ---
SHIM="$(mktemp -d)"; trap 'rm -rf "$SHIM"' EXIT
cat > "$SHIM/rtk" <<'SH'
#!/usr/bin/env bash
case "$1" in
  --version) echo "rtk 0.50.0" ;;
  rewrite) case "$2" in
      probe-ask) echo "rtk probe-ask"; exit 3 ;;
      probe-read) echo "rtk read probe-read"; exit 0 ;;
      *) exit 1 ;;
    esac ;;
esac
SH
chmod +x "$SHIM/rtk"
shim_raw() { # shim_raw <cmd> -> hook stdout with the shim first on PATH
  jq -n --arg cmd "$1" '{tool_input:{command:$cmd}}' \
    | PATH="$SHIM:$PATH" bash "$H"
}
check T11-rc3-passthrough "$(shim_raw probe-ask)" ""
check T12-rc0-still-rewrites \
  "$(shim_raw probe-read | jq -r '.hookSpecificOutput.updatedInput.command')" \
  "rtk read probe-read"
check T13-pin-matches \
  "$(cd "$(dirname "$H")" && { sha256sum -c .rtk-hook.sha256 \
     || shasum -a 256 -c .rtk-hook.sha256; } >/dev/null 2>&1 \
     && echo ok || echo mismatch)" ok

# --- T14: the registry reader is never rewritten (installed rtk, BDR-162).
#     Absence check, so its positive control runs first: a raw grep of a
#     registry IS rewritten. ---
if command -v rtk >/dev/null 2>&1; then
  check T14-control-raw-grep-rewritten \
    "$(raw 'grep -n foo .claude/memory/decisions.md' | grep -c 'rtk ')" "1"
  check T14-index "$(raw 'bash ~/.claude/lib/memory.sh index' \
    | grep -c 'rtk ')" "0"
  check T14-index-C "$(raw 'bash ~/.claude/lib/memory.sh -C /tmp/x index blocker' \
    | grep -c 'rtk ')" "0"
  check T14-show "$(raw 'bash ~/.claude/lib/memory.sh show BDR-001 LRN-002' \
    | grep -c 'rtk ')" "0"
  check T14-find "$(raw 'bash ~/.claude/lib/memory.sh find rtk grep --limit 5' \
    | grep -c 'rtk ')" "0"
  check T14-since \
    "$(raw 'bash ~/.claude/lib/memory.sh since 2026-12-01 --until 2026-12-05' \
    | grep -c 'rtk ')" "0"
  check T14-absolute "$(raw 'bash /home/u/.claude/lib/memory.sh index' \
    | grep -c 'rtk ')" "0"
else
  echo "SKIP T14-memory-sh-not-rewritten (rtk not on PATH)"
fi

printf 'PASS=%s FAIL=%s\n' "$pass" "$fail"; [ "$fail" -eq 0 ]
