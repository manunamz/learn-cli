# demo/: how the video in the README is made

The video shows real lrn output: `capture.sh` runs each command in a pretend terminal (macOS's `script`), in a throwaway home folder, and saves exactly what lrn printed. `record.cjs` plays that back in [xterm.js](https://xtermjs.org), typing the commands out, and saves every frame. `make.sh` does both, then cuts the frames into `media/demo.mp4` and the looping `media/demo.webp`.

```sh
cd demo && npm install --no-save playwright @xterm/xterm && npx playwright install chromium && cd ..
bash demo/make.sh
```

Needs macOS, Node, `ffmpeg` and `img2webp` (`brew install ffmpeg webp`). To change what the video shows, edit the `shot` lines in `capture.sh` and the `SHOTS` list (captions and timing) in `record.cjs`.
