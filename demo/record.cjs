// demo/record.cjs: play back what demo/capture.sh saved, in a terminal drawn by xterm.js,
// and save every frame. Then demo/make.sh joins the shots into media/demo.mp4 and .webp.
//
//   node demo/record.cjs            → demo/frames/<shot>/00001.png …
//
// Needs `playwright` and `@xterm/xterm`: `npm install --no-save playwright @xterm/xterm` in
// demo/, or point DEMO_MODULES at a node_modules folder that has them.
const fs = require('fs')
const path = require('path')

const here = __dirname
const modules = process.env.DEMO_MODULES || path.join(here, 'node_modules')
const { chromium } = require(path.join(modules, 'playwright'))
const xtermDir = path.join(modules, '@xterm', 'xterm')

const FPS = 30
const OUT = path.join(here, 'out')
const FRAMES = path.join(here, 'frames')
const shotText = name => fs.readFileSync(path.join(OUT, name + '.txt'), 'utf8')
const logo = fs.readFileSync(path.join(here, '..', 'logo', 'logo.svg'), 'utf8')

const PROMPT = '\x1b[2m~\x1b[0m \x1b[36m$\x1b[0m '

// --- the shots: a caption, then what gets typed and what lrn printed
const SHOTS = [
  { name: 'title', card: 'title', hold: 2.0 },
  { name: 'find', title: 'Ask in plain words', sub: 'get the command, with every flag explained',
    cmd: 'lrn find files bigger than 100mb', hold: 2.7 },
  { name: 'setup', title: 'Offline or AI, your pick', sub: 'fuzzy search works on its own; plug in Claude or your own agent for smarter help',
    cmd: 'lrn setup', until: 'agent mode: claude', hold: 2.6,
    answers: [{ after: 'Pick 1, 2 or 3:', text: '3' }, { after: 'Agent command:', text: '' }] },
  { name: 'with', title: 'Learn a tool', sub: '--with <command> teaches the command you want to learn',
    cmd: 'lrn search for TODO in this folder --with grep', hold: 2.2, head: 10 },
  { name: 'typo', title: 'Typos welcome', sub: 'it asks what you meant, and you can answer',
    cmd: 'lrn gerp', answers: [{ after: '[Y/n] ', text: 'y' }], hold: 2.2, head: 9 },
  { name: 'list', title: 'Every command you have', sub: 'sorted into menus, with what each one does',
    cmd: 'lrn list', hold: 2.2 },
  { name: 'again', title: 'Real usage starts the learning', sub: 'look something up twice and it joins your drill list',
    cmd: 'lrn find files bigger than 100mb', hold: 2.2, tail: 4 },
  { name: 'drill', title: 'Then it quizzes you', sub: 'until you know it by heart',
    cmd: 'lrn drill', answers: [{ after: '  $ ', text: 'find . -type f -size +100M' }], hold: 2.2 },
  { name: 'end', card: 'end', hold: 3.0 },
]

// Turn a shot into timed events: [{ t, kind, ... }]
function timeline(shot) {
  const ev = []
  let t = 0
  if (shot.card) { ev.push({ t: 0, kind: 'card', card: shot.card }); return { ev, length: shot.hold } }
  ev.push({ t: 0, kind: 'caption', title: shot.title, sub: shot.sub })
  ev.push({ t: 0, kind: 'write', data: PROMPT })
  t = 0.7
  const type = (text, cps) => {
    for (const ch of text) { ev.push({ t, kind: 'write', data: ch }); t += 1 / cps * (0.75 + 0.5 * pseudo()) }
  }
  type(shot.cmd, 28)
  t += 0.25
  ev.push({ t, kind: 'write', data: '\r\n' })
  t += 0.35                                       // lrn thinking (it really takes about this long)

  let text = shotText(shot.name)
  if (shot.tail) {                                // just the last lines: the part this shot is about
    const lines = text.replace(/\s+$/, '').split('\r\n')
    text = '\x1b[2m  …\x1b[0m\r\n' + lines.slice(-shot.tail).join('\r\n') + '\r\n'
  }
  if (shot.until) {                               // up to the line that has this, then stop
    const lines = text.split('\r\n')
    const stop = lines.findIndex(l => l.includes(shot.until))
    if (stop < 0) throw new Error(`${shot.name}: no line has "${shot.until}"`)
    text = lines.slice(0, stop + 1).join('\r\n') + '\r\n'
  }
  if (shot.head) {                                // just the first lines: the rest would scroll the point away
    const lines = text.split('\r\n')
    text = lines.slice(0, shot.head).join('\r\n') + '\r\n\x1b[2m  …\x1b[0m\r\n'
  }
  // Split the output where lrn waited for an answer, so we can type the answer there.
  const pieces = []
  let rest = text
  for (const a of shot.answers || []) {           // { after: the prompt, text: what was typed }
    const j = rest.indexOf(a.after)
    const k = rest.indexOf(a.text + '\r\n', j + a.after.length)   // the echo of the answer, after the prompt
    pieces.push({ out: rest.slice(0, k) }, { answer: a.text })
    rest = rest.slice(k + a.text.length)
  }
  pieces.push({ out: rest })
  for (const p of pieces) {
    if (p.answer !== undefined) { t += 0.6; type(p.answer, 18); t += 0.3; continue }
    for (const line of p.out.split(/(?<=\r\n)/)) { ev.push({ t, kind: 'write', data: line }); t += 0.018 }
  }
  if (!/\r\n$/.test(text)) ev.push({ t, kind: 'write', data: '\r\n' })
  ev.push({ t, kind: 'write', data: PROMPT })
  return { ev, length: t + shot.hold }
}

let seed = 7
function pseudo() { seed = (seed * 16807) % 2147483647; return seed / 2147483647 }

const PAGE = `<!doctype html><html><head><meta charset="utf-8">
<link rel="stylesheet" href="file://${xtermDir}/css/xterm.css">
<script src="file://${xtermDir}/lib/xterm.js"></script>
<style>
  :root { --bg: #0b0d11; --term: #16181d; --edge: #2c313b; --cyan: #3fd0e0; --yellow: #f5c84c; --dim: #8b93a1; --fg: #e6e8eb; }
  html, body { margin: 0; height: 100%; background: radial-gradient(ellipse at 50% 30%, #151a22 0%, var(--bg) 70%); overflow: hidden;
    font-family: Menlo, 'SF Mono', monospace; color: var(--fg); }
  #caption { position: absolute; top: 16px; left: 0; right: 0; text-align: center; transition: opacity .3s; }
  #caption .big { font-size: 32px; font-weight: 700; color: var(--fg); letter-spacing: -0.5px; }
  #caption .big::before { content: '› '; color: var(--cyan); }
  #caption .sub { margin-top: 8px; font-size: 17px; color: var(--dim); }
  #window { position: absolute; left: 50%; top: 106px; transform: translateX(-50%); background: var(--term);
    border: 1.5px solid var(--edge); border-radius: 12px; box-shadow: 0 24px 60px rgba(0,0,0,.55); overflow: hidden; }
  #bar { height: 30px; display: flex; align-items: center; gap: 8px; padding: 0 14px; border-bottom: 1px solid #22262e; }
  #bar i { width: 11px; height: 11px; border-radius: 50%; background: #3a3f4b; display: block; }
  #bar span { margin-left: auto; margin-right: auto; font-size: 12px; color: var(--dim); transform: translateX(-28px); }
  #term { padding: 10px 14px 12px; }
  .xterm-viewport, .xterm .scrollbar, .xterm .xterm-scrollable-element > .scrollbar { display: none !important; }
  .xterm .xterm-screen, .xterm-scrollable-element { background: transparent !important; box-shadow: none !important; }
  .card { position: absolute; inset: 0; display: none; flex-direction: column; align-items: center; justify-content: center; gap: 18px; background: inherit; }
  .card svg { width: 150px; height: 150px; }
  .card .name { font-size: 64px; font-weight: 700; letter-spacing: -1px; }
  .card .pitch { font-size: 22px; color: var(--dim); }
  .card .pitch b { color: var(--cyan); font-weight: 400; }
  .card .try { font-size: 20px; margin-top: 10px; }
  .card .try span { color: var(--cyan); }
</style></head><body>
<div id="caption"><div class="big"></div><div class="sub"></div></div>
<div id="window"><div id="bar"><i></i><i></i><i></i><span>~ — zsh</span></div><div id="term"></div></div>
<div class="card" id="title">${logo}<div class="name">lrn</div>
  <div class="pitch">say what you want to do · get the terminal command · learn it</div></div>
<div class="card" id="end">${logo}<div class="name">learn-cli</div>
  <div class="pitch">plain words in, <b>terminal commands</b> out</div>
  <div class="try">bash + awk, ai-optional &nbsp;·&nbsp; <span>lrn help</span></div></div>
<script>
  const term = new Terminal({ cols: 80, rows: 26, fontFamily: "Menlo, 'Apple Color Emoji', monospace", fontSize: 16, lineHeight: 1.1,
    cursorBlink: false, cursorStyle: 'block', allowTransparency: false, scrollback: 0,
    theme: { background: '#16181d', foreground: '#e6e8eb', cursor: '#e6e8eb', cursorAccent: '#16181d',
      black: '#16181d', brightBlack: '#5c6370', red: '#f07178', green: '#5fd38d', yellow: '#f5c84c', blue: '#61afef',
      magenta: '#c678dd', cyan: '#3fd0e0', white: '#e6e8eb', brightGreen: '#5fd38d', brightYellow: '#f5c84c',
      brightCyan: '#3fd0e0', brightWhite: '#ffffff' } })
  term.open(document.getElementById('term'))
  term.focus()                       // a focused terminal draws a solid cursor
  window.write = d => new Promise(r => term.write(d, r))
  window.reset = () => { term.reset(); document.querySelectorAll('.card').forEach(c => c.style.display = 'none') }
  window.caption = (big, sub) => { document.querySelector('#caption .big').textContent = big; document.querySelector('#caption .sub').textContent = sub }
  window.card = id => { document.getElementById(id).style.display = 'flex' }
  window.settle = () => new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)))
</script></body></html>`

;(async () => {
  const only = process.argv[2]
  const browser = await chromium.launch({ channel: 'chromium' })   // full Chromium: it has the emoji font
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 }, deviceScaleFactor: 1.5, colorScheme: 'dark' })
  const pagePath = path.join(OUT, 'page.html')
  fs.writeFileSync(pagePath, PAGE)
  await page.goto('file://' + pagePath)
  await page.evaluate(() => document.fonts.ready)
  for (const shot of SHOTS) {
    if (only && shot.name !== only) continue
    const { ev, length } = timeline(shot)
    const dir = path.join(FRAMES, shot.name)
    fs.rmSync(dir, { recursive: true, force: true })
    fs.mkdirSync(dir, { recursive: true })
    await page.evaluate(() => window.reset())
    let next = 0
    const frames = Math.round(length * FPS)
    for (let f = 0; f < frames; f++) {
      const t = f / FPS
      while (next < ev.length && ev[next].t <= t) {
        const e = ev[next++]
        if (e.kind === 'write') await page.evaluate(d => window.write(d), e.data)
        else if (e.kind === 'caption') await page.evaluate(([b, s]) => window.caption(b, s), [e.title, e.sub])
        else if (e.kind === 'card') await page.evaluate(id => window.card(id), e.card)
      }
      await page.evaluate(() => window.settle())
      await page.screenshot({ path: path.join(dir, String(f + 1).padStart(5, '0') + '.png') })
    }
    console.log(`${shot.name}: ${frames} frames (${length.toFixed(1)} s)`)
  }
  await browser.close()
})()
