# common.sh: paths, colors, config and small helpers shared by every part of lrn.
# Sourced by bin/lrn; written for bash 3.2 (what macOS ships), so no associative arrays.

LRN_CONFIG_DIR=${XDG_CONFIG_HOME:-$HOME/.config}/lrn
LRN_CONFIG=$LRN_CONFIG_DIR/config
LRN_DATA=${XDG_DATA_HOME:-$HOME/.local/share}/lrn
mkdir -p "$LRN_DATA/man"

# Scratch files live in one folder per run, removed however lrn exits (even Ctrl+C).
LRN_TMPDIR=$(mktemp -d "${TMPDIR:-/tmp}/lrn.XXXXXX")
trap 'rm -rf "$LRN_TMPDIR"' EXIT
trap 'printf "\n" >&2; exit 130' INT
lrn_tmp() { mktemp "$LRN_TMPDIR/tmp.XXXXXX"; }

# Colors only when talking to a terminal, and never when NO_COLOR is set (no-color.org).
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    B=$'\033[1m' D=$'\033[2m' U=$'\033[4m' C=$'\033[36m' Y=$'\033[33m' G=$'\033[32m' R=$'\033[31m' N=$'\033[0m'
else
    B='' D='' U='' C='' Y='' G='' R='' N=''
fi

# How wide to make output: the terminal's width, at most 80 (long lines are hard to read).
# 0 means "not a terminal" (output going to a file or another program): don't wrap at all.
lrn_width() {
    local cols=${COLUMNS:-0}
    case $cols in ''|*[!0-9]*) cols=0 ;; esac
    if [ "$cols" -le 0 ] && { [ -t 1 ] || [ -t 2 ]; }; then
        cols=$(tput cols 2>/dev/null) || cols=0
        case $cols in ''|*[!0-9]*) cols=0 ;; esac
    fi
    [ "$cols" -gt 80 ] && cols=80
    printf '%s' "$cols"
}
LRN_WIDTH=$(lrn_width)

# Wrap text to the screen (see lib/fit.awk).
fit() {
    if [ "$LRN_WIDTH" -gt 0 ]; then LC_ALL=C awk -f "$LRN_HOME/lib/fit.awk" -v width="$LRN_WIDTH"
    else sed $'s/^\001//'; fi
}

# Print a line for the person (to stderr, so it never mixes into piped output).
# A line starting with \001 is shown exactly as is, never wrapped.
say() {
    local s="$*"
    if [ "$LRN_WIDTH" -gt 0 ] && [ ${#s} -gt "$LRN_WIDTH" ]; then printf '%s\n' "$s" | fit >&2
    else printf '%s\n' "${s#$'\001'}" >&2; fi
}
warn() { say "${Y}lrn:${N} $*"; }
die()  { say "${R}lrn:${N} $*"; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

# How to install a package on this computer: "brew install jq", "sudo apt install jq", …
install_cmd() {
    if have brew; then printf 'brew install %s' "$1"
    elif have apt-get; then printf 'sudo apt install %s' "$1"
    elif have dnf; then printf 'sudo dnf install %s' "$1"
    elif have pacman; then printf 'sudo pacman -S %s' "$1"
    elif have zypper; then printf 'sudo zypper install %s' "$1"
    else printf "your system's package manager (the package is called %s)" "$1"
    fi
}

# whisper.cpp is in Homebrew but not in most Linux package managers.
whisper_install_cmd() {
    if have brew; then install_cmd whisper-cpp
    else printf 'build it from https://github.com/ggml-org/whisper.cpp (it makes whisper-cli)'
    fi
}

# Run one of our awk scripts with the shared text helpers loaded first.
lrn_awk() {
    local script=$1; shift
    awk -f "$LRN_HOME/lib/text.awk" -f "$LRN_HOME/lib/$script" "$@"
}

# --- config: plain "key=value" lines, readable with cat, editable with any editor.

config_get() {   # config_get key [default]
    local v=''
    [ -f "$LRN_CONFIG" ] && v=$(awk -F= -v k="$1" '$1 == k { sub(/^[^=]*=/, ""); print; exit }' "$LRN_CONFIG")
    printf '%s' "${v:-${2:-}}"
}

config_set() {   # config_set key value   (an empty value removes the key)
    mkdir -p "$LRN_CONFIG_DIR"
    local tmp
    tmp=$(mktemp "$LRN_CONFIG_DIR/config.XXXXXX")
    [ -f "$LRN_CONFIG" ] && grep -v "^$1=" "$LRN_CONFIG" > "$tmp"
    [ -n "$2" ] && printf '%s=%s\n' "$1" "$2" >> "$tmp"
    chmod 600 "$tmp"        # it may hold an API key
    mv "$tmp" "$LRN_CONFIG"
}

# some-command | write_file path: the file appears all at once, so another lrn window never
# reads half of it, and a Ctrl-C halfway leaves the old file alone.
write_file() {
    local tmp
    tmp=$(mktemp "$1.XXXXXX") || return 1
    if cat > "$tmp" && mv "$tmp" "$1"; then return 0; fi
    rm -f "$tmp"
    return 1
}

# lock file / unlock file: one lrn at a time for a read-add-write (like lookup counts), so two
# windows can't both read 4 and both write 5. mkdir either makes the folder or fails, never
# both, which makes it a lock. One left behind by a killed lrn is ignored after 2 seconds.
lock() {
    local tries=0
    until mkdir "$1.lock" 2>/dev/null; do
        tries=$((tries + 1))
        [ $tries -ge 40 ] && return 0
        sleep 0.05
    done
}
unlock() { rmdir "$1.lock" 2>/dev/null; return 0; }

api_key() { printf '%s' "${ANTHROPIC_API_KEY:-$(config_get api_key)}"; }

copy_to_clipboard() {
    if have pbcopy; then pbcopy
    elif have wl-copy; then wl-copy
    elif have xclip; then xclip -selection clipboard
    else return 1
    fi
}

# Show paths the short way: /Users/you/.zshrc → ~/.zshrc
tilde() { case $1 in "$HOME"/*) printf '~/%s' "${1#"$HOME"/}" ;; *) printf '%s' "$1" ;; esac; }

# Is this a command name we can safely hand to `man` and use in a file name?
valid_cmd_name() { case $1 in ''|*[!A-Za-z0-9._+-]*) return 1 ;; esac; }
