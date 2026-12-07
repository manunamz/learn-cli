#!/usr/bin/env bash
# demo/make.sh: capture, record and cut the demo into media/demo.mp4 and media/demo.webp.
#
#   bash demo/make.sh               (DEMO_MODULES=… if playwright and @xterm/xterm live elsewhere)
#
# Needs ffmpeg and img2webp (brew install ffmpeg webp). The steps:
#   demo/capture.sh   real lrn output, in a pretend terminal and a throwaway home folder
#   demo/record.cjs   played back in xterm.js, one PNG per frame (30 fps, 1920×1080)
#   ffmpeg            each shot to a clip, joined with 0.3 s crossfades
set -eu
cd "$(dirname "$0")/.."
FADE=0.3
SHOTS="title find setup with typo list again drill end"

bash demo/capture.sh
node demo/record.cjs

mkdir -p demo/out/clips media
inputs=() durations=()
for s in $SHOTS; do
    ffmpeg -loglevel error -y -framerate 30 -i "demo/frames/$s/%05d.png" -c:v libx264 -crf 12 -preset fast \
        -pix_fmt yuv420p "demo/out/clips/$s.mp4"
    inputs+=(-i "demo/out/clips/$s.mp4")
    durations+=("$(ls "demo/frames/$s" | wc -l | awk '{ printf "%.4f", $1 / 30 }')")
done

# Crossfade each clip into the next: [0][1]xfade → [v1], [v1][2]xfade → [v2], …
filter='' prev='0:v' offset=0 i=0
for d in "${durations[@]}"; do
    if [ $i -gt 0 ]; then
        filter+="[$prev][$i:v]xfade=transition=fade:duration=$FADE:offset=$offset[v$i];"
        prev="v$i"
    fi
    offset=$(awk -v o="$offset" -v d="$d" -v f="$FADE" 'BEGIN { printf "%.4f", o + d - f }')
    i=$((i + 1))
done
ffmpeg -loglevel error -y "${inputs[@]}" -filter_complex "${filter%;}" -map "[$prev]" \
    -c:v libx264 -crf 12 -preset fast -pix_fmt yuv420p demo/out/cut.mp4

# The sizes from ~/projects/manunamz/README.md: 1080p MP4 under ~8 MB, 720px WebP under ~6 MB.
ffmpeg -loglevel error -y -i demo/out/cut.mp4 -vf scale=-2:1080 -c:v libx264 -crf 28 -preset veryslow \
    -tune animation -pix_fmt yuv420p -movflags +faststart media/demo.mp4
rm -rf demo/out/webp && mkdir -p demo/out/webp
ffmpeg -loglevel error -y -i media/demo.mp4 -vf "fps=10,scale=720:-1:flags=lanczos" demo/out/webp/%05d.png
img2webp -loop 0 -lossy -q 55 -m 6 -d 100 demo/out/webp/*.png -o media/demo.webp >/dev/null
ls -lh media/demo.mp4 media/demo.webp | awk '{ print $5, $NF }'
