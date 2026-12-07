# index.sh: build and refresh the three indexes lrn searches.
#   tldr.tsv   examples from the tldr pages (downloaded by `lrn update`)
#   seed.tsv   examples from the pages/ folder bundled with lrn (works offline)
#   local.tsv  every command on your $PATH, with its man-page summary

TLDR_URL=https://codeload.github.com/tldr-pages/tldr/tar.gz/refs/heads/main

tldr_platform() { [ "$(uname -s)" = Darwin ] && echo osx || echo linux; }

update_tldr() {
    local tmp platform
    platform=$(tldr_platform)
    tmp=$(mktemp -d "$LRN_DATA/tldr.XXXXXX")
    say "${D}downloading tldr pages (common + $platform)…${N}"
    # Stream the GitHub tarball straight into tar, keeping just the two folders we need.
    if ! curl -fsSL "$TLDR_URL" | tar -xz -C "$tmp" --strip-components=1 \
            "tldr-main/pages/common" "tldr-main/pages/$platform"; then
        rm -rf "$tmp"
        warn "couldn't download the examples (no internet?). lrn keeps working with what it has; try 'lrn update' later."
        return 1
    fi
    # Platform pages are listed last, so they replace common pages of the same name.
    lrn_awk index-tldr.awk "$tmp"/pages/common/*.md "$tmp/pages/$platform"/*.md | write_file "$LRN_DATA/tldr.tsv"
    rm -rf "$tmp"
    say "${G}✓${N} $(cut -f2 "$LRN_DATA/tldr.tsv" | sort -u | wc -l | tr -d ' ') pages of examples"
}

# Every executable on $PATH, one name per line.
# The $PATH folders that hold this computer's commands. Project folders (a virtualenv's
# bin, node_modules/.bin, relative paths) come and go as you move between projects,
# so they're left out of the index.
path_dirs() {
    local IFS=: dir
    for dir in $PATH; do
        case $dir in
            ''|[!/]*|*/node_modules/.bin|*/.venv/bin|*/venv/bin|*/.direnv/*|*/.tox/*) continue ;;
        esac
        [ -d "$dir" ] && printf '%s\n' "$dir"
    done
}

# Every executable in those folders, one name per line.
path_commands() {
    path_dirs | while read -r dir; do
        find -L "$dir" -maxdepth 1 -type f -perm -u+x 2>/dev/null
    done | sed 's|.*/||' | LC_ALL=C sort -u     # C order: comm (refresh_local) needs one fixed order
}

update_local() {
    local whatis cmds extra
    whatis=$(lrn_tmp); cmds=$(lrn_tmp); extra=$(lrn_tmp)
    # `man -k .` asks the manual's own database for every page's one-line summary.
    man -k . > "$whatis" 2>/dev/null || apropos -r . > "$whatis" 2>/dev/null
    path_commands > "$cmds"
    # The database misses some (often everything Homebrew installed), so look those up
    # another way, then build the index for real.
    lrn_awk index-local.awk "$whatis" /dev/null "$cmds" | awk -F'\t' '$3 == "" { print $2 }' |
        describe_missing > "$extra"
    lrn_awk index-local.awk "$whatis" "$extra" "$cmds" | write_file "$LRN_DATA/local.tsv"
    rm -f "$whatis" "$cmds" "$extra"
    rm -f "$LRN_DATA"/man/*.tsv        # man pages may have changed with the installs
    path_dirs > "$LRN_DATA/local.path"
}

# Commands on stdin with no summary yet → "cmd<tab>summary" from wherever we can find one.
describe_missing() {
    local missing c p target
    missing=$(lrn_tmp)
    cat > "$missing"
    # 1. Their own man page file, read directly (manpath lists the manual folders).
    { manpath 2>/dev/null || man -w 2>/dev/null; } | tr ':' '\n' | while read -r dir; do
        for sec in 1 6 8; do [ -d "$dir/man$sec" ] && find "$dir/man$sec" -maxdepth 1 \( -type f -o -type l \) 2>/dev/null; done
    done | awk -v list="$missing" '
        BEGIN { while ((getline c < list) > 0) want[c] = 1 }
        { name = $0; sub(/.*\//, "", name); sub(/\.[168][a-z0-9]*(\.(gz|bz2|xz|zst))?$/, "", name)
          if ((name in want) && !(name in seen)) { seen[name] = 1; print name "\t" $0 } }' |
    while IFS=$'\t' read -r c p; do
        case $p in
            *.gz) gzip -dc "$p" ;; *.bz2) bzip2 -dc "$p" ;; *.xz) xz -dc "$p" ;; *.zst) zstd -dcq "$p" ;;
            *) cat "$p" ;;
        esac 2>/dev/null |
            awk -f "$LRN_HOME/lib/man-name.awk" | awk -v c="$c" 'NF { print c "\t" $0; exit }'
    done
    # 2. The tldr page's summary.
    [ -s "$LRN_DATA/tldr.tsv" ] && awk -F'\t' -v list="$missing" '
        BEGIN { while ((getline c < list) > 0) want[c] = 1 }
        ($2 in want) && !($2 in seen) && $7 != "" { seen[$2] = 1; print $2 "\t" $7 }' "$LRN_DATA/tldr.tsv"
    # 3. A link to another command (cupsreject → cupsaccept) borrows that one's summary.
    while read -r c; do
        valid_cmd_name "$c" || continue
        p=$(command -v "$c" 2>/dev/null) || continue
        [ -L "$p" ] || continue
        target=$(basename "$(readlink "$p")")
        [ "$target" != "$c" ] && printf '%s\t=%s\n' "$c" "$target"
    done < "$missing"
    rm -f "$missing"
}

ensure_local() {
    if [ ! -s "$LRN_DATA/local.tsv" ]; then
        say "${D}looking through the commands installed on this machine (one time)…${N}"
        update_local
        say "${G}✓${N} found $(wc -l < "$LRN_DATA/local.tsv" | tr -d ' ') commands"
    else
        local_changed && refresh_local
    fi
    ensure_personal      # this project's tools and your shortcuts (personal.sh)
}

# Did anything get installed or removed since the index was made? Adding or removing a
# file changes its folder's "last modified" time, so this is one quick check per folder.
local_changed() {
    local idx=$LRN_DATA/local.tsv dir
    [ "$(path_dirs)" = "$(cat "$LRN_DATA/local.path" 2>/dev/null)" ] || return 0
    while read -r dir; do
        [ "$dir" -nt "$idx" ] && return 0
    done < "$LRN_DATA/local.path"
    return 1
}

# Rescan just the difference: look up the new commands, drop the removed ones.
refresh_local() {
    local idx=$LRN_DATA/local.tsv old now added gone whatis extra new_lines n list
    old=$(lrn_tmp); now=$(lrn_tmp); added=$(lrn_tmp); gone=$(lrn_tmp)
    cut -f2 "$idx" | LC_ALL=C sort -u > "$old"
    path_commands > "$now"
    LC_ALL=C comm -13 "$old" "$now" > "$added"
    LC_ALL=C comm -23 "$old" "$now" > "$gone"
    new_lines=$(lrn_tmp)
    if [ -s "$added" ]; then
        whatis=$(lrn_tmp); extra=$(lrn_tmp)
        man -k . > "$whatis" 2>/dev/null || apropos -r . > "$whatis" 2>/dev/null
        lrn_awk index-local.awk "$whatis" /dev/null "$added" | awk -F'\t' '$3 == "" { print $2 }' |
            describe_missing > "$extra"
        lrn_awk index-local.awk "$whatis" "$extra" "$added" > "$new_lines"
        while read -r n; do rm -f "$LRN_DATA/man/$n.tsv"; done < "$added"   # fresh manuals for these
    fi
    { awk -F'\t' -v gone="$gone" 'BEGIN { while ((getline c < gone) > 0) out[c] = 1 } !($2 in out)' "$idx"
      cat "$new_lines"; } | write_file "$idx"
    path_dirs > "$LRN_DATA/local.path"
    # Say what changed, briefly.
    n=$(grep -c . "$added")
    if [ "$n" -gt 0 ]; then
        list=$(head -5 "$added" | paste -sd, - | sed 's/,/, /g')
        [ "$n" -gt 5 ] && list="$list and $((n - 5)) more"
        say "  ${G}✓${N} ${D}noticed $n new command$( [ "$n" = 1 ] || echo s): $list${N}"
    fi
}

# A gentle reminder, at most once a week, when the examples are missing or two months old.
nudge_update() {
    local stamp=$LRN_DATA/nudged
    [ -n "$(find "$stamp" -mtime -7 2>/dev/null)" ] && return 0
    if [ ! -s "$LRN_DATA/tldr.tsv" ]; then
        say "  ${D}tip: thousands more examples are one download away:${N} lrn update"
    elif [ -n "$(find "$LRN_DATA/tldr.tsv" -mtime +60 2>/dev/null)" ]; then
        say "  ${D}your examples are over two months old · refresh them:${N} lrn update"
    else
        return 0
    fi
    say ""
    touch "$stamp"
}

# Pages lrn ships (pages/) and pages you added (lrn add-page), which come second so yours win.
ensure_seed() {
    local seed=$LRN_DATA/seed.tsv mine=$LRN_DATA/pages
    if [ ! -s "$seed" ] || [ -n "$(find "$LRN_HOME/pages" "$mine" -newer "$seed" -name '*.md' 2>/dev/null)" ] ||
        [ "$(cat "$seed.pages" 2>/dev/null)" != "$(ls "$mine" 2>/dev/null)" ]; then
        lrn_awk index-tldr.awk -v os="$(tldr_platform)" "$LRN_HOME"/pages/*.md $(ls "$mine"/*.md 2>/dev/null) > "$seed"
        ls "$mine" 2>/dev/null > "$seed.pages"   # so a removed page is noticed too
    fi
}

# lrn add-page FILE...: keep an example page (tldr's format) that a tool ships, e.g. intent's man/it.md.
# The page's own "# name" line names it, so it.md teaches `lrn it`.
add_page() {
    local f name n
    [ $# -gt 0 ] || { say "  usage: lrn add-page <page.md>...   ${D}(an example page in tldr's format)${N}"; return 2; }
    mkdir -p "$LRN_DATA/pages"
    for f in "$@"; do
        [ -f "$f" ] || { warn "no file $f"; return 1; }
        name=$(awk 'NR == 1 && /^# [A-Za-z0-9._+-]+$/ { print substr($0, 3) } { exit }' "$f")
        [ -n "$name" ] || { warn "$f isn't an example page: its first line should be \"# <command>\""; return 1; }
        n=$(grep -c '^- ' "$f")
        [ "$n" -gt 0 ] || { warn "$f has no examples (each is a \"- what it does:\" line, then the command in backticks)"; return 1; }
        cp "$f" "$LRN_DATA/pages/$name.md"
        say "  ${G}✓${N} $n example(s) for ${C}$name${N}  ${D}(kept in $LRN_DATA/pages/$name.md; delete it to remove)${N}"
    done
    ensure_seed
}

# The index files to search, best source first (see search.awk).
index_files() {
    [ -s "$LRN_DATA/tldr.tsv" ] && echo "$LRN_DATA/tldr.tsv"
    echo "$LRN_DATA/seed.tsv"
    echo "$LRN_DATA/local.tsv"
    [ -n "$PROJECT_TSV" ] && echo "$PROJECT_TSV"
    return 0
}

# Everything you can run: installed commands, this project's tools, your shortcuts.
local_files() {
    echo "$LRN_DATA/local.tsv"
    [ -n "$PROJECT_TSV" ] && echo "$PROJECT_TSV"
    [ -n "$SHORTCUTS_TSV" ] && echo "$SHORTCUTS_TSV"
    return 0
}

# A command's options as "flags<tab>doc" lines, cached after the first `man` call.
# Manual pages print bold as "x<backspace>x" and underline as "_<backspace>x". `col -bx`
# removes that; without col (some Linux systems), awk does the same.
plain_text() {
    if have col; then col -bx
    else LC_ALL=C awk '{ while (match($0, /.\010/)) $0 = substr($0, 1, RSTART - 1) substr($0, RSTART + 2); print }'
    fi
}

man_options() {
    valid_cmd_name "$1" || return 0
    local cache=$LRN_DATA/man/$1.tsv
    if [ ! -s "$cache" ]; then
        MANWIDTH=100 man "$1" 2>/dev/null | plain_text | awk -f "$LRN_HOME/lib/man.awk" | write_file "$cache"
        [ -s "$cache" ] || rm -f "$cache"      # no manual (yet): don't remember that, look again next time
    fi
    cat "$cache" 2>/dev/null
}

# One line: the command's man-page summary (from the local index).
summary_of() {
    awk -F'\t' -v c="$1" '$2 == c && $3 != "" { print $3; exit }' $(local_files)
}

installed_names() { cut -f2 "$LRN_DATA/local.tsv" ${PROJECT_TSV:+"$PROJECT_TSV"}; }

has_man() { valid_cmd_name "$1" && man -w "$1" >/dev/null 2>&1; }

is_installed() { valid_cmd_name "$1" && awk -F'\t' -v c="$1" '$2 == c { f = 1; exit } END { exit !f }' "$LRN_DATA/local.tsv" ${PROJECT_TSV:+"$PROJECT_TSV"}; }

has_examples() {
    local f
    for f in "$LRN_DATA/tldr.tsv" "$LRN_DATA/seed.tsv"; do
        [ -f "$f" ] && awk -F'\t' -v c="$1" '$2 == c { f = 1; exit } END { exit !f }' "$f" && return 0
    done
    return 1
}
