# lib/: the parts lrn is made of

`bin/lrn` loads the `.sh` files in this folder (bash) and runs the `.awk` files (awk) to do the heavy lifting. Each file starts with a comment saying what it does.

Want the story instead of a list? Read the [tour](../TOUR.md).

## Reading order

If you read just a few files, read them in this order. Each one builds on the one before.

| # | file | what it does | lines |
|---|---|---|---|
| 1 | `common.sh` | small helpers everyone uses: colors, settings, error messages | 132 |
| 2 | `text.awk` | turns sentences into search words: drops "the", trims "searching" → "search", adds synonyms | 152 |
| 3 | `index-tldr.awk` | flattens example pages (`pages/*.md`, tldr) into one searchable line per example | 72 |
| 4 | `search.awk` | scores every example against your words and prints the best ones | 142 |
| 5 | `render.awk` | fills in the blanks: `{{path/to/file}}` → `<path/to/file>` or your own value | 55 |
| 6 | `man.awk` | reads a man page and pulls out each flag and its description | 45 |
| 7 | `flags.awk` | explains the flags in an answer, and suggests related ones | 95 |
| 8 | `answer.sh` | puts an answer together and prints it (or turns it into JSON) | 246 |

## The rest

| file | what it does |
|---|---|
| `index.sh` | downloads the tldr pages, lists your installed commands, keeps the indexes fresh |
| `index-local.awk` | sorts every installed command into a menu ("Files & folders", …) |
| `llm.sh` | writes the prompt and asks Claude (via `curl`) or your own AI tool |
| `menus.sh` | the help screen, `lrn list`, `lrn browse`, and "did you mean …?" |
| `setup.sh` | the questions `lrn setup` asks you |
| `personal.sh` | this project's tools (node_modules, .venv, vendor), and your aliases and functions, which it gets by asking your shell |
| `personal.awk` | turns those into index lines; reads alias and function definitions (and the comment above each) out of the files your shell loaded |
| `fit.awk` | wraps every screen to your terminal's width, keeping columns lined up and commands runnable |
| `man-name.awk` | reads a command's one-line description straight from its man page file |
| `drill.sh` | `lrn drill`: the quiz, spacing out reviews, adding what you look up |
| `drill.awk` | reads and edits DRILL.md, and decides if two commands are "the same" |

## Why some code looks old-fashioned

Everything here runs on the **bash 3.2** and **awk** that every Mac ships with, so nobody has to install anything first. That rules out some newer conveniences. For example, bash 3.2 has no dictionaries, and the Mac's awk has no `gensub`. When code looks roundabout, there's usually a comment saying why.

## Trying a part on its own

Every `.awk` file can run by itself, which is a great way to learn what it does. Load `text.awk` first when a file uses its helpers:

```sh
awk -f lib/text.awk -f lib/search.awk -v goal="show hidden files" ~/.local/share/lrn/seed.tsv
```

The [tour](../TOUR.md) has a "Try it" command for every file.
