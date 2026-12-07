# tar

> Pack files into an archive (.tar), optionally compressed (.tar.gz), or unpack one.

- Extract a .tar or .tar.gz archive into the current directory:

`tar -xzf {{path/to/archive.tar.gz}}`

- Extract an archive into a given directory:

`tar -xzf {{path/to/archive.tar.gz}} -C {{path/to/directory}}`

- Create a compressed archive from a directory:

`tar -czf {{path/to/archive.tar.gz}} {{path/to/directory}}`

- List what is inside an archive without extracting it:

`tar -tzf {{path/to/archive.tar.gz}}`
