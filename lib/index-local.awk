# index-local.awk: every command on $PATH, with its man-page summary and a menu category:
#   L <tab> command <tab> summary <tab> (empty) <tab> summary tokens <tab> command tokens <tab> category
#
# Three inputs: `man -k .` output (the whatis database), extra summaries for commands the
# database missed ("cmd<tab>summary", or "cmd<tab>=other" for a command that is another
# command under a new name), then the list of command names.
#   awk -f lib/text.awk -f lib/index-local.awk whatis.txt extra.tsv commands.txt

BEGIN { text_init() }

# --- file 1: lines like "grep(1), egrep(1) - file pattern searcher"  (macOS)
#             or "ls (1)               - list directory contents"  (Linux's man-db)
FILENAME == ARGV[1] {
    split_at = index($0, " - ")
    if (!split_at) next
    names = substr($0, 1, split_at - 1)
    summary = substr($0, split_at + 3)
    n = split(names, parts, ",")
    for (i = 1; i <= n; i++) {
        name = parts[i]
        gsub(/^[ ]+|[ ]+$/, "", name)
        # Only user commands (1), games (6) and admin commands (8); skip C functions etc.
        if (name !~ /\((1|6|8)[a-z]*\)$/) continue
        sub(/[ ]*\(.*$/, "", name)
        if (!(name in SUMMARY)) SUMMARY[name] = summary
    }
    next
}

# --- file 2: summaries found elsewhere (man page files, tldr), first one wins
FILENAME == ARGV[2] {
    split($0, f, "\t")
    if (f[2] ~ /^=/) ALIAS[f[1]] = substr(f[2], 2)
    else if (!(f[1] in SUMMARY) && f[2] != "") SUMMARY[f[1]] = f[2]
    next
}

# --- file 3: one command name per line
{
    cmd = $0
    if (cmd == "" || cmd ~ /[\t ]/) next
    s = (cmd in SUMMARY) ? SUMMARY[cmd] : (cmd in ALIAS && ALIAS[cmd] in SUMMARY) ? SUMMARY[ALIAS[cmd]] : ""
    gsub(/\t/, " ", s)
    print "L\t" cmd "\t" s "\t\t" tokens(s) "\t" tokens(cmd) "\t" category(cmd, s)
}

# First matching rule wins, so the order matters: more specific menus come first.
# Words are matched at word starts (" compil" hits "compiler", not "sleeping" for "ping").
function category(cmd, s) {
    s = " " tolower(cmd " " s) " "
    gsub(/[^a-z0-9]+/, " ", s)
    if (cmd ~ /^(git|svn|hg|make|cmake|gcc|cc|clang|python|python3|pip|pip3|node|npm|npx|yarn|ruby|gem|perl|go|cargo|rustc|java|javac|swift|xcodebuild|lldb|gdb|diff|patch)$/ ||
        s ~ / (compil|debug|version control|repositor|librar|linker|symbol|object file|source code|interpreter|programming|package manager|github|gitlab|docker|kubernetes|container)/) return "Developer tools"
    if (s ~ / (archive|compress|decompress|zip |unzip|tar |gzip|bzip|xz |extract)/) return "Archives & compression"
    if (s ~ / (search|find |locate|pattern|grep)/) return "Search & find"
    if (s ~ / (network|http|url|internet|dns |host |ssh|socket|ftp|download|transfer|mail|wifi|airport|ping |route)/) return "Network & web"
    if (s ~ / (disk|volume|mount|filesystem|file system|storage|partition|space usage)/) return "Disks & storage"
    if (s ~ / (user|group|permission|owner|password|login|privilege|keychain|sudo|security|certificate|crypt|encrypt)/) return "Users & security"
    if (s ~ / (process |processes|kill|signal|memory|cpu|launch|daemon|kernel|system|sleep|power|uptime|logs? |schedul|cron|monitor|hardware)/) return "Processes & system"
    if (s ~ / (image|audio|video|sound|pdf|picture|photo|colou?r|netpbm|font|music|speech|speak|movie|pnm|pam |ppm|pgm|pbm)/) return "Media & images"
    if (s ~ / (json|csv|xml|yaml|text|lines? |sort|column|words? |character|format|stream editor|convert|encod)/) return "Text & data"
    if (s ~ / (director|folder|files? |copy|move|rename|link|path)/) return "Files & folders"
    if (s ~ / (shell|terminal|command|tty|environment|alias|history|screen|prompt|clipboard|print|manual|documentation)/) return "Shell & terminal"
    return "Other"
}
