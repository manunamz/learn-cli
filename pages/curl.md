# curl

> Send and receive data over the network, usually web (HTTP) requests.

- Download a file, keeping its name:

`curl -O {{https://example.com/file.zip}}`

- Download a file and save it under a new name, following redirects:

`curl -L -o {{path/to/file}} {{https://example.com/file}}`

- Show only the response headers:

`curl -I {{https://example.com}}`

- Send JSON in a POST request:

`curl -X POST -H "Content-Type: application/json" -d '{{json_data}}' {{https://example.com/api}}`
