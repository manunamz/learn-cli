# ps

> Show the programs (processes) that are running.

- List all running processes:

`ps aux`

- Find a running process by name:

`ps aux | grep {{process_name}}`

- Show the processes using the most memory first (macOS):

`ps aux -m | head`

- Show the processes using the most memory first (Linux):

`ps aux --sort=-%mem | head`
