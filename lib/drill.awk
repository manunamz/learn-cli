# drill.awk: read and edit the drill list, a markdown file people also edit by hand.
#
# A card is one line:
#   - `du -sh * | sort -h` — Show the size of each folder, sorted <!-- box=2 due=2026-12-04 -->
# The <!-- … --> part is lrn's bookkeeping; it's optional (a new line by hand has none).
# Cards under "## Up next" wait their turn. Every other line is left exactly as it is.
#
#   list:    awk -f lib/drill.awk -v mode=list DRILL.md
#            → section <tab> command <tab> description <tab> box <tab> due
#   add:     -v mode=add -v cmd='…' -v desc='…' -v size=10      prints the new file
#   set:     -v mode=set -v cmd='…' -v box=3 -v due=2026-12-08   prints the new file
#   remove:  -v mode=remove -v cmd='…'                           prints the new file;
#            the first "Up next" card moves up to fill the gap
#   (add/set/remove exit 3, printing nothing, when the card is or isn't there as expected)
#
#   same:    two commands on stdin → "yes" if they use the same commands and flags
#   used:    -v mode=used CARDS.tsv HISTORY → cards that a history line really used
#   shortcut: -v mode=shortcut -v cmd='…' shortcuts.tsv → "name<tab>kind<tab>place" of an alias that runs it

BEGIN { if (!size) size = 10 }

mode == "same" { A[++na] = $0; next }
mode == "shortcut" {
    split($0, f, "\t")
    if (f[8] != "function" && f[10] != "" && same_cmd(f[10], cmd)) { print f[2] "\t" f[8] "\t" f[9]; exit }
    next
}
mode == "used" && FNR == NR { split($0, f, "\t"); CARD[++nc] = f[2]; next }
mode == "used" {
    line = $0
    sub(/^: [0-9]+:[0-9]+;/, "", line)          # zsh (extended) history: ": time:0;command"
    if (line ~ /^  (when|paths):|^    - /) next   # fish history keeps extra detail lines…
    sub(/^- cmd: /, "", line)                    # …and puts the command after "- cmd: "
    for (i = 1; i <= nc; i++) if (!(i in HIT) && covers(line, CARD[i])) { HIT[i] = 1; print CARD[i] }
    next
}

{
    n++
    L[n] = $0
    if ($0 ~ /^##[^#]/) {
        CUR = (tolower($0) ~ /next|queue|later|wait/) ? "next" : "learning"
        HEAD[CUR] = n
    }
    SEC[n] = CUR ? CUR : "learning"
    if (parse($0)) { IS[n] = 1; C[n] = P_CMD; D[n] = P_DESC; BX[n] = P_BOX; DU[n] = P_DUE }
}

END {
    if (mode == "same") { print (same_cmd(A[1], A[2]) ? "yes" : "no"); exit }
    if (mode == "used") exit
    if (mode == "list") {
        for (i = 1; i <= n; i++) if (IS[i]) print SEC[i] "\t" C[i] "\t" D[i] "\t" BX[i] "\t" DU[i]
        exit
    }
    found = 0
    for (i = 1; i <= n; i++) if (IS[i] && C[i] == cmd) { found = i; break }
    if (mode == "add") {
        if (found) exit 3
        nl = 0
        for (i = 1; i <= n; i++) if (IS[i] && SEC[i] == "learning") nl++
        target = (nl < size) ? "learning" : "next"
        last = 0
        for (i = 1; i <= n; i++) if (IS[i] && SEC[i] == target) last = i
        if (!last && HEAD[target]) last = HEAD[target] + (L[HEAD[target] + 1] == "" ? 1 : 0)   # after the blank line
        line = card(cmd, desc, 0, "")
        if (last) AFTER[last] = line
        else TAIL = "\n## " (target == "next" ? "Up next" : "Learning") "\n\n" line
    } else if (mode == "set") {
        if (!found) exit 3
        L[found] = card(C[found], D[found], box, due)
    } else if (mode == "remove") {
        if (!found) exit 3
        DEL[found] = 1
        if (SEC[found] == "learning") promote(found)
    }
    for (i = 1; i <= n; i++) {
        if (!(i in DEL)) print L[i]
        if (i in AFTER) print AFTER[i]
    }
    if (TAIL != "") print TAIL
}

# Move the first waiting card up into "Learning", after the last learning card.
function promote(gap,   i, j, k) {
    for (i = 1; i <= n; i++) if (IS[i] && SEC[i] == "next" && !(i in DEL)) { j = i; break }
    if (!j) return
    k = gap
    for (i = 1; i <= n; i++) if (IS[i] && SEC[i] == "learning" && !(i in DEL)) k = i
    DEL[j] = 1
    AFTER[k] = L[j]
    PROMOTED = C[j]
}

function card(c, d, b, u) {
    return "- `" c "`" (d != "" ? " — " d : "") " <!-- box=" (b + 0) (u != "" ? " due=" u : "") " -->"
}

# Split a card line into P_CMD, P_DESC, P_BOX, P_DUE. Returns 0 for any other line.
function parse(line,   meta, rest, n, kv, i, p) {
    if (line !~ /^[-*] `/) return 0
    P_BOX = 0; P_DUE = ""
    if (match(line, /<!--.*-->/)) {
        meta = substr(line, RSTART + 4, RLENGTH - 7)
        line = substr(line, 1, RSTART - 1)
        n = split(meta, kv, " ")
        for (i = 1; i <= n; i++) {
            if (kv[i] ~ /^box=/) P_BOX = substr(kv[i], 5) + 0
            if (kv[i] ~ /^due=/) P_DUE = substr(kv[i], 5)
        }
    }
    rest = substr(line, 4)
    sub(/[ ]+$/, "", rest)
    # The command ends at the backtick before " — description", or at the last backtick.
    if (match(rest, /` +(—|--|-|:) /)) {
        P_CMD = substr(rest, 1, RSTART - 1)
        P_DESC = substr(rest, RSTART + RLENGTH)
    } else {
        P_DESC = ""
        for (p = length(rest); p > 0 && substr(rest, p, 1) != "`"; p--) ;
        P_CMD = (p > 0) ? substr(rest, 1, p - 1) : rest
    }
    return P_CMD != ""
}

# --- comparing commands by what matters: which programs, which flags.
# "du -sh * | sort -h" → segments "du -h -s" and "sort -h". File names and values don't count,
# and "-sh" is the same as "-hs" or "-s -h".

function skeleton(c, out,   n, segs, i, m, w, j, k, f, nf, fl, q, t, s) {
    gsub(/\|\||&&|;/, "|", c)
    n = split(c, segs, "|")
    for (i = 1; i <= n; i++) {
        m = split(segs[i], w, " ")
        j = 1
        while (j <= m && (w[j] == "sudo" || w[j] ~ /^[A-Za-z_]+=/)) j++
        if (j > m) continue
        sub(/.*\//, "", w[j])                      # /usr/bin/grep → grep
        nf = 0
        for (k = j + 1; k <= m; k++) {
            f = w[k]
            if (f !~ /^--?[A-Za-z]/) continue
            sub(/=.*/, "", f)
            if (f ~ /^-[A-Za-z][A-Za-z]+$/) { for (q = 2; q <= length(f); q++) fl[++nf] = "-" substr(f, q, 1) }
            else fl[++nf] = f
        }
        for (q = 2; q <= nf; q++) {                # insertion sort; flag lists are short
            t = fl[q]
            for (k = q - 1; k >= 1 && fl[k] > t; k--) fl[k + 1] = fl[k]
            fl[k + 1] = t
        }
        s = w[j]
        for (q = 1; q <= nf; q++) if (q == 1 || fl[q] != fl[q - 1]) s = s " " fl[q]
        out[s] = 1
    }
}

function same_cmd(a, b,   x, y, k) {
    skeleton(a, x); skeleton(b, y)
    for (k in x) if (!(k in y)) return 0
    for (k in y) if (!(k in x)) return 0
    return 1
}

# Did a real command line use everything the card teaches? Extra flags are fine:
# "tar -xzvf a.tgz" covers the card "tar -xzf <file>".
function covers(line, c,   x, y, k, h, any) {
    skeleton(line, x); skeleton(c, y)
    any = 0
    for (k in y) {
        any = 1
        if (k in x) continue
        for (h in x) if (superset(h, k)) break
        if (!superset(h, k)) return 0
    }
    return any
}

# "tar -f -v -x -z" ⊇ "tar -f -x -z": same program, and every flag of the second is in the first.
function superset(big, small,   b, s, nb, ns, i, j, have) {
    nb = split(big, b, " "); ns = split(small, s, " ")
    if (b[1] != s[1]) return 0
    for (i = 2; i <= nb; i++) have[b[i]] = 1
    for (j = 2; j <= ns; j++) if (!(s[j] in have)) return 0
    return 1
}
