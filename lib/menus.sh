# menus.sh: the friendly parts. Help, menus of installed commands, browsing, "did you mean".

# The menus of `lrn list` and `lrn browse`, in order. (index-local.awk decides which is which.)
CATEGORY_ORDER="This project|Your shortcuts|Files & folders|Search & find|Text & data|Archives & compression|Disks & storage|Processes & system|Network & web|Users & security|Shell & terminal|Developer tools|Media & images|Other|No description"

SUBCOMMANDS="help list browse drill setup update config"

# Commands most people meet first; they lead each menu.
FAMILIAR="ls cd pwd cp mv rm mkdir touch cat less head tail open find grep rg mdfind locate du df tar zip unzip gzip
curl wget ssh scp rsync ping ps top kill killall caffeinate sleep chmod chown sudo whoami sed awk sort uniq wc cut tr jq diff
git make python3 node npm brew man history which echo pbcopy pbpaste say clear date cal"

show_help() {
    local mode count
    mode=$(config_get mode fuzzy)
    count=$( [ -s "$LRN_DATA/local.tsv" ] && awk -F'\t' '$3 != ""' "$LRN_DATA/local.tsv" | wc -l | tr -d ' ')
    cat <<EOF | fit

  ${B}lrn${N} — say what you want to do, get the terminal command (and learn what it means)

  ${B}Just type what you want, in plain words:${N}
    ${C}lrn${N} find big files in this folder
    ${C}lrn${N} search file content in this directory for a given substring ${C}--with grep${N}
    ${C}lrn${N} 'replace "cat" with "dog" in notes.txt'     ${D}quoted words fill in the blanks${N}

  ${B}Other things you can do:${N}
    ${C}lrn tar${N}                 what a command does, with examples
    ${C}lrn list${N}                ${count:-the} commands on this machine, grouped by what they do
    ${C}lrn list files${N}          just one group (files, search, network, text, …)
    ${C}lrn list --all${N}          include commands with no description
    ${C}lrn browse${N}              pick from menus instead of typing
    ${C}lrn --listen${N}            say it out loud instead of typing

  ${B}Practice:${N}
    ${C}lrn drill${N}               a quick quiz on the ~10 commands you're learning
    ${C}lrn drill add${N}           add the last answer to your list ${D}(lrn drill help for more)${N}

  ${B}Options:${N}
    ${C}--with${N} grep             use this command (or end your words with "using grep")
    ${C}--mode${N} fuzzy|api|agent  how to answer, just this once ${D}(now: $mode)${N}
    ${C}--copy${N}                  copy the command to the clipboard
    ${C}--long${N}                  spell flags out (--recursive instead of -r)
    ${C}--top${N} N                 show N-1 other ways too ${D}(default 3)${N}
    ${C}--json${N}                  machine-readable, for scripts and AI agents
    ${C}--show-prompt${N}           see what an AI mode would be asked ${D}(sends nothing)${N}

  ${B}Curious how lrn works inside?${N}  Take the tour: ${C}less $(tilde "$LRN_HOME/TOUR.md")${N}

  ${B}Housekeeping:${N}
    ${C}lrn setup${N}               choose a mode, add an API key, set up voice
    ${C}lrn update${N}              download fresh examples, re-scan installed commands
    ${C}lrn add-page FILE${N}       add a tool's own example page ${D}(tldr's format, e.g. intent's man/it.md)${N}
    ${C}lrn config${N}              show settings ${D}(lrn config KEY VALUE to change one)${N}

  ${D}Nothing here will run a command for you — lrn shows it, you decide.${N}

EOF
}

# One menu per category: counts and familiar names first. With a category, list its commands.
list_commands() {   # list_commands [category words…] [--all]
    ensure_local
    local want="$*" all=0
    case " $want " in *" --all "*) all=1; want=$(printf '%s' "$want" | sed 's/--all//; s/^ *//; s/ *$//') ;; esac
    case $want in help|-h|--help) list_help; return ;; esac
    local pages=''
    [ -s "$LRN_DATA/tldr.tsv" ] && pages=$LRN_DATA/tldr.tsv
    local out
    out=$(awk -F'\t' -v want="$want" -v all="$all" -v width="$LRN_WIDTH" -v categories="$CATEGORY_ORDER" -v familiar="$(printf "%s" "$FAMILIAR" | tr "\n" " ")" \
        -v B="$B" -v D="$D" -v C="$C" -v Y="$Y" -v N="$N" '
        # With colors on, commands that have examples are colored; with colors off, starred.
        BEGIN { STAR = (C == "") ? "*" : ""; HINT = (C == "") ? "names with a * have examples" : "names in " C "color" N D " have examples" }
        FILENAME != last { file++; last = FILENAME }
        file == 1 && FILENAME ~ /tldr|seed/ { EX[$2] = 1; next }
        $1 == "L" {
            if ($3 == "" && !all) { hidden++; next }
            cat = ($3 == "" ? "No description" : $7)
            n[cat]++
            CMD[cat, n[cat]] = $2; SUM[cat, n[cat]] = $3
        }
        END {
            # Number only the groups that have commands, so the menu always counts 1, 2, 3…
            ncat = split(categories, every, "|")
            for (i = 1; i <= ncat; i++) if (every[i] in n) order[++NORDER] = every[i]
            nf = split(familiar, f, /[ \n]+/)
            for (i = 1; i <= nf; i++) RANK[f[i]] = i
            if (want == "") overview(); else one(want)
        }
        function overview(   i, cat, j, shown, line, k, best, bj, used) {
            printf "\n  %sCommands on this machine%s, by what they are for:\n\n", B, N
            for (i = 1; i <= NORDER; i++) {
                cat = order[i]
                if (!(cat in n)) continue
                # A taste of each menu: familiar names first.
                line = ""; delete used
                for (shown = 0; shown < 6; shown++) {
                    best = 1e9; bj = 0
                    for (j = 1; j <= n[cat]; j++) {
                        if (j in used) continue
                        k = (CMD[cat, j] in RANK) ? RANK[CMD[cat, j]] : 1000 + j
                        if (k < best) { best = k; bj = j }
                    }
                    if (!bj) break
                    used[bj] = 1
                    # One row per group, so the columns stay lined up: stop before it would wrap.
                    # (37 = the number, name and count columns; 3 for ", …")
                    if (width && line != "" && 37 + length(line ", " CMD[cat, bj]) + 3 > width) break
                    line = line (line == "" ? "" : ", ") CMD[cat, bj]
                }
                printf "  %s%2d%s  %s%-24s%s %s%4d%s  %s%s, …%s\n", D, i, N, B, cat, N, D, n[cat], N, D, line, N
            }
            printf "\n  %sSee one group:%s lrn list files   %s(a word or the number works)%s\n", D, N, D, N
            printf "  %sLearn a command:%s lrn <name>\n", D, N
            if (!all && hidden) printf "  %s%d more have no description; see them with:%s lrn list --all\n", D, hidden, N
            printf "\n"
        }
        function one(want,   i, cat, j, w, hit, mark, name) {
            w = tolower(want)
            for (i = 1; i <= NORDER; i++) {
                cat = order[i]
                if (!(cat in n)) continue
                # Match at word starts, so "ls" will not hit "Developer too-ls".
                if (w == i "" || index(" " tolower(cat), " " w) || (w ~ /^file/ && cat ~ /^Files/) || (w ~ /^(net|web|internet)/ && cat ~ /^Network/) ||
                    (w ~ /^(proc|sys)/ && cat ~ /^Processes/) || (w ~ /^(dev|code|program)/ && cat ~ /^Developer/) ||
                    (w ~ /^(alias|func|mine|my)/ && cat ~ /^Your/)) { hit = cat; break }
            }
            if (hit == "") {
                print "@@nogroup"   # bin side decides: a command name, or a typo
                for (i = 1; i <= NORDER; i++) if (order[i] in n) printf "    %s%d%s %s\n", D, i, N, order[i]
                exit
            }
            printf "\n  %s%s%s %s(%d)%s\n\n", B, hit, N, D, n[hit], N
            sort_cat(hit)
            for (j = 1; j <= n[hit]; j++) {
                mark = (CMD[hit, j] in EX) ? C : ""
                name = CMD[hit, j] ((CMD[hit, j] in EX) ? STAR : "")
                printf "  %s%-18s%s  %s\n", mark, name, N, SUM[hit, j]
            }
            printf "\n  %sLearn one:%s lrn <name>   %s(%s)%s\n\n", D, N, D, HINT, N
        }
        function sort_cat(cat,   i, j, tc, ts) {   # insertion sort by name; menus are small
            for (i = 2; i <= n[cat]; i++) {
                tc = CMD[cat, i]; ts = SUM[cat, i]
                for (j = i - 1; j >= 1 && CMD[cat, j] > tc; j--) { CMD[cat, j + 1] = CMD[cat, j]; SUM[cat, j + 1] = SUM[cat, j] }
                CMD[cat, j + 1] = tc; SUM[cat, j + 1] = ts
            }
        }' ${pages:-$LRN_DATA/seed.tsv} $(local_files))
    if [ "${out%%$'\n'*}" != "@@nogroup" ]; then
        printf '%s\n' "$out" | fit | page_output
        return
    fi
    # Not a group. Maybe a command ("lrn list ls"): show it, and which group it lives in.
    if valid_cmd_name "$want" && { is_installed "$want" || has_examples "$want"; }; then
        about_command "$want"
        local group
        group=$(awk -F'\t' -v c="$want" '$2 == c && $3 != "" { print $7; exit }' $(local_files))
        [ -n "$group" ] && printf '  %s%s is in the "%s" group:%s lrn list %s\n\n' "$D" "$want" "$group" "$N" "$(printf '%s' "$group" | awk '{ print tolower($1) }')"
        return
    fi
    printf '\n  No group called "%s". Try one of these:\n' "$want"
    printf '%s\n\n' "${out#*$'\n'}"
    return 1
}

# Long lists scroll in `less` when we're in a terminal.
page_output() {
    if [ -t 1 ] && have less; then less -RFX; else cat; fi
}

# Interactive menus, using bash's own `select` (try: help select).
browse() {
    if [ ! -t 0 ]; then
        say "  ${D}(browse needs a keyboard to answer it; here's the list instead)${N}"
        list_commands
        return
    fi
    local cats cat name ncats PS3 IFS_SAVE=$IFS
    # Same groups in the same order as `lrn list`, so "3" means the same thing in both.
    cats=$(printf '%s\n' "$CATEGORY_ORDER" | tr '|' '\n' | while read -r cat; do
        awk -F'\t' -v c="$cat" '$1 == "L" && $3 != "" && $7 == c { print c; exit }' $(local_files)
    done)
    ncats=$(printf '%s\n' "$cats" | wc -l | tr -d ' ')
    while :; do
        printf '\n  %sWhat kind of thing do you want to do?%s  %s(a number or a word like "files"; q to quit)%s\n\n' "$B" "$N" "$D" "$N"
        PS3=$'\n  number? '
        [ "$LRN_WIDTH" -gt 0 ] && COLUMNS=$LRN_WIDTH      # `select` lays out its menu to fit $COLUMNS
        IFS=$'\n'
        cat=''
        select cat in $cats; do
            [ -n "$cat" ] && break
            case $REPLY in q|Q|quit|exit) break ;; esac
            # Not a number? Try it as a word from a group's name.
            cat=$(printf '%s\n' "$cats" | awk -v w="$(printf '%s' "$REPLY" | tr 'A-Z' 'a-z')" 'w != "" && index(" " tolower($0), " " w) { print; exit }')
            [ -n "$cat" ] && break
            say "  ${Y}Pick a number from 1 to $ncats${N}, a word like \"files\", or q to quit."
        done
        IFS=$IFS_SAVE
        [ -n "$cat" ] || return 0      # q, or Ctrl+D
        list_commands "$cat"
        while :; do
            printf '  %sWhich command? (a name to learn about it, Enter to go back, q to quit)%s ' "$D" "$N"
            read -r name || return 0
            case $name in q|Q|quit|exit) return 0 ;; '') break ;; esac
            about_command "$name" || continue      # not a command: it said so; ask again
            printf '  %sPress Enter to keep browsing, q to quit.%s ' "$D" "$N"
            read -r name || return 0
            case $name in q|Q|quit|exit) return 0 ;; esac
            break
        done
    done
}

list_help() {
    cat <<EOF | fit

  ${B}lrn list${N} — the commands installed on this computer, grouped by what they do

    ${C}lrn list${N}            all the groups, numbered
    ${C}lrn list 3${N}          one group, by its number…
    ${C}lrn list text${N}       …or by a word from its name
    ${C}lrn list --all${N}      also show commands that have no description
    ${C}lrn list ls${N}         a command's own page (same as: lrn ls)
    ${C}lrn browse${N}          the same menus, one question at a time

  Long lists open in a scrolling view: ↑/↓ or space to move, /word to search, q to close.

EOF
}

# "Did you mean …?" as a real question when someone's there to answer it (Enter = yes).
# Without a keyboard (a script, a pipe) it just says it. Returns 0 only for a yes.
did_you_mean() {   # did_you_mean "lrn grep"
    if [ -t 0 ] && [ -t 2 ]; then
        printf '  Did you mean %s%s%s? %s[Y/n]%s ' "$C" "$1" "$N" "$D" "$N" >&2
        local reply
        read -r reply || { printf '\n' >&2; return 1; }
        case $reply in ''|[Yy]*) return 0 ;; esac
        return 1
    fi
    say "  Did you mean ${C}$1${N}?"
    return 1
}

# Edit distance, for "did you mean". Swapping two neighbors ("gerp") counts as one edit.
# Small inputs, so the simple O(n·m) table is fine. Ties go to the earlier candidate.
closest() {   # closest word candidates… → best candidate within distance 2, if any
    local word=$1; shift
    printf '%s\n' "$@" | awk -v w="$word" '
        function lev(a, b,   i, j, la, lb, d, cost, x) {
            la = length(a); lb = length(b)
            for (i = 0; i <= la; i++) d[i, 0] = i
            for (j = 0; j <= lb; j++) d[0, j] = j
            for (i = 1; i <= la; i++) for (j = 1; j <= lb; j++) {
                cost = (substr(a, i, 1) == substr(b, j, 1)) ? 0 : 1
                x = d[i - 1, j] + 1
                if (d[i, j - 1] + 1 < x) x = d[i, j - 1] + 1
                if (d[i - 1, j - 1] + cost < x) x = d[i - 1, j - 1] + cost
                if (i > 1 && j > 1 && substr(a, i, 1) == substr(b, j - 1, 1) && substr(a, i - 1, 1) == substr(b, j, 1) && d[i - 2, j - 2] + 1 < x)
                    x = d[i - 2, j - 2] + 1
                d[i, j] = x
            }
            return d[la, lb]
        }
        NF { x = lev(w, $1); if (x < best || best == "") { best = x; name = $1 } }
        # Short words get one typo, longer ones two ("blarg" is not "clang").
        END { if (best != "" && best <= (length(w) <= 5 ? 1 : 2) && best < length(w)) print name }'
}
