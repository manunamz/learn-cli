# systemd-inhibit

> Keep a Linux computer awake while a command runs (Linux's caffeinate).

- Keep the computer awake for an hour:

`systemd-inhibit sleep {{3600}}`

- Keep the computer awake until a command finishes:

`systemd-inhibit {{command}}`
