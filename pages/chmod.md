# chmod

> Change who may read, write or run a file.

- Make a script executable:

`chmod +x {{path/to/script}}`

- Let only the owner read and write a file:

`chmod 600 {{path/to/file}}`

- Change permissions on a directory and everything in it:

`chmod -R {{u+rwX}} {{path/to/directory}}`
