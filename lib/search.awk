# search.awk: rank examples and installed commands against a goal with BM25.
#
#   awk -f lib/text.awk -f lib/search.awk -v goal="..." [-v tool=grep] [-v top=3] [-v min=5] \
#       tldr.tsv seed.tsv local.tsv
#
# Inputs (any may be missing) are index lines from index-tldr.awk / index-local.awk.
# Examples from tldr and from lrn's own seed pages are pooled. Local commands that
# have examples are skipped; they're only there to cover what the examples don't.
#
# Output, best first:  score <tab> kind <tab> page <tab> description <tab> template <tab> installed

BEGIN {
    FS = "\t"
    K1 = 1.2; B = 0.6
    text_init()
    goal_weights(goal)
    top = top ? top : 3
    # Below this score a match is a coincidence ("the thing" → twine), so say nothing was
    # found instead. Not when you named the tool: then any of its examples beats none.
    min = (min != "") ? min : (tool != "" ? 0 : 5)
    split("cd echo export alias unalias history type source set unset read printf test pushd popd jobs fg bg wait exec eval ulimit umask", b, " ")
    for (i in b) BUILTIN[b[i]] = 1
    # Everyday commands get a nudge, so beginners meet `du` before an exotic lookalike.
    n = split("ls cd pwd cp mv rm mkdir rmdir touch cat less more head tail grep find xargs sed awk sort uniq wc cut tr " \
              "tee diff du df ps top kill killall pkill lsof chmod chown ln tar gzip gunzip zip unzip curl wget ssh scp rsync " \
              "ping echo printf env which man open pbcopy pbpaste say caffeinate history date cal file stat basename dirname " \
              "git jq less watch nohup sleep time crontab mount umount whoami id sudo uname uptime hostname shasum md5 base64", b, " ")
    for (i = 1; i <= n; i++) CORE[b[i]] = 1
    n = split("file find sort time date sleep watch kill open say man cut head tail less more which top test join " \
              "split paste look yes touch link write wait make patch units cal list copy move tree echo type print " \
              "read last who what history stat", b, " ")
    for (i = 1; i <= n; i++) ENGLISH[b[i]] = 1
    GOAL_PADDED = " " tolower(goal) " "
    gsub(/[^a-z0-9+-]+/, " ", GOAL_PADDED)
}

FNR == 1 { fileno++ }

{
    kind = $1; page = $2
    if (kind == "L") {
        INSTALLED[page] = 1
        HAVE_LOCAL = 1
        if ($5 != "") LOCAL_TOKS[page] = $5
        if (page in PAGE_FILE || $3 == "") next
    } else {
        PAGE_FILE[page] = fileno
        if (FILENAME ~ /seed\.tsv$/) SEED[page] = 1
    }

    # Document frequencies over everything, for idf.
    n = split($5, t, " ")
    ndocs++
    totlen += n
    delete seen
    hit = 0
    for (i = 1; i <= n; i++) {
        if (!(t[i] in seen)) { seen[t[i]] = 1; DF[t[i]]++ }
        if (t[i] in WEIGHT) hit = 1
    }
    if (!hit && !matches_any($6)) next
    if (tool != "" && page != tool && !uses($4, tool)) next

    nc++
    C_KIND[nc] = kind; C_PAGE[nc] = page; C_DESC[nc] = $3; C_TMPL[nc] = $4
    C_DTOKS[nc] = $5; C_PTOKS[nc] = " " $6 " "; C_SEED[nc] = (FILENAME ~ /seed\.tsv$/)
}

END {
    avg = ndocs ? totlen / ndocs : 1
    for (k in WEIGHT) IDF[k] = log(1 + (ndocs - DF[k] + 0.5) / (DF[k] + 0.5))
    for (c = 1; c <= nc; c++) SCORE[c] = score(c)
    for (r = 0; r < top; r++) {
        best = 0; bi = 0
        for (c = 1; c <= nc; c++) if (SCORE[c] > best) { best = SCORE[c]; bi = c }
        if (!bi || best < min) break
        # "-" for an empty template: bash's `read` would collapse an empty tab field.
        printf "%.2f\t%s\t%s\t%s\t%s\t%d\n", best, C_KIND[bi], C_PAGE[bi], C_DESC[bi], (C_TMPL[bi] == "" ? "-" : C_TMPL[bi]), installed(bi)
        SCORE[bi] = 0
    }
}

function score(c,   s, k, f, n, d, at) {
    d = " " C_DTOKS[c] " "
    n = split(C_DTOKS[c], _, " ")
    s = 0
    for (k in WEIGHT) {
        # Term frequency: occurrences of " k " in the padded token string.
        f = 0
        while ((at = index(d, " " k " "))) { f++; d = substr(d, at + length(k) + 1) }
        d = " " C_DTOKS[c] " "
        if (f) s += WEIGHT[k] * IDF[k] * (f * (K1 + 1)) / (f + K1 * (1 - B + B * n / avg))
        # The command's name and summary are a weaker hint than the example itself.
        else if (index(C_PTOKS[c], " " k " ")) s += 0.25 * WEIGHT[k] * IDF[k]
    }
    # The goal names the command outright ("…with tar"). Commands that are also everyday
    # words ("sort", "file", "find") only get a small nudge, since "sorted by" isn't a request for sort.
    if (index(GOAL_PADDED, " " C_PAGE[c] " ")) s += (C_PAGE[c] in ENGLISH) ? 1 : 5
    if (C_PAGE[c] in CORE) s += 3
    if (C_SEED[c]) s += 1.5                        # lrn's own beginner examples
    if (!installed(c)) s *= 0.5                    # prefer what's on this machine
    return s
}

function installed(c,   w) {
    if (!HAVE_LOCAL) return 1
    if (C_KIND[c] == "L") return 1
    split(C_TMPL[c], w, " ")
    if (w[1] == "sudo") w[1] = w[2]
    if (w[1] in BUILTIN) return 1
    if (!(w[1] in INSTALLED) && !(C_PAGE[c] in INSTALLED)) return 0
    # Same name, different program? (GNU coreutils' `gdu` is not the tldr page's `gdu`.)
    # Our own seed pages are written for the real thing, so they skip this check.
    if (!(C_PAGE[c] in SEED) && C_PAGE[c] in LOCAL_TOKS && !shares_token(LOCAL_TOKS[C_PAGE[c]], C_PTOKS[c])) return 0
    return 1
}

# Two summaries describe the same program if they share a word (two, for longer summaries).
function shares_token(toks, padded,   n, t, i, hits) {
    n = split(toks, t, " ")
    hits = 0
    for (i = 1; i <= n; i++) if (index(padded, " " t[i] " ")) hits++
    return hits >= (n <= 3 ? (n ? 1 : 0) : 2)
}

function matches_any(toks,   n, t, i) {
    n = split(toks, t, " ")
    for (i = 1; i <= n; i++) if (t[i] in WEIGHT) return 1
    return 0
}

# Does the template run `cmd`, at the start or anywhere in a pipeline?
function uses(tmpl, cmd,   n, seg, i, w) {
    gsub(/\|\||&&|\$\(|;/, "|", tmpl)
    n = split(tmpl, seg, "|")
    for (i = 1; i <= n; i++) {
        split(seg[i], w, " ")
        if (w[1] == "sudo") w[1] = w[2]
        if (w[1] == cmd) return 1
    }
    return 0
}
