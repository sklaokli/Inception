# User Documentation

This guide explains how an end user or administrator can operate, access, and verify the **Inception** stack.

---

## 1. Services Provided by the Stack

The infrastructure runs three isolated Docker containers connected on a private bridge network (`inception`):

| Service | Purpose | Exposure |
| :--- | :--- | :--- |
| **NGINX** | Reverse proxy and web server acting as the sole entrypoint over HTTPS (TLSv1.2 / TLSv1.3). | Host port `443` only |
| **WordPress + PHP-FPM** | Serves the WordPress application and processes PHP requests via FastCGI (`php-fpm8.2`). | Internal port `9000` |
| **MariaDB** | Relational database storing WordPress posts, users, and site settings. | Internal port `3306` |

---

## 2. Starting and Stopping the Project

Run all commands from the root directory of the repository:

- **Build and start all services in the background:**
  ```bash
  make
  # or
  make up
  ```
- **Pause running services (keeps containers and data intact):**
  ```bash
  make stop
  ```
- **Resume paused services:**
  ```bash
  make start
  ```
- **Stop and remove containers and the network (persistent data remains):**
  ```bash
  make down
  ```
- **Full reset (deletes containers, images, volumes, persistent host data, and generated secrets):**
  ```bash
  make fclean
  ```

---

## 3. Accessing the Website and Administration Panel

Ensure your local domain resolves to your host/VM by having `127.0.0.1 sklaokli.42.fr` (matching `DOMAIN_NAME` in `srcs/.env`) inside `/etc/hosts`.

- **Main Website:** `https://sklaokli.42.fr`
- **WordPress Administration Panel:** `https://sklaokli.42.fr/wp-admin` (or `https://sklaokli.42.fr/wp-login.php`)

> **Note:** Because the TLS certificate is self-signed, your browser will show a security warning on the first visit. Accept/proceed past the self-signed certificate warning to open the site.

---

## 4. Locating and Managing Credentials

Non-sensitive settings and confidential passwords are stored separately:

- **Non-sensitive configuration (`srcs/.env`):**
  Contains `DOMAIN_NAME`, `MYSQL_DATABASE`, `MYSQL_USER`, `WP_TITLE`, `WP_ADMIN_USER`, `WP_ADMIN_EMAIL`, `WP_USER`, and `WP_USER_EMAIL`.
- **Passwords (`secrets/`):**
  Mounted securely at runtime into `/run/secrets/` inside the containers:
  - `secrets/db_root_password.txt` — MariaDB `root` password
  - `secrets/db_password.txt` — MariaDB application user (`MYSQL_USER`) password
  - `secrets/wp_admin_password.txt` — WordPress administrator (`WP_ADMIN_USER`) password
  - `secrets/wp_user_password.txt` — Secondary WordPress author (`WP_USER`) password

### Rotating or Changing Credentials
- If `make setup` generated random passwords, run `make info` (or inspect `secrets/*.txt`, permissions `0600`) to get your login passwords.
- To set custom passwords before the first launch, edit the files in `secrets/` before running `make up`.
- Once WordPress and MariaDB have initialized their volumes, changing `secrets/*.txt` alone will not overwrite passwords already stored in the database; update them inside WordPress (`Users` -> `Profile` or `wp user update`) or MariaDB (`ALTER USER`), or run `make fclean && make up` for a clean re-initialization.

---

## 5. Checking That Services Are Running Correctly

- **Check container status:**
  ```bash
  make status
  ```
  All three containers (`nginx`, `wordpress`, `mariadb`) should show status `Up`.
- **Inspect recent service logs:**
  ```bash
  make logs
  ```
- **Test HTTPS & TLS protocol from the terminal:**
  ```bash
  curl -kI --tlsv1.2 https://sklaokli.42.fr
  ```
  Verify that TLSv1.0/1.1 are rejected (for example, `curl -kI --tlsv1.1 --tls-max 1.1 https://sklaokli.42.fr` fails the handshake).
- **Check MariaDB connectivity from inside the container:**
  ```bash
  docker exec -it mariadb mariadb -u root -p"$(cat secrets/db_root_password.txt)" -e "SHOW DATABASES;"
  ```
