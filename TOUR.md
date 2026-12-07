# A tour of lrn's insides

lrn is about 1,500 lines of **bash** and **awk**, two of the oldest tools in the terminal. Nothing about it is magic. It's built from the same commands it teaches, so learning how it works *is* learning the terminal.

This tour follows one question from the moment you press Enter to the answer on your screen:

```
lrn extract a tar.gz file
```

Each stop has a **🧪 Try it** box. Paste those lines into your terminal and watch that piece work on its own. Run them from inside the `learn-cli` folder:

```sh
cd ~/projects/manunamz/learn-cli     # or wherever you put it
```

Some words might be new; the [glossary](#glossary) at the bottom has them all.

---

## The map

```
 you type words
      │
      ▼
 bin/lrn ─────────────── reads your words and options, decides what to do
      │
      ▼
 lib/search.awk ──────── finds the best-matching examples (uses lib/text.awk)
      │                    in three lists made by lib/index.sh:
      │                      • tldr.tsv   examples from the tldr project
      │                      • seed.tsv   lrn's own beginner examples (pages/)
      │                      • local.tsv  every command installed on your machine
      ▼
 lib/render.awk ──────── fills in the blanks: {{path/to/file}} → <path/to/file>
      │
      ▼
 lib/man.awk + flags.awk  explains each flag using your own man pages
      │
      ▼
 lib/answer.sh ───────── prints it all nicely (or as JSON)

 (in AI modes, lib/llm.sh also sends everything above to Claude or your own AI tool)
```

---

## Stop 1: your words arrive (`bin/lrn`)

When you type `lrn extract a tar.gz file`, your **shell** (zsh or bash) splits the line on spaces and hands lrn a list of **arguments**: `extract`, `a`, `tar.gz`, `file`. Inside a bash script they're called `$1`, `$2`, `$3`… and `$#` is how many there are.

> 🧪 **Try it.** Pretend to be the shell:
> ```sh
> set -- extract a tar.gz file --with tar
> echo "$# arguments. The first is $1, the fourth is $4, the sixth is $6"
> ```

`bin/lrn` walks through the arguments one by one with a `while` loop and a `case` statement. Anything starting with `--` is an option (like `--with tar`); everything else becomes part of your goal. Open `bin/lrn` and find the line `while [ $# -gt 0 ]; do`. That loop is the whole option parser. `shift` throws away the argument it just handled.

**Quotes matter.** `lrn 'find "TODO" here'` arrives as *one* argument, with the inner `"TODO"` still in it. That's how lrn knows TODO is a value you want filled in.

---

## Stop 2: where the examples come from (`lib/index.sh`, `lib/index-tldr.awk`)

lrn doesn't invent commands. It searches **examples written by people**. They come from two places:

- `pages/`: 22 short pages written for lrn, aimed at beginners. Open one: `cat pages/tar.md`
- the [tldr pages](https://github.com/tldr-pages/tldr), about 5,000 community-written pages. `lrn update` downloads them with one pipeline:
  ```sh
  curl -fsSL <github-url> | tar -xz …
  ```
  `curl` downloads the file and `|` (a **pipe**) streams it straight into `tar`, which unpacks it. Nothing is saved in between.

Markdown is nice to read but slow to search, so `index-tldr.awk` flattens every page into one **TSV** file: one example per line, with columns separated by tabs.

> 🧪 **Try it.** Turn a page into index lines, then keep just columns 2–4 with `cut`:
> ```sh
> awk -f lib/text.awk -f lib/index-tldr.awk pages/tar.md | cut -f2-4
> ```

**awk** reads its input one line at a time and runs your rules on each line. A rule like `/^- / { … }` means "for every line starting with `- `, do this". `index-tldr.awk` is just four of those rules.

---

## Stop 3: every command on your machine (`lib/index-local.awk`)

What about commands tldr has never heard of? lrn also lists **everything installed**. Two ingredients:

1. **`$PATH`** is the list of folders your shell searches for commands. Every program in them is a command you can run.
2. **`man -k .`** asks the manual's database for the one-line summary of every man page.

> 🧪 **Try it.**
> ```sh
> echo "$PATH" | tr ':' '\n'                # the folders, one per line
> man -k . 2>/dev/null | grep '^grep('      # one command's summary
> ```

`index-local.awk` joins the two and sorts each command into a menu ("Files & folders", "Network & web", …) by spotting words in its summary. That's what `lrn list` shows.

> 🧪 **Try it.** Count your commands per menu: column 7 is the menu, `sort | uniq -c` counts repeats.
> ```sh
> awk -F'\t' '$3 != "" { print $7 }' ~/.local/share/lrn/local.tsv | sort | uniq -c | sort -rn
> ```

---

## Stop 4: understanding your words (`lib/text.awk`)

Computers don't understand language, so lrn cheats in three small ways:

1. **Drop filler words.** "a", "the", "in", "for" are thrown away.
2. **Trim word endings** (called *stemming*). "searching", "searches" and "search" all become `search`, and "recursively" becomes `recur`. The trimming is crude, but the same rules run on your words *and* on the examples, so they still meet in the middle.
3. **Add synonyms.** If you say "folder", lrn also looks for "directory", since that's the word docs use. Synonyms count less than your actual words.

> 🧪 **Try it.** See what lrn really hears:
> ```sh
> awk -f lib/text.awk -f <(echo 'BEGIN { text_init(); print tokens("Searching recursively in the directories") }')
> ```
> (`<( … )` turns a command's output into a pretend file. Handy!)

---

## Stop 5: picking the best example (`lib/search.awk`)

Every example gets a score, and the highest one wins. The formula is **BM25**, the same idea classic search engines used. It boils down to three common-sense rules:

- **Rare words count more.** Lots of examples say "file", but few say "tar". Matching "tar" means much more.
- **Repeating a word helps less and less.** Saying "file" five times doesn't make an example five times better.
- **Short, focused descriptions win** over long ones that mention everything.

Then lrn adds a few nudges of its own:

| nudge | why |
|---|---|
| +5 if you *named* the command ("…with tar") | you clearly want it |
| +3 for everyday commands (`ls`, `grep`, `du`, …) | beginners should meet `du` before some exotic lookalike |
| +1.5 for lrn's own beginner pages | written for you |
| ×0.5 if it isn't installed | an answer you can't run isn't much help |

> 🧪 **Try it.** Run the search on its own and see the raw scores (first column):
> ```sh
> awk -f lib/text.awk -f lib/search.awk -v goal="extract a tar.gz file" -v top=5 \
>     ~/.local/share/lrn/{tldr,seed,local}.tsv | cut -f1,3,5
> ```
> Change the goal and watch the scores move. Try "show disk usage" or "keep my mac awake".

---

## Stop 6: filling in the blanks (`lib/render.awk`)

Examples are written with blanks: `tar -xzf {{path/to/archive.tar.gz}}`. `render.awk` fills them in:

- If you quoted something (`'photos.tar.gz'`), it goes in the blank.
- If you said "this folder" or "here", a directory blank becomes `.` (which means "the folder I'm in").
- Anything else becomes a visible `<placeholder>` for you to replace.

> 🧪 **Try it.**
> ```sh
> echo 'tar -xzf {{path/to/archive.tar.gz}}' | awk -f lib/render.awk -v goal="extract 'photos.tar.gz'"
> ```

---

## Stop 7: explaining the flags (`lib/man.awk`, `lib/flags.awk`)

Every command comes with a manual: `man tar`. Those pages are written for experts, but they're accurate, and they describe the exact version on *your* machine. lrn reads them for you:

1. `man grep` prints the manual, and `col -bx` strips out its bold and underline formatting codes.
2. `man.awk` finds the lines that start with a flag (`-r`, `--recursive`) and keeps each flag's description.
3. `flags.awk` looks up each flag in your command, including bundles: `-rn` is really `-r` plus `-n`.

> 🧪 **Try it.**
> ```sh
> man grep | col -bx | awk -f lib/man.awk | head -5
> man grep | col -bx | awk -f lib/man.awk | awk -f lib/text.awk -f lib/flags.awk -v mode=explain -v words="-rn"
> ```

The "also handy" section works the same way, but backwards: it searches the man page for flags whose descriptions match *your* words.

---

## Stop 8: asking an AI (`lib/llm.sh`), only in api/agent mode

Keyword matching has limits. "Convert my iPhone photos to jpg" needs actual understanding. In AI modes, lrn writes a **prompt**, a plain-text letter to the model containing:

- your goal and your system (macOS's `sed` differs from Linux's, for example),
- the examples the keyword search found,
- the relevant part of your local man page,

and asks for the answer back as **JSON**, a strict format programs can read reliably.

> 🧪 **Try it.** See the exact letter lrn would send. Nothing is sent:
> ```sh
> lrn extract a tar.gz file --show-prompt
> ```

Then `curl` posts it to Claude, or the prompt is piped (`|`) into whatever AI command you chose (`claude -p`, `llm`, …). `jq` reads the JSON reply. Your API key is passed with `curl -K -` (read from the pipe) instead of on the command line, because anything on a command line can be seen by other programs (try `ps aux`).

---

## Stop 9: the pretty printing (`lib/answer.sh`)

Every part of lrn talks to every other part in tiny tab-separated **records**:

```
R    tar -xzf <path/to/archive.tar.gz>    Extract a .tar or .tar.gz archive…
F    -x    Extract to disk from the archive.
F    -z    (x mode only) …
```

`R` is the answer, `F` a flag explanation, `A` another way, and so on. The printer turns them into the colored layout. Colors are just invisible codes your terminal understands:

> 🧪 **Try it.**
> ```sh
> printf '\033[1;36mbold cyan\033[0m back to normal\n'
> lrn extract a tar.gz file --json | jq -r .command      # the same records, as JSON
> ```

---

## Stop 10: making it stick (`lib/drill.sh`, `lib/drill.awk`)

`lrn drill` keeps your learning list in a plain markdown file, so you can read and edit it like any note. lrn's bookkeeping hides inside HTML comments, which markdown viewers don't show:

```
- `du -sh * | sort -h` — see which folders are biggest <!-- box=2 due=2026-12-04 -->
```

**Boxes** are the *Leitner system*, a way of using flashcards from the 1970s. Every card starts in box 0. A right answer moves it up a box, and higher boxes wait longer (1, 3, 7, 14 days). A wrong answer sends it back to box 0. Clear box 4 and it's mastered.

**Is your answer right?** Typing it exactly like lrn's version would be too strict, so `drill.awk` boils both commands down to a *skeleton*: which programs, which flags, ignoring file names and flag order. `du -hs .` and `du -sh *` have the same skeleton, `du -h -s`.

> 🧪 **Try it.**
> ```sh
> printf '%s\n' 'du -hs * | sort -h' 'du -sh * | sort -h' | awk -f lib/drill.awk -v mode=same
> printf '%s\n' 'grep -r x .'      'grep -rn x .'       | awk -f lib/drill.awk -v mode=same
> ```

**Dates without a calendar library.** awk on a Mac can't do date math, so bash asks `date` instead. Mac and Linux spell it differently, so lrn tries one and falls back to the other:
```sh
date -v+3d +%F 2>/dev/null || date -d "+3 days" +%F
```

---

## Things we got wrong along the way

Real bugs from building lrn. Every programmer hits ones like these:

- **The search took 7 seconds.** In awk, just *reading* `WEIGHT[x]` quietly creates `x` in the array. One innocent-looking check added thousands of entries, and every later loop got slower. The fix was to ask `(x in WEIGHT)` first. (`lib/search.awk`, look for "reading WEIGHT".)
- **`caffeinate` was filed under "Network".** The network rule looked for "ping", and "slee**ping**" contains "ping". Now words only match at the start of a word.
- **`lrn list ls` showed developer tools.** Same bug in a new place: "ls" is hiding in "too**ls**".
- **Old bash, new problems.** Macs ship bash 3.2 from 2007, which gets confused by a `case … )` inside `$( … )`. Some odd-looking code in lrn is there just to keep old bash happy.

---

## Your turn

Small changes you can make and test today:

1. **Add a synonym.** In `lib/text.awk`, find `syn["see"] = …` and add your own line, like `syn["tidy"] = "clean remove"`. Then compare the output of `lrn tidy up empty files` before and after.
2. **Write an example page.** Copy `pages/head.md` to `pages/yourcommand.md` and follow the same shape. The next `lrn` run picks it up. See [pages/README.md](pages/README.md).
3. **Add a familiar command.** The `CORE` list in `lib/search.awk` decides which commands get the everyday nudge.
4. **Run the tests** to check you didn't break anything: `bash test/run.sh`
5. **Watch it think.** Run any command with tracing on: `bash -x bin/lrn list ls 2>&1 | less`. Every line bash runs gets printed with a `+` in front.

---

## Glossary

| word | meaning |
|---|---|
| **terminal** | the window you type commands into |
| **shell** | the program inside the terminal that reads your commands (zsh on new Macs, often bash on Linux) |
| **command** | a program you run by name, like `ls` or `grep` |
| **argument** | a word you give a command: in `ls Documents`, `Documents` is the argument |
| **flag / option** | an argument that changes behavior, starting with `-` or `--`: `ls -a` |
| **pipe** `\|` | sends one command's output into the next command's input |
| **stdin / stdout** | a program's input and output streams; pipes connect one's stdout to the next one's stdin |
| **stderr** | a second output stream for messages and errors, so they don't mix with real output |
| **`$PATH`** | the list of folders the shell searches for commands |
| **man page** | a command's built-in manual: `man ls` (press `q` to leave) |
| **bash** | a shell, and also a programming language for scripts |
| **awk** | a small language for processing text line by line, from 1977 and still everywhere |
| **regex** | a pattern for matching text: `^-` means "starts with a dash" |
| **TSV** | "tab-separated values": a table stored as text, with columns split by tabs |
| **JSON** | a strict text format for data, e.g. `{"command": "ls -a"}` |
| **stemming** | trimming words to a common root: searching → search |
| **BM25** | a classic formula for ranking search results |
| **API / API key** | a way for programs to talk to a service, and the password that proves it's you |
