# <img src="logo/logo.svg" width="32" height="32" alt="" align="top"> learn-cli

[![underhood: model optional](https://underhood-badge.netlify.app/badges/model-optional.svg)](https://underhood-badge.netlify.app)

[![Demo: lrn turns "find files bigger than 100mb" into a find command with its flags explained, lrn setup offers offline search, the Claude API or your own AI agent (agent is picked), teaches grep with --with, answers a typo with "Did you mean lrn grep?", lists every command on the computer in groups, adds a twice-looked-up command to the drill list, then quizzes on it. All output is real lrn output, played back in a terminal.](media/demo.webp)](media/demo.mp4)

**Say what you want to do. Get the terminal command, and learn what each part means.**

```
$ lrn search file content in this directory for a given substring --with grep

  $ grep -rn "<search_pattern>" .
    Search every file in a directory (and its subdirectories), showing line numbers
    ↑ swap the <yellow parts> for your own values

  what the flags mean
    -r  Recursively search subdirectories listed.
    -n  Each output line is preceded by its relative line number in the file, starting at line 1.

  other ways
    $ grep -rI "<search_pattern>" .
      Search for a pattern in all files recursively in a directory, ignoring binary files
```

lrn (short for *learn*) never runs anything for you. It shows you the command and explains it, and you decide what to do with it.

**New to the terminal?** You're who this is for. Words like *flag*, *pipe* and *PATH* are explained in the [glossary](TOUR.md#glossary).

---

## Install it

You need a Mac or a Linux computer. Everything lrn needs comes built in (bash, awk and the manual pages), except `jq` for the optional AI features. lrn is tested on macOS; on Linux it should work too, and if something looks off there, please open an issue.

1. **Open a terminal.** On a Mac, press ⌘ Space, type `Terminal`, and press Enter. On most Linux desktops, press Ctrl+Alt+T.
2. **Download lrn** into a folder of your choice. `git clone` copies it from GitHub, and `cd` ("change directory") goes into it:
   ```sh
   git clone https://github.com/manunamz/learn-cli.git
   cd learn-cli
   ```
   No `git`? Use the green **Code → Download ZIP** button on GitHub instead, unzip it, and `cd` into the folder.
3. **Install:**
   ```sh
   make install
   ```
   This puts a shortcut to lrn in `~/.local/bin`, a folder your terminal searches for commands. The shortcut points back to this folder, so keep it where it is. (No `make`? This does the same: `mkdir -p ~/.local/bin && ln -sf "$PWD/bin/lrn" ~/.local/bin/lrn`.)
4. **Say hello:**
   ```sh
   lrn
   ```
   The first time, lrn asks a few setup questions. If you're unsure, press Enter to accept the default.

**"command not found: lrn"?** Your terminal isn't searching `~/.local/bin` yet. Run the line for your shell once (`echo $SHELL` tells you which you have), then open a new terminal window:
```sh
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc      # zsh: a Mac's usual shell
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc     # bash: most Linux computers
fish_add_path ~/.local/bin                                   # fish
```

**To update:** `git pull` in the learn-cli folder. **To uninstall:** `make uninstall`. Your settings live in `~/.config/lrn` and the downloaded examples in `~/.local/share/lrn`; delete those folders too if you want everything gone.

---

## Your first five minutes

Type these and see what happens:

```sh
lrn find big files in this folder           # just describe what you want
lrn show hidden files
lrn 'replace "cat" with "dog" in notes.txt' # words in "quotes" fill in the blanks
lrn how big is this folder using du         # "using …" picks the command
lrn tar                                     # what is tar? examples, please
lrn list                                    # every command on your computer, in groups
lrn list network                            # just one group
lrn browse                                  # pick from menus instead of typing
lrn drill                                   # a quick quiz on what you're learning
```

Made a typo? lrn guesses what you meant: `lrn gerp` → *Did you mean lrn grep?*

Stuck? `lrn help`, or help on one part: `lrn help drill`, `lrn help list`, `lrn help config`. lrn never just quits on you: if something can't work (no internet, no keyboard, a command that doesn't exist), it says why and offers the next best thing.

### Options

| option | what it does |
|---|---|
| `--with grep` | use this particular command |
| `--copy` | copy the answer to your clipboard, ready to paste |
| `--long` | spell flags out: `--recursive` instead of `-r` |
| `--top 5` | show more alternatives |
| `--listen` | say it out loud instead of typing (see [Voice](#voice)) |
| `--mode api` | ask an AI just this once (see [Modes](#three-ways-to-answer)) |
| `--json` | machine-readable output, for scripts and AI agents |
| `--show-prompt` | see exactly what an AI would be asked (nothing is sent) |
| `--do "…"` | give your goal as one quoted string |

---

## Three ways to answer

Pick one during setup, or change it any time with `lrn setup`.

| mode | how it works | good | costs |
|---|---|---|---|
| **fuzzy** (default) | matches your words against example docs and your computer's own manuals | offline, private, instant | can miss unusual requests |
| **api** | asks Claude, sending along the examples and manual pages it found | handles anything you can describe | needs an [API key](https://console.anthropic.com); pay per use |
| **agent** | asks an AI tool you already have, like `claude -p`, `llm` or `ollama run llama3` | uses what you've set up | depends on the tool |

If an AI mode fails (no internet, no key), lrn says so and falls back to fuzzy.

Your API key is saved in `~/.config/lrn/config`, readable only by you. Or skip saving it and set `ANTHROPIC_API_KEY` in your environment instead.

AI agents can use lrn too: `lrn <goal> --json` returns the command, the flag meanings and alternatives as JSON.

---

## Drill: make it stick

Looking a command up is the first step; remembering it is the goal. `lrn drill` keeps a short list of about 10 commands you're learning and quizzes you on them, a few minutes at a time.

```sh
lrn drill              # quiz me on what's due: you see the description, you type the command
lrn drill list         # my list, with progress ●●○○○
lrn drill add          # add the answer lrn just showed me
lrn drill done 3       # I've got #3, archive it
lrn drill edit         # it's a plain markdown file, so edit it however you like
```

**How a command gets on the list:** you add it, or you look the same thing up twice and lrn adds it for you. (Not answers lrn had to piece together from a manual: those are guesses, so add them yourself if they turn out right.) When the list is full, new ones wait in an "Up next" section.

**How it comes off:** each right answer makes lrn wait longer before asking again (1 day, 3, 7, then 14). Get it right after the 14-day wait and it's mastered: it moves to `DRILL-archive.md`, and the next one moves up. Miss one and that card starts over. (This is called *spaced repetition*. It's how flashcard apps beat forgetting.) Or just say `lrn drill done 3` when you feel you've got it.

**Optional:** `lrn config drill_history on` lets lrn read your shell history (on your computer only), so *really using* a command counts as a review. Use one from memory on roughly the quiz schedule, and it graduates without ever being quizzed.

- It reads the history of the shell your terminal runs (zsh on a new Mac, usually bash on Linux, or fish) from that shell's usual file. To pick another: `lrn config drill_shell bash`, or point at an exact file with `lrn config drill_history_file ~/path`.
- zsh and bash normally save history only when a terminal window closes, so drill catches up after you close one. When you turn this on, lrn shows the one line that makes your shell save right away, explains how to add it yourself, and offers to add it for you (the answer defaults to no).

The list lives at `~/.config/lrn/DRILL.md` (`lrn drill path` prints it). Change the size with `lrn config drill_size 15`, or turn off auto-adding with `lrn config drill_auto off`.

---

## Voice

`lrn --listen` records until you pause, turns your speech into text on your own computer, and answers.

It needs two free tools, `sox` (records audio) and `whisper-cpp` (understands speech):

```sh
brew install sox whisper-cpp     # on a Mac, with Homebrew: https://brew.sh
lrn setup                        # say yes to voice; it downloads a ~140 MB speech model
```

On Linux, install `sox` with your package manager (`sudo apt install sox`) and build [whisper.cpp](https://github.com/ggml-org/whisper.cpp), which gives you `whisper-cli`.

Prefer a different speech tool? Any command that prints what you said will work:
```sh
lrn config voice_command 'my-dictation-tool --once'
```

---

## Commands that are yours

lrn also knows two kinds of commands that aren't installed system-wide:

- **This project's tools.** Inside a project folder, lrn finds the tools installed just for it: `node_modules/.bin` (eslint, vite, …), a Python `.venv` or `venv` (pytest, ruff, …), PHP's `vendor/bin`. `lrn eslint` describes the tool (from its package) and how to run it there (`npx eslint`). They show up first in `lrn list` as **This project**.
- **Your shortcuts.** Your aliases and functions (and fish abbreviations). `lrn gs` shows what your alias runs, where it's written, and what its flags mean. If an answer matches one of your aliases, lrn tells you: *you already have a shortcut for this: ll*. They're listed as **Your shortcuts**.

  Dotfiles load aliases in all sorts of ways (a loop over a folder, oh-my-zsh, a plugin manager), so rather than guess, lrn asks your shell. It starts the shell your terminal runs (zsh, bash or fish) once, in the background with no keyboard attached, the way opening a new terminal window does. It asks for the aliases, the functions, and every file the shell read. It asks again only when one of those files changes. Rather it didn't? `lrn config shortcuts files` makes lrn read just `~/.zshrc`, `~/.bashrc` and similar files without starting your shell, and `lrn config shortcuts off` turns this off.

---

## Keeping it fresh

**New commands are noticed on their own.** Install something (`brew install htop`) and the next time you run lrn it says `noticed 1 new command: htop` and knows about it. Each run checks whether any folder on your `$PATH` changed, which takes a few milliseconds, and rescans only what's different.

**Examples come from the internet, so that's your call.** If they're over two months old (or you've never downloaded them), lrn mentions it, at most once a week. Refresh everything any time with:

```sh
lrn update
```

---

## How does it work?

**Take the [tour](TOUR.md).** It follows one question through lrn's insides, with little commands to try at every stop. lrn is written in **bash** and **awk**, the languages of the terminal itself, so learning how lrn works is also learning the terminal.

### What's in this folder

```
learn-cli/
├── README.md          you are here
├── TOUR.md            how lrn works inside, step by step
├── LICENSE            MIT: use it, change it, share it
├── Makefile           `make install`, `make test`
├── logo/              the logo at the top of this page
├── media/             the demo video
├── demo/              how the demo video is made (see demo/README.md)
├── bin/
│   └── lrn            the command you run: reads your words, decides what to do
├── lib/               the parts lrn is made of (see lib/README.md)
├── pages/             beginner example pages, one per command (see pages/README.md)
├── scripts/
│   └── lrn-listen     records your voice and turns it into text
└── test/
    └── run.sh         checks that everything still works: `make test`
```

Your own settings and downloads are kept outside this folder:

- `~/.config/lrn/config`: your settings, as plain `key=value` lines. `lrn config` lists every setting with what it does; change one with `lrn config mode api`, undo with `lrn config mode default`.
- `~/.config/lrn/DRILL.md` and `DRILL-archive.md`: your drill list and the commands you've mastered.
- `~/.local/share/lrn/`: the search indexes, and saved copies of man-page flags so lookups are fast.

---

## Troubleshooting

| problem | fix |
|---|---|
| `command not found: lrn` | see [Install it](#install-it), step 4 |
| the answer is way off | try fewer, plainer words; name the tool with `--with`; or run `lrn update` for more examples |
| `lrn update` fails | check your internet connection; it downloads from github.com |
| "needs jq" | `brew install jq` (Mac), `sudo apt install jq` (Debian/Ubuntu), `sudo dnf install jq` (Fedora) or `sudo pacman -S jq` (Arch); lrn's message names the one for your computer |
| "isn't installed here" | the answer uses a command you don't have; install it, or ask again with `--with` and a command you do have |
| colors look weird | turn them off with `export NO_COLOR=1` (commands with examples get a `*` instead) |
| your aliases don't show up | lrn asks the shell your terminal runs; if you use a different one, say which: `lrn config drill_shell bash` |
| a command you know is missing from `lrn list` | it may have no description: `lrn list --all`. Or run `lrn update` to rescan everything |

Something else? Run the tests (`make test`), or watch exactly what lrn does with `bash -x bin/lrn <your words>`.

---

## Credits

Most examples come from the [tldr-pages](https://github.com/tldr-pages/tldr) project (CC BY 4.0), downloaded to your computer by `lrn update`. The beginner pages in `pages/` were written for lrn. Flag explanations come from the manual pages already on your computer.

## License

[MIT](LICENSE). The tldr examples lrn downloads are [CC BY 4.0](https://github.com/tldr-pages/tldr/blob/main/LICENSE.md).
