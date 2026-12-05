*This project has been created as part of the 42 curriculum by sklaokli.*

# Inception

A multi-container system administration infrastructure built with Docker and Docker Compose, running WordPress, MariaDB, and NGINX with TLSv1.2/TLSv1.3 on Debian Bookworm.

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

- **Base Image (`debian:bookworm`):**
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
- Linux OS with `docker` and `docker compose` installed.
- Add domain routing to `/etc/hosts`:
  ```bash
  sudo echo "127.0.0.1 sklaokli.42.fr" >> /etc/hosts
  ```

### 2.2 Setup & Credentials
Create required secrets in `secrets/`:
```bash
mkdir -p secrets
echo "your_root_password" > secrets/db_root_password.txt
echo "your_user_password" > secrets/db_password.txt
echo "your_admin_password" > secrets/credentials.txt
```

### 2.3 Compilation & Execution
All lifecycle management is orchestrated through the root `Makefile`:

- **Build and start the stack:**
  ```bash
  make
  # or
  make up
  ```
- **Stop containers:**
  ```bash
  make stop
  ```
- **View container status:**
  ```bash
  make status
  ```
- **Full cleanup (removes containers, networks, and volumes):**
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

---

## 4. Appendix: Service Reference & Notes

### NGINX & OpenSSL Reference

#### SSL Certificate Generation
```bash
mkdir -p /etc/nginx/ssl
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout /etc/nginx/ssl/inception.key \
    -out /etc/nginx/ssl/inception.crt \
    -subj "/C=TH/ST=Bangkok/L=Bangkok/O=42/OU=sklaokli/CN=sklaokli.42.fr"
```
- `req -x509`: Create a self-signed X.509 certificate.
- `-nodes`: Do not encrypt the private key with a password so NGINX can boot non-interactively.
- `-days 365`: Valid for 1 year.
- `-newkey rsa:2048`: 2048-bit RSA key.
- `-subj`: Non-interactive certificate subject info (`CN=sklaokli.42.fr`).

#### NGINX Server Block Sample (`/etc/nginx/conf.d/default.conf`)
```nginx
server {
    listen 443 ssl;
    listen [::]:443 ssl;

    server_name sklaokli.42.fr;

    ssl_certificate /etc/nginx/ssl/inception.crt;
    ssl_certificate_key /etc/nginx/ssl/inception.key;
    ssl_protocols TLSv1.2 TLSv1.3;

    root /var/www/html;
    index index.php index.html;

    location / {
        try_files $uri $uri/ /index.php?$args;
    }

    location ~ \.php$ {
        include fastcgi_params;
        fastcgi_intercept_errors on;
        fastcgi_pass wordpress:9000;
        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
    }
}
```
