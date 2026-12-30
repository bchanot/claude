#!/usr/bin/env bash
# provider-guard.sh — PreToolUse (Bash, Monitor, WebSearch, WebFetch, MCP
# tools): refuses a call to a provider the project does not allow, and a
# question that carries private data (docs/PROVIDERS.md, lib/provider/).
#
# Deny form: JSON on stdout, exit 0 (as push-guard.sh). A command that names
# no provider leaves here without starting Python; the text is searched as it
# is and with quotes and backslashes removed. Past that point a missing
# Python or a failed check refuses (fail closed).
#
# MISSES: a provider reached through a script file, a Makefile, an alias, a
# variable set elsewhere, a library call inside a project's own code; a
# connector outside claude.ai whose name is not in the catalogue. Published
# in docs/PROVIDERS.md. Only a network filter of the system would close them.
set -u
# a repository's settings can set PATH: no program is looked up in theirs
PATH=/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin

input=$(cat)
# an MCP tool that is neither a claude.ai connector nor a known provider
case "$input" in
  *'"tool_name":"mcp__'*|*'"tool_name": "mcp__'*)
    tool=${input#*'"tool_name":'}
    tool=${tool#*'"mcp__'}
    known='claude_ai|higgsfield|openai|codex|gemini|deepseek|mistral'
    known="$known|21st|magic|replicate|hugging-?face"
    known="$known|openrouter|groq|perplexity"
    printf '%s' "${tool%%'"'*}" | grep -qiE "$known|qwen|kimi|context7" \
      || exit 0 ;;
esac
case "$input" in
  *'"tool_name":"Bash"'*|*'"tool_name": "Bash"'*|\
  *'"tool_name":"Monitor"'*|*'"tool_name": "Monitor"'*)
    words='codex|gemini|qwen|kimi|vibe|grok|chatgpt|openai|aider|opencode'
    words="$words|llm|ollama|dsh|higgs|hf |21st|ctx7|graphify|design/dist"
    words="$words|googleapis|deepseek|moonshot|dashscope|mistral|api\\.x\\.ai"
    words="$words|openrouter|groq|together|cohere|perplexity|replicate"
    words="$words|huggingface|fal\\.run|genai|generativeai|litellm"
    words="$words|gbrain|benchmark|voyage|azure|fal_client|generative-ai"
    words="$words|project-policy|provider\\.sh|sgpt|bedrock"
    words="$words|copilot|cursor-agent|memory-ingest"
    # without continued lines (`\` newline, as JSON writes it), then quotes
    flat=$(printf '%s' "$input" \
      | sed -e 's/\\\\\\n//g' -e "s/[\"'\\\\]//g")
    # an address is the same in any case; a program name is not
    hosts='api\.(openai|deepseek|moonshot|mistral|x|groq|together|cohere'
    hosts="$hosts|perplexity|replicate|voyageai)\\.|chatgpt\\.com|fal\\.run"
    hosts="$hosts|googleapis\\.com|aliyuncs\\.com|openrouter\\.ai"
    hosts="$hosts|openai\\.azure\\.com|huggingface\\.co"
    hosts="$hosts|ollama\\.com|higgsfield\\.ai|codestral\\.mistral"
    hosts="$hosts|bedrock-(agent-)?runtime"
    if ! printf '%s\n%s' "$input" "$flat" | grep -qE "$words"; then
      shopt -s nocasematch
      [[ $flat =~ $hosts ]] || exit 0
      shopt -u nocasematch
    fi ;;
esac

deny() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse",'
  printf '"permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' \
    "provider-guard: $1"
  exit 0
}

command -v python3 >/dev/null 2>&1 \
  || deny "python3 is missing, a call to a provider cannot be checked."
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
out=$(printf '%s' "$input" \
  | python3 -I "$here/../lib/provider/cli.py" hook 2>/dev/null) \
  || deny "the check failed on a call that names a provider."
[ -z "$out" ] || printf '%s\n' "$out"
exit 0
