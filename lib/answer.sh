# answer.sh: build an answer as "records", then print them for people or as JSON.
#
# Records are tab-separated lines, so every part of lrn can produce and read them:
#   R  command  description  source  page     the answer
#   F  flag     meaning                        what a flag in the answer does
#   X  flag     meaning                        a related flag you might want
#   A  command  description                    another way to do it
#   W  text                                    a warning
#   N  text                                    a note

# Deterministic mode: keyword search over examples, man pages for the flags.
fuzzy_answer() {   # fuzzy_answer goal tool top long
    local goal=$1 tool=$2 top=$3 long=$4 results n=0
    local score kind page desc tmpl inst cmd main first_kind=T
    results=$(lrn_awk search.awk -v goal="$goal" -v tool="$tool" -v top="$top" $(index_files))
    if [ -z "$results" ]; then
        [ -n "$tool" ] && { man_answer "$goal" "$tool"; return; }
        return 1
    fi
    while IFS=$'\t' read -r score kind page desc tmpl inst; do
        n=$((n + 1))
        if [ "$kind" = L ]; then
            # An installed command with no examples: build one from its man page.
            # As an alternative, a bare command name only helps when there are no worked examples.
            if [ $n = 1 ]; then man_answer "$goal" "$page"; first_kind=L
            elif [ "$first_kind" = L ]; then printf 'A\t%s <args>\t%s\n' "$page" "$desc"; fi
            continue
        fi
        cmd=$(printf '%s\n' "$tmpl" | awk -f "$LRN_HOME/lib/render.awk" -v goal="$goal" -v long="$long")
        if [ $n = 1 ]; then
            printf 'R\t%s\t%s\texamples\t%s\n' "$cmd" "$desc" "$page"
            explain_flags "$cmd"
            main=${tool:-$(first_word "$cmd")}
            related_flags "$goal" "$main" "$cmd"
            [ "$inst" = 0 ] && printf 'W\t%s\n' "$(first_word "$cmd") isn't installed here. To get it: $(install_hint "$(first_word "$cmd")")  ·  or ask again with --with and a command you have"
        else
            printf 'A\t%s\t%s\n' "$cmd" "$desc"
        fi
    done <<< "$results"
}

# Assemble "cmd -flags <args>" from the man page when there's no example to start from.
man_answer() {   # man_answer goal cmd
    local goal=$1 cmd=$2 summary flags picked=''
    summary=$(summary_of "$cmd")
    flags=$(man_options "$cmd" | lrn_awk flags.awk -v mode=related -v goal="$goal" -v cmd="$cmd" -v max=2)
    if [ -z "$(man_options "$cmd")" ]; then
        printf 'R\t%s <args>\t%s\tman\t%s\n' "$cmd" "${summary:-no description available}" "$cmd"
        printf 'N\t%s\n' "There's no manual page for $cmd. Try: $cmd --help"
        return
    fi
    while IFS=$'\t' read -r f doc; do
        [ -n "$f" ] || continue
        picked="$picked ${f%%,*}"
    done <<< "$flags"
    printf 'R\t%s%s <args>\t%s\tman\t%s\n' "$cmd" "$picked" "${summary:-built from: man $cmd}" "$cmd"
    printf '%s\n' "$flags" | awk -F'\t' 'NF { print "F\t" $1 "\t" $2 }'
    printf 'N\t%s\n' "Pieced together from 'man $cmd' (no ready-made example found). Check the man page before running it."
}

first_word() { set -f; set -- $1; set +f; [ "${1:-}" = sudo ] && shift; printf '%s' "${1:-}"; }

# F records for every flag in every part of a pipeline, each from its own man page.
explain_flags() {
    local cmd words
    printf '%s\n' "$1" | awk '{
        gsub(/\|\||&&|;|\|/, "\n")
        n = split($0, segs, "\n")
        for (i = 1; i <= n; i++) {
            m = split(segs[i], w, " ")
            j = (w[1] == "sudo") ? 2 : 1
            rest = ""
            for (k = j + 1; k <= m; k++) rest = rest " " w[k]
            if (w[j] != "") print w[j] "\t" rest
        }
    }' | while IFS=$'\t' read -r cmd words; do
        man_options "$cmd" | lrn_awk flags.awk -v mode=explain -v words="$words" | awk -F'\t' '{ print "F\t" $1 "\t" $2 }'
    done
}

related_flags() {   # related_flags goal cmd command-so-far
    local used
    used=$(printf '%s\n' "$3" | tr ' ' '\n' | grep -- '^-' | tr '\n' ' ')
    man_options "$2" | lrn_awk flags.awk -v mode=related -v goal="$1" -v cmd="$2" -v used="$used" | awk -F'\t' '{ print "X\t" $1 "\t" $2 }'
}

# lrn <command>: what it is, and the examples we know for it.
# Returns 1 (after saying so, with suggestions) when there's no such command anywhere.
about_command() { about_page "$@" | fit; return "${PIPESTATUS[0]}"; }

about_page() {
    local cmd=$1 summary f installed=0 man=0 examples mine proj
    mine=$(shortcut "$cmd") || mine=''
    proj=$(project_tool "$cmd") || proj=''
    is_installed "$cmd" && installed=1
    has_man "$cmd" && man=1
    # (No `case` in here: bash 3.2 misreads its ")" inside $( ).)
    examples=$(for f in "$LRN_DATA/tldr.tsv" "$LRN_DATA/seed.tsv"; do     # example pages only
        [ -f "$f" ] || continue
        awk -F'\t' -v c="$cmd" '$2 == c { print $3 "\t" $4 }' "$f"
    done | awk -F'\t' '!seen[$2]++' | head -12)

    # Only your alias or function by that name: explain that.
    if [ -n "$mine" ] && [ $installed = 0 ] && [ -z "$examples" ]; then
        shortcut_page "$cmd"
        return
    fi
    if [ $installed = 0 ] && [ $man = 0 ] && [ -z "$examples" ]; then
        printf '\n  I don'"'"'t know a command called %s%s%s.\n' "$B" "$cmd" "$N"
        local guess
        guess=$(closest "$cmd" $FAMILIAR $(installed_names))
        if [ -n "$guess" ] && did_you_mean "$guess"; then
            about_page "$guess"
            return
        fi
        printf '  %sOr describe what you want to do:%s lrn <plain words>  ·  %sbrowse:%s lrn list\n\n' "$D" "$N" "$D" "$N"
        return 1
    fi

    summary=$(summary_of "$cmd")
    printf '\n  %s%s%s' "$B$C" "$cmd" "$N"
    [ -n "$summary" ] && printf '  %s' "$summary"
    if [ -n "$proj" ]; then printf '   %s✓ in this project%s\n' "$G" "$N"
    elif [ $installed = 1 ]; then printf '   %s✓ installed%s\n' "$G" "$N"
    else printf '   %snot installed%s\n' "$Y" "$N"; fi
    [ -n "$proj" ] && printf '  %srun it with:%s %s\n' "$D" "$N" "$(project_run_hint "$cmd" "${proj%%$'\t'*}" "${proj#*$'\t'}")"
    if [ -n "$mine" ]; then
        local mkind mwhere msum mruns
        IFS=$'\t' read -r mkind mwhere msum mruns <<< "$mine"
        [ "$mruns" = - ] && mruns=''
        [ "$mruns" = - ] && mruns=''
        printf '  %syou also have %s called %s%s, %s%s\n' "$D" "$(a_or_an "$mkind")" "$cmd" "${mruns:+ (runs: $mruns)}" "$(where_text "$mwhere")" "$N"
    fi
    printf '\n'
    if [ -n "$examples" ]; then
        # tldr and lrn's own pages often share an example ("ls {{[-a|--all]}}" and "ls -a"),
        # so skip any that come out the same once the blanks are filled in.
        local shown=$'\n' example
        while IFS=$'\t' read -r desc tmpl; do
            example=$(printf '%s\n' "$tmpl" | awk -f "$LRN_HOME/lib/render.awk" -v goal='')
            case $shown in *$'\n'"$example"$'\n'*) continue ;; esac
            shown="$shown$example"$'\n'
            printf '  %s%s%s\n' "$D" "$desc" "$N"
            printf '    %s$%s %s\n\n' "$D" "$N" "$(printf '%s\n' "$example" | highlight)"
        done <<< "$examples"
    elif [ -n "$(man_options "$cmd")" ]; then
        printf '  %sNo ready-made examples yet. Its options, from the manual:%s\n\n' "$D" "$N"
        man_options "$cmd" | head -10 | awk -F'\t' '{ printf "    %-20s  %s\n", $1, substr($2, 1, 200) }'
        printf '\n'
    else
        printf '  %sNo examples or manual for %s yet. Many commands describe themselves:%s\n' "$D" "$cmd" "$N"
        printf '    %s --help     %s(that runs it, so only for commands you trust)%s\n\n' "$cmd" "$D" "$N"
    fi
    [ $man = 1 ] && printf '  %sfull manual:%s man %s  ·  ' "$D" "$N" "$cmd" || printf '  '
    printf '%sask:%s lrn <what you want> --with %s\n' "$D" "$N" "$cmd"
    [ $installed = 0 ] && printf '  %sto get it:%s %s\n' "$D" "$N" "$(install_hint "$cmd")"
    printf '\n'
}

# How to install a command, only claiming what we've checked.
install_hint() {
    if have brew; then
        if HOMEBREW_NO_AUTO_UPDATE=1 brew info --formula "$1" >/dev/null 2>&1; then
            printf 'brew install %s' "$1"
        else
            printf 'brew search %s   (it may come in a package with another name)' "$1"
        fi
    elif have apt-cache && apt-cache show "$1" >/dev/null 2>&1; then
        printf 'sudo apt install %s' "$1"
    elif have dnf; then
        printf "dnf provides '*/bin/%s'   (finds the package that has it)" "$1"
    elif have pacman && pacman -Si "$1" >/dev/null 2>&1; then
        printf 'sudo pacman -S %s' "$1"
    elif have pacman; then
        printf 'pacman -F %s   (finds the package that has it)' "$1"
    else
        printf 'search the web for "install %s" plus your system'"'"'s name' "$1"
    fi
}

# Where to read more about an answer: the manual if there is one, else lrn's page, else --help.
more_hint() {
    if has_man "$1"; then printf 'man %s' "$1"
    elif has_examples "$1"; then printf 'lrn %s' "$1"
    else printf '%s --help' "$1"
    fi
}

# Make <placeholders> stand out.
highlight() { awk -v y="$Y" -v n="$N" -v c="$B" '{ gsub(/<[^<>]+>/, y "&" n c); print c $0 n }'; }

print_records() {
    awk -F'\t' -v B="$B" -v D="$D" -v C="$C" -v Y="$Y" -v G="$G" -v N="$N" '
        $1 == "R" { cmd = $2; desc = $3; src = $4; page = $5 }
        $1 == "F" && !seenf[$2]++ { nf++; ff[nf] = $2; fd[nf] = $3 }
        $1 == "X" { nx++; xf[nx] = $2; xd[nx] = $3 }
        $1 == "A" { na++; ac[na] = $2; ad[na] = $3 }
        $1 == "W" { nw++; w[nw] = $2 }
        $1 == "N" { nn++; nt[nn] = $2 }
        $1 == "M" { more = $2 }
        function hl(s) { gsub(/<[^<>]+>/, Y "&" N B, s); return B s N }
        function width(a, n,   i, m) { m = 0; for (i = 1; i <= n; i++) if (length(a[i]) > m) m = length(a[i]); return m > 22 ? 22 : m }
        END {
            if (cmd == "") exit 1
            printf "\n  %s$%s %s\n", D, N, hl(cmd)
            if (desc != "") printf "    %s%s%s\n", D, desc, N
            if (cmd ~ /<[^<>]+>/) printf "    %s↑ swap the %s<yellow parts>%s%s for your own values%s\n", D, Y, N, D, N
            if (nf) {
                printf "\n  %swhat the flags mean%s\n", B, N
                m = width(ff, nf)
                for (i = 1; i <= nf; i++) printf "    %s%-" m "s%s  %s\n", C, ff[i], N, fd[i]
            }
            if (nx) {
                printf "\n  %salso handy%s\n", B, N
                m = width(xf, nx)
                for (i = 1; i <= nx; i++) printf "    %s%-" m "s%s  %s\n", C, xf[i], N, xd[i]
            }
            if (na) {
                printf "\n  %sother ways%s\n", B, N
                for (i = 1; i <= na; i++) printf "    %s$%s %s\n      %s%s%s\n", D, N, hl(ac[i]), D, ad[i], N
            }
            for (i = 1; i <= nn; i++) printf "\n  %snote:%s %s\n", D, N, nt[i]
            for (i = 1; i <= nw; i++) printf "\n  %s!%s %s\n", Y, N, w[i]
            split(cmd, words, " ")
            if (more == "") more = "man " (page != "" && page != "-" ? page : words[1])
            printf "\n  %sfrom %s · more: %s%s\n\n", D, src, more, N
        }'
}

records_to_json() {
    if ! have jq; then
        warn "--json needs jq ($(install_cmd jq)). Showing the normal answer instead."
        print_records
        return
    fi
    jq -R -s '
        [split("\n")[] | select(length > 0) | split("\t")] as $r
        | ($r | map(select(.[0] == "R")) | first) as $a
        | {
            command: $a[1], description: $a[2], source: $a[3],
            flags:        [$r[] | select(.[0] == "F") | {flag: .[1], meaning: .[2]}],
            related:      [$r[] | select(.[0] == "X") | {flag: .[1], meaning: .[2]}],
            alternatives: [$r[] | select(.[0] == "A") | {command: .[1], description: .[2]}],
            notes:        [$r[] | select(.[0] == "N" or .[0] == "W") | .[1]]
          }'
}
