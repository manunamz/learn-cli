# text.awk: shared helpers for tokenizing, stemming and synonyms.
# Loaded alongside other scripts:  awk -f lib/text.awk -f lib/search.awk ...
# Written for the plain BSD/"one true" awk that ships with macOS (no gawk extras).

function text_init(   n, i, w, k, syn) {
    n = split("a an the of in on at to for from by with and or but is are be this that these those " \
              "it its my me i you your we our do does how what which can want need some any into given " \
              "using use via please just then so as each every there here than get make", w, " ")
    for (i = 1; i <= n; i++) STOP[w[i]] = 1

    # Suffixes stripped by stem(), tried in order. "rep" replaces the suffix.
    NSUF = split("ies ied ing ion ive able ible ed es ly s y e", SUF, " ")
    split("i i _ _ _ _ _ _ _ _ _ i _", REP, " ")
    for (i = 1; i <= NSUF; i++) if (REP[i] == "_") REP[i] = ""

    # How people describe a goal -> words the docs tend to use.
    syn["search"] = "find pattern match grep look"
    syn["find"] = "search locate match"
    syn["look"] = "search find"
    syn["substring"] = "string pattern text"
    syn["string"] = "pattern text"
    syn["text"] = "string pattern content"
    syn["content"] = "text pattern line"
    syn["inside"] = "content text"
    syn["directory"] = "folder recursive path"
    syn["folder"] = "directory recursive"
    syn["dir"] = "directory folder"
    syn["subdirectory"] = "recursive directory"
    syn["delete"] = "remove"
    syn["remove"] = "delete"
    syn["erase"] = "delete remove"
    syn["copy"] = "duplicate"
    syn["move"] = "rename"
    syn["rename"] = "move"
    syn["size"] = "space disk usage byte"
    syn["big"] = "size largest"
    syn["biggest"] = "size largest"
    syn["largest"] = "size sort"
    syn["space"] = "disk size usage"
    syn["count"] = "number line word"
    syn["number"] = "count"
    syn["show"] = "list print display"
    syn["see"] = "show list display"
    syn["view"] = "show display"
    syn["list"] = "show print"
    syn["print"] = "show display output"
    syn["display"] = "show print"
    syn["process"] = "pid running"
    syn["program"] = "process running"
    syn["kill"] = "terminate stop signal"
    syn["stop"] = "kill terminate"
    syn["download"] = "fetch url http"
    syn["fetch"] = "download"
    syn["compress"] = "archive zip gzip"
    syn["extract"] = "unpack decompress archive"
    syn["unzip"] = "extract zip"
    syn["zip"] = "compress archive"
    syn["replace"] = "substitute"
    syn["substitute"] = "replace"
    syn["permission"] = "mode access"
    syn["owner"] = "user group"
    syn["ignore"] = "insensitive exclude"
    syn["case"] = "insensitive ignore"
    syn["hidden"] = "dot all"
    syn["recent"] = "modified time newest"
    syn["modified"] = "time changed"
    syn["old"] = "time modified"
    syn["name"] = "filename"
    syn["named"] = "name filename"
    syn["filename"] = "name"
    syn["first"] = "head beginning top"
    syn["last"] = "tail end"
    syn["end"] = "tail last"
    syn["follow"] = "tail live"
    syn["watch"] = "follow live"
    syn["port"] = "listen network socket"
    syn["network"] = "port connection"
    syn["sort"] = "order"
    syn["order"] = "sort"
    syn["unique"] = "duplicate distinct"
    syn["duplicate"] = "unique"
    syn["computer"] = "system"
    syn["machine"] = "system"
    syn["memory"] = "ram"
    syn["ram"] = "memory"
    syn["sleep"] = "awake idle"
    syn["awake"] = "sleep prevent"
    syn["bigger"] = "size larger"
    syn["larger"] = "size"
    syn["smaller"] = "size"
    syn["mb"] = "size"
    syn["gb"] = "size"
    for (k in syn) SYN[stem(k)] = stem_all(syn[k])
}

# Crude, but it only has to agree with itself: strip suffixes until none apply.
function stem(w,   changed, i, n) {
    w = tolower(w)
    changed = 1
    while (changed) {
        changed = 0
        for (i = 1; i <= NSUF; i++) {
            n = length(w) - length(SUF[i])
            if (n >= 3 && substr(w, n + 1) == SUF[i]) {
                w = substr(w, 1, n) REP[i]
                changed = 1
                break
            }
        }
    }
    return w
}

function stem_all(s,   n, i, w, out) {
    n = split(s, w, " ")
    out = ""
    for (i = 1; i <= n; i++) out = out (i > 1 ? " " : "") stem(w[i])
    return out
}

# Space-separated stemmed tokens of s, stopwords dropped.
function tokens(s,   n, i, w, out) {
    s = tolower(s)
    # Words with letters beyond plain a-z ("fïles") go whole. Split up, their leftover
    # pieces ("f", "les") would match words they have nothing to do with.
    gsub("[a-z0-9]*[^\t -~][^ \t]*", " ", s)
    gsub(/[^a-z0-9]+/, " ", s)
    n = split(s, w, " ")
    out = ""
    for (i = 1; i <= n; i++) if (!(w[i] in STOP)) out = out (out == "" ? "" : " ") stem(w[i])
    return out
}

# Fill WEIGHT[token]: words from the goal count 1, their synonyms 0.4.
function goal_weights(goal,   n, i, t, m, j, s, g, e) {
    n = split(tokens(goal), t, " ")
    # Bare numbers ("port 8080", "100mb" splits off "100") are values, not intent. Single
    # letters ("x", "a") mostly match flags and "Mac OS X", not what you meant.
    for (i = 1; i <= n; i++) if (t[i] !~ /^[0-9]+$/ && length(t[i]) > 1) WEIGHT[t[i]] = 1
    # File extensions ("x.tar.gz" → gz) hint at the goal but shouldn't dominate it.
    g = tolower(goal)
    while (match(g, /\.[a-z0-9]+/)) {
        e = stem(substr(g, RSTART + 1, RLENGTH - 1))
        if (e in WEIGHT) WEIGHT[e] = 0.5
        g = substr(g, RSTART + RLENGTH)
    }
    for (i = 1; i <= n; i++) {
        if (!(t[i] in SYN)) continue
        m = split(SYN[t[i]], s, " ")
        for (j = 1; j <= m; j++) if (!(s[j] in WEIGHT)) WEIGHT[s[j]] = 0.4
    }
}
