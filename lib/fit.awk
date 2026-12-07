# fit.awk: fit text to the terminal's width without losing its shape.
#   some-output | LC_ALL=C awk -f lib/fit.awk -v width=60
#
#   • a long line wraps, keeping its indent (and a hanging indent after "• ", "- ", "lrn: ")
#   • a two-column line ("  -r   Recursively search…") wraps its right column under itself,
#     or moves it below the left one when there's no room
#   • hint lines ("a  ·  b  ·  c", or parts split by 3+ spaces) put each part on its own line
#   • a command ("$ grep -rn …", or a help example starting "lrn …") breaks only between
#     words, never inside quotes, and each broken line ends in " \" so it still pastes and
#     runs. A note after it (2+ spaces) stays beside it if there's room, else goes below.
#   • color codes take no room; a line starting with \001 is printed exactly as it is
#
# Run with LC_ALL=C so awk sees bytes; vlen() counts UTF-8 characters itself.

BEGIN {
    if (width < 20) width = 20
    CONT = "[" sprintf("%c", 128) "-" sprintf("%c", 191) "]"   # UTF-8 continuation bytes
}

# How many columns s takes on screen: no color codes, one per character.
function vlen(s) {
    gsub(/\033\[[0-9;]*m/, "", s)
    gsub(CONT, "", s)
    return length(s)
}

function spaces(n,   s) { s = ""; while (n-- > 0) s = s " "; return s }

/^\001/ { print substr($0, 2); next }
vlen($0) <= width { print; next }

{
    plain = $0
    gsub(/\033\[[0-9;]*m/, "", plain)
    match(plain, /^ */); ind = RLENGTH
    # ("lrn drill — practice…" is a heading, not a command.)
    if (plain ~ /^ *\$ / || (plain ~ /^ *lrn [a-z0-9'"<-]/ && !index(plain, " — "))) { command($0, ind); next }

    # Hint line with " · " between parts: one part per line, dots dropped.
    if (index(plain, " · ")) {
        n = split($0, part, / +· +/)
        for (i = 1; i <= n; i++) {
            sub(/^ +/, "", part[i])
            if (vlen(part[i]) > 0) { nw = words(part[i]); flow(1, nw, spaces(ind), ind, ind + 2) }
        }
        next
    }
    nw = words($0)
    # Hint line: several parts split by 3+ spaces → one part per line.
    big = 0
    for (i = 2; i <= nw; i++) if (GAP[i] >= 3) big++
    if (big >= 2) {
        line = spaces(ind); cur = ind
        for (i = 1; i <= nw; i++) {
            if (i > 1 && GAP[i] >= 3) { print line; line = spaces(ind); cur = ind }
            else if (i > 1) { line = line " "; cur++ }
            line = line W[i]; cur += vlen(W[i])
        }
        print line
        next
    }
    # Two columns: the first gap of 2+ spaces after some text.
    split_at = 0; pos = ind
    for (i = 1; i <= nw; i++) {
        if (i > 1 && GAP[i] >= 2) { split_at = i; col = pos + GAP[i]; break }
        pos += (i > 1 ? GAP[i] : 0) + vlen(W[i])
    }
    if (split_at) {
        line = spaces(ind)
        for (i = 1; i < split_at; i++) line = line (i > 1 ? spaces(GAP[i]) : "") W[i]
        if (width - col >= 24) {
            flow(split_at, nw, line spaces(col - pos), col, col)
        } else {
            print line                                  # no room beside it: go below
            c = ind + 4
            if (width - c < 20) c = 2
            flow(split_at, nw, spaces(c), c, c)
        }
        next
    }
    # Plain text, with a hanging indent after a bullet or "lrn:".
    cont = ind
    if (match(plain, /^ *(• |- |! |\* |↑ |lrn: )/)) cont = vlen(substr(plain, 1, RLENGTH))
    if (width - ind < 24) { cont = 2 + (cont - ind); ind = 2 }   # deep indents waste narrow screens
    flow(1, nw, spaces(ind), ind, cont)
}

# Split a line into words W[1..n] and the spaces before each, GAP[1..n] (GAP[1] = indent).
# Color codes stick to the word that follows them.
function words(s,   i, c, n, cur, gap, len) {
    n = 0; cur = ""; gap = 0; len = length(s); i = 1
    delete W; delete GAP
    while (i <= len) {
        c = substr(s, i, 1)
        if (c == "\033" && match(substr(s, i), /^\033\[[0-9;]*m/)) { cur = cur substr(s, i, RLENGTH); i += RLENGTH; continue }
        if (c == " ") {
            if (vlen(cur) > 0) { n++; W[n] = cur; GAP[n] = gap; cur = ""; gap = 0 }
            gap++
        } else cur = cur c
        i++
    }
    if (cur != "") { n++; W[n] = cur; GAP[n] = gap }
    return n
}

# Print words a..b after `line` (already `cur` columns wide), wrapping to `cont` spaces.
function flow(a, b, line, cur, cont,   i, l, sep) {
    for (i = a; i <= b; i++) {
        l = vlen(W[i])
        sep = (i == a) ? "" : " "
        if (cur + length(sep) + l > width && cur > cont) { print line; line = spaces(cont); cur = cont; sep = "" }
        line = line sep W[i]
        cur += length(sep) + l
    }
    print line
}

# A shell command: split at spaces outside quotes, continue broken lines with " \".
function command(s, ind,   i, c, q, len, n, cur, tok, gap, line, cont, l, note, lines, notecol, nw) {
    n = 0; tok = ""; q = ""; gap = 0; note = ""; len = length(s); i = 1
    delete T
    while (i <= len) {
        c = substr(s, i, 1)
        if (c == "\033" && match(substr(s, i), /^\033\[[0-9;]*m/)) { tok = tok substr(s, i, RLENGTH); i += RLENGTH; continue }
        if (q == "" && c == " ") {
            if (vlen(tok) > 0) { T[++n] = tok; tok = ""; gap = 0 }
            gap++
            # Two or more spaces after the command's second word: the rest is a note.
            if (gap == 2 && n >= 2) {
                note = substr(s, i + 1)
                match(note, /^ */)
                notecol = vlen(substr(s, 1, i)) + RLENGTH     # where the note started, on screen
                note = substr(note, RLENGTH + 1)
                break
            }
            i++; continue
        }
        if (q == "" && (c == "'" || c == "\"")) q = c
        else if (q != "" && c == q) q = ""
        tok = tok c
        i++
    }
    if (note == "" && vlen(tok) > 0) T[++n] = tok
    cont = ind + 4
    line = spaces(ind); cur = ind; lines = 1
    for (i = 1; i <= n; i++) {
        l = vlen(T[i])
        # Leave room for " \" when breaking; the first two words always stay together.
        if (i > 2 && cur + 1 + l + 2 > width) { print line " \\"; line = spaces(cont); cur = cont; lines++ }
        else if (i > 1) { line = line " "; cur++ }
        line = line T[i]
        cur += l
    }
    if (note == "") { print line; return }
    nw = words(note)
    # Keep the note in its own column (so a list of them stays lined up), or put it below.
    if (lines == 1 && cur + 2 <= notecol && width - notecol >= 24) {
        flow(1, nw, line spaces(notecol - cur), notecol, notecol)
    } else {
        print line
        flow(1, nw, spaces(ind + 4), ind + 4, ind + 4)   # below it
    }
}
