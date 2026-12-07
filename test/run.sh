#!/usr/bin/env bash
# test/run.sh: small checks for the awk pieces and the whole lrn command.
# Uses a throwaway config/data folder, the bundled seed pages only, and no network.
#   bash test/run.sh
set -u
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export XDG_CONFIG_HOME=$tmp/config XDG_DATA_HOME=$tmp/data NO_COLOR=1
# A pretend home folder, so lrn never reads (or starts a shell with) your real startup files.
mkdir -p "$tmp/home"
export HOME=$tmp/home ZDOTDIR=$tmp/home
pass=0 fail=0

check() {   # check "name" "expected substring" "actual"
    if printf '%s' "$3" | grep -qF -- "$2"; then pass=$((pass + 1))
    else fail=$((fail + 1)); printf 'FAIL %s\n  wanted: %s\n  got:    %s\n' "$1" "$2" "$(printf '%s' "$3" | head -5)"
    fi
}

render() { printf '%s\n' "$1" | awk -f lib/render.awk -v goal="$2" -v long="${3:-0}"; }

# --- render.awk
check "short flag"     'grep -r "TODO" .' "$(render 'grep {{[-r|--recursive]}} "{{pattern}}" {{path/to/directory}}' 'find "TODO" in this directory')"
check "long flag"      'grep --recursive' "$(render 'grep {{[-r|--recursive]}}' '' 1)"
check "placeholder"    '<path/to/file>'   "$(render 'cat {{path/to/file1 path/to/file2 ...}}' '')"
check "quoted path"    'tar -xf backup.tar' "$(render 'tar -xf {{path/to/file.tar}}' "extract 'backup.tar'")"
check "redirect gap"   'pbcopy < <path/to/file>' "$(render 'pbcopy <{{path/to/file}}' '')"

# --- text.awk: stems agree across word forms
printf 'BEGIN { text_init(); print stem("recursively"), stem("recursive"), stem("directories"), stem("directory") }' > "$tmp/t.awk"
stems=$(awk -f lib/text.awk -f "$tmp/t.awk")
check "stemming" 'recur recur directori directori' "$stems"

# --- man.awk: both man page layouts
bsd=$(printf '     -r, --recursive\n             Recursively search subdirectories.\n\n     -n      Number lines.\n' | awk -f lib/man.awk)
gnu=$(printf '  -i, --ignore-case         ignore case distinctions in patterns\n' | awk -f lib/man.awk)
check "bsd options"  $'-r,--recursive\tRecursively search subdirectories.' "$bsd"
check "bsd short"    $'-n\tNumber lines.' "$bsd"
check "gnu options"  $'-i,--ignore-case\tignore case distinctions in patterns' "$gnu"

# --- the whole thing
out=$(bin/lrn search file content in this directory for a given substring --with grep 2>/dev/null)
check "readme example"  'grep -rn "<search_pattern>" .' "$out"
check "flag meanings"   'Recursively search' "$out"
check "tar"         'tar -xzf'   "$(bin/lrn extract a tar.gz file 2>/dev/null)"
check "using X"     'du -sh'     "$(bin/lrn how big is this folder using du 2>/dev/null)"
check "chmod"       'chmod +x'   "$(bin/lrn make a script executable 2>/dev/null)"
check "json"        '"command": "lsof -i :<port>"' "$(bin/lrn what is using port 3000 --json 2>/dev/null)"
check "about"       'Create a compressed archive' "$(bin/lrn tar 2>/dev/null)"
check "about footer" 'man tar' "$(bin/lrn tar 2>/dev/null)"
check "did you mean" 'lrn grep'  "$(bin/lrn gerp 2>&1)"
check "bad option"  '--with'      "$(bin/lrn x --wiht grep 2>&1)"
check "--how still works"   'grep -rn' "$(bin/lrn search inside files in this directory --how grep 2>/dev/null)"
check "--using works too"   'grep -rn' "$(bin/lrn search inside files in this directory --using grep 2>/dev/null)"
check "help"        'plain words' "$(bin/lrn help 2>&1)"
check "list"        'Files & folders' "$(bin/lrn list 2>&1)"
check "list a command" "is in the \"Files & folders\" group" "$(bin/lrn list ls 2>&1)"
check "list by word"  "Developer tools" "$(bin/lrn list tools 2>&1)"

# --- add-page: a tool's own example page
printf '# zork\n\n> Explore the underground.\n\n- Go north into the cave:\n\n`zork go {{north}}`\n' > "$tmp/zork.md"
check "add-page"         '1 example(s) for zork' "$(bin/lrn add-page "$tmp/zork.md" 2>&1)"
check "added page shows" 'zork go <north>' "$(bin/lrn zork 2>/dev/null)"
check "added page found" 'zork go' "$(bin/lrn go north into the cave 2>/dev/null)"
printf 'no heading\n' > "$tmp/bad.md"
check "add-page refuses"  "isn't an example page" "$(bin/lrn add-page "$tmp/bad.md" 2>&1)"
rm "$XDG_DATA_HOME/lrn/pages/zork.md"
check "removed page gone" "couldn't find a command" "$(bin/lrn zork 2>&1)"

# --- drill
same() { printf '%s\n%s\n' "$1" "$2" | awk -f lib/drill.awk -v mode=same; }
check "same: bundled flags"  yes "$(same 'du -hs * | sort -h' 'du -sh * | sort -h')"
check "same: missing flag"   no  "$(same 'grep -r x .' 'grep -rn "<pattern>" .')"
check "used: extra flags ok" 'tar -xzf <file>' "$(printf 'learning\ttar -xzf <file>\n' > "$tmp/c.tsv"; echo 'sudo tar -xzvf a.tgz' | awk -f lib/drill.awk -v mode=used "$tmp/c.tsv" -)"
rm -f "$XDG_CONFIG_HOME/lrn/DRILL.md" "$XDG_DATA_HOME/lrn/lookups.tsv"    # start the drill tests from an empty list
bin/lrn config drill_size 1 >/dev/null 2>&1
bin/lrn drill add 'ls -a' 'show hidden files' </dev/null >/dev/null 2>&1
bin/lrn drill add 'du -sh *' 'folder sizes' </dev/null >/dev/null 2>&1
check "drill list"     'Up next'      "$(bin/lrn drill list 2>&1)"
check "drill done"     'moved up from Up next: du -sh *' "$(bin/lrn drill done 1 2>&1)"
check "drill archive"  '`ls -a` — show hidden files' "$(cat "$XDG_CONFIG_HOME/lrn/DRILL-archive.md")"
bin/lrn drill rm 1 >/dev/null 2>&1
bin/lrn count lines in a file >/dev/null 2>&1
check "auto-add"       'added to your drill list' "$(bin/lrn count lines in a file 2>&1)"
check "fish history"   'tar -xzf <file>' "$(printf -- '- cmd: tar -xzvf a.tgz\n  when: 1\n' | awk -f lib/drill.awk -v mode=used "$tmp/c.tsv" -)"
check "shell default"  '.zsh_history' "$(SHELL=/bin/zsh bin/lrn drill help 2>&1)"
bin/lrn config drill_shell bash >/dev/null 2>&1
check "shell option"   '.bash_history' "$(SHELL=/bin/zsh bin/lrn drill help 2>&1)"
check "drill typo"     'lrn drill list' "$(bin/lrn drill lsit 2>&1)"

# --- noticing new installs
mkdir -p "$tmp/newbin"
PATH="$tmp/newbin:$PATH" bin/lrn tar >/dev/null 2>&1          # index now includes the (empty) folder
sleep 1; printf '#!/bin/sh\n' > "$tmp/newbin/lrn-test-tool"; chmod +x "$tmp/newbin/lrn-test-tool"
check "notices new commands" 'noticed 1 new command: lrn-test-tool' "$(PATH="$tmp/newbin:$PATH" bin/lrn tar 2>&1)"
check "knows the new one"    'lrn-test-tool' "$(PATH="$tmp/newbin:$PATH" bin/lrn lrn-test-tool 2>&1)"

# --- nonsense gets "couldn't find", not a random command
check "one letter"           "couldn't find" "$(bin/lrn x 2>&1)"
check "letters only"         "couldn't find" "$(bin/lrn x y z 2>&1)"
check "weak match"           "couldn't find" "$(bin/lrn the thing 2>&1)"
check "accented words"       "couldn't find" "$(bin/lrn ünïcödé fïles 2>&1)"
printf 'BEGIN { text_init(); print "[" tokens("find fïles café-bar folder") "]" }' > "$tmp/t.awk"
check "accents drop whole"   '[find folder]' "$(awk -f lib/text.awk -f "$tmp/t.awk")"

# --- guesses from a manual don't go on the drill list
PATH="$tmp/newbin:$PATH" bin/lrn do the thing --with lrn-test-tool >/dev/null 2>&1
PATH="$tmp/newbin:$PATH" bin/lrn do the thing --with lrn-test-tool >/dev/null 2>&1
check "man guess not added"  "0" "$(bin/lrn drill list 2>&1 | grep -c lrn-test-tool)"

# --- two lrn windows at once don't lose lookup counts
total() { awk -F'\t' '{ s += $2 } END { print s + 0 }' "$tmp/data/lrn/lookups.tsv"; }
before=$(total)
for i in 1 2 3 4 5 6; do bin/lrn extract a tar.gz file >/dev/null 2>&1 & done; wait
check "parallel lookups"     "$((before + 6))" "$(total)"
check "no leftover files"    "0" "$(ls -a "$tmp/data/lrn" | grep -cE '\.lock$|\.[A-Za-z0-9]{6}$')"

# --- list numbers count from 1, whatever groups exist
check "list starts at 1"     ' 1  Files & folders' "$(HOME=$tmp/empty bin/lrn list 2>&1)"
check "list 1 is a group"    'Files & folders (' "$(HOME=$tmp/empty bin/lrn list 1 2>&1)"

# --- menu words vs. questions
check "list is a menu"       'Files & folders' "$(bin/lrn list files 2>&1)"
check "list… is a question"  'du -sh' "$(bin/lrn list files sorted by size 2>/dev/null)"
check "help… is a question"  'find' "$(bin/lrn help me find big files 2>/dev/null)"

# --- this project's tools, and your shortcuts (a pretend project and home folder)
bin/lrn config drill_shell auto >/dev/null 2>&1      # the drill tests above picked bash
proj=$tmp/home/code/app
mkdir -p "$proj/node_modules/prettier/bin" "$proj/node_modules/.bin" "$proj/src"
printf '{\n  "description": "Prettier is an opinionated code formatter"\n}\n' > "$proj/node_modules/prettier/package.json"
printf '#!/bin/sh\n' > "$proj/node_modules/prettier/bin/prettier.cjs"; chmod +x "$proj/node_modules/prettier/bin/prettier.cjs"
ln -s ../prettier/bin/prettier.cjs "$proj/node_modules/.bin/prettier"
printf "alias gs='git status'\nalias hid='ls -a'\n# say hello\nhi() {\n  echo hi\n}\n" > "$tmp/home/.zshrc"
lrn_bin=$PWD/bin/lrn
check "project tool"         'Prettier is an opinionated code formatter' "$(cd "$proj/src" && HOME=$tmp/home "$lrn_bin" prettier 2>&1)"
check "how to run it"        'npx prettier' "$(cd "$proj/src" && HOME=$tmp/home "$lrn_bin" prettier 2>&1)"
outside=$(cd "$tmp" && HOME=$tmp/home "$lrn_bin" prettier 2>&1)
check "not outside project"  "0" "$(printf '%s' "$outside" | grep -c 'in this project')"
check "your alias"           'git status' "$(HOME=$tmp/home bin/lrn gs 2>&1)"
check "your function"        'say hello' "$(HOME=$tmp/home bin/lrn hi 2>&1)"
check "shortcut note"        'shortcut for this: hid' "$(HOME=$tmp/home bin/lrn show hidden files 2>&1)"
check "shortcuts group"      'Your shortcuts' "$(HOME=$tmp/home bin/lrn list 2>&1)"

# Aliases loaded the way real dotfiles do: a loop over a folder, which only the shell can follow.
mkdir -p "$tmp/home/.dots" "$tmp/home/.bdots"
printf '# jump home\nalias hm="cd ~"\n' > "$tmp/home/.dots/nav.zsh"
cat >> "$tmp/home/.zshrc" <<'RC'
for f in $HOME/.dots/*.zsh; do source $f; done
if false; then alias never='echo no'; fi
RC
check "alias from a loop"    'in ~/.dots/nav.zsh (line 2)' "$(SHELL=/bin/zsh bin/lrn hm 2>&1)"
check "its comment"          'jump home' "$(SHELL=/bin/zsh bin/lrn list shortcuts 2>&1)"
check "not if it never ran"  '0' "$(SHELL=/bin/zsh bin/lrn list shortcuts 2>&1 | grep -c never)"
bin/lrn config shortcuts files >/dev/null 2>&1
check "files only"           '0' "$(SHELL=/bin/zsh bin/lrn list shortcuts 2>&1 | grep -c 'hm ')"
bin/lrn config shortcuts default >/dev/null 2>&1
printf "alias bb='echo from bash'\n" > "$tmp/home/.bdots/b.sh"
printf 'for f in ~/.bdots/*.sh; do . "$f"; done\n' > "$tmp/home/.bashrc"
printf '. ~/.bashrc\n' > "$tmp/home/.bash_profile"
check "bash too"             'in ~/.bdots/b.sh (line 1)' "$(SHELL=/bin/bash bin/lrn bb 2>&1)"
# Forms the files themselves can hold: fish, two at once, escaped quotes, plugin-made.
printf "%s\n" "alias a1='x' a2=\"y\"" "alias fq 'ls -la'" "abbr -a -U -- gco git checkout" "alias q='it'\\''s'" > "$tmp/forms"
forms=$(awk -f lib/text.awk -f lib/personal.awk -v mode=shortcuts "$tmp/forms" | cut -f2,10 | tr '\t\n' '=;')
check "alias forms"          "a1=x;a2=y;fq=ls -la;gco=git checkout;q=it's;" "$forms"
printf '@@aliases\nalias gst=%s\n@@functions\n' "'git status'" > "$tmp/report"
check "plugin-made alias"    $'gst\tyour alias for: git status' "$(awk -f lib/text.awk -f lib/personal.awk -v mode=shortcuts -v live="$tmp/report" "$tmp/report" | cut -f2,3)"

# --- narrow screens: wrap to fit, keep commands runnable, leave pipes alone
narrow=$(COLUMNS=40 bin/lrn send json in a post request with curl 2>/dev/null)
check "wraps commands with \\"  '-H \'  "$narrow"
check "no wrapping in pipes"    'curl -X POST -H "Content-Type: application/json"' "$(bin/lrn send json in a post request with curl 2>/dev/null)"
over=$(for a in "" "list" "list net" "tar" "find big files" "help drill" "drill list" "config"; do COLUMNS=40 bin/lrn $a 2>&1; done |
       LC_ALL=C awk -v c="$(printf '[\200-\277]')" '{ s = $0; gsub(/\033\[[0-9;]*m/, "", s); gsub(c, "", s) } length(s) > 40 && s !~ /\// && s !~ /notes\.txt/')
check "fits in 40 columns"      "0" "$(printf '%s' "$over" | grep -c .)"
[ -n "$over" ] && printf '  too wide: %s\n' "$over"

# --- never crash: every kind of input should end in words for a person, not a bash error
crashes=0
while IFS= read -r args; do
    out=$(eval "bin/lrn $args" </dev/null 2>&1)
    if printf '%s' "$out" | grep -qE 'line [0-9]+:|command not found|unbound variable|syntax error|awk: |No such file|Traceback'; then
        crashes=$((crashes + 1)); printf 'CRASH lrn %s\n%s\n' "$args" "$(printf '%s' "$out" | head -4)"
    elif [ -z "$out" ]; then
        crashes=$((crashes + 1)); printf 'SILENT lrn %s (no output at all)\n' "$args"
    fi
done <<'CASES'

help
help drill
help config
help list
help nosuchtopic
--version
list
list 99
list zzz
list help
list --all
list ls
list files
browse
drill
drill list
drill add
drill done
drill done 999
drill rm nothing
drill frob
drill help
drill archive
drill path
config
config mode
config mood
config mode banana
config drill_size lots
config drill_size default
setup
gerp
blarg
'"'"'"'"'"'"'"'
find files --with
find files --with zzqqx
find files --with "rm -rf"
find files --top
find files --top 0
find files --mode banana
find files --mode api
find files --json
find files --bogus
--do
-- --with
asdkjh qwe zxc
"!@#$%^&*()"
"a | b ; c && d"
tar --with
--listen
CASES
check "no crashes" "0" "$crashes"

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
