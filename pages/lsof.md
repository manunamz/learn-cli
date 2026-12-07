# lsof

> List open files, including network ports, and which programs have them open.

- See which program is using a network port:

`lsof -i :{{port}}`

- See which programs have a file open:

`lsof {{path/to/file}}`
