# grep

> Search inside files for lines that match a pattern.

- Search for a word in one file:

`grep "{{search_pattern}}" {{path/to/file}}`

- Search every file in a directory (and its subdirectories), showing line numbers:

`grep {{[-rn|--recursive --line-number]}} "{{search_pattern}}" {{path/to/directory}}`

- Search ignoring upper/lower case:

`grep {{[-i|--ignore-case]}} "{{search_pattern}}" {{path/to/file}}`

- List only the names of files that contain a match:

`grep {{[-rl|--recursive --files-with-matches]}} "{{search_pattern}}" {{path/to/directory}}`

- Show lines that do not match:

`grep {{[-v|--invert-match]}} "{{search_pattern}}" {{path/to/file}}`

- Count matching lines:

`grep {{[-c|--count]}} "{{search_pattern}}" {{path/to/file}}`
