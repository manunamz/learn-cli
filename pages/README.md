# pages/: beginner examples

Each file here teaches one command, with a few examples written for people new to the terminal. lrn searches these alongside the [tldr pages](https://github.com/tldr-pages/tldr), and prefers these a little when both match.

## Write your own

1. Copy a short page to start from:
   ```sh
   cp pages/head.md pages/mycommand.md
   ```
   The file name must be the command's name, plus `.md`.
2. Edit it. The shape is strict, because lrn reads it line by line:

   ````markdown
   # mycommand

   > One sentence: what the command is for.

   - What this example does, in plain words, ending with a colon:

   `mycommand --some-flag {{path/to/file}}`
   ````

   - `#`: the command's name
   - `>`: a short summary (you can have more than one `>` line)
   - `-`: describes one example. **Use the words a beginner would type**; that's what gets matched.
   - `` ` ``: the command itself, in backticks, on its own line
   - `{{…}}`: a blank for the reader to fill in. Use `{{path/to/file}}` or `{{path/to/directory}}` for paths; lrn knows to fill those with `.` when someone says "this folder".
   - `{{[-r|--recursive]}}`: a flag with short and long spellings; lrn shows the short one, or the long one with `--long`.
3. Try it. lrn notices changed pages automatically:
   ```sh
   lrn mycommand                    # does your page show up?
   lrn <words from your example>    # does a plain question find it?
   ```

## Pages a tool ships

Some tools ship their own page in this format (intent's is `man/it.md`). Add it to your lrn with
`lrn add-page path/to/page.md`. It's kept in `~/.local/share/lrn/pages/` (named by its `#` line),
searched along with these, and wins over a bundled page of the same name. Delete the file to remove it.

## Tips

- Keep descriptions short and concrete: "Show the last lines of a file", not "Display trailing content".
- Mention the everyday words people use: "folder" *and* "directory", "delete" *and* "remove".
- If an example deletes or overwrites something, say so in the description.
- Check that each command really works on your computer. Mac and Linux versions of a command sometimes differ. When they do, write both, and end each description with `(macOS)` or `(Linux)`: lrn shows only the one for the computer it's on. `pages/sed.md` does this for `sed -i`.
