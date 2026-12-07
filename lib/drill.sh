# drill.sh: a short list of commands you're learning, and a quiz that spaces them out.
#
# The list is a plain markdown file (DRILL.md) you can edit by hand. About 10 commands are
# "Learning"; extras wait in "Up next". Each card sits in a box from 0 to 4. A right answer
# moves it up a box and waits longer before asking again (spaced repetition, the Leitner
# way); a wrong one sends it back to box 0. Answer right in box 4 and it's mastered: it
# moves to DRILL-archive.md and the next card moves up.

DRILL_WAIT_DAYS=(0 1 3 7 14)     # days until the next quiz, by box
DRILL_BOXES=5                    # right answer in the last box = mastered

drill_file()    { config_get drill_file "$LRN_CONFIG_DIR/DRILL.md"; }
drill_archive() { printf '%s/DRILL-archive.md' "$(dirname "$(drill_file)")"; }
drill_size()    { config_get drill_size 10; }

today() { date +%F; }
date_plus() {   # date_plus N → the date N days from now (BSD date first, then GNU)
    date -v+"$1"d +%F 2>/dev/null || date -d "+$1 days" +%F
}

drill_init() {
    local f
    f=$(drill_file)
    [ -f "$f" ] && return
    mkdir -p "$(dirname "$f")"
    cat > "$f" <<'EOF'
# Drill

The commands you're learning right now, about 10 at a time.

- Practice: `lrn drill` quizzes you on the ones that are due.
- Add one: `lrn drill add 'du -sh *'`, or type a new line under "Learning" yourself.
- Got one down? `lrn drill done 2`, or just delete its line.
  Commands you master in the quiz move to DRILL-archive.md on their own.

The <!-- box=… due=… --> notes are lrn's memory of when to ask you next. Leave them be.

## Learning

## Up next

EOF
}

drill_cards() { drill_init; awk -f "$LRN_HOME/lib/drill.awk" -v mode=list "$(drill_file)"; }

# Run an editing mode of drill.awk and save the result, keeping the old file if it fails.
drill_edit() {   # drill_edit mode [awk -v settings…]
    local f tmp status
    drill_init
    f=$(drill_file)
    lock "$f"
    tmp=$(mktemp "$f.XXXXXX")
    awk -f "$LRN_HOME/lib/drill.awk" -v mode="$1" -v size="$(drill_size)" "${@:2}" "$f" > "$tmp"
    status=$?
    if [ $status = 0 ]; then mv "$tmp" "$f"; else rm -f "$tmp"; fi
    unlock "$f"
    return $status
}

drill_has() {   # is this exact command on the list?
    drill_cards | awk -F'\t' -v c="$1" '$2 == c { f = 1 } END { exit !f }'
}
in_archive() { [ -f "$(drill_archive)" ] && grep -qF -- "- \`$1\`" "$(drill_archive)"; }

drill_add() {   # drill_add command [description]
    local cmd=$1 desc=${2:-}
    [ -n "$cmd" ] || { warn "add what? Example: lrn drill add 'du -sh *'"; return 1; }
    if [ -z "$desc" ] && [ -t 0 ]; then
        printf '  In your own words, what does it do? %s(Enter to skip)%s ' "$D" "$N"
        read -r desc
    fi
    desc=$(printf '%s' "$desc" | tr '\t\n' '  ')
    if ! drill_edit add -v cmd="$cmd" -v desc="$desc"; then
        say "  ${D}already on your list:${N} $cmd"
        return 1
    fi
    if drill_cards | awk -F'\t' -v c="$cmd" '$2 == c && $1 == "next" { f = 1 } END { exit !f }'; then
        say "  ${G}＋${N} added to ${B}Up next${N}: $cmd  ${D}(your list is full; it moves up when one is mastered)${N}"
    else
        say "  ${G}＋${N} added: $cmd  ${D}— practice with: lrn drill${N}"
    fi
}

# Turn "3" or a piece of a command into the exact command on the list.
drill_resolve() {
    local want=$1
    drill_cards | awk -F'\t' -v w="$want" '
        { n++; c[n] = $2 }
        END {
            if (w ~ /^[0-9]+$/) { if (w >= 1 && w <= n) print c[w]; exit }
            for (i = 1; i <= n; i++) if (c[i] == w) { print c[i]; exit }
            for (i = 1; i <= n; i++) if (index(c[i], w)) { print c[i]; exit }
        }'
}

drill_done() {   # drill_done command → archive it (you've got it)
    local cmd desc
    cmd=$(drill_resolve "$1")
    [ -n "$cmd" ] || { warn "no card matching '$1'. Here's your list:"; drill_list; return 1; }
    desc=$(drill_cards | awk -F'\t' -v c="$cmd" '$2 == c { print $3; exit }')
    drill_edit remove -v cmd="$cmd" || return 1
    [ -f "$(drill_archive)" ] || printf '# Mastered\n\nCommands you learned with lrn drill. Nice work.\n\n' > "$(drill_archive)"
    printf -- '- `%s`%s  *(mastered %s)*\n' "$cmd" "${desc:+ — $desc}" "$(today)" >> "$(drill_archive)"
    say "  ${G}🎓 mastered:${N} $cmd  ${D}→ $(drill_archive)${N}"
    drill_report_promotion
}

drill_remove() {
    local cmd
    cmd=$(drill_resolve "$1")
    [ -n "$cmd" ] || { warn "no card matching '$1'. Here's your list:"; drill_list; return 1; }
    drill_edit remove -v cmd="$cmd" && say "  ${D}removed:${N} $cmd"
    drill_report_promotion
}

# After a card leaves, mention the one that moved up from "Up next".
DRILL_LEARNING_BEFORE=''
drill_report_promotion() {
    local now
    now=$(drill_cards | awk -F'\t' '$1 == "learning" { print $2 }')
    [ -n "$DRILL_LEARNING_BEFORE" ] || return 0
    printf '%s\n' "$now" | while read -r c; do
        printf '%s\n' "$DRILL_LEARNING_BEFORE" | grep -qxF -- "$c" || say "  ${C}↑${N} moved up from Up next: $c"
    done
}

drill_due_count() {
    [ -f "$(drill_file)" ] || { echo 0; return; }
    drill_cards | awk -F'\t' -v t="$(today)" '$1 == "learning" && ($5 == "" || $5 <= t) { n++ } END { print n + 0 }'
}

drill_list() {
    drill_scan_history
    local t
    t=$(today)
    drill_cards | awk -F'\t' -v t="$t" -v boxes="$DRILL_BOXES" -v B="$B" -v D="$D" -v C="$C" -v G="$G" -v Y="$Y" -v N="$N" '
        $1 != sec { sec = $1; printf "\n  %s%s%s\n", B, (sec == "next" ? "Up next" : "Learning"), N }
        {
            n++
            dots = ""
            for (i = 0; i < boxes; i++) dots = dots (i < $4 ? "●" : "○")
            when = ($1 == "next") ? "" : ($5 == "" || $5 <= t) ? Y "due now" N : D "next: " $5 N
            printf "  %s%2d%s  %s%s%s  %s  %s\n", D, n, N, C, $2, N, dots, when
            if ($3 != "") printf "        %s%s%s\n", D, $3, N
        }
        END {
            if (!n) printf "\n  Nothing to drill yet. Add a command: %slrn drill add %s%s\n", C, "'"'"'du -sh *'"'"'", N
            printf "\n"
        }' | fit
    say "  ${D}file:${N} $(tilde "$(drill_file)")  ·  ${D}practice:${N} lrn drill  ·  ${D}mastered one?${N} lrn drill done <number>"
    say ""
}

# The quiz: each due card shows its description; you type the command.
drill_quiz() {
    if [ ! -t 0 ]; then
        say "  ${D}(the quiz needs a keyboard to answer it; here's your list instead)${N}"
        drill_list
        return
    fi
    drill_scan_history
    local t due total i=0 sec cmd desc box when answer verdict
    t=$(today)
    due=$(drill_cards | awk -F'\t' -v t="$t" '$1 == "learning" && ($5 == "" || $5 <= t)' | sort -t$'\t' -k5,5)
    if [ -z "$due" ]; then
        local next
        next=$(drill_cards | awk -F'\t' '$1 == "learning" && $5 != "" { print $5 }' | sort | head -1)
        if [ -z "$(drill_cards)" ]; then
            say ""; say "  Your drill list is empty. Look something up (${C}lrn show hidden files${N}), then ${C}lrn drill add${N}."; say ""
        else
            say ""; say "  ${G}Nothing due.${N} Next quiz: ${B}${next:-whenever you like}${N}.  ${D}(lrn drill list to see them all)${N}"; say ""
        fi
        return 0
    fi
    total=$(printf '%s\n' "$due" | wc -l | tr -d ' ')
    say ""
    say "  ${B}Drill time.${N} Type the command for each one."
    say "  ${D}(Enter if you don't know, q to stop)${N}"
    # Read cards from file descriptor 3, so `read` for answers still reads the keyboard.
    while IFS=$'\t' read -r sec cmd desc box when <&3; do
        i=$((i + 1))
        say ""
        say "  ${D}$i/$total${N}  ${B}${desc:-$(drill_hint "$cmd")}${N}"
        read -e -r -p "  \$ " answer || break
        case $answer in q|quit|exit) break ;; esac
        if [ -n "$answer" ] && [ "$(printf '%s\n%s\n' "$answer" "$cmd" | awk -f "$LRN_HOME/lib/drill.awk" -v mode=same)" = yes ]; then
            say "  ${G}✓ yes!${N}"
            [ "$answer" != "$cmd" ] && say "    ${D}lrn's version:${N} $cmd"
            drill_grade "$cmd" "$box" right
        else
            [ -n "$answer" ] && say "  ${Y}✗ not quite.${N}" || say "  ${D}Here it is:${N}"
            say "    \$ ${B}$cmd${N}"
            explain_flags "$cmd" | awk -F'\t' '!seen[$2]++ { printf "      %-6s  %s\n", $2, $3 }' | fit >&2
            if [ -n "$answer" ]; then
                local ok
                read -r -p "  Was yours right too? Some commands have more than one good answer. y/N " ok
                case $ok in [Yy]*) drill_grade "$cmd" "$box" right; continue ;; esac
            fi
            drill_grade "$cmd" "$box" wrong
        fi
    done 3<<< "$due"
    say ""
    say "  ${D}See you next time.${N} ${D}lrn drill list${N} shows your progress."
    say ""
}

# No description? Hint with the command's name and its man-page summary.
drill_hint() {
    local name summary
    name=$(first_word "$1")
    summary=$(summary_of "$name")
    printf 'Use %s%s — type the full command from your list' "$name" "${summary:+ ($summary)}"
}

drill_grade() {   # drill_grade command box right|wrong
    local cmd=$1 box=${2:-0}
    if [ "$3" = right ]; then
        box=$((box + 1))
        if [ $box -ge $DRILL_BOXES ]; then
            DRILL_LEARNING_BEFORE=$(drill_cards | awk -F'\t' '$1 == "learning" { print $2 }')
            drill_done "$cmd"
            return
        fi
        drill_edit set -v cmd="$cmd" -v box=$box -v due="$(date_plus "${DRILL_WAIT_DAYS[$box]}")"
        say "    ${D}next time: in ${DRILL_WAIT_DAYS[$box]} day(s)${N}"
    else
        drill_edit set -v cmd="$cmd" -v box=0 -v due="$(date_plus 1)"
        say "    ${D}back to the start; you'll see it again tomorrow${N}"
    fi
}

# --- level 2: notice what you look up, and (if you allow it) what you really run.

# Called after every answer lrn prints. Asking for the same thing again means it hasn't stuck
# yet, so after a few lookups it joins the drill list by itself.
drill_note_lookup() {   # drill_note_lookup command description copied(0/1) source
    local cmd=$1 desc=$2 bump=$((1 + ${3:-0})) seen after log new
    printf '%s\t%s\n' "$cmd" "$desc" > "$LRN_DATA/last-answer.tsv"   # `lrn drill add` can still take it
    [ "$(config_get drill_auto on)" = on ] || return 0
    # Pieced together from a manual ("man"), it's a guess, not something worth practicing.
    [ "${4:-}" = man ] && return 0
    after=$(config_get drill_auto_after 2)
    log=$LRN_DATA/lookups.tsv
    touch "$log"
    lock "$log"
    new=$(mktemp "$log.XXXXXX") || { unlock "$log"; return 0; }
    # Count by command with its <blanks> removed, so it's the same card whatever file you name.
    seen=$(awk -F'\t' -v bump=$bump -v c="$cmd" -v out="$new" '
        { count[$1] = $2 }
        END {
            k = c; gsub(/<[^>]*>/, "", k); gsub(/[ ]+/, " ", k)
            count[k] += bump
            for (x in count) print x "\t" count[x] > out
            print count[k]
        }' "$log")
    mv "$new" "$log"
    unlock "$log"
    [ "$seen" -ge "$after" ] || return 0
    drill_has "$cmd" && return 0
    in_archive "$cmd" && return 0
    drill_edit add -v cmd="$cmd" -v desc="$desc" 2>/dev/null &&
        say "  ${G}＋${N} ${D}added to your drill list (looked up $seen times)  ·  practice:${N} lrn drill"
}

# Which shell's history to read. "auto" (the default) means the shell your terminal runs,
# and its standard history file. Override with:
#   lrn config drill_shell bash              read bash's history instead
#   lrn config drill_history_file ~/.myhist  read this exact file
drill_shell() {
    local shell
    shell=$(config_get drill_shell auto)
    [ "$shell" = auto ] && shell=$(basename "${SHELL:-sh}")
    printf '%s' "$shell"
}

drill_history_file() {
    local file
    file=$(config_get drill_history_file)
    if [ -z "$file" ]; then
        case $(drill_shell) in
            zsh)  file=$HOME/.zsh_history ;;
            bash) file=$HOME/.bash_history ;;
            fish) file=${XDG_DATA_HOME:-$HOME/.local/share}/fish/fish_history ;;
        esac
    fi
    case $file in "~/"*) file=$HOME/${file#"~/"} ;; esac
    printf '%s' "$file"
}

# Opt-in (lrn config drill_history on): read new lines of your shell history, on this computer
# only, and count a due card as reviewed when you really used it.
drill_scan_history() {
    [ "$(config_get drill_history off)" = on ] || return 0
    local hist name offset lines cards used c box
    hist=$(drill_history_file)
    [ -n "$hist" ] && [ -f "$hist" ] || return 0
    cards=$(lrn_tmp)
    drill_cards | awk -F'\t' -v t="$(today)" '$1 == "learning" && ($5 == "" || $5 <= t)' > "$cards"
    # Remember how far we've read, per history file.
    name=$LRN_DATA/history-offset.$(printf '%s' "$hist" | tr '/' '_')
    lines=$(wc -l < "$hist" | tr -d ' ')
    offset=$(cat "$name" 2>/dev/null || echo '')
    printf '%s\n' "$lines" > "$name"
    # First look: start from now, don't grade the past. And if history was trimmed, start over.
    if [ -n "$offset" ] && [ -s "$cards" ]; then
        [ "$lines" -ge "$offset" ] || offset=0
        used=$(tail -n +"$((offset + 1))" "$hist" | LC_ALL=C awk -f "$LRN_HOME/lib/drill.awk" -v mode=used "$cards" -)
        if [ -n "$used" ]; then
            while read -r c; do
                box=$(awk -F'\t' -v c="$c" '$2 == c { print $4; exit }' "$cards")
                say "  ${G}✓${N} you used ${B}$c${N} in your terminal: counts as a review"
                drill_grade "$c" "$box" right
            done <<< "$used"
        fi
    fi
    rm -f "$cards"
}

# zsh and bash, as they come, write history only when a terminal window closes, so drill
# sees a command after you close the window you ran it in. One line in the shell's startup
# file changes that. lrn explains it and shows the line; it only edits the file if you say so.
history_tip_line() {   # → "startup-file<tab>line", or nothing if no change is needed
    local rc line
    case $(drill_shell) in
        zsh)  rc=$HOME/.zshrc;  line='setopt INC_APPEND_HISTORY  # save each command right away (lrn drill)' ;;
        bash) rc=$HOME/.bashrc; line='PROMPT_COMMAND="history -a${PROMPT_COMMAND:+; $PROMPT_COMMAND}"  # save each command right away (lrn drill)' ;;
        *) return 0 ;;        # fish already saves right away
    esac
    # Already saving as you go? (oh-my-zsh turns on share_history, which does.)
    [ -f "$rc" ] && grep -qiE 'inc_append_history|share_history|history -a|oh-my-zsh\.sh' "$rc" && return 0
    printf '%s\t%s\n' "$rc" "$line"
}

history_tip() {   # history_tip [offer]   ("offer": ask whether lrn should add the line)
    local tip rc line
    tip=$(history_tip_line)
    [ -n "$tip" ] || return 0
    rc=$(tilde "${tip%%$'\t'*}"); line=${tip#*$'\t'}
    say ""
    say "  ${B}One thing to know:${N} $(drill_shell) saves your history when a terminal window closes."
    say "  So drill notices a command once you close the window you ran it in. That's the"
    say "  normal setting and works fine. If you'd rather it notice right away, add this"
    say "  line to ${C}$rc${N} (the file $(drill_shell) reads when a new window opens):"
    say ""
    say $'\001'"    ${B}$line${N}"          # never wrapped: it has to stay one line
    say ""
    say "  ${D}To add it yourself, open the file in an editor:${N} nano $rc"
    say "  ${D}or append it in one go (>> adds to the end of a file):${N}"
    say "    \$ echo '$line' >> $rc"
    say "  ${D}Then open a new terminal window.${N}"
    if [ "${1:-}" = offer ] && [ -t 0 ] && yes_no "Want lrn to add the line for you? y/n" n; then
        printf '\n%s\n' "$line" >> "${tip%%$'\t'*}"
        say "  ${G}✓${N} added to $rc. It takes effect in new terminal windows."
    fi
}

drill_main() {   # lrn drill [list|add|done|rm|edit|path] …
    local sub=${1:-}
    [ $# -gt 0 ] && shift
    case $sub in
        '') drill_quiz ;;
        list|ls) drill_list ;;
        add)
            if [ $# -eq 0 ]; then
                [ -s "$LRN_DATA/last-answer.tsv" ] || { warn "nothing to add yet. Ask something first (lrn show hidden files), or: lrn drill add 'du -sh *'"; return 1; }
                local last desc
                IFS=$'\t' read -r last desc < "$LRN_DATA/last-answer.tsv"
                drill_add "$last" "$desc"
            else
                drill_add "$1" "${2:-}"
            fi ;;
        done|mastered|got) [ $# -gt 0 ] || { say "  Which one? ${C}lrn drill done <number>${N}"; drill_list; return 1; }
            DRILL_LEARNING_BEFORE=$(drill_cards | awk -F'\t' '$1 == "learning" { print $2 }')
            drill_done "$1" ;;
        rm|remove|delete) [ $# -gt 0 ] || { say "  Which one? ${C}lrn drill rm <number>${N}"; drill_list; return 1; }
            DRILL_LEARNING_BEFORE=$(drill_cards | awk -F'\t' '$1 == "learning" { print $2 }')
            drill_remove "$1" ;;
        edit) drill_init; "${EDITOR:-nano}" "$(drill_file)" ;;
        path) drill_init; drill_file; echo ;;
        archive) [ -f "$(drill_archive)" ] && page_output < "$(drill_archive)" || say "  Nothing mastered yet. Keep going!" ;;
        help|-h|--help) drill_help ;;
        *)
            local guess
            guess=$(closest "$sub" list add done rm edit path archive help)
            warn "I don't know 'lrn drill $sub'."
            if [ -n "$guess" ] && did_you_mean "lrn drill $guess"; then
                drill_main "$guess" "$@"
                return
            fi
            drill_help
            return 1 ;;
    esac
}

drill_help() {
    cat <<EOF | fit

  ${B}lrn drill${N} — practice the commands you're learning, a few minutes at a time

    ${C}lrn drill${N}                quiz me on what's due
    ${C}lrn drill list${N}           my list, with progress ●●○○○
    ${C}lrn drill add${N}            add the last answer lrn showed me
    ${C}lrn drill add 'du -sh *'${N} add any command
    ${C}lrn drill done 3${N}         I've got #3: move it to the archive
    ${C}lrn drill rm 3${N}           drop #3 without archiving it
    ${C}lrn drill edit${N}           open the list in your editor (it's plain markdown)
    ${C}lrn drill archive${N}        everything you've mastered

  Answer right and a card waits longer before the next quiz (1, 3, 7, then 14 days).
  Get it right after the 14-day wait and it's mastered. Miss one and it starts over.

  Commands you look up ${B}$(config_get drill_auto_after 2)+ times${N} join the list by themselves ${D}(lrn config drill_auto off to stop)${N}.
  ${D}Optional: lrn config drill_history on — using a command in your own terminal counts as a review.${N}
  ${D}It reads $(drill_shell)'s history ($(tilde "$(drill_history_file)")); change with lrn config drill_shell bash|zsh|fish.${N}

EOF
}
