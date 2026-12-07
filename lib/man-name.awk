# man-name.awk: pull the one-line description out of a man page's source file.
#   awk -f lib/man-name.awk /opt/homebrew/share/man/man1/wget.1
# Man pages are written in "roff", an old typesetting language. Two common styles:
#   .Nd file pattern searcher                     BSD style: .Nd is "name description"
#   .SH NAME                                      classic style: the line after the
#   grep \- print lines that match patterns       NAME heading, after the dash

/^\.Nd / { d = substr($0, 5); exit }
/^\.S[Hh] +"?NAME"?/ { in_name = 1; next }
in_name && /^\.S[Hh]/ { exit }
in_name && /^\./ { next }                       # formatting commands inside NAME
in_name && NF { d = $0; exit }

END {
    if (d == "") exit
    gsub(/\\f[A-Z]|\\f\([A-Z][A-Z]|\\&|\\\*\([A-Za-z][A-Za-z]/, "", d)   # font switches and such
    gsub(/\\\(em|\\\(en|\\-/, "-", d)
    gsub(/\\ /, " ", d)
    gsub(/"/, "", d)
    p = index(d, " - ")                          # "grep - print lines…" → "print lines…"
    if (p) d = substr(d, p + 3)
    gsub(/^[ \t]+|[ \t]+$/, "", d)
    if (d != "") print d
}
