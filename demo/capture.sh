#!/usr/bin/env bash
# demo/capture.sh: run real lrn commands in a pretend terminal and save exactly what they print
# (colors and all), for demo/record.cjs to play back. macOS only (it uses macOS's `script`).
#
#   bash demo/capture.sh            → demo/out/*.txt, one file per shot
#
# Everything runs in a throwaway home folder, so your own settings, aliases and drill list
# never show up in the video.
set -eu
cd "$(dirname "$0")/.."
lrn=$PWD/bin/lrn
out=$PWD/demo/out
mkdir -p "$out"

home=$(mktemp -d)
trap 'rm -rf "$home"' EXIT
export HOME=$home ZDOTDIR=$home SHELL=/bin/zsh LRN_MODE=fuzzy
export XDG_CONFIG_HOME=$home/.config XDG_DATA_HOME=$home/.local/share
unset NO_COLOR
mkdir -p "$XDG_CONFIG_HOME/lrn" "$XDG_DATA_HOME/lrn"
printf 'mode=fuzzy\n' > "$XDG_CONFIG_HOME/lrn/config"
cd "$home"

# The tldr examples: reuse your download if there is one, else fetch them.
if [ -s "${LRN_DEMO_TLDR:-}" ]; then cp "$LRN_DEMO_TLDR" "$XDG_DATA_HOME/lrn/tldr.tsv"; else "$lrn" update >/dev/null; fi
"$lrn" tar >/dev/null 2>&1          # first run indexes this computer's commands; keep that off camera

# shot name "typed answers" lrn-args…: run lrn in an 80×40 pretend terminal. Answers (one per
# line; an empty line is just Enter) are typed one at a time, each once lrn is waiting for it.
shot() {
    local name=$1 answers=$2
    shift 2
    { sleep 2
      [ -n "$answers" ] && printf '%b' "$answers" | while IFS= read -r a; do printf '%s\n' "$a"; sleep 1; done
      sleep 1; } |
        script -q "$out/$name.raw" bash -c 'stty cols 80 rows 40; exec "$@"' _ "$lrn" "$@" >/dev/null
    # script adds carriage returns and a ^D at the end; keep just what lrn printed
    LC_ALL=C sed -e 's/\^D\x08\x08//g' "$out/$name.raw" > "$out/$name.txt"
    rm -f "$out/$name.raw"
}

shot find   '' find files bigger than 100mb
shot with   '' search for TODO in this folder --with grep
shot again  '' find files bigger than 100mb          # the second lookup: lrn adds it to the drill list
shot typo   'y\n' gerp
shot list   '' list
shot drill  'find . -type f -size +100M\n' drill
shot setup  '3\n\n\n\n' setup                       # last: it switches this throwaway setup to agent mode
echo "captured: $(ls "$out"/*.txt | wc -l | tr -d ' ') shots in demo/out"
