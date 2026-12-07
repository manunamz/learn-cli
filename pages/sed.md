# sed

> Edit text as it streams by: find and replace, delete lines, and more.

- Replace text in each line and print the result:

`sed 's/{{old}}/{{new}}/g' {{path/to/file}}`

- Replace text in a file in place (macOS):

`sed -i '' 's/{{old}}/{{new}}/g' {{path/to/file}}`

- Replace text in a file in place (Linux):

`sed -i 's/{{old}}/{{new}}/g' {{path/to/file}}`

- Delete lines that match a pattern:

`sed '/{{pattern}}/d' {{path/to/file}}`
