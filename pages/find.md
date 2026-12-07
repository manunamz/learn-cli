# find

> Look for files and directories by name, size, age or type.

- Find files by name in a directory and everything below it:

`find {{path/to/directory}} -name "{{*.txt}}"`

- Find files by name, ignoring case:

`find {{path/to/directory}} -iname "{{*report*}}"`

- Find files bigger than a size:

`find {{path/to/directory}} -type f -size +{{100M}}`

- Find files modified in the last few days:

`find {{path/to/directory}} -type f -mtime -{{7}}`

- Find only directories:

`find {{path/to/directory}} -type d -name "{{name}}"`

- Find empty files and delete them (check the list first without -delete!):

`find {{path/to/directory}} -type f -empty -delete`
