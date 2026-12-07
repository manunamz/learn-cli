# man.awk: pull the option list out of a rendered man page.
#   man grep | col -bx | awk -f lib/man.awk
# prints one option per line:   -r,--recursive <tab> Recursively search subdirectories listed.
#
# Handles both layouts:
#   BSD:   "     -r, --recursive"              GNU:  "  -r, --recursive   read all files…"
#          "             Recursively search…"

# Each new option header flushes the one before it.
function flush() {
    if (flags != "" && doc ~ /[A-Za-z]/) {
        gsub(/[ ]+/, " ", doc)
        sub(/^ /, "", doc)
        print flags "\t" doc
    }
    flags = ""
    doc = ""
}

{
    line = $0
    match(line, /^[ ]*/)
    indent = RLENGTH
    rest = substr(line, indent + 1)

    if (indent >= 2 && indent <= 12 && rest ~ /^--?[A-Za-z0-9?@#]/) {
        flush()
        head_indent = indent
        # Text after a run of 2+ spaces is the description (GNU style).
        desc_at = index(rest, "  ")
        head = desc_at ? substr(rest, 1, desc_at - 1) : rest
        doc = desc_at ? substr(rest, desc_at) : ""
        n = split(head, words, /[ ,|\[\]=]+/)
        for (i = 1; i <= n; i++)
            if (words[i] ~ /^--?[A-Za-z0-9?@#]/) flags = flags (flags == "" ? "" : ",") words[i]
        next
    }
    if (flags == "") next
    if (rest == "") { blank++; if (blank > 1) flush(); next }
    blank = 0
    if (indent > head_indent) { if (length(doc) < 600) doc = doc " " rest }
    else flush()
}

END { flush() }
