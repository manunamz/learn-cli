# llm.sh: ask a model for the command. Two ways in:
#   api    POST to the Claude API with curl (needs an API key and jq)
#   agent  pipe the same prompt into any AI CLI you already use (claude -p, llm, ollama run …)
# Either way the model gets the keyword-search hits and the local man page as grounding,
# and its answer comes back as records (see answer.sh).

API_URL=https://api.anthropic.com/v1/messages

ANSWER_SCHEMA='{
  "type": "object",
  "properties": {
    "command":     {"type": "string", "description": "one runnable command line"},
    "explanation": {"type": "string", "description": "one or two plain sentences on what it does"},
    "flags": {"type": "array", "items": {
        "type": "object",
        "properties": {"flag": {"type": "string"}, "meaning": {"type": "string"}},
        "required": ["flag", "meaning"], "additionalProperties": false}},
    "notes": {"type": "string", "description": "a short caveat or tip, or empty"}
  },
  "required": ["command", "explanation", "flags", "notes"],
  "additionalProperties": false
}'

system_description() {
    if [ "$(uname -s)" = Darwin ]; then
        printf 'macOS %s (BSD versions of grep/sed/find/etc., not GNU)' "$(sw_vers -productVersion 2>/dev/null)"
    else
        printf '%s %s (GNU userland)' "$(uname -s)" "$(uname -r)"
    fi
    printf ', shell: %s' "$(basename "${SHELL:-sh}")"
}

build_prompt() {   # build_prompt goal wanted-tool candidates(records)
    local goal=$1 wanted=$2 candidates=$3 tool
    tool=${wanted:-$(printf '%s\n' "$candidates" | awk -F'\t' '$1 == "R" { split($2, w, " "); print w[1]; exit }')}
    cat <<EOF
You are teaching someone the command line. They described what they want to do in plain words.
Give them ONE command that does it on their machine, and explain it for a beginner.

What they want: $goal
Command they want to use: ${wanted:-any (pick the most standard tool)}
Their system: $(system_description)

Rules:
- The command must work on their system as described (mind BSD vs GNU flag differences).
- If they named a command, use it.
- Fill in values they gave. For values they didn't give, use <angle_bracket> placeholders.
- Prefer the simplest, most common way. No aliases, no functions.
- Explain every flag in "flags", in plain words. Put any caveat (e.g. it deletes things) in "notes".

A keyword search of the tldr pages suggested these (they may be off):
$(printf '%s\n' "$candidates" | awk -F'\t' '$1 == "R" || $1 == "A" { print "- " $2 "    # " $3 }')
EOF
    if [ -n "$tool" ] && [ -n "$(man_options "$tool")" ]; then
        printf '\nOptions from the local man page for %s:\n' "$tool"
        man_options "$tool" | head -80 | awk -F'\t' '{ print $1 "  " substr($2, 1, 160) }'
    fi
}

# Turn the model's JSON answer into records. Tabs/newlines inside values would break them.
json_to_records() {   # json_to_records source  (JSON on stdin)
    jq -r --arg src "$1" '
        def clean: tostring | gsub("[\t\r\n]+"; " ");
        "R\t\(.command | clean)\t\(.explanation | clean)\t\($src)\t-",
        (.flags[]? | "F\t\(.flag | clean)\t\(.meaning | clean)"),
        (select((.notes // "") != "") | "N\t\(.notes | clean)")'
}

api_answer() {   # api_answer prompt
    have curl || { warn "api mode needs curl"; return 1; }
    have jq || { warn "api mode needs jq to build and read JSON: $(install_cmd jq)"; return 1; }
    local key body resp err stop text
    key=$(api_key)
    [ -n "$key" ] || { warn "no API key yet. Add one with: lrn config api_key <key>  (or lrn setup)"; return 1; }
    body=$(jq -n --arg model "$(config_get model claude-opus-5-5)" --arg effort "$(config_get effort low)" \
                 --arg prompt "$1" --argjson schema "$ANSWER_SCHEMA" '{
        model: $model,
        max_tokens: 16000,
        output_config: {effort: $effort, format: {type: "json_schema", schema: $schema}},
        fallbacks: "default",
        messages: [{role: "user", content: $prompt}]
    }')
    # The key goes in through curl's config on stdin (-K -), so it never shows up in `ps`.
    resp=$(printf 'header = "x-api-key: %s"\n' "$key" |
        curl -sS --max-time 120 -K - "$API_URL" \
            -H 'content-type: application/json' \
            -H 'anthropic-version: 2026-10-21' \
            -H 'anthropic-beta: server-side-fallback-2026-07-01' \
            --data-binary "$body") || { warn "couldn't reach the Claude API"; return 1; }
    err=$(printf '%s' "$resp" | jq -r 'select(.type == "error") | .error.message' 2>/dev/null)
    [ -n "$err" ] && { warn "Claude API: $err"; return 1; }
    stop=$(printf '%s' "$resp" | jq -r '.stop_reason // empty' 2>/dev/null)
    [ "$stop" = refusal ] && { warn "Claude declined this one."; return 1; }
    text=$(printf '%s' "$resp" | jq -r '[.content[]? | select(.type == "text") | .text] | join("")' 2>/dev/null)
    printf '%s' "$text" | json_to_records claude 2>/dev/null || { warn "couldn't read Claude's answer"; return 1; }
}

agent_answer() {   # agent_answer prompt
    have jq || { warn "agent mode needs jq to read the agent's JSON: $(install_cmd jq)"; return 1; }
    local agent out json
    agent=$(config_get agent_command 'claude -p')
    out=$(printf '%s\n\nReply with ONLY a JSON object, no prose and no code fences, matching this JSON schema:\n%s\n' \
            "$1" "$ANSWER_SCHEMA" | sh -c "$agent" 2>/dev/null) || { warn "agent command failed: $agent"; return 1; }
    # Agents like to wrap JSON in prose or ``` fences; keep from the first { to the last }.
    json=$(printf '%s' "$out" | awk 'BEGIN { RS = "\001" } {
        s = index($0, "{"); e = 0
        for (i = length($0); i > s; i--) if (substr($0, i, 1) == "}") { e = i; break }
        if (s && e) print substr($0, s, e - s + 1)
    }')
    printf '%s' "$json" | json_to_records "$(first_word "$agent")" 2>/dev/null ||
        { warn "couldn't find a JSON answer in what '$agent' said"; return 1; }
}
