# User Documentation

This guide explains how an end user or administrator can operate, access and verify the **Inception** stack.

---

## 1. Services Provided by the Stack

Eight dedicated containers communicate over the `inception` bridge network.

| Service | Purpose |
| :--- | :--- |
| NGINX | Secure HTTPS access to the web applications. |
| WordPress | Website content, administration and publishing. |
| MariaDB | Stores WordPress posts, users and settings. |
| Redis | Accelerates database-backed WordPress operations using object caching. |
| Adminer | Browser-based database administration. |
| GoAccess | NGINX access statistics and live traffic dashboard. |
| Popcat | Interactive static bonus website. |
| FTP | Local file upload, download and management of WordPress files. |

---

## 2. Starting and Stopping the Project

Run commands from the repository root.

| Command | Action |
| :--- | :--- |
| `make` | Build and start all services. |
| `make up` | Start services in the background. |
| `make stop` | Stop running containers while retaining data. |
| `make start` | Start existing stopped containers. |
| `make down` | Stop and remove containers and the network; retain data. |
| `make status` | Show current container status. |
| `make info` | Show service addresses. |
| `make logs` | Show recent logs. |

A fresh installation can take longer because WordPress must download files, initialize its database and install the cache plugin.

**Warning:** `make fclean` and `make re` erase the persistent website and database files and generated secrets. Do not use either for ordinary restarts.

---

## 3. Accessing the Services

Make sure the client's hosts file maps the domain names to the appropriate host or VM address. For local access:

```text
127.0.0.1 sklaokli.42.fr adminer.sklaokli.42.fr goaccess.sklaokli.42.fr popcat.sklaokli.42.fr
```

| Service | Address |
| :--- | :--- |
| WordPress | https://sklaokli.42.fr |
| WordPress admin | https://sklaokli.42.fr/wp-admin/ |
| Adminer | https://adminer.sklaokli.42.fr |
| GoAccess | https://goaccess.sklaokli.42.fr |
| Popcat | https://popcat.sklaokli.42.fr |
| FTP | ftp://127.0.0.1:21 |

NGINX uses a self-signed certificate for this development environment. Verify the expected hostname and certificate before proceeding through a browser warning.

### WordPress

Sign in using the administrator account from `make credentials` to manage the site, or use the secondary author account to create and manage its own posts.

### Adminer

Choose MySQL as the database system. Enter `mariadb` as the server, the application username and password shown by `make credentials`, and the database name from `srcs/.env`. Browse tables or run SQL queries. Avoid changing tables directly unless you understand the consequences.

### GoAccess

Open the dashboard to see NGINX access statistics. Generate new web requests to observe live updates. GoAccess is intended for local evaluation; do not expose internal access statistics publicly.

### Popcat

Open the static site and interact with the cat counter. Sound and reset controls are provided by the website.

### FTP

Use an FTP client with these settings:

| Setting | Value |
| :--- | :--- |
| Protocol | Plain FTP |
| Host | `127.0.0.1` |
| Port | `21` |
| Username | `ftpuser` |
| Password | See `make credentials` |
| Transfer mode | Passive |

FTP is accessible locally and shares the WordPress website files. Test listing from the Linux host:

```bash
curl --user ftpuser ftp://127.0.0.1/
```

Enter the password when prompted. To upload a disposable file:

```bash
printf 'Inception FTP test\n' > /tmp/ftp-test.txt
curl --user ftpuser -T /tmp/ftp-test.txt ftp://127.0.0.1/
curl --user ftpuser ftp://127.0.0.1/ftp-test.txt
curl --user ftpuser -Q 'DELE ftp-test.txt' ftp://127.0.0.1/
```

Plain FTP does not encrypt credentials or transfers. Only use it in the trusted local environment. Changes to shared files affect the live website; the FTP account is privileged and must not be shared with untrusted users.

---

## 4. Locating and Managing Credentials

Run:

```bash
make credentials
```

Do this privately; the command prints actual passwords.

| File | Purpose |
| :--- | :--- |
| `secrets/db_root_password.txt` | MariaDB root password |
| `secrets/db_password.txt` | MariaDB application password |
| `secrets/wp_admin_password.txt` | WordPress administrator password |
| `secrets/wp_user_password.txt` | WordPress author password |
| `secrets/wp_redis_password.txt` | Redis authentication |
| `secrets/ftp_password.txt` | FTP login |

Non-sensitive configuration is stored in `srcs/.env`. Keep both that file and all password files out of Git.

### Changing Passwords

Before first initialization, passwords can be provided through the relevant secret files. After initialization, changing a file alone does not reliably update credentials already stored in WordPress or MariaDB. Coordinate account changes, secret files and dependent configuration; Redis and FTP also need their runtime configurations reapplied. Back up data before a destructive reset. Never expose passwords in logs or screenshots.

---

## 5. Checking That Services Are Running Correctly

```bash
make status
make logs
```

All eight containers should show `Up` after initialization. Test the HTTPS endpoints:

```bash
for host in sklaokli.42.fr adminer.sklaokli.42.fr goaccess.sklaokli.42.fr popcat.sklaokli.42.fr; do
    printf '%-30s ' "$host"
    curl -ksS --max-time 10 -o /dev/null -w 'HTTP %{http_code}\n' "https://$host"
done
```

Expect HTTP 200 for the four home pages once ready. The curl `-k` option is used only for the known local self-signed certificate.

If a service is unavailable, inspect its logs using `make logs-<service>`. For WordPress, check `make logs-wordpress` and wait until the service has finished initialization. For persistent problems consult [DEV_DOC.md](DEV_DOC.md).

