# Docker and the services beside it

This rule-set starts again the background services that
`~/AGENT-tools/tools/free-memory.sh` stops to free RAM: Docker (with
containerd, which it runs on), MariaDB, and Apache. A docker command, a
Laravel test, or a local site fails while they are down, and the error names
no stopped service (`Cannot connect to the Docker daemon`, `Connection
refused`).

- Before a docker command, check that the daemon runs with `docker info >
  /dev/null 2>&1`; a non-zero exit with the message above means it is down.
  Check the other services with `systemctl is-active <unit>`.
- Start only the services the task needs, and only when the prompt history
  does not ask to keep them stopped. Each start needs root:

      # Docker: containerd first, since dockerd runs on top of it; the socket
      # then starts dockerd again on demand.
      sudo systemctl start containerd.service
      sudo systemctl start docker.socket docker.service

      # MariaDB (its socket too, which `free-memory.sh` stops as well).
      sudo systemctl start mariadb.socket mariadb.service

      # Apache.
      sudo systemctl start apache2.service

- Check each start the same way, `systemctl is-active <unit>` printing
  `active` for every unit above that was started, and for Docker
  `docker info` exiting with 0. A unit that stays `failed` shows its reason
  in `journalctl -u <unit> -n 50 --no-pager`.
- Start, never `enable` or `unmask`: the units stay enabled across a stop,
  and `free-memory.sh` only stops them for the running boot; hence a reboot
  starts them on its own.
- A run without a terminal (a detached job, an agent's shell) has no way to
  ask for the sudo password; there `sudo -S` reads it from a pipe
  (`printf '%s\n' "$password" | sudo -S systemctl start <unit>`), with a
  password the user gave in the session. Never write it into a file.
