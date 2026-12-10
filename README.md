*This project has been created as part of the 42 curriculum by sklaokli.*

# Inception

A multi-container system administration infrastructure built with Docker and Docker Compose. It runs WordPress, MariaDB and NGINX over HTTPS, together with five bonus services, using custom images based on Debian Bookworm (`debian:bookworm-slim`).

---

## 1. Description

### 1.1 Overview

The project explores containerization, system administration, network isolation, persistent storage, TLS and service orchestration without using pre-built application images.

| Service | Role | Port |
| :--- | :--- | :--- |
| NGINX | HTTPS web server and reverse proxy | 443 (published) |
| WordPress | PHP 8.2-FPM and dynamic site content | 9000 (internal) |
| MariaDB | WordPress database | 3306 (internal) |
| Redis | WordPress object caching | 6379 (internal) |
| Adminer | Database administration interface | 8080 (internal) |
| GoAccess | Real-time NGINX access-log dashboard | 8081 (internal WebSocket) |
| Popcat | Static interactive website served by Python | 8082 (internal) |
| FTP | File management for the shared WordPress volume using vsftpd | 21, 21100–21110 (localhost only) |

NGINX is the only published web entrypoint. The FTP bonus has separate loopback-only ports for its control connection and passive transfers.

### 1.2 Architectural and Design Choices

- **Base image:** All eight images are built from `debian:bookworm-slim`, using versioned distribution tags rather than `latest`. Application packages are installed in each custom Dockerfile.
- **Process lifecycle:** Entrypoints initialize services and use `exec` to launch their long-running processes. Services use `restart: unless-stopped`.
- **Networking:** Services communicate by name on the custom `inception` bridge network. Database, cache, PHP-FPM and bonus HTTP service ports are not published directly.
- **HTTPS:** NGINX serves four virtual hosts using TLS 1.2 and 1.3 with a self-signed certificate covering all four domain names.
- **Storage:** Named volumes backed by local directories under `/home/<login>/data` persist MariaDB data and WordPress files. WordPress and FTP share writable access; NGINX mounts the WordPress volume read-only.
- **Startup:** Compose controls container startup order; bounded entrypoint waits handle database initialization and log availability. No Docker healthchecks are configured.

```mermaid
flowchart TD
    Browser["Web Browser"] -->|HTTPS :443| NGINX["NGINX"]
    Client["FTP Client"] -->|FTP :21| FTP["FTP"]

    NGINX -->|FastCGI :9000| WP["WordPress"]
    NGINX -->|HTTP :8080| Adminer["Adminer"]
    NGINX -->|WebSocket :8081| GoAccess["GoAccess"]
    NGINX -->|HTTP :8082| Static["Popcat"]

    WP -->|SQL :3306| DB["MariaDB"]
    WP -->|Cache :6379| Redis["Redis"]
    Adminer -->|SQL :3306| DB

    subgraph Storage["Docker Volumes"]
        WPData[("wordpress_data<br/>Website files")]
        DBData[("mariadb_data<br/>Database records")]
        Logs[("nginx_logs<br/>Access logs")]
        Report[("goaccess_html<br/>Dashboard files")]
    end

    WP -.->|Read / Write| WPData
    FTP -.->|Read / Write| WPData
    NGINX -.->|Read only| WPData

    DB -.->|Read / Write| DBData

    NGINX -.->|Write| Logs
    GoAccess -.->|Read| Logs

    GoAccess -.->|Write| Report
    NGINX -.->|Read only| Report
```

### 1.3 Mandatory Comparisons

#### Virtual Machines vs. Docker

| Feature | Virtual Machines | Docker Containers |
| :--- | :--- | :--- |
| Architecture | Virtual hardware and a separate guest OS kernel. | Isolated processes sharing the host Linux kernel. |
| Resource usage | Includes guest OS overhead. | Generally lower overhead; resources can be limited with cgroups. |
| Startup | Boots a guest OS. | Starts application processes. |
| Isolation | Hypervisor and guest kernel boundary. | Namespaces, cgroups and a shared-kernel security boundary. |

#### Secrets vs. Environment Variables

| Feature | Environment Variables | Docker Compose Secrets |
| :--- | :--- | :--- |
| Storage | Non-sensitive settings in `.env` and container environments. | Host secret files mounted at `/run/secrets/<name>` for authorized services. |
| Visibility | Environment values may appear in inspection output and inherited environments. | Secret values are not passed directly through Compose environment configuration. |
| Use | Domain names, usernames, database names. | Passwords and other confidential values. |

Local Compose file-backed secrets are not encrypted automatically or guaranteed to reside in tmpfs. Protect the host files and restrict Docker access.

#### Docker Network vs. Host Network

| Feature | Custom Bridge Network | Host Network |
| :--- | :--- | :--- |
| Isolation | Separate container network namespaces and service-name DNS. | Shares the host network namespace. |
| Exposure | Host access is controlled through published ports. | Services bind directly to the host network. |
| Project choice | Custom `inception` bridge network. | Not used. |

#### Docker Volumes vs. Bind Mounts

| Feature | Named Volumes | Bind Mounts |
| :--- | :--- | :--- |
| Management | Docker manages named volume objects and mounts. | A host filesystem path is mounted directly. |
| Portability | Typically decoupled from host paths. | Depends on host paths and permissions. |
| Project choice | Named volumes with local driver options for host-backed persistence. | No direct service bind mounts for the two persistent data directories. |

The project uses named volumes configured with the local driver's bind options. Consequently, these two volumes still depend on their designated host paths.

---

## 2. Instructions

### 2.1 Prerequisites

- Linux VM with Docker Engine, Docker Compose v2, GNU Make and OpenSSL.
- Internet access for image builds and initial WordPress/plugin downloads.
- Add the following line to the hosts file of the machine running your browser, adjusting the IP and domain if necessary:

```text
127.0.0.1 sklaokli.42.fr adminer.sklaokli.42.fr goaccess.sklaokli.42.fr popcat.sklaokli.42.fr
```

For WSL development, configure both Debian and Windows hosts files as needed. The evaluation VM may require its own IP instead of localhost.

### 2.2 Setup and Credentials

```bash
cp srcs/.env.example srcs/.env
make setup
```

Review the environment template before building. Set your domain, database settings, WordPress users and FTP user (`ftpuser`). The WordPress administrator username must not contain `admin` or `administrator`. The Makefile sets the persistent data path to `/home/$(USER)/data`.

Six secret files are generated on first setup with mode `0600`:

- `secrets/db_root_password.txt`
- `secrets/db_password.txt`
- `secrets/wp_admin_password.txt`
- `secrets/wp_user_password.txt`
- `secrets/wp_redis_password.txt`
- `secrets/ftp_password.txt`

The environment file and actual secret files must not be committed. Keep existing secrets synchronized with initialized data.

### 2.3 Compilation and Execution

| Command | Purpose |
| :--- | :--- |
| `make` | Build custom images and start the stack. |
| `make setup` | Check configuration, generate missing secrets for fresh setup and create directories. |
| `make build` | Build images without starting services. |
| `make up` | Start containers in detached mode. |
| `make stop` / `make start` | Stop / start existing containers. |
| `make down` | Remove containers and the project network; retain persistent data. |
| `make status` / `make logs` | Inspect containers and recent logs. |
| `make info` | Show service addresses. |
| `make credentials` | Display credentials privately. |
| `make clean` | Remove containers and project images. |
| `make fclean` / `make re` | Destructive reset / reset and rebuild. |
| `make help` | List available commands. |

**Warning:** `make fclean` and `make re` delete stored site/database data and secrets.

### 2.4 Accessing the Applications

| Application | Address |
| :--- | :--- |
| WordPress | https://sklaokli.42.fr |
| WordPress administration | https://sklaokli.42.fr/wp-admin/ |
| Adminer | https://adminer.sklaokli.42.fr |
| GoAccess | https://goaccess.sklaokli.42.fr |
| Popcat | https://popcat.sklaokli.42.fr |
| FTP | ftp://127.0.0.1:21 |

The development certificate is self-signed. FTP is unencrypted and restricted to local development access.

See [USER_DOC.md](USER_DOC.md) for operating instructions and [DEV_DOC.md](DEV_DOC.md) for implementation and troubleshooting.

---

## 3. Resources and AI Usage

### 3.1 Documentation and References

- [Docker documentation](https://docs.docker.com/)
- [Docker Compose file reference](https://docs.docker.com/reference/compose-file/)
- [NGINX documentation](https://nginx.org/en/docs/)
- [MariaDB documentation](https://mariadb.com/docs/)
- [WP-CLI command reference](https://developer.wordpress.org/cli/commands/)
- [Redis documentation](https://redis.io/docs/)
- [Adminer](https://www.adminer.org/)
- [GoAccess documentation](https://goaccess.io/man)
- [vsftpd configuration manual](https://manpages.debian.org/bookworm/vsftpd/vsftpd.conf.5.en.html)

### 3.2 AI Usage

AI was used to explain Docker and Linux concepts, review shell scripts and configuration, diagnose database initialization and WSL networking issues, propose improvements, help implement the FTP bonus, and revise documentation. Suggestions were applied and tested by the author through terminal commands and browser checks, including HTTPS, database integrity, cache connectivity, shared FTP files, persistence and WordPress restart recovery. The author remains responsible for understanding and defending the implementation.
