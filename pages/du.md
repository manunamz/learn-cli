# du

> Show how much disk space files and directories use.

- Show the total size of a directory, in readable units:

`du -sh {{path/to/directory}}`

- Show the size of each folder in the current directory, sorted by size:

`du -sh * | sort -h`

- Show sizes one level deep:

`du -h -d 1 {{path/to/directory}}`
