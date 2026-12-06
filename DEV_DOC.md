# Developer Documentation

This guide describes how to set up, build, manage, and inspect the **Inception** infrastructure from scratch.

---

## 1. Environment Setup from Scratch

### Prerequisites
- Linux host or VM with **Docker Engine**, **Docker Compose v2**, **GNU Make**, and **OpenSSL**.
- Hostname mapping in `/etc/hosts` so `<login>.42.fr` resolves locally:
  ```bash
  echo "127.0.0.1 sklaokli.42.fr" | sudo tee -a /etc/hosts
  ```

### Configuration Files (`srcs/.env`)
Create `srcs/.env` from the provided template:
```bash
cp srcs/.env.example srcs/.env
```
Required variables in `srcs/.env`:
- `DATA_PATH`: Host path for persistent volumes (`/home/<login>/data`).
- `DOMAIN_NAME`: Local domain name (`<login>.42.fr`).
- `MYSQL_DATABASE` / `MYSQL_USER`: MariaDB database name and application user.
- `WP_TITLE`, `WP_ADMIN_USER`, `WP_ADMIN_EMAIL`, `WP_USER`, `WP_USER_EMAIL`: WordPress site configuration. `WP_ADMIN_USER` must **not** contain `admin` or `administrator`.

> **Security Rule:** `srcs/.env` and `secrets/*.txt` are ignored in `.gitignore` and must never be committed to Git.

### Secrets (`secrets/`)
Running `make setup` automatically creates `secrets/` (mode `0700`) and generates 32-character alphanumeric secrets (mode `0600`) for any missing file:
- `secrets/db_root_password.txt`
- `secrets/db_password.txt`
- `secrets/wp_admin_password.txt`
- `secrets/wp_user_password.txt`

You may pre-populate any of these files before running `make` if you prefer specific passwords.

---

## 2. Building and Launching the Project

The root [Makefile](file:///home/sklaokli/sgoinfre/inception-scratch/Makefile) wraps `docker compose -p inception --env-file ./srcs/.env -f ./srcs/docker-compose.yml`:

- **Generate secrets, verify `srcs/.env`, and create host data directories:**
  ```bash
  make setup
  ```
- **Build custom Debian Bookworm (`debian:bookworm-slim`) images without starting containers:**
  ```bash
  make build
  ```
- **Build images and start all containers in detached mode:**
  ```bash
  make up    # same as: make
  ```
- **Clean up containers and project images:**
  ```bash
  make clean
  ```
- **Full teardown and rebuild from scratch:**
  ```bash
  make re
  ```

---

## 3. Managing Containers, Networks, and Volumes

### Makefile Targets
- `make help` — Lists all available Makefile targets.
- `make status` — Lists container states (`docker compose ... ps`).
- `make logs` / `make logs-<service>` — Shows the last 50 lines of logs (all services or `nginx`/`mariadb`/`wordpress`).
- `make sh-<service>` — Opens an interactive `bash` shell inside `nginx`, `mariadb`, or `wordpress`.
- `make info` — Prints site URLs and displays `secrets/*.txt` passwords.
- `make stop` / `make start` — Pauses and resumes containers.
- `make down` — Stops and removes containers and the `inception` bridge network.

### Direct Docker Commands
- **Open a shell inside a running container:**
  ```bash
  docker exec -it nginx sh
  docker exec -it wordpress sh
  docker exec -it mariadb sh
  ```
- **Inspect volumes and network:**
  ```bash
  docker volume ls
  docker volume inspect inception_mariadb_data inception_wordpress_data
  docker network inspect inception
  ```
- **Verify PID 1 processes (no wrapper loops or background daemons):**
  ```bash
  docker exec mariadb ps -eo pid,comm
  docker exec wordpress ps -eo pid,comm
  docker exec nginx ps -eo pid,comm
  ```

---

## 4. Data Storage and Persistence

Persistent data uses **Docker named volumes** (`inception_mariadb_data` and `inception_wordpress_data`) configured in [srcs/docker-compose.yml](file:///home/sklaokli/sgoinfre/inception-scratch/srcs/docker-compose.yml) with the `local` driver bound to `${DATA_PATH}` (`/home/<login>/data`):

| Named Volume | Host Storage Directory | Container Mount Point(s) | Contents |
| :--- | :--- | :--- | :--- |
| `inception_mariadb_data` | `/home/<login>/data/mariadb` | `mariadb:/var/lib/mysql` | MariaDB system tables and WordPress database files |
| `inception_wordpress_data` | `/home/<login>/data/wordpress` | `wordpress:/var/www/html`<br>`nginx:/var/www/html:ro` | WordPress core files, `wp-config.php`, themes, plugins, uploads |

### How Persistence Works Across Restarts
1. On initial startup, `mariadb` runs `mariadb-install-db` and `mariadbd --bootstrap` only if `/var/lib/mysql/${MYSQL_DATABASE}` does not exist yet, then executes `mariadbd` directly as PID 1.
2. `wordpress` waits for `mariadb:3306` using `mariadb-admin ping`, downloads WordPress, creates `wp-config.php`, installs the site, and creates the secondary user only when WordPress is not yet installed, then executes `php-fpm8.2 -F` as PID 1.
3. Stopping or removing containers (`make stop`, `make down`, or container crash restarts via `restart: unless-stopped`) preserves all database records and site files in `/home/<login>/data/`. Only `make fclean` deletes the named volumes, host data directories, and generated `secrets/*.txt`.
