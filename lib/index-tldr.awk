# index-tldr.awk: turn tldr-format pages (*.md) into one tab-separated line per example:
#   T <tab> page <tab> description <tab> template <tab> description tokens <tab> page tokens <tab> page summary
# If the same page name shows up twice (common/ then osx/), the later file wins.
# With -v os=osx (or linux), an example whose description ends in "(macOS)" or "(Linux)"
# is kept only on that system, so one page can hold both spellings (sed -i '' vs sed -i).
#
#   awk -f lib/text.awk -f lib/index-tldr.awk [-v os=osx] pages/*.md > index.tsv

BEGIN { text_init(); FS = "\n" }

# pages/README.md explains the format; it isn't a page itself.
FILENAME ~ /(^|\/)README\.md$/ { next }

FNR == 1 {
    page = FILENAME
    sub(/.*\//, "", page)
    sub(/\.md$/, "", page)
    if (!(page in out)) order[++npages] = page
    out[page] = ""
    summary[page] = ""
    desc = ""
}

/^> / && !/^> (More information|See also)/ {
    summary[page] = summary[page] " " substr($0, 3)
    next
}

/^- / {
    desc = substr($0, 3)
    sub(/:[ ]*$/, "", desc)
    if (desc ~ / \((macOS|Linux)\)$/) {
        if (os != "" && (desc ~ /\(macOS\)$/) != (os == "osx")) desc = ""   # the other system's
        else sub(/ \((macOS|Linux)\)$/, "", desc)
    }
    next
}

/^`/ && desc != "" {
    tmpl = $0
    gsub(/^`|`[ ]*$/, "", tmpl)
    gsub(/\t/, " ", tmpl)
    out[page] = out[page] desc "\t" tmpl "\n"
    desc = ""
}

END {
    for (i = 1; i <= npages; i++) {
        p = order[i]
        ptoks = tokens(p " " summary[p])
        sum = summary[p]
        gsub(/^ +|`/, "", sum)
        if (match(sum, /\. [A-Z]/)) sum = substr(sum, 1, RSTART)   # first sentence is plenty
        gsub(/\t/, " ", sum)
        n = split(out[p], lines, "\n")
        for (j = 1; j <= n; j++) {
            if (lines[j] == "") continue
            split(lines[j], f, "\t")
            print "T\t" p "\t" f[1] "\t" f[2] "\t" tokens(unbracket(f[1])) "\t" ptoks "\t" sum
        }
    }
}

# tldr marks mnemonic letters like "E[x]tract" or "[r]ecursively"; drop the brackets for matching.
function unbracket(s,   out) {
    out = ""
    while (match(s, /\[[A-Za-z]\]/)) {
        out = out substr(s, 1, RSTART - 1) substr(s, RSTART + 1, 1)
        s = substr(s, RSTART + RLENGTH)
    }
    return out s
}
