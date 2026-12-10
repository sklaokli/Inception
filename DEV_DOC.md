# Developer Documentation

This guide describes how to set up, build, manage and inspect the **Inception** infrastructure from scratch.

---

## 1. Environment Setup from Scratch

### Prerequisites

- Linux VM with **Docker Engine**, **Docker Compose v2**, **GNU Make**, **OpenSSL** and curl for testing.
- Internet access for package and WordPress downloads.
- Configure hostname mappings manually in the client hosts file:

```text
127.0.0.1 sklaokli.42.fr adminer.sklaokli.42.fr goaccess.sklaokli.42.fr popcat.sklaokli.42.fr
```

Use the evaluation VM's address if accessing it remotely.

### Configuration Files

```bash
cp srcs/.env.example srcs/.env
```

Review the following settings:

| Variable | Purpose |
| :--- | :--- |
| `DOMAIN_NAME` | Primary domain; bonus subdomains derive from this value. |
| `MYSQL_DATABASE`, `MYSQL_USER` | Application database and account. |
| `WP_TITLE` | WordPress site title. |
| `WP_ADMIN_USER`, `WP_ADMIN_EMAIL` | WordPress administrator identity; username must not contain admin or administrator. |
| `WP_USER`, `WP_USER_EMAIL` | Secondary author identity. |
| `FTP_USER` | FTP login (`ftpuser` in the current entrypoint). |

The Makefile exports `DATA_PATH` as `/home/$(USER)/data`. Compose derives the two persistent directories from it.

### Secrets

`make setup` checks the environment, generates missing secrets for a fresh installation and creates host data directories. The Makefile uses mode `0600` for generated secret files and `0700` when it creates the secret directory.

| Secret filename | Consumers |
| :--- | :--- |
| `db_root_password.txt` | MariaDB |
| `db_password.txt` | MariaDB, WordPress |
| `wp_admin_password.txt` | WordPress |
| `wp_user_password.txt` | WordPress |
| `wp_redis_password.txt` | Redis, WordPress |
| `ftp_password.txt` | FTP |

Secret files are mounted under `/run/secrets/` without the `.txt` extension. Pre-populate them before initial setup if needed. The Makefile refuses missing secrets when persistent data directories already exist to prevent mismatched credentials.

Do not commit `srcs/.env` or the secret files. Keep `srcs/.env.example` and `secrets/.gitkeep` tracked.

---

## 2. Building and Launching the Project

The root [Makefile](Makefile) wraps:

```bash
docker compose -p inception --env-file ./srcs/.env -f ./srcs/docker-compose.yml
```

```bash
make setup
make build
make up
```

Alternatively, `make` performs the build and startup in sequence. Each service has its own Dockerfile under `srcs/requirements/`; bonus services live under `bonus/`. Images are tagged `<service>:inception`.

Validate configuration and scripts:

```bash
docker compose --env-file srcs/.env -f srcs/docker-compose.yml config --quiet
find srcs/requirements -type f -name '*.sh' -exec sh -n {} \;
find srcs/requirements -type f -name '*.sh' -exec shellcheck -s sh {} +
```

ShellCheck and shfmt are optional developer tools, not runtime dependencies.

### Service Lifecycle

- **MariaDB:** Initializes system tables when needed, configures the database and application account using a temporary local server, shuts down that server and starts the normal daemon. Initialization state prevents incomplete setup from being mistaken for a finished installation.
- **WordPress:** Downloads core files when missing, writes configuration, waits for an authenticated database query to succeed, installs WordPress and creates the secondary author when necessary, configures Redis, then starts PHP-FPM.
- **NGINX:** Configures virtual hosts, generates a certificate with subject alternative names, checks the configuration and runs in the foreground.
- **Redis:** Loads its secret and starts a password-protected in-memory cache.
- **Adminer:** Uses PHP's built-in server for the bundled Adminer application.
- **GoAccess:** Waits for the shared NGINX access log and generates a live HTML report with WebSocket updates.
- **Static:** Serves the Popcat website with Python's HTTP server.
- **FTP:** Loads its login secret, creates the local authentication account and starts vsftpd. Authenticated sessions map to `www-data` for compatible file ownership.

The current Compose file uses startup ordering rather than healthchecks. Readiness waits in WordPress, MariaDB and GoAccess are bounded. During a fresh installation, NGINX may temporarily return 403 or 502 until PHP-FPM is ready.

---

## 3. Managing Containers and Networking

### Makefile Targets

| Command | Purpose |
| :--- | :--- |
| `make help` | List targets. |
| `make status` | Inspect container states. |
| `make logs` | Last 50 log lines per service. |
| `make logs-<service>` | Last 50 lines for one service. |
| `make sh-<service>` | Open Bash in a container. |
| `make info` | Service addresses only. |
| `make credentials` | Display secrets privately. |
| `make cache-flush` | Flush WordPress object cache. |
| `make stop` / `make start` | Stop / start existing containers. |
| `make down` | Remove containers and network without deleting volumes. |
| `make clean` | Remove containers and project images. |
| `make sandbox` | Disposable Debian container. |

Per-service targets support `nginx`, `mariadb`, `wordpress`, `redis`, `adminer`, `goaccess`, `static` and `ftp`.

### Network Exposure

| Service | Internal port | Host exposure |
| :--- | :--- | :--- |
| NGINX | 443 | 443 |
| WordPress | 9000 | None |
| MariaDB | 3306 | None |
| Redis | 6379 | None |
| Adminer | 8080 | None |
| GoAccess | 8081 | None |
| Static | 8082 | None |
| FTP | 21, 21100–21110 | Loopback only |

All containers join the `inception` bridge network. NGINX uses service-name routing for FastCGI and reverse proxy connections. GoAccess reads shared logs and exposes its WebSocket through the HTTPS virtual host.

### Inspection

```bash
docker network inspect inception
docker volume ls
docker volume inspect inception_mariadb_data inception_wordpress_data
docker ps --format 'table {{.Names}}\t{{.Ports}}'
docker exec nginx nginx -t
docker top wordpress
docker top mariadb
```

---

## 4. Data Storage and Persistence

| Named volume | Host storage | Mounts |
| :--- | :--- | :--- |
| `inception_mariadb_data` | `/home/<login>/data/mariadb` | MariaDB: `/var/lib/mysql` (RW) |
| `inception_wordpress_data` | `/home/<login>/data/wordpress` | WordPress and FTP: `/var/www/html` (RW); NGINX: same path (RO) |
| `inception_nginx_logs` | Docker-managed storage | NGINX writes logs; GoAccess reads them. |
| `inception_goaccess_html` | Docker-managed storage | GoAccess writes HTML; NGINX reads it. |

The database and website volumes use the local driver with bind options and `nocopy: true` on the relevant service mounts. Redis is a regenerable cache rather than persistent application storage.

### Persistence and Reset

`make down` and `make stop` preserve data. Automatic container recovery uses `restart: unless-stopped`.

**Destructive operations:** `make fclean` removes project containers, images, volumes, designated host data directories and generated secrets. `make re` performs that reset and rebuilds. Back up any required data before either command.

---

## 5. Validation and Troubleshooting

### Functional Checks

```bash
make status
docker exec wordpress wp core is-installed --allow-root
docker exec wordpress wp user list --allow-root
docker exec wordpress wp db check --allow-root
docker exec wordpress wp redis status --allow-root
docker exec nginx nginx -t
curl -ksS -o /dev/null -w 'HTTP %{http_code}\n' https://sklaokli.42.fr
curl --user ftpuser ftp://127.0.0.1/
```

Use `make credentials` privately to retrieve the FTP password. Do not paste full credentials, configuration files containing secrets or sensitive logs into issue reports.

The FTP upload test should create a disposable file, verify it in the WordPress container and remove it. Verify anonymous/invalid logins are rejected and the user cannot escape its chroot.

### Troubleshooting

| Symptom | Action |
| :--- | :--- |
| 403 or 502 during initial setup | Inspect `make logs-wordpress`; wait for initialization and PHP-FPM startup. |
| Database unavailable | Inspect `make logs-mariadb`, verify database/user settings and that secret files match the initialized database. |
| Redis not connected | Inspect Redis and WordPress logs and run `wp redis status`. |
| GoAccess blank or not updating | Check NGINX logs, GoAccess logs and the browser WebSocket connection. |
| FTP listing fails | Check `make logs-ftp`, credentials and localhost/passive port access. |
| Certificate warning | Verify the expected self-signed certificate and hostname; do not ignore unrelated certificate warnings. |
| Windows cannot access a working WSL service | Check Windows hosts resolution, port forwarding and the local WSL Docker workaround if applicable. |

The optional `wsl-docker-fix` workaround is specific to the development machine and not part of the project or required on a normal Linux VM. It may need reapplying after Docker or WSL restarts.

### Verification Status

Functional tests have confirmed all eight services, TLS 1.2/1.3 access, rejection of legacy TLS and port 80, database table integrity, Redis connectivity, WordPress persistence and automatic restart recovery, and FTP listing/upload/download/deletion across the shared volume. A full reset was tested before the FTP addition; repeat a clean install of the final eight-service stack only when data loss is acceptable. Final FTP negative-access checks and evaluation VM testing remain to be confirmed.
