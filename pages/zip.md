# zip

> Pack files and folders into a .zip file (the kind every computer can open).

- Zip a folder, with everything inside it:

`zip -r {{archive.zip}} {{path/to/folder}}`

- Zip a few files:

`zip {{archive.zip}} {{file1}} {{file2}}`

- Zip a folder, leaving out macOS's hidden .DS_Store files:

`zip -r {{archive.zip}} {{path/to/folder}} -x '*.DS_Store'`

- Unzip it again:

`unzip {{archive.zip}}`
