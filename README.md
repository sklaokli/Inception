*This project has been created as part of the 42 curriculum by sklaokli.*

# Inception

A multi-container system administration infrastructure built with Docker and Docker Compose, running WordPress, MariaDB, and NGINX with TLSv1.2/TLSv1.3 on Debian Bookworm (`debian:bookworm-slim`).

---

## 1. Description

### 1.1 Overview
The goal of this project is to deepen knowledge of system administration, network isolation, and container orchestration using Docker Compose without using pre-built images from Docker Hub (outside the official Debian base image).

The infrastructure is composed of three dedicated containers communicating over an internal bridge network:
- **NGINX**: The sole entrypoint to the stack, exposing only port 443 with TLSv1.2/TLSv1.3 encryption.
- **WordPress + PHP-FPM**: Manages dynamic site content and FastCGI request handling (listens internally on port 9000).
- **MariaDB**: The relational database management system storing all WordPress data (listens internally on port 3306).

---

### 1.2 Architectural & Design Choices

- **Base Image (`debian:bookworm-slim`):**
  - **No `:latest` tag:** Strictly adheres to the rule prohibiting unversioned or `latest` tags.
  - **Modern Security & Stability:** Debian 11 (*Bullseye*) has reached end-of-life for primary security support; Debian 12 (*Bookworm*) provides active security patches, modern package versions, and a robust LTS foundation.
  - **Standard glibc & ecosystem:** Ensures reliable execution and predictable paths (`/etc/nginx/`, `/etc/mysql/`, `/etc/php/8.2/`) across all containers.
- **PHP Version:** Uses **PHP 8.2-FPM** (`php8.2-fpm`), the native default for Debian Bookworm, paired with WP-CLI for WordPress automation.
- **PID 1 Execution:** All entrypoints use `exec` to replace the shell process with the service binary, avoiding zombie processes and ensuring graceful `SIGTERM` shutdown.

---

### 1.3 Mandatory Comparisons

#### 1. Virtual Machines vs. Docker
| Feature | Virtual Machines (VM) | Docker Containers |
| :--- | :--- | :--- |
| **Architecture** | Emulates complete hardware via a hypervisor (Type 1 or 2); runs a full guest OS kernel. | Isolated user-space processes sharing the host Linux kernel via namespaces and cgroups. |
| **Resource Usage** | Heavy; pre-allocates fixed CPU, RAM, and virtual disk storage. | Lightweight; uses only the RAM and CPU required by the running process. |
| **Startup Time** | Minutes (full OS boot cycle). | Milliseconds to seconds (process launch). |
| **Isolation** | Strong hardware-level isolation. | Process-level isolation (shared kernel security boundary). |

#### 2. Secrets vs. Environment Variables
| Feature | Environment Variables (`.env`) | Docker Secrets |
| :--- | :--- | :--- |
| **Storage & Visibility** | Stored in plain text in memory, container inspect output (`docker inspect`), and process environment (`/proc/$PID/environ`). | Mounted in an in-memory `tmpfs` file inside the container (typically at `/run/secrets/<secret_name>`). |
| **Leak Risk** | Easily exposed via child process inheritance, logs, or error dumps. | Highly restricted; only containers explicitly granted the secret can read the file. |
| **Use Case** | Non-sensitive configurations (domain names, database names, ports, debug flags). | Highly confidential data (database root password, user passwords, credentials). |

#### 3. Docker Network vs. Host Network
| Feature | Docker Network (Bridge) | Host Network (`--network host`) |
| :--- | :--- | :--- |
| **Isolation** | Complete network namespace isolation. Containers communicate via an internal DNS resolver. | No network isolation; container shares host network interfaces and port space directly. |
| **Security** | Port access is explicitly controlled (e.g., port 3306 and 9000 remain private). | Any port opened by a container is immediately exposed on the host machine. |
| **Subject Rule** | Required (custom bridge network connecting containers). | Strictly forbidden by the 42 subject. |

#### 4. Docker Volumes vs. Bind Mounts
| Feature | Docker Named Volumes | Host Bind Mounts |
| :--- | :--- | :--- |
| **Management** | Fully managed by the Docker engine (`docker volume ls`). | Directly tied to arbitrary host directory paths and host permissions. |
| **Portability** | High; abstract storage layer independent of host directory hierarchy. | Low; relies on host filesystem paths existing and having matching UID/GID permissions. |
| **Subject Rule** | Required for persistent data (`mariadb_data` and `wordpress_data` backed by `/home/sklaokli/data`). | Plain bind mounts are explicitly disallowed for persistent database and site storage. |

---

## 2. Instructions

### 2.1 Prerequisites
- Linux VM with `docker`, `docker compose`, `make`, and `openssl` installed.
- Add domain routing to `/etc/hosts`:
  ```bash
  echo "127.0.0.1 sklaokli.42.fr" | sudo tee -a /etc/hosts
  ```

### 2.2 Setup & Credentials
1. Create your environment file from the template:
   ```bash
   cp srcs/.env.example srcs/.env
   ```
   Fill in `DATA_PATH`, `DOMAIN_NAME`, database settings, and WordPress users (remember: `WP_ADMIN_USER` must **not** contain `admin` or `administrator`).
2. Generate or create the required Docker secret files in `secrets/`:
   ```bash
   make setup
   ```
   This automatically generates random 32-character passwords with `0600` permissions in:
   - `secrets/db_root_password.txt`
   - `secrets/db_password.txt`
   - `secrets/wp_admin_password.txt`
   - `secrets/wp_user_password.txt`

### 2.3 Compilation & Execution
All lifecycle management is orchestrated through the root `Makefile`:

- **Build and start the stack:**
  ```bash
  make
  # or
  make up
  ```
- **Stop containers (pause without removing):**
  ```bash
  make stop
  ```
- **Resume stopped containers:**
  ```bash
  make start
  ```
- **Stop and remove containers and network:**
  ```bash
  make down
  ```
- **View container status / stream logs:**
  ```bash
  make status
  make logs
  ```
- **Full reset (removes containers, images, volumes, host data, and generated secrets):**
  ```bash
  make fclean
  ```

### 2.4 Accessing the Application
- **Website:** [https://sklaokli.42.fr](https://sklaokli.42.fr)
- **WordPress Admin Panel:** [https://sklaokli.42.fr/wp-login.php](https://sklaokli.42.fr/wp-login.php)

---

## 3. Resources & AI Usage

### 3.1 Documentation & References
- [Docker Documentation](https://docs.docker.com/)
- [Docker Compose File Specification](https://docs.docker.com/compose/compose-file/)
- [NGINX Documentation & SSL Configuration](https://nginx.org/en/docs/)
- [MariaDB Knowledge Base](https://mariadb.com/kb/en/)
- [WP-CLI Command Reference](https://developer.wordpress.org/cli/commands/)

### 3.2 AI Usage
In accordance with Chapter IV of the subject:
- **Concept Learning & Exploration:** AI was used as a learning companion to clarify the Linux process model (PID 1, `execve` signal propagation), Docker network isolation, and comparisons between named volumes and bind mounts.
- **Troubleshooting:** Used to review syntax and configuration options for PHP-FPM pool listening directives and NGINX TLS restrictions.
- **Verification:** All generated architectural decisions and configurations were independently verified against the official documentation and peer-reviewed in the 42 environment.
