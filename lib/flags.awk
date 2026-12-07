# flags.awk: explain or suggest flags, reading the option list made by man.awk.
#
#   explain the flags a command uses:
#     awk -f lib/text.awk -f lib/flags.awk -v mode=explain -v words="-rn --color=always" opts.tsv
#   suggest flags whose docs match the goal (skipping ones already used):
#     awk -f lib/text.awk -f lib/flags.awk -v mode=related -v goal="..." -v cmd=grep -v used="-r -n" opts.tsv
#
# Output: flag <tab> first sentence of its description

BEGIN { FS = "\t"; text_init() }

{
    n_opts++
    FLAGS[n_opts] = $1
    DOC[n_opts] = $2
    split($1, fl, ",")
    for (i in fl) OWNER[fl[i]] = n_opts
}

END {
    if (mode == "explain") explain()
    else if (mode == "related") related()
}

function explain(   n, i, w, name, j) {
    n = split(words, w, " ")
    for (i = 1; i <= n; i++) {
        if (w[i] !~ /^--?[A-Za-z0-9]/) continue
        name = w[i]
        sub(/=.*/, "", name)
        if (name in OWNER) { print name "\t" sentence(DOC[OWNER[name]]); continue }
        # Bundled short flags: -rn means -r and -n.
        if (name ~ /^-[A-Za-z][A-Za-z]+$/)
            for (j = 2; j <= length(name); j++)
                if (("-" substr(name, j, 1)) in OWNER) print "-" substr(name, j, 1) "\t" sentence(DOC[OWNER["-" substr(name, j, 1)]])
    }
}

function related(   i, j, n, t, df, seen, toks, s, best, bi, k, u, nu, uf, skip, m, fl, limit, picked, hits) {
    goal_weights(goal)
    for (i = 1; i <= n_opts; i++) {
        toks[i] = " " tokens(DOC[i]) " "
        delete seen
        n = split(toks[i], t, " ")
        for (j = 1; j <= n; j++) if (!(t[j] in seen)) { seen[t[j]] = 1; df[t[j]]++ }
    }
    # Flags the command already has (expanding bundles like -rn).
    nu = split(used, u, " ")
    for (i = 1; i <= nu; i++) {
        uf[u[i]] = 1
        if (u[i] ~ /^-[A-Za-z][A-Za-z]+$/) for (j = 2; j <= length(u[i]); j++) uf["-" substr(u[i], j, 1)] = 1
    }
    for (i = 1; i <= n_opts; i++) {
        s[i] = 0
        m = split(FLAGS[i], fl, ",")
        skip = 0
        for (j = 1; j <= m; j++) if (fl[j] in uf) skip = 1
        if (skip) continue
        # Needs two different goal words (or close synonyms) in its description, not counting
        # the command's own name: "find" in find's man page tells us nothing.
        hits = 0
        for (k in WEIGHT)
            if (k != stem(cmd) && index(toks[i], " " k " ")) {
                hits++
                s[i] += WEIGHT[k] * log(1 + (n_opts - df[k] + 0.5) / (df[k] + 0.5))
            }
        if (hits < 2) s[i] = 0
    }
    limit = (max ? max : 3)
    for (picked = 0; picked < limit; picked++) {
        best = 2.5; bi = 0
        for (i = 1; i <= n_opts; i++) if (s[i] > best) { best = s[i]; bi = i }
        if (!bi) break
        print FLAGS[bi] "\t" sentence(DOC[bi])
        s[bi] = 0
    }
}

# First sentence (at least 20 chars). Over 160 chars, cut at a word and add "…".
function sentence(d,   pos, p) {
    pos = 0
    while (match(substr(d, pos + 1), /[.;]( [A-Z(]|$)/)) {   # "i.e. the" is not an ending
        p = pos + RSTART
        if (p >= 20) return clip(substr(d, 1, p))
        pos = p
    }
    return clip(d)
}

function clip(s) {
    if (length(s) <= 160) return s
    s = substr(s, 1, 160)
    sub(/[ ,;:]+[^ ]*$/, "", s)
    return s "…"
}
