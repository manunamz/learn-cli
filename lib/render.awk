# render.awk: turn a tldr template into a runnable-looking command.
#   echo 'grep {{[-r|--recursive]}} "{{search_pattern}}" {{path/to/directory}}' |
#     awk -f lib/render.awk -v goal='find "TODO" in this directory'
#   → grep -r "TODO" .
#
#   {{[-r|--recursive]}}      → -r   (or --recursive with -v long=1)
#   {{-A|-B|-C}}              → -A   (first choice)
#   {{path/to/directory}}     → .    when the goal says "this directory" / "here"
#   {{anything}}              → a "quoted" word from the goal, else <anything>

BEGIN {
    g = goal
    # Quoted bits of the goal become values, paths and non-paths kept apart.
    while (match(g, /"[^"]+"|'[^']+'|`[^`]+`/)) {
        v = substr(g, RSTART + 1, RLENGTH - 2)
        g = substr(g, RSTART + RLENGTH)
        if (v ~ /[\/~]|\.[A-Za-z0-9]+$/) PATHS[++np] = v
        else OTHER[++no] = v
    }
    lg = tolower(goal)
    here = (lg ~ /(this|current|working|present) (dir|directory|folder)|(^| )here( |$)|(^| )cwd( |$)/)
}

{
    out = ""
    s = $0
    while (match(s, /\{\{[^}]*\}\}/)) {
        out = out substr(s, 1, RSTART - 1)
        # "pbcopy <{{file}}" would read as "pbcopy <<file>", so keep redirections apart.
        if (out ~ /[<>]$/) out = out " "
        out = out fill(substr(s, RSTART + 2, RLENGTH - 4))
        s = substr(s, RSTART + RLENGTH)
    }
    print out s
}

function fill(name,   parts, n) {
    if (name ~ /^\[.*\|.*\]$/) {
        n = split(substr(name, 2, length(name) - 2), parts, "|")
        return long ? parts[2] : parts[1]
    }
    if (name ~ /^-/ && index(name, "|")) {
        split(name, parts, "|")
        return parts[1]
    }
    if (name ~ /path\/to|directory|file/) {
        if (pi < np) return PATHS[++pi]
        if (name ~ /directory/ && here) return "."
    } else if (oi < no) {
        return OTHER[++oi]
    }
    split(name, parts, " ")
    sub(/1$/, "", parts[1])
    return "<" parts[1] ">"
}
