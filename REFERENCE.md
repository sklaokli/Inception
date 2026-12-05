A README.md file must be provided at the root of your Git repository. Its purpose is
to allow anyone unfamiliar with the project (peers, staff, recruiters, etc.) to quickly
understand what the project is about, how to run it, and where to find more information
on the topic.
The README.md must include at least:
•The very first line must be italicized and read: This project has been created as part
of the 42 curriculum by <login1>[, <login2>[, <login3>[...]]].
•A “Description” section that clearly presents the project, including its goal and a
brief overview.
•An “Instructions” section containing any relevant information about compilation,
installation, and/or execution.
•A “Resources” section listing classic references related to the topic (documen-
tation, articles, tutorials, etc.), as well as a description of how AI was used —
specifying for which tasks and which parts of the project.
➠ Additional sections may be required depending on the project (e.g., usage
examples, feature list, technical choices, etc.).
Any required additions will be explicitly listed below.
•A Project description section must also explain the use of Docker and the sources
included in the project. It must indicate the main design choices, as well as a
comparison between:
◦Virtual Machines vs Docker
◦Secrets vs Environment Variables
◦Docker Network vs Host Network
◦Docker Volumes vs Bind Mounts

## Technical & Design Choices

### 1. Base Image: `debian:bullseye`

- **Subject Compliance:**
  - **Penultimate Stable:** Debian 12 (_Bookworm_) is the current stable release; Debian 11 (_Bullseye_) is the penultimate stable (_oldstable_) release.
  - **No `:latest`:** Strictly adheres to the rule prohibiting unversioned or `latest` tags.

- **Why Debian over Alpine?**
  - **Standard glibc:** Prevents edge-case runtime and compilation issues with PHP-FPM, MariaDB, and WP-CLI.
  - **Standardized Paths:** Predictable `/etc/nginx/`, `/etc/mysql/`, and `/var/www/html/` structures across all containers.
  - **Ecosystem Consistency:** Standard `apt` package manager with stable dependencies.

## Notes

### Nginx

Here is how you use each one step-by-step:

---

### Part 1: How to use OpenSSL (Generate the SSL Keys)

You use OpenSSL once to generate the `.key` (private key) and `.crt` (public certificate) files.

#### 1. Create a folder to hold your certificates:

```bash
mkdir -p /etc/nginx/ssl
```

#### 2. Run the generation command:

```bash
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout /etc/nginx/ssl/inception.key \
    -out /etc/nginx/ssl/inception.crt \
    -subj "/C=TH/ST=Bangkok/L=Bangkok/O=42/OU=sklaokli/CN=sklaokli.42.fr"
```

**What each flag does:**

- `req -x509`: Create a self-signed X.509 certificate.
- `-nodes`: _(No DES)_ Do not encrypt the private key with a password, so NGINX can boot without asking for a password.
- `-days 365`: Valid for 1 year.
- `-newkey rsa:2048`: Create a new 2048-bit RSA key.
- `-keyout`: Where to save the private key (`inception.key`).
- `-out`: Where to save the public certificate (`inception.crt`).
- `-subj`: Fills in the certificate info non-interactively (`CN` = Common Name = your domain name).

#### 3. Verify it worked:

```bash
ls -la /etc/nginx/ssl
```

You should see both `inception.crt` and `inception.key`.

---

Why do we have two files (.crt and .key)?

.crt (Public Certificate): Sent to the browser so it can verify identity and encrypt communication.
.key (Private Key): Kept strictly secret inside NGINX to decrypt incoming traffic.
In NGINX config: NGINX needs both paths (ssl_certificate and ssl_certificate_key) to make HTTPS work.

Why is it "Self-Signed" (-x509)?

Real websites get certificates signed by trusted authorities (like Let's Encrypt).
Since sklaokli.42.fr is a local fake domain, no authority will sign it, so you sign it yourself.
During evaluation: This is why your browser shows the red "Warning: Potential Security Risk / Not Secure" page that you have to accept.

Why do we need -nodes and -subj in Docker?

-subj: By default, OpenSSL asks 6 interactive questions in the terminal ("Country?", "City?"). In Docker, there is no human typing during docker build, so it would hang forever. -subj answers all the questions in one line.
-nodes (No DES): Prevents OpenSSL from locking the private key behind a passphrase. If the key had a passphrase, NGINX would freeze on container boot waiting for someone to type a password.

### Part 2: How to use NGINX (Configure & Run the Web Server)

NGINX is configured using simple text configuration files. In Debian, it reads files inside `/etc/nginx/conf.d/`.

To tell NGINX to use the certificate you just generated, you create a `server` block:

#### 1. Create an NGINX config file (e.g. `/etc/nginx/conf.d/default.conf`):

```nginx
server {
    # 1. Listen on port 443 with SSL enabled
    listen 443 ssl;
    listen [::]:443 ssl;

    # 2. Set your 42 domain name
    server_name sklaokli.42.fr;

    # 3. Tell NGINX where your OpenSSL certificates live
    ssl_certificate /etc/nginx/ssl/inception.crt;
    ssl_certificate_key /etc/nginx/ssl/inception.key;

    # 4. Mandatory 42 Subject rule: Only allow TLSv1.2 and TLSv1.3!
    ssl_protocols TLSv1.2 TLSv1.3;

    # 5. Define where website HTML files are stored
    root /var/www/html;
    index index.html;

    location / {
        try_files $uri $uri/ =404;
    }
}
```

#### 2. Create a quick test page:

```bash
echo "<h1>Hello from Inception NGINX!</h1>" > /var/www/html/index.html
```

#### 3. Test your NGINX configuration for syntax errors:

```bash
nginx -t
```

If it says `syntax is ok` and `test is successful`, your config is valid!

#### 4. Run NGINX:

- **Inside Docker (PID 1 rule):**
  ```bash
  nginx -g "daemon off;"
  ```
  _(The `-g "daemon off;"` tells NGINX to stay in the foreground so the container doesn't exit)._

#### 5. Test your HTTPS connection:

From another terminal:

```bash
curl -k https://localhost:443
```

_(`-k` tells curl to accept our self-signed certificate)._

---

Try running the **OpenSSL command** inside your sandbox container right now and check `ls -la /etc/nginx/ssl`!

Can you run it without all those flags?

If you run it on your own terminal with no flags:

bash
openssl req -new -newkey rsa:2048 -keyout my.key -out my.csr

It will stop and interrogate you interactively with a survey:

text
Enter PEM pass phrase:
Country Name (2 letter code) [AU]:
State or Province Name [Some-State]:
Locality Name (eg, city) []:
Organization Name [Internet Widgits Pty Ltd]:
Common Name (e.g. server FQDN) []:
Email Address []:

And worse: it doesn't even give you a usable certificate! It gives you a CSR (Certificate Signing Request), which is just an application file you'd have to send to a third-party company to approve.

Why do we need the flags in Docker?

There are two critical reasons why flags are mandatory in Docker:

1. Docker Build has no keyboard (Non-Interactive)

When docker build runs in your terminal, it executes unattended. If OpenSSL stops and asks "What is your country code?", there is no user input. The build freezes forever waiting for an answer that will never come.

👉 The -subj flag answers all those survey questions upfront in one line so it never stops to ask. 2. The Container Must Boot Automatically (Unattended Reboots)

By default, OpenSSL forces you to protect your private key with a password.

If your private key has a password, every time NGINX boots, NGINX freezes and prints: "Enter password for inception.key:".
The 42 subject requires containers to restart automatically on crash (restart: always). If NGINX stops and waits for a password, your site never comes back up!
👉 The -nodes flag tells OpenSSL: "Do not put a password on this private key". 3. Skipping the Middleman (-x509)
By default, OpenSSL assumes you are applying to a real Certificate Authority.
👉 The -x509 flag tells OpenSSL: "Skip the middleman, sign it right now yourself and give me the .crt file directly."


---

### Part 3: Why we COPY to `/etc/nginx/conf.d/default.conf` & The TLS Trap

#### 1. Why `/etc/nginx/conf.d/*.conf`?
Inside Debian's default `/etc/nginx/nginx.conf`, the `http` block includes:
```nginx
include /etc/nginx/conf.d/*.conf;
include /etc/nginx/sites-enabled/*;
```
- NGINX automatically loads any file ending in `.conf` located in `/etc/nginx/conf.d/`.
- Therefore, using `COPY conf/nginx.conf /etc/nginx/conf.d/default.conf` cleanly injects our custom server configuration without modifying the base system configuration.

#### 2. The Subject Trap: Default SSL Protocols vs. 42 Rules
In Debian's default `/etc/nginx/nginx.conf`, the SSL settings specify:
```nginx
ssl_protocols TLSv1 TLSv1.1 TLSv1.2 TLSv1.3;
```
- By default, NGINX permits obsolete protocols (`TLSv1` and `TLSv1.1`).
- **Subject Requirement (Chapter V):**
  > *"A Docker container that contains NGINX with TLSv1.2 or TLSv1.3 only."*
- **The Fix:** In our custom server block in `conf/nginx.conf`, we explicitly override this with:
  ```nginx
  ssl_protocols TLSv1.2 TLSv1.3;
  ```
  This ensures our container rejects outdated TLS versions and satisfies the evaluation criteria.


---

## MariaDB Command Reference & Cheat Sheet

### 1. Terminal / Client CLI Commands
- `mariadb -u <user> -p`: Connect locally to MariaDB (prompts for password).
- `mariadb -h <host> -P 3306 -u <user> -p <db>`: Connect remotely to another container/host.
- `mariadb -u <user> -p -e "<SQL_QUERY>"`: Execute a single query from the shell without opening interactive prompt.
- `mariadb -u <user> -p <db_name> < backup.sql`: Import an SQL file into a database.
- `mariadb-dump -u <user> -p <db_name> > dump.sql`: Backup/dump a database.
- `mysqladmin -u root -p ping`: Check if MariaDB daemon is running.
- `mysqladmin -u root -p shutdown`: Gracefully shut down MariaDB.
- `mysql_install_db --user=mysql --datadir=/var/lib/mysql`: Initialize system tables in a fresh data directory.
- `mysqld_safe --skip-networking &`: Boot temporary daemon in background for bootstrap queries.
- `exec mysqld_safe --user=mysql`: Run main server in foreground as PID 1.

### 2. Context & Navigation Inside MariaDB Prompt
- `SELECT DATABASE();`: Shows currently selected database (returns `NULL` if none selected).
- `SELECT CURRENT_USER();`: Shows connected user and host.
- `USE <database_name>;`: Selects/switches into a database (e.g., `USE wordpress;`).
- `STATUS;`: Displays server uptime, version, and connection status.
- `EXIT;` or `QUIT;`: Exits the MariaDB prompt.

### 3. User & Privilege Management (DCL)
- `SELECT User, Host FROM mysql.user;`: Lists all database users and allowed hosts.
- `CREATE USER IF NOT EXISTS 'wp_user'@'%' IDENTIFIED BY 'password';`: Creates a user allowed to connect from any container on the Docker network (`%`).
- `ALTER USER 'root'@'localhost' IDENTIFIED BY 'new_password';`: Sets or changes the root password.
- `GRANT ALL PRIVILEGES ON wordpress.* TO 'wp_user'@'%';`: Grants full rights on the `wordpress` database to `wp_user`.
- `SHOW GRANTS FOR 'wp_user'@'%';`: Displays granted permissions for a user.
- `FLUSH PRIVILEGES;`: Reloads privilege tables into memory.

### 4. Database & Table Management (DDL)
- `SHOW DATABASES;`: Lists all databases available to the current user.
- `CREATE DATABASE IF NOT EXISTS wordpress;`: Creates a database.
- `DROP DATABASE IF EXISTS wordpress;`: Deletes a database.
- `SHOW TABLES;`: Lists tables inside the currently active database.
- `DESCRIBE <table_name>;`: Shows structure and column types of a table.
- `DROP TABLE IF EXISTS <table_name>;`: Drops a table.

### 5. Data Manipulation (DML)
- `SELECT * FROM <table_name>;`: Queries all rows and columns.
- `SELECT * FROM <table_name> WHERE <condition>;`: Filtered query.
- `INSERT INTO <table_name> (col1, col2) VALUES ('val1', 'val2');`: Inserts a row.
- `UPDATE <table_name> SET col1 = 'val' WHERE <condition>;`: Updates rows.
- `DELETE FROM <table_name> WHERE <condition>;`: Deletes rows.

### 6. Process & Server Diagnostics
- `SHOW PROCESSLIST;`: Shows active running queries and connections.
- `KILL <thread_id>;`: Kills a stuck query or connection.
- `SHOW VARIABLES LIKE 'bind_address';`: Checks current bind address (`0.0.0.0`).
- `SHOW VARIABLES LIKE 'port';`: Checks port (`3306`).


---

## Dockerfile Best Practices: `apt-get` Guidelines

### 1. Do we need `-y` in `apt-get update -y`?
- **No.** `apt-get update` only downloads and refreshes package indexes from repositories. It **never prompts for user confirmation**, so passing `-y` has no effect.
- **`-y` is only needed for commands that prompt interactively**, such as `apt-get install -y` or `apt-get upgrade -y`, where `apt` asks `Do you want to continue? [Y/n]`. In Docker, without `-y` on `install`, `docker build` hangs or fails because there is no interactive terminal.

### 2. Should we use `apt-get upgrade -y` in Dockerfiles?
- **No, avoid it.** Official Docker best practices explicitly discourage `RUN apt-get upgrade`:
  1. **Non-deterministic / Unreproducible builds:** Building the image today vs. next week may pull different package versions, which can break dependencies or introduce unexpected behavior during peer evaluation.
  2. **Image bloat & slow builds:** Upgrading every system library downloads hundreds of megabytes of packages the container doesn't use, increasing build time and image size.
  3. **The Docker Way:** If security fixes are needed in base libraries, update the base image tag (e.g., `FROM debian:<updated_point_release>`) rather than upgrading everything inside the container build.

### 3. The Standard Docker Pattern
```dockerfile
RUN apt-get update && \
    apt-get install -y \
        <package1> \
        <package2> && \
    rm -rf /var/lib/apt/lists/*
```
- **Chained in a single `RUN` layer:** Ensures the apt cache cleanup (`rm -rf /var/lib/apt/lists/*`) happens in the exact same layer where the cache was downloaded, keeping the final image lean.


---

## Detailed MariaDB Configuration Reference (`50-server.cnf` Template)

```ini
# Client connection defaults
[client]
port            = 3306
socket          = /var/run/mysqld/mysqld.sock
default-character-set = utf8mb4

# MariaDB Server settings
[mysqld]
# Basic & Network Settings
user            = mysql
port            = 3306
bind-address    = 127.0.0.1
socket          = /var/run/mysqld/mysqld.sock
datadir         = /var/lib/mysql
tmpdir          = /tmp

# Character Set & Collation
character-set-server  = utf8mb4
collation-server      = utf8mb4_unicode_ci

# InnoDB Storage Engine Tuning
# Set buffer pool to ~50-70% of total RAM on a dedicated DB server
innodb_buffer_pool_size = 2G
innodb_log_file_size    = 512M
innodb_flush_log_at_trx_commit = 1
innodb_flush_method     = O_DIRECT

# Connections & Caching
max_connections         = 150
table_open_cache        = 2000
thread_cache_size       = 16
max_allowed_packet      = 64M

# Logging & Troubleshooting
log_error               = /var/log/mysql/error.log
slow_query_log          = 1
slow_query_log_file     = /var/log/mysql/mariadb-slow.log
long_query_time         = 2

# MariaDB-specific group (read only by MariaDB, ignored by MySQL)
[mariadb]
# Add MariaDB-only features or plugins here
```


---

## Configuration Philosophy: Rule of Minimal Configuration

### How to know what to configure?
> **Rule:** Only configure what you actively need to change from the default. Every unnecessary directive is a potential source of failure (e.g., setting `innodb_buffer_pool_size = 2G` in a 1GB VM leads to an OOM crash).

### The 3 Questions to Ask:
1. **What default breaks containerization?**
   - Debian default: `bind-address = 127.0.0.1` (only allows localhost).
   - Problem: In Docker, each container has its own network namespace; WordPress gets `Connection Refused`.
   - **Fix:** `bind-address = 0.0.0.0` (listens on all interfaces).

2. **What does the 42 subject require?**
   - Standard MySQL port: `port = 3306`.
   - Persistent volume data storage: `datadir = /var/lib/mysql`.

3. **What basic paths does the daemon need to run stably?**
   - Unprivileged user: `user = mysql`.
   - Local IPC socket: `socket = /run/mysqld/mysqld.sock`.
   - Process ID tracking: `pid-file = /run/mysqld/mysqld.pid`.

### Minimal Necessary `conf/50-server.cnf` for Inception:
```ini
[mysqld]
user                    = mysql
pid-file                = /run/mysqld/mysqld.pid
socket                  = /run/mysqld/mysqld.sock
port                    = 3306
basedir                 = /usr
datadir                 = /var/lib/mysql
tmpdir                  = /tmp
bind-address            = 0.0.0.0
```


---

## Video Notes: Docker Image BEST Practices - From 1.1GB to 8MB

- **Source:** [Velum Theory — Docker Image BEST Practices - From 1.1GB to 8MB](https://www.youtube.com/watch?v=4EeDdXNdP-A)
- **Length:** 10:53 (653 seconds)
- **Measurement Context:** Measured with Docker 29.6 and Go 1.23; sizes are uncompressed layer sizes from `docker history`.

### Overview: Starting State vs. Final State
- **Starting Example:** A small Go web server (answers one web address and returns one line of text) compiles to an ~**8 MB** binary, yet its naive Docker image weighed **1.1 GB** (>100× larger than the binary).
- **Hidden problems Docker doesn't warn about (none count as errors):**
  1. Massive image bloat (1.1 GB).
  2. A local testing passwords file leaked into the image.
  3. Every rebuild took far longer than necessary.
  4. The server ran as `root` with full control inside the container.
  5. Stopping the container took ~11 seconds (forced `SIGKILL` instead of clean `SIGTERM` shutdown).
- **Final Result:** Under **8 MB**, faster cached rebuilds, zero leaked secrets, non-root execution, ~1 second graceful shutdown, reproducible pinned builds, and automated vulnerability scanning.

---

### 0:00 — A 1.1 GB image for an 8 MB program
- An image carries everything a program needs to run, plus anything accidentally pulled in during the build.
- Every fix in the video comes from understanding two fundamental rules about how Docker builds images.

---

### 0:48 — What an image is: layers
- **Image vs. Container vs. Dockerfile:**
  - **Docker image:** A packed copy of the program plus the files and tools it depends on.
  - **Container:** A running instance of that image.
  - **Dockerfile:** The text recipe whose instructions (e.g., `COPY`, `RUN`) build the image.
- **How layers work:** Every instruction that changes files saves its changes as a new layer; the image is all layers stacked together (like sheets of tracing paper).
- **Rule 1 — Layers only add:**
  - If an earlier line adds/copies a file and a later line deletes it, the later layer only *hides* the file.
  - The deleted file **still lives in the earlier layer**, still consumes space, and can still be extracted/read by anyone who unpacks the image.
- **Rule 2 — The build cache works top-down:**
  - Docker remembers previously built layers in its cache.
  - On rebuild, it walks the `Dockerfile` from top to bottom and reuses each layer as long as that instruction and its input files haven't changed.
  - **As soon as one line changes, Docker rebuilds that layer and every layer below it.**

---

### 2:06 — `.dockerignore`
- **The problem:** `docker build` sends the entire target directory (**build context**) to the builder. A `COPY . .` copies everything in that folder into an image layer:
  - `.git/` (full commit history — can be larger than the source code itself).
  - Log files, test results, editor settings.
  - Local environment files (`.env`) containing testing passwords and API keys.
- Because layers only add, all of those files end up permanently stored inside an image layer.
- **The fix:** Place a `.dockerignore` file next to the `Dockerfile` (using `.gitignore`-style patterns) listing `.git`, logs, test artifacts, and `.env` / password files.
- **Result:** Excluded files never reach the Docker builder; saves a few MB on small projects (or hundreds of MB on repos with long git history) and keeps local credentials out of the image.

---

### 3:14 — Put slow steps first (Layer Ordering & Cache)
- **The problem:** Copying all source code first and downloading dependencies afterward invalidates the cache on every 1-line code edit, forcing Docker to re-download every library from the internet on every rebuild.
- **The fix (Go example):**
  1. Copy only the dependency manifest files first (`go.mod` and `go.sum`).
  2. Download dependencies (slow step, rarely changes → stays cached).
  3. Copy the rest of the source code last (fast step, changes often).
- **General rule for any language:** Put slow steps that rarely change near the top of the `Dockerfile`, and files you edit every day near the bottom.

---

### 4:11 — Install less, clean up in the same step
- **The problem:** Someone added debugging tools (a text editor, process viewer, database client) and split `RUN apt-get update` and `RUN apt-get install` across two lines. That causes 3 issues:
  1. Extra tools add unnecessary size and aren't needed at runtime.
  2. The `apt-get update` package list is saved into its own layer.
  3. Because the `update` line itself never changes, Docker caches it forever — months later, editing the `install` line installs packages against an outdated package list.
- **The fix:**
  - Install **only** what the program needs at runtime.
  - Combine `apt-get update`, `apt-get install`, and cache cleanup in **one single `RUN` step** so they cache/rebuild together and the package list is deleted before the layer is saved (deleting it in a later `RUN` saves nothing).
- **Result:** Dropping debug tools and the cached package list removed **~70 MB** from the image.

---

### 5:21 — The base image
- The `FROM` line usually accounts for most of an image's size (the official Go image is **900+ MB** because it bundles a full Linux OS, compiler, build tools, and utilities).
- **Base image options:**
  - **Full:** Complete Linux system + compilers/tools.
  - **Slim:** Same Linux system with extra tools/docs stripped out.
  - **Alpine:** Tiny Linux distribution (~a few MB).
  - **Distroless:** Contains only what an app needs to run — not even a shell/command line.
- **The catch:** Compiled apps need build tools during compilation, even though they don't need them at runtime.

---

### 6:13 — Multi-stage builds
- A `Dockerfile` can have **multiple `FROM` lines**, each starting a new build stage with a fresh base.
- **How the two stages work (Go example):**
  - **Stage 1 (Builder):** Uses the full Go image to download libraries, copy code, and compile a single binary (with `cgo` disabled so the binary is self-contained and doesn't link to external OS C libraries).
  - **Stage 2 (Final):** Starts from `scratch` (completely empty image — no OS, no files) and copies **only two things** from Stage 1:
    1. The compiled server binary.
    2. A small bundle of CA security certificates (needed to make outbound HTTPS/TLS requests).
- **Result:** Compiler, source code, and downloaded libraries stay behind in Stage 1 and never enter any layer of the shipped image. Image size drops to **under 8 MB** (nearly the exact size of the binary).
- **Note for interpreted languages (Node, Python):** The final stage still needs its language runtime so it won't shrink to a few MB, but multi-stage builds still strip out compilers/build tools and produce a major size reduction.

---

### 7:29 — Keep secrets out of the image
- `.dockerignore` blocks accidental local password files, but sometimes a build step genuinely needs a secret (e.g., an access token/key to download a private dependency).
- **What NOT to do:**
  - `COPY`ing a key file leaves it permanently inside an image layer.
  - Passing secrets via build arguments (`ARG`) is unsafe because build settings are saved in the image metadata/history and can be read back.
- **The fix — BuildKit secret mounts:**
  - Pass the secret to `docker build --secret ...` and mount it only on the single `RUN` instruction that needs it (`--mount=type=secret,...`).
  - The secret exists only while that command runs and disappears immediately afterward — never written to any layer.
- **If a secret ever leaked into a shipped image:** Fixing the `Dockerfile` is not enough; anyone who pulled that image still has the secret, so **you must rotate/revoke the key**.

---

### 8:16 — Don't run as root (`USER`)
- By default, container processes run as `root` (UID `0`). Although containers are isolated from the host, container breakouts/vulnerabilities have happened before — running as `root` gives an attacker maximum power if the server is compromised.
- **The fix:** Add a `USER` instruction with a non-root numeric UID so the process has minimal privileges and cannot modify the files it runs from.
  - In `scratch` (which has no `/etc/passwd` user accounts), specify a numeric UID directly — many teams use **`65532`** (e.g., `USER 65532`).
  - In OS-based images, create a dedicated unprivileged user or use an existing non-root user provided by the official image.

---

### 8:58 — Let the app shut down cleanly (Exec-form `CMD`)
- When stopping a container (`docker stop`), Docker sends **`SIGTERM`** (polite request to finish in-flight work and exit) to PID 1. If the process is still running after the grace timeout, Docker sends **`SIGKILL`** (abruptly kills it, even mid-request).
- **Shell-form `CMD`** (`CMD /app/server`):
  - Docker wraps it in a shell (`/bin/sh -c ...`), making the **shell** PID 1 instead of your app.
  - The shell receives `SIGTERM`, does not forward it to the child process, and Docker resorts to `SIGKILL` after waiting (**~11 seconds** to stop in the video's test).
- **Exec-form `CMD`** (`CMD ["/app/server"]` — JSON array in square brackets):
  - Docker executes the binary directly as PID 1 without a shell.
  - Your app receives `SIGTERM` directly, finishes active requests, and exits cleanly (**~1 second** to stop in the video's test).
  - Also required for `scratch` / distroless images since there is no shell inside them anyway.

---

### 10:00 — Keep it fresh (Digests, Automation, & Scanning)
- **Tags are mutable:** A tag like `golang:1.23` is only a moving label — maintainers push new builds under the same tag, so the exact same `Dockerfile` can silently build on a different base next month.
- **Pin by digest:** Locking `FROM` to a specific `@sha256:...` digest guarantees repeatable, immutable builds that never change unexpectedly.
- **The trade-off:** Pinning stops automatic security patches, so pair digest pinning with automated dependency-update tools like **Dependabot** or **Renovate** (which open PRs whenever a new digest is published).
- **Ongoing maintenance:**
  - Rebuild images regularly even when application code hasn't changed.
  - Run an image vulnerability scanner such as **Docker Scout** or **Trivy** on every build to catch newly discovered CVEs in older dependencies.

---

### Video References
- Docker build best practices: https://docs.docker.com/build/building/best-practices/
- Multi-stage builds: https://docs.docker.com/build/building/multi-stage/
- Build secrets: https://docs.docker.com/build/building/secrets/
- Dockerfile reference (`USER`, `CMD`, `ENTRYPOINT`): https://docs.docker.com/reference/dockerfile/
- Distroless images: https://github.com/GoogleContainerTools/distroless
