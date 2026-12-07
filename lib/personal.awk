# personal.awk: commands that are yours, as index lines like index-local.awk makes:
#   L <tab> name <tab> summary <tab> <tab> tokens <tab> name tokens <tab> group <tab> kind <tab> where <tab> runs
#
#   this project's tools ("name<tab>summary" lines in, from personal.sh):
#     awk -f lib/text.awk -f lib/personal.awk -v mode=project -v kind=node -v dir=… tools.tsv
#   your aliases and functions, read from shell startup files:
#     awk -f lib/text.awk -f lib/personal.awk -v mode=shortcuts ~/.zshrc ~/.bashrc
#   …checked against what your shell reported (see personal.sh), which comes first:
#     awk -f lib/text.awk -f lib/personal.awk -v mode=shortcuts -v live=report.txt -v home=$HOME \
#         report.txt ~/.zshrc ~/.dotfiles/zsh/aliases.zsh …

BEGIN { text_init(); FS = "\t" }

mode == "project" {
    summary = $2
    if (summary == "") summary = "a tool in this project (" (kind == "node" ? "node_modules" : kind == "php" ? "vendor" : "its Python environment") ")"
    print "L\t" $1 "\t" summary "\t\t" tokens(summary) "\t" tokens($1) "\tThis project\t" kind "\t" dir "\t"
    next
}

# --- shortcuts
#
# With a report from your shell (live=…), it decides which aliases and functions exist and
# what they run; the files only add where each is written and the comment above it. That
# way an alias that's commented out, or inside an `if` that didn't happen, isn't listed.
# The report, made by personal.sh:
#   @@aliases                         then alias lines, as `alias -L` (zsh), `alias` (bash),
#   alias ll='ls -la'                 or `alias`/`abbr --show` (fish) print them
#   @@functions
#   name <tab> file it came from [<tab> line]

FNR == 1 { comment = "" }

live != "" && FILENAME == live {
    if ($0 == "@@aliases" || $0 == "@@functions") { section = $0; next }
    if (section == "@@aliases") {
        n = parse_aliases($0)
        for (i = 1; i <= n; i++) {
            # zsh is born with these two (try: zsh -fc alias); they aren't anyone's shortcuts.
            if ((AN[i] == "run-help" && AV[i] == "man") || (AN[i] == "which-command" && AV[i] == "whence")) continue
            remember(AN[i], AK, AV[i], "", "")
        }
    } else if (section == "@@functions") {
        split($0, f, "\t")
        if (f[1] != "" && !(f[1] in LIVE)) remember(f[1], "function", "", f[2], f[3])
    }
    next
}

# The first comment in a file describes it; for a function file (autoloaded, the whole file is
# the function) that's the best summary there is.
/^[ \t]*#/ && !/^#!/ {
    c = $0
    sub(/^[ \t]*#+[ \t]*/, "", c)
    comment = c
    if (!(FILENAME in FIRST)) FIRST[FILENAME] = c
    next
}

# alias ll='ls -la'      alias -g G='| grep'      alias a='x' b='y'      fish: alias ll 'ls -la'
/^[ \t]*(alias|abbr)[ \t]/ {
    n = parse_aliases($0)
    for (i = 1; i <= n; i++) keep(AN[i], AK, "your " AK " for: " AV[i], AV[i])
    next
}

# name() {     function name {     function name() {      (top-level only; _helpers skipped)
/^(function[ \t]+[A-Za-z][A-Za-z0-9_.-]*|[A-Za-z][A-Za-z0-9_.-]*[ \t]*\(\))/ {
    line = $0
    sub(/^function[ \t]+/, "", line)
    match(line, /^[A-Za-z][A-Za-z0-9_.-]*/)
    keep(substr(line, 1, RLENGTH), "function", comment != "" && comment !~ /^https?:/ ? comment : "a shell function you wrote", "")
    next
}

{ if ($0 !~ /^[ \t]*$/) comment = "" }

function remember(name, kind, value, file, line) {
    if (!(name in LIVE)) LORDER[++nlive] = name
    LIVE[name] = kind; LIVEV[name] = value; LIVEF[name] = file; LIVEL[name] = line
}

# Split an alias line into AN[1..n] (names) and AV[1..n] (what they run); AK is the kind.
function parse_aliases(text,   n, name, val) {
    line = text                    # global: take_word() eats words off the front of it
    n = 0; AK = "alias"
    if (line ~ /^[ \t]*abbr[ \t]/) {                     # fish: abbr -a -U -- gco 'git checkout'
        AK = "abbreviation"
        sub(/^[ \t]*abbr[ \t]+/, "", line)
        while (line ~ /^-/) { if (line ~ /^--([ \t]|$)/) { sub(/^--[ \t]*/, "", line); break }; sub(/^-[^ \t]*[ \t]*/, "", line) }
        if (!match(line, /^[^ \t=]+/)) return 0
        name = substr(line, 1, RLENGTH); line = substr(line, RLENGTH + 1)
        sub(/^[ \t]+/, "", line)
        val = ""
        while (line != "" && line !~ /^[;#]/) val = val (val == "" ? "" : " ") take_word()   # each word, unquoted
        if (name ~ /^[A-Za-z0-9_.+:@,%-]+$/) { AN[++n] = name; AV[n] = val }
        return n
    }
    sub(/^[ \t]*alias[ \t]+/, "", line)
    while (line ~ /^-[A-Za-z-]*([ \t]|$)/) sub(/^-[A-Za-z-]*[ \t]*/, "", line)
    while (line != "") {
        if (match(line, /^[^ \t=;'"]+=/)) {               # name=value (zsh, bash, fish's alias a=b)
            name = substr(line, 1, RLENGTH - 1); line = substr(line, RLENGTH + 1)
        } else if (n == 0 && match(line, /^[^ \t=;'"]+[ \t]+/)) {   # fish: alias name value
            name = line; sub(/[ \t].*/, "", name); line = substr(line, RLENGTH + 1)
            val = ""
            while (line != "" && line !~ /^[;#]/) val = val (val == "" ? "" : " ") take_word()
            if (name ~ /^[A-Za-z0-9_.+:@,%-]+$/) { AN[++n] = name; AV[n] = val }
            break
        } else break
        val = take_word()
        gsub(/\t/, " ", val)
        if (name ~ /^[A-Za-z0-9_.+:@,%-]+$/) { AN[++n] = name; AV[n] = val }
        if (line ~ /^[;#]/) break
    }
    return n
}

# Take one shell word off the front of `line` and return it unquoted: 'it'\''s' → it's.
function take_word(   w, q, e) {
    w = ""
    while (line != "" && line !~ /^[ \t;]/) {
        q = substr(line, 1, 1)
        if (q == "'") {
            line = substr(line, 2); e = index(line, "'")
            if (!e) { w = w line; line = ""; break }
            w = w substr(line, 1, e - 1); line = substr(line, e + 1)
        } else if (q == "\"") {
            line = substr(line, 2)
            while (line != "" && substr(line, 1, 1) != "\"") {
                if (substr(line, 1, 1) == "\\") { w = w substr(line, 2, 1); line = substr(line, 3) }
                else { w = w substr(line, 1, 1); line = substr(line, 2) }
            }
            line = substr(line, 2)
        } else if (q == "\\") {
            w = w substr(line, 2, 1); line = substr(line, 3)
        } else {
            w = w q; line = substr(line, 2)                # one plain character at a time
        }
    }
    sub(/^[ \t]+/, "", line)
    if (w == "" && line ~ /^;/) line = substr(line, 2)    # always move forward
    return w
}

# Later definitions win, the same way your shell sees them. With a report, only what your
# shell really ended up with counts, and the definition that matches it wins.
function keep(name, kind, summary, runs) {
    if (live != "") {
        if (!(name in LIVE) || (kind == "function") != (LIVE[name] == "function")) { comment = ""; return }
        if (kind == "function" && !yours(name, FILENAME)) { comment = ""; return }
        if (kind != "function" && runs != LIVEV[name] && (name in LINE)) { comment = ""; return }
        kind = LIVE[name]
    }
    if (kind != "function" && comment != "") summary = comment
    gsub(/\t/, " ", summary)
    if (!(name in LINE)) ORDER[++n_out] = name
    LINE[name] = entry(name, kind, summary, runs, FILENAME ":" FNR)
    comment = ""
}

function entry(name, kind, summary, runs, where) {
    return "L\t" name "\t" summary "\t\t" tokens(summary " " runs) "\t" tokens(name) "\tYour shortcuts\t" kind "\t" where "\t" runs
}

# A function worth listing: one you wrote, not a framework's or the shell's own helpers.
function yours(name, file) {
    if (name ~ /^[_.+-]/ || name ~ /[:\/]/ || file == "") return 0
    if (home != "" && index(file, home "/") != 1) return 0
    return file !~ /\/\.oh-my-zsh\/(lib|tools)\/|zsh-syntax-highlighting|zsh-autosuggestions|\/\.zinit\/|\/\.antidote\/|\/\.zprezto\/modules\/|\/node_modules\//
}

END {
    for (i = 1; i <= n_out; i++) print LINE[ORDER[i]]
    # What your shell has that no file we read spells out (a plugin made it, or it's in an
    # autoloaded function file): list it anyway, from the shell's own words.
    for (i = 1; i <= nlive; i++) {
        name = LORDER[i]
        if (name in LINE) continue
        if (LIVE[name] == "function") {
            if (!yours(name, LIVEF[name])) continue
            print entry(name, "function", (LIVEF[name] in FIRST) ? FIRST[LIVEF[name]] : "a shell function you wrote", "",
                        LIVEF[name] (LIVEL[name] != "" ? ":" LIVEL[name] : ""))
        } else {
            print entry(name, LIVE[name], "your " LIVE[name] " for: " LIVEV[name], LIVEV[name], "-")
        }
    }
}
