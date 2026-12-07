# setup.sh: the first-run conversation. Re-run any time with `lrn setup`.

WHISPER_MODEL_URL=https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.en.bin

ask() {   # ask "question" default → answer (default on Enter)
    local reply
    printf '  %s %s[%s]%s ' "$1" "$D" "$2" "$N" >&2
    read -r reply || reply=''
    printf '%s' "${reply:-$2}"
}

yes_no() { case $(ask "$1" "$2") in [Yy]*) return 0 ;; *) return 1 ;; esac; }

run_setup() {
    if [ ! -t 0 ]; then
        warn "setup asks questions, so it needs a keyboard. You can set everything directly instead:"
        config_screen
        return
    fi
    cat <<EOF | fit >&2

  ${B}Welcome to lrn!${N}
  Say what you want to do; lrn shows the command and explains it.

  How should lrn work out the command?

    ${B}1${N}  Offline     matches your words against example docs and man pages.
                   Free, private, instant. Good for everyday tasks.
    ${B}2${N}  Claude API  sends your words (plus the docs it found) to Claude.
                   Better at unusual requests. Needs an API key from console.anthropic.com.
    ${B}3${N}  Your agent  pipes the question into an AI command you already use,
                   like ${C}claude -p${N}, ${C}llm${N} or ${C}ollama run llama3${N}.

EOF
    case $(ask "Pick 1, 2 or 3:" "$(mode_number "$(config_get mode fuzzy)")") in
        2) setup_api ;;
        3) setup_agent ;;
        *) config_set mode fuzzy; say "  ${G}✓${N} offline mode" ;;
    esac
    setup_docs
    setup_drill
    setup_voice
    printf '\n  %sAll set.%s Try: %slrn find big files in this folder%s  ·  %slrn help%s for more\n\n' "$B" "$N" "$C" "$N" "$C" "$N" >&2
}

mode_number() { case $1 in api) echo 2 ;; agent) echo 3 ;; *) echo 1 ;; esac; }

setup_api() {
    local key
    config_set mode api
    if [ -n "${ANTHROPIC_API_KEY:-}" ]; then
        say "  ${G}✓${N} using ANTHROPIC_API_KEY from your environment"
        return
    fi
    printf '  Paste your API key %s(typing is hidden; Enter to skip)%s: ' "$D" "$N" >&2
    read -rs key; echo >&2       # -s: don't echo, like a password prompt
    if [ -n "$key" ]; then
        config_set api_key "$key"
        say "  ${G}✓${N} saved to $LRN_CONFIG (only you can read it)"
    else
        say "  ${D}no key saved; set ANTHROPIC_API_KEY or run lrn setup again${N}"
    fi
    have jq || warn "Claude mode needs jq for JSON: $(install_cmd jq)"
}

setup_agent() {
    local default='claude -p' cmd
    have claude || default='llm'
    say "  lrn will run this command with the question on its standard input:"
    cmd=$(ask "Agent command:" "$(config_get agent_command "$default")")
    config_set mode agent
    config_set agent_command "$cmd"
    have "$(first_word "$cmd")" || warn "can't find '$(first_word "$cmd")' on your PATH yet"
    have jq || warn "agent mode needs jq to read answers: $(install_cmd jq)"
    say "  ${G}✓${N} agent mode: $cmd"
}

setup_docs() {
    ensure_local
    if [ ! -s "$LRN_DATA/tldr.tsv" ]; then
        printf '\n' >&2
        if yes_no "Download the tldr example pages (~10 MB, gives far better answers)? y/n" y; then update_tldr; fi
    fi
}

setup_drill() {
    say ""
    say "  ${B}Drill${N} keeps a short list of commands you are learning and quizzes you now and then."
    say "  Commands you look up twice join it by themselves (${C}lrn drill help${N})."
    say "  It can also count it when you use one in your own terminal. ${D}(It reads your $(drill_shell) history, on this computer only.)${N}"
    if yes_no "Count those too? y/n" n; then
        config_set drill_history on
        history_tip offer
    else
        config_set drill_history off
    fi
}

setup_voice() {
    printf '\n' >&2
    yes_no "Set up voice input (lrn --listen)? y/n" n || return 0
    have rec || { warn "voice needs sox for recording: $(install_cmd sox)   (then: lrn setup)"; return 0; }
    if ! have whisper-cli; then
        warn "voice needs whisper.cpp for speech-to-text: $(whisper_install_cmd)   (then: lrn setup)"
        return 0
    fi
    local model
    model=$(config_get whisper_model "$LRN_DATA/ggml-base.en.bin")
    if [ ! -f "$model" ]; then
        if yes_no "Download the English speech model (~140 MB) to $model? y/n" y; then
            curl -fL --progress-bar -o "$model.part" "$WHISPER_MODEL_URL" && mv "$model.part" "$model" ||
                { warn "download failed"; return 0; }
        else
            model=$(ask "Path to a whisper.cpp model (.bin):" "$model")
        fi
    fi
    config_set whisper_model "$model"
    say "  ${G}✓${N} voice ready: lrn --listen  (talk, then pause for two seconds)"
}
