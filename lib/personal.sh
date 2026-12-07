# personal.sh: commands that are yours. Two kinds lrn finds on its own:
#
#   This project:    tools installed inside the folder you're in (or a folder above it):
#                    node_modules/.bin, a Python .venv or venv, PHP's vendor/bin.
#                    They only work in that project, so they're looked up fresh each run
#                    (cached per folder until that folder changes).
#   Your shortcuts:  aliases and functions from your shell's startup files (~/.zshrc, …).

PROJECT_TSV=''      # this project's tools, as index lines (empty when you're not in one)
SHORTCUTS_TSV=''    # your aliases and functions, as index lines (empty when you have none)

ensure_personal() {
    PROJECT_TSV=$(project_index)
    SHORTCUTS_TSV=$(shortcuts_index)
}

# --- This project

# Tool folders for where you are now, nearest first. Stops at your home folder.
project_tool_dirs() {
    local d=$PWD sub
    {
        [ -n "${VIRTUAL_ENV:-}" ] && [ -d "$VIRTUAL_ENV/bin" ] && printf '%s\n' "$VIRTUAL_ENV/bin"
        while [ -n "$d" ] && [ "$d" != "$HOME" ] && [ "$d" != / ]; do
            for sub in node_modules/.bin .venv/bin venv/bin vendor/bin; do
                [ -d "$d/$sub" ] && printf '%s\n' "$d/$sub"
            done
            d=${d%/*}
        done
    } | awk '!seen[$0]++'
}

# One file with every tool from those folders (the nearest folder wins a name), or nothing.
project_index() {
    local dirs dir out
    dirs=$(project_tool_dirs)
    [ -n "$dirs" ] || return 0
    out=$(lrn_tmp)
    while read -r dir; do cat "$(project_dir_index "$dir")"; done <<< "$dirs" |
        awk -F'\t' '!seen[$2]++' > "$out"
    [ -s "$out" ] && printf '%s' "$out"
}

project_kind() {
    case $1 in */node_modules/.bin) echo node ;; */vendor/bin) echo php ;; *) echo python ;; esac
}

# Index one tool folder (cached until the folder changes) and print the cache's path.
project_dir_index() {
    local dir=$1 cache kind list name
    cache=$LRN_DATA/projects/$(printf '%s' "$dir" | cksum | cut -d' ' -f1).tsv
    if [ ! -f "$cache" ] || [ "$dir" -nt "$cache" ]; then
        mkdir -p "$LRN_DATA/projects"
        kind=$(project_kind "$dir")
        list=$(lrn_tmp)
        find -L "$dir" -maxdepth 1 -type f -perm -u+x 2>/dev/null | sed 's|.*/||' | sort -u |
        while read -r name; do
            valid_cmd_name "$name" || continue
            printf '%s\t%s\n' "$name" "$(project_tool_summary "$kind" "$dir" "$name")"
        done > "$list"
        # No description from the package? Borrow tldr's, if it has a page.
        if [ -s "$LRN_DATA/tldr.tsv" ]; then
            awk -F'\t' -v OFS='\t' 'FNR == NR { if ($7 != "" && !($2 in s)) s[$2] = $7; next }
                                     $2 == "" && ($1 in s) { $2 = s[$1] } { print }' "$LRN_DATA/tldr.tsv" "$list" > "$list.2" &&
                mv "$list.2" "$list"
        fi
        lrn_awk personal.awk -v mode=project -v kind="$kind" -v dir="$dir" "$list" | write_file "$cache"
    fi
    printf '%s' "$cache"
}

# Ask the package that installed the tool what it's for.
project_tool_summary() {   # project_tool_summary kind dir name
    local kind=$1 dir=$2 name=$3 link p ep
    case $kind in
        node)
            # node_modules/.bin/eslint is a link into node_modules/eslint/…; its package.json knows.
            link=$(readlink "$dir/$name") || return 0
            p=$(cd "$dir" 2>/dev/null && cd "$(dirname "$link")" 2>/dev/null && pwd) || return 0
            while [ -n "$p" ] && [ "$p" != / ] && [ ! -f "$p/package.json" ]; do p=${p%/*}; done
            [ -f "$p/package.json" ] &&
                sed -n 's/^[[:space:]]*"description"[[:space:]]*:[[:space:]]*"\(.*\)".*$/\1/p' "$p/package.json" |
                head -1 | sed 's/\\"/"/g'
            ;;
        python)
            # Each installed Python package lists its commands in entry_points.txt.
            ep=$(grep -lE "^[[:space:]]*$name[[:space:]]*=" "${dir%/bin}"/lib/python*/site-packages/*.dist-info/entry_points.txt 2>/dev/null | head -1)
            [ -n "$ep" ] && sed -n 's/^Summary: //p' "${ep%/entry_points.txt}/METADATA" 2>/dev/null | head -1
            ;;
    esac
}

project_tool() {   # project_tool name → "kind<tab>dir", if it's one of this project's tools
    [ -n "$PROJECT_TSV" ] && awk -F'\t' -v c="$1" '$2 == c { print $8 "\t" $9; f = 1; exit } END { exit !f }' "$PROJECT_TSV"
}

# How to run a project tool from where you are.
project_run_hint() {   # project_run_hint name kind dir
    local name=$1 kind=$2 dir=$3 rel
    case $dir in "$PWD"/*) rel=./${dir#"$PWD"/} ;; *) rel=$(tilde "$dir") ;; esac
    case $kind in
        node) printf 'npx %s   (or: %s/%s)' "$name" "$rel" "$name" ;;
        python)
            if [ "${VIRTUAL_ENV:-}/bin" = "$dir" ]; then printf '%s   (your virtual environment is on)' "$name"
            else printf '%s/%s   (or turn the environment on first: source %s/activate)' "$rel" "$name" "$rel"; fi ;;
        *) printf '%s/%s' "$rel" "$name" ;;
    esac
}

# --- Your shortcuts
#
# Dotfiles load aliases in all sorts of ways: a loop over a folder, oh-my-zsh, a plugin
# manager. No amount of file-reading follows them all, so lrn asks your shell instead. It
# starts the shell your terminal runs, in the background and with no keyboard attached, the
# way a new terminal window would, and asks for its aliases, its functions and every file it
# read along the way. Then it reads those files for line numbers and comments.
# It only asks again when one of those files changes.
#   lrn config shortcuts files    don't start your shell; just read ~/.zshrc and friends
#   lrn config shortcuts off      don't look for shortcuts at all

# The startup files a shell reads on its own (the ones that exist).
shortcut_files() {
    local f zdot=${ZDOTDIR:-$HOME} fish=${XDG_CONFIG_HOME:-$HOME/.config}/fish
    for f in "$zdot/.zshenv" "$zdot/.zprofile" "$zdot/.zshrc" "$zdot/.zlogin" \
             "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile" "$HOME/.bashrc" \
             "$HOME/.bash_aliases" "$HOME/.zsh_aliases" "$HOME/.aliases" \
             "$fish/config.fish" "$fish"/conf.d/*.fish; do
        [ -f "$f" ] && printf '%s\n' "$f"
    done
}

# run_for seconds command…: run it, but stop it if it takes longer than that.
run_for() {
    local secs=$1 pid watch status
    shift
    "$@" &
    pid=$!
    ( sleep "$secs"; kill "$pid" 2>/dev/null ) &
    watch=$!
    wait "$pid"; status=$?
    kill "$watch" 2>/dev/null
    return $status
}

# shell_report shell report trace: ask the shell (see the top of this section). The report
# is what personal.awk reads; the trace is where the shell says which files it read.
shell_report() {
    local shell=$1 report=$2 trace=$3 login=''
    # A Mac terminal starts a "login" shell (which reads .zprofile/.bash_profile too); Linux
    # terminals usually don't.
    [ "$(uname -s)" = Darwin ] && login=l
    case $shell in
        zsh)
            run_for 5 env LRN_ASKING=1 zsh -o sourcetrace -${login}ic '
                print -r -- @@aliases; alias -L
                print -r -- @@functions
                for f in ${(k)functions}; do print -r -- "$f"$'"'"'\t'"'"'"${functions_source[$f]}"; done' ;;
        bash)
            run_for 5 env LRN_ASKING=1 bash -${login}ixc '
                echo @@aliases; alias
                echo @@functions; shopt -s extdebug
                for f in $(compgen -A function); do
                    declare -F "$f" | { read -r n l p; printf "%s\t%s\t%s\n" "$n" "$p" "$l"; }
                done' ;;
        fish)
            run_for 5 env LRN_ASKING=1 fish -c '
                echo @@aliases; alias; abbr --show
                echo @@functions
                for f in (functions -n)
                    set -l p (functions --details $f)
                    string match -q -- "$HOME/*" $p; and printf "%s\t%s\n" $f $p
                end' ;;
        *) return 1 ;;
    esac < /dev/null > "$report" 2> "$trace"
    grep -q '^@@functions' "$report"
}

# The files a shell said it read: zsh's sourcetrace lines ("+/path:1> <sourcetrace>") and
# bash's trace of `source`/`.` commands.
traced_files() {
    awk '/<sourcetrace>$/ { f = $0; sub(/^\++/, "", f); sub(/:[0-9]+> <sourcetrace>$/, "", f); print f; next }
         /^\++ (source|\.) / { f = $0; sub(/^\++ (source|\.) /, "", f); sub(/ .*/, "", f); gsub(/'"'"'/, "", f); print f }' "$1"
}

# Index your aliases and functions (rebuilt when a file they come from changes); print its path.
shortcuts_index() {
    local how shell cache=$LRN_DATA/shortcuts.tsv list=$LRN_DATA/shortcuts.files
    local startup files f stale=0 report='' trace
    how=$(config_get shortcuts shell)
    [ "$how" = off ] && return 0
    shell=$(drill_shell)                       # the shell your terminal runs (or the one you picked)
    case $shell in zsh|bash|fish) have "$shell" || how=files ;; *) how=files ;; esac
    startup=$(shortcut_files)

    # Still fresh? Same way of looking, no new startup file, and nothing it read has changed.
    if [ -f "$cache" ] && [ -f "$list" ] && [ "$(head -1 "$list")" = "$how $shell" ]; then
        files=$(tail -n +2 "$list")
        while read -r f; do
            [ -n "$f" ] || continue
            case $'\n'$files$'\n' in *$'\n'"$f"$'\n'*) ;; *) stale=1; break ;; esac
        done <<< "$startup"
        if [ $stale = 0 ]; then
            while read -r f; do
                [ -n "$f" ] || continue
                if [ ! -e "$f" ] || [ "$f" -nt "$cache" ]; then stale=1; break; fi
            done <<< "$files"
        fi
    else
        stale=1
    fi

    if [ $stale = 1 ]; then
        files=$startup
        if [ "$how" = shell ]; then
            report=$(lrn_tmp); trace=$(lrn_tmp)
            if shell_report "$shell" "$report" "$trace"; then
                # Every file the shell read (yours, and the system's in /etc), plus the files your
                # functions came from. Not caches it rewrites on every start (.zcompdump, ~/.cache/…).
                files=$({ printf '%s\n' "$startup"; traced_files "$trace"
                          awk -F'\t' '/^@@functions/ { on = 1; next } on && $2 != "" { print $2 }' "$report"; } |
                        awk '/^\// && !/zcompdump|\/\.cache\// && !seen[$0]++' | while read -r f; do [ -f "$f" ] && echo "$f"; done)
            else
                report=''                      # couldn't ask (it took too long?): read the files instead
            fi
        fi
        local IFS=$'\n'
        lrn_awk personal.awk -v mode=shortcuts -v live="$report" -v home="$HOME" $report $files 2>/dev/null |
            write_file "$cache"
        unset IFS
        # Remember what to watch: the files, and the folders of yours (a new file in ~/.dotfiles/zsh
        # changes that folder), but not your home folder itself, which changes all the time.
        { echo "$how $shell"
          printf '%s\n' "$files"
          printf '%s\n' "$files" | sed 's|/[^/]*$||' | awk -v home="$HOME" 'index($0, home "/") == 1 && !seen[$0]++'
        } > "$list"
    fi
    [ -s "$cache" ] && printf '%s' "$cache"
}

# shortcut name → "kind<tab>file:line<tab>summary<tab>runs", if it's yours. ("-" for nothing to
# run: bash's `read` would otherwise squash the empty field and shift the others.) The place
# is "file:line", just "file" (a function file), or "-" (a plugin made it; no file says so).
shortcut() {
    [ -n "$SHORTCUTS_TSV" ] && awk -F'\t' -v c="$1" '$2 == c { print $8 "\t" $9 "\t" $3 "\t" ($10 == "" ? "-" : $10); f = 1; exit } END { exit !f }' "$SHORTCUTS_TSV"
}

# Do you already have an alias for this command? → "name<tab>file"
shortcut_for() {
    [ -n "$SHORTCUTS_TSV" ] || return 1
    awk -f "$LRN_HOME/lib/drill.awk" -v mode=shortcut -v cmd="$1" "$SHORTCUTS_TSV"
}

# lrn <your alias>: what it runs, and what that means.
shortcut_page() {   # shortcut_page name
    local name=$1 info kind where runs summary file='' change
    info=$(shortcut "$name") || return 1
    IFS=$'\t' read -r kind where summary runs <<< "$info"
    [ "$runs" = - ] && runs=''
    printf '\n  %s%s%s  %syour %s, %s%s\n\n' "$B$C" "$name" "$N" "$D" "$kind" "$(where_text "$where")" "$N"
    case $where in "$HOME"/*) file=$(tilde "${where%:[0-9]*}") ;; esac     # only offer to edit your own files
    change=${file:+  ·  ${D}change it:${N} nano $file}
    if [ "$kind" != function ]; then
        printf '  %sTyping%s %s %sruns:%s\n' "$D" "$N" "$name" "$D" "$N"
        printf '    %s$%s %s\n' "$D" "$N" "$(printf '%s\n' "$runs" | highlight)"
        local flags
        flags=$(explain_flags "$runs")
        if [ -n "$flags" ]; then
            printf '\n  %swhat the flags mean%s\n' "$B" "$N"
            printf '%s\n' "$flags" | awk -F'\t' '!seen[$2]++ { printf "    %-6s  %s\n", $2, $3 }'
        fi
        printf '\n  %sthe real command:%s lrn %s%s\n\n' "$D" "$N" "$(first_word "$runs")" "$change"
    else
        printf '  %s\n\n' "$summary"
        printf '  %ssee what it does:%s type %s%s\n\n' "$D" "$N" "$name" "$change"
    fi
}

# "in ~/.zshrc (line 3)", "in ~/.dotfiles/functions/c", or "set up when your shell starts"
where_text() {
    case $1 in
        -) printf 'set up when your shell starts (by a plugin or framework)' ;;
        "$HOME"/*:[0-9]*) printf 'in %s (line %s)' "$(tilde "${1%:*}")" "${1##*:}" ;;
        "$HOME"/*) printf 'in %s' "$(tilde "$1")" ;;
        *:[0-9]*) printf 'set up by your system, in %s (line %s)' "${1%:*}" "${1##*:}" ;;
        *) printf 'set up by your system, in %s' "$1" ;;
    esac
}

a_or_an() { case $1 in [aeiou]*) printf 'an %s' "$1" ;; *) printf 'a %s' "$1" ;; esac; }
