# Inception — Defense & Study Handbook

**42 curriculum | sklaokli | Debian Bookworm / Docker Compose**

This handbook covers the concepts, commands and likely defense questions for your eight-service implementation. Understand the mechanisms rather than memorizing the answers. The complete official subject/evaluation sheet was not supplied; compare its exact requirements against the final repository.

## 1. Explain the project in 60 seconds

Inception is a containerized web infrastructure. Each service is built from Debian Bookworm slim with a dedicated Dockerfile. Docker Compose manages the services, a custom bridge network, persistent volumes and scoped secrets. NGINX terminates HTTPS and forwards dynamic PHP requests to PHP-FPM. WordPress stores its records in MariaDB and caches objects in Redis. Adminer manages SQL data, GoAccess analyzes logs, Popcat is an independent static site, and FTP exposes the shared WordPress files.

| Service | Role | Container port | Host exposure |
|---|---|---:|---|
| nginx | HTTPS, reverse proxy, FastCGI | 443 | 443 |
| wordpress | PHP-FPM 8.2 | 9000 | none |
| mariadb | SQL database | 3306 | none |
| redis | Object cache | 6379 | none |
| adminer | Database web UI | 8080 | through NGINX |
| goaccess | Log analysis and WebSocket | 8081 | through NGINX |
| static | Popcat HTTP server | 8082 | through NGINX |
| ftp | vsftpd file transfer | 21 + passive ports | localhost FTP; verify mappings |

### Network architecture

```text
                     OUTSIDE DOCKER
      Browser                             FTP client
         |                                    |
     HTTPS :443                         FTP :21 + passive
         |                                    |
=========|====================================|=========
         v           Docker bridge            v
    +-----------+                        +---------+
    |   NGINX   |                        |   FTP   |
    +-----+-----+                        +---------+
          |
          +-- FastCGI :9000 --> WordPress -- SQL :3306 -+
          |                       |                     |
          |                       +-- Redis :6379       v
          +-- HTTP :8080 -----> Adminer -- SQL --> MariaDB
          |
          +-- HTTP :8082 -----> Popcat
          |
          +-- WebSocket :8081 -> GoAccess
========================================================
```

### Shared storage architecture

```text
  WordPress (RW)    FTP (RW)    NGINX (RO)
        |              |             |
        +--------------+-------------+
                       |
                       v
              [ wordpress_data ]
              PHP, plugins, uploads

  MariaDB (RW) --------> [ mariadb_data ]
                          posts, users, settings

  NGINX -------> [ nginx_logs ] -------> GoAccess
       write                    read only    |
                                             | write
                                             v
  NGINX <----- [ goaccess_html ] <-----------+
      read only
```

**Critical distinction:** MariaDB stores WordPress posts, users, settings and metadata. The WordPress volume stores PHP source, themes, plugins, uploads and configuration. Redis is a cache, not the authoritative database.

## 2. Linux, virtual machines and containers

```text
  VIRTUAL MACHINES                CONTAINERS
  +---------+ +---------+        +---------+ +---------+
  | App A   | | App B   |        | App A   | | App B   |
  | Guest OS| | Guest OS|        | Libs A  | | Libs B  |
  | Kernel A| | Kernel B|        +---------+ +---------+
  +---------+ +---------+        | Container runtime   |
  |     Hypervisor      |        +---------------------+
  +---------------------+        | Shared Linux kernel |
  |      Hardware       |        +---------------------+
  +---------------------+        |      Hardware       |
                                 +---------------------+

  Namespaces -> what processes can SEE
  cgroups    -> what resources processes can USE
```

| Concept | Remember |
|---|---|
| Kernel / user space | Kernel manages hardware and resources; apps request services via syscalls. |
| Process | Running program with PID, memory, credentials and file descriptors. |
| Namespace | Isolates PID, mounts, network, hostname, IPC and optionally UID mapping. |
| cgroup | Accounts for and limits CPU, RAM, I/O and processes. |
| Capabilities / seccomp | Restrict privileges / system calls. Isolation is not absolute. |
| Docker CLI → Engine → runtime | CLI requests operations; daemon manages resources; containerd/runc run containers. |
| WSL 2 | Linux kernel inside a managed VM; Docker shares that kernel, not Windows'. |

**Q: Why Docker instead of a VM?** Repeatable builds, fast startup, less overhead, service isolation and convenient orchestration. VMs can run another kernel and provide a stronger separate kernel boundary.

**Q: Is a container a lightweight VM?** Not technically: a container isolates processes rather than emulating a complete machine.

## 3. Images, layers and Dockerfiles

```text
 Dockerfile -- build --> Image -- run --> Container
                            |                  |
                       push / pull             +-- writable layer
                            |                  +-- mounted volumes
                         Registry

                Container A         Container B
              +---------------+   +---------------+
              | writable A    |   | writable B    |
              +-------+-------+   +-------+-------+
                      |                   |
                      +--------+----------+
                               |
                       +-------v-------+
                       | COPY scripts  | read only
                       | RUN packages  | read only
                       | FROM Debian   | read only
                       +---------------+
                          shared image
```

Registry: image distribution storage. Repository: group of images. Tag: mutable reference. Digest: exact content identity.

Overlay-style storage combines read-only layers and a writable upper layer. Removing a container removes its writable layer, not its named volumes. BuildKit may retain cached layers even when an image tag is removed.

| Instruction | Meaning |
|---|---|
| FROM | Base image |
| RUN | Execute during build |
| COPY | Add files from build context |
| ARG | Build-time parameter; not a secret mechanism |
| ENV | Environment default |
| WORKDIR | Working directory |
| EXPOSE | Documents intended port, does not publish it |
| USER | Default execution identity |
| ENTRYPOINT | Main executable |
| CMD | Default command or arguments |
| HEALTHCHECK | Optional health probe, not automatic restart |

Why Bookworm slim? Stable, smaller Debian user space with native PHP 8.2 packages. A release tag is not fully reproducible: repositories and tags can change. Digests, exact package versions, and download checksums improve reproducibility. Your WP-CLI was pinned and checksum checked; WordPress and plugin downloads may change if unpinned.

Install dependencies at build time; initialize data and read secrets at runtime. Do not bake passwords or site data into images. Combine apt-get update, package installation and removal of apt lists in one RUN so discarded files are not retained in lower layers. COPY --chmod=755 makes entrypoint executable. JSON-array ENTRYPOINT avoids an implicit shell.

**Q: Why does fclean followed by make build quickly?** Build cache may survive deletion of images.

## 4. PID 1, foreground processes and signals

```text
 BEFORE exec                   AFTER exec
 +-----------------+          +-----------------+
 | PID 1: sh       |  exec    | PID 1: daemon   |
 | initialize data | -------> | foreground      |
 +-----------------+          +--------+--------+
                                       |
 docker stop ---- SIGTERM ------------>+
                                       |
                                 graceful exit
                                       |
                           if timeout: SIGKILL
```

The container lives as long as PID 1. PID 1 has special signal handling and orphan-reaping responsibilities. exec replaces the shell without changing its PID.

- NGINX: daemon off; PHP-FPM: -F; Redis: --daemonize no; MariaDB runs in foreground.
- No artificial tail -f, sleep infinity, or endless keepalive loop.
- Docker stop sends the configured stop signal (normally TERM), waits, then KILL if necessary. TERM can be handled; KILL cannot.
- restart: unless-stopped restarts an exited container according to Docker's restart policy; manually stopped containers remain stopped until explicitly started. Health failure alone does not restart a container.
- Temporary MariaDB background process during initialization is legitimate: it performs real work, is shut down and waited for before exec.

Observed: TERM sent to WordPress PID 1 resulted in restart count 1 and HTTPS 200. KILL sent from inside its namespace did not restart it; PID 1 has special signal rules.

```sh
docker inspect -f '{{.State.Status}} {{.RestartCount}}' wordpress
docker exec wordpress sh -c 'cat /proc/1/comm'
docker top wordpress
```

**Q: Why exec instead of backgrounding the service?** The real service determines the container lifecycle and receives shutdown signals.

## 5. Compose and startup

```text
 make
  |
  +-- setup: secrets + data directories
  +-- build: Dockerfiles -> images
  +-- up: network + volumes + containers
                 |
     +-----------+------------+
     v           v            v
  MariaDB      Redis       GoAccess
     |           |            |
     +----+------+            +-- waits for access log
          v
      WordPress -- waits for authenticated DB query
          |
          v
        NGINX -- may start before PHP-FPM is ready

  depends_on = started, NOT ready
```

Compose declares services, networks, volumes and secrets. Service names are network DNS names. container_name is optional and constrains simple scaling. Project name inception scopes named resources except explicitly named objects.

- build selects local context; image names the built image.
- depends_on short form orders startup, not application readiness.
- environment sets variables; env_file injects variables into containers; --env-file supplies Compose interpolation.
- ports publishes host-to-container mappings; expose does not publish ports or act as a firewall.
- YAML indentation matters; do not mix mapping and sequence syntax inside depends_on.

Your final design removed healthchecks; entrypoints retain bounded initialization waits. WordPress tests an authenticated database query, MariaDB checks its temporary local socket, GoAccess checks that the log exists and is readable. No cyclic dependency: GoAccess can wait for NGINX to create its log.

Tradeoff: on cold startup, NGINX can briefly return 403 (files absent) or 502 (PHP-FPM unavailable). Persistent failure is not normal. A service_healthy startup condition could gate on an optional healthcheck, but is not the final configuration.

```sh
docker compose --env-file srcs/.env -f srcs/docker-compose.yml config --quiet
make status
make logs-wordpress
```

## 6. Networking

```text
 HOST                         DOCKER NETWORK
 127.0.0.1:443 -- publish --> nginx:443
                                  |
                                  +--> wordpress:9000
                                            |
                                            +--> mariadb:3306
                                            +--> redis:6379

 wordpress:9000 and mariadb:3306 are internal endpoints.
 Each container has its OWN 127.0.0.1.
```

IP identifies an interface; TCP provides reliable ordered bytes and a handshake (SYN, SYN-ACK, ACK); UDP sends datagrams without TCP reliability. A port identifies a listening endpoint. DNS resolves names. HTTP is an application protocol; HTTPS is HTTP protected by TLS.

A bridge is a virtual switch connected to containers by veth pairs. Docker supplies DNS and routing/NAT; peers can communicate without expose.

- 0.0.0.0 binds all IPv4 interfaces; 127.0.0.1 refers to loopback in the current network namespace.
- WordPress uses mariadb:3306 and redis:6379, not localhost. NGINX uses wordpress:9000.
- Host port 443 maps to NGINX 443. FTP has a separate localhost binding and passive port range.
- NAT translates addresses/ports. Host networking shares the host namespace; not used here.
- /etc/hosts is local name mapping. Windows and WSL have separate hosts files.
- Container IPs can change on recreation; service DNS names are preferable. If NGINX resolved a stale upstream IP, reload/recreate it as needed.

```sh
docker network inspect inception
docker exec wordpress getent hosts mariadb redis
docker ps --format 'table {{.Names}}\t{{.Ports}}'
```

**Q: Why does ping work but HTTPS fail?** Ping proves limited name resolution/ICMP reachability, not TCP, TLS, proxy routing or PHP readiness.

## 7. Volumes and file permissions

```text
                  CONTAINER             HOST
            +-------------------+
  Image --->| writable layer    |  deleted with container
            |                   |
            | /var/www/html ----+----> /home/sklaokli/data/wordpress
            +-------------------+           named volume

  make down   : remove container, keep data
  make up     : new container, mount same data
  make fclean : remove both (destructive)

  Permission example:  0  6  4  0
                          |  |  |
                       owner group others
                         rw   r    -
```

Your primary volumes are named local-driver volumes backed by explicit host bind directories. They have Docker volume identity but depend on the host path. They are not purely portable Docker-managed storage.

| Volume | Contents | Access |
|---|---|---|
| inception_mariadb_data | /home/sklaokli/data/mariadb; DB tables | MariaDB RW |
| inception_wordpress_data | /home/sklaokli/data/wordpress; PHP, uploads, plugins, wp-config.php | WP/FTP RW, NGINX RO |
| inception_nginx_logs | NGINX logs | NGINX RW, GoAccess RO |
| inception_goaccess_html | Generated dashboard | GoAccess RW, NGINX RO |

A mount obscures image files at its target. Empty named volumes can receive pre-existing image files; nocopy: true prevents that. Debian's MariaDB package prepopulated system tables during build, which originally caused application DB/user initialization to be skipped. Fix: clean image data and explicit runtime initialization/completion detection.

Linux permissions: owner/group/other rwx; 0644 owner RW others R; 0640 owner RW group R; 0600 owner RW only. Directory 0755 permits traversal by others but only owner writes. Creating/deleting a file requires write+execute on its parent directory. UID/GID are numeric across containers; www-data commonly 33 on Debian. RO mounts add a separate restriction.

```sh
docker volume inspect inception_mariadb_data inception_wordpress_data
docker inspect -f '{{range .Mounts}}{{println .Name .Destination .RW}}{{end}}' wordpress
docker exec wordpress ls -ln /var/www/html
```

**Q: What survives make down?** Named volumes, host data and images. Containers and network disappear. Redis in-memory cache may be lost.

**Q: What about make fclean?** Deletes project containers/images/volumes, host data and secrets. Destructive.

## 8. Secrets and environment

```text
  HOST FILES                        AUTHORIZED CONTAINERS
  srcs/.env ----------------------> configuration variables
      (domain, user, DB name)

  secrets/db_root_password.txt ----> MariaDB only
  secrets/db_password.txt ---------> MariaDB + WordPress
  secrets/wp_admin_password.txt ---> WordPress
  secrets/wp_user_password.txt ----> WordPress
  secrets/wp_redis_password.txt ---> WordPress + Redis
  secrets/ftp_password.txt --------> FTP
                                    |
                                    v
                               /run/secrets/
```

Non-secret settings live in srcs/.env. Six password files: db_root_password.txt, db_password.txt, wp_admin_password.txt, wp_user_password.txt, wp_redis_password.txt, ftp_password.txt. Compose grants each service only its declared secret files under /run/secrets/<name>.

Local Compose file-backed secrets are not automatically encrypted or guaranteed tmpfs (unlike the familiar Swarm secret model). Environment variables can appear in inspection output and be inherited by child processes. Files reduce accidental exposure; privileged processes and host administrators can still read them.

Make generates random alphanumeric secrets and sets 0600 mode; directory gets 0700 on creation. Existing persistent data needs matching secrets: missing secrets should be restored, not silently regenerated. Changing a file alone does not change a password stored in MariaDB or WordPress. Rotate both the service and secret consistently.

```sh
git ls-files -- secrets/ srcs/.env
git check-ignore srcs/.env secrets/db_password.txt
make info
# Only in a private terminal:
make credentials
```

Your previously tracked .env was empty; current tracked secret path was only .gitkeep. Redis password previously appeared in WP-CLI logs; --quiet was added and a reset generated new secrets. Never share passwords or configuration dumps publicly. FTP access to wp-config.php gives powerful trusted access.

**Q: Is .gitignore enough to remove committed secrets?** No. It only prevents new untracked files from being added automatically. Rotate exposed credentials and address history separately.

## 9. NGINX, HTTP, HTTPS and TLS

### From URL to response

```text
 Browser                  NGINX                 WordPress
    |                        |                       |
    | TCP connect :443       |                       |
    |----------------------->|                       |
    | TLS handshake          |                       |
    |<---------------------->|                       |
    | HTTPS GET /            |                       |
    |----------------------->|                       |
    |                        | FastCGI request       |
    |                        |---------------------->|
    |                        |                       | SQL/cache
    |                        |<----------------------|
    | HTTPS response         |      PHP output       |
    |<-----------------------|                       |
```

NGINX is an event-driven web server, reverse proxy and TLS endpoint. A master process manages worker processes; workers handle many connections using nonblocking I/O.

HTTP request includes method, path, headers and optional body. Response includes status, headers and body. Common methods: GET fetches, POST submits, PUT replaces, DELETE removes. Common statuses:

| Status | Meaning / investigation |
|---|---|
| 200 | successful response |
| 301/302 | redirect |
| 403 | forbidden; permissions, no directory index or explicit denial |
| 404 | requested resource not found |
| 500 | application/server error |
| 502 | invalid/unavailable upstream (e.g. PHP-FPM not listening) |
| 504 | upstream timeout |
| 000 from curl | no HTTP status received; investigate DNS/TCP/TLS/timeouts |

Reverse proxy accepts client requests and connects to internal servers. Forward proxy acts on behalf of clients. NGINX can serve static files directly and pass PHP to FastCGI. FastCGI is NOT HTTP: do not proxy_pass PHP-FPM with HTTP.

Virtual hosts select a server block by listening address/port and hostname (TLS SNI for certificate selection, HTTP Host for HTTP routing). Your four names:

- sklaokli.42.fr — WordPress
- adminer.sklaokli.42.fr — Adminer
- goaccess.sklaokli.42.fr — GoAccess
- popcat.sklaokli.42.fr — static application

Separate server blocks avoid complex subpath rewrites and cookie/path problems. Shared snippets avoid duplicating TLS/common settings. Template placeholders are replaced at startup using DOMAIN_NAME. Validate input before inserting into configuration.

Directive concepts: root maps URI to filesystem; alias replaces the matching location prefix; index chooses default file; try_files checks candidates and falls back to WordPress index.php; fastcgi_pass selects PHP upstream; SCRIPT_FILENAME tells PHP-FPM where the script is; proxy_pass forwards HTTP; access_log records requests; error_log records diagnostics; server_tokens off reduces version exposure. Shared WordPress mount must use compatible file paths in NGINX and PHP-FPM.

### TLS

TLS provides confidentiality, integrity and authenticated identity when verification succeeds.

```text
 ClientHello  --> versions, cipher suites, SNI, key share
 ServerHello  <-- chosen parameters and key share
              ... derive session keys ...
 Certificate  <-- identity and proof of private key
 Finished     <-> verify handshake
 Application  <-> encrypted HTTP using symmetric keys
```

Typical TLS 1.3 handshake; TLS 1.2 differs in details.

Certificate contains subject, issuer, validity, public key, SAN hostnames and signature. Self-signed means issuer signs its own certificate; encryption can work but the client does not automatically trust the issuer. SAN lists the four DNS names. CN alone is insufficient for modern hostname verification. RSA key is private, should be mode 0600; do not share it. A self-signed certificate is suitable for controlled evaluation; use a verified trust chain in production.

Only TLS 1.2 and 1.3 are enabled. Port 80 is not published. FTP is separate from HTTPS and is not secured by NGINX TLS.

```sh
docker exec nginx nginx -t
docker exec nginx openssl x509 -in /etc/nginx/ssl/inception.crt \
    -noout -subject -issuer -dates -ext subjectAltName
for version in 1.0 1.1 1.2 1.3; do
    printf 'TLS %s: ' "$version"
    curl -ks --max-time 5 --tlsv"$version" --tls-max "$version" \
        -o /dev/null -w '%{http_code}\n' https://sklaokli.42.fr
done
curl -v --max-time 5 http://sklaokli.42.fr
```

Expected from previous tests: TLS 1.0/1.1 fail, TLS 1.2/1.3 return 200, port 80 fails. curl -k disables trust/hostname verification; useful for local testing, not a production security practice. TLS rejection can also be influenced by client support; inspect NGINX configuration for proof.

**Q: What happens when opening WordPress?** DNS/hosts resolves name, TCP connects to port 443, TLS negotiates and establishes keys, NGINX selects virtual host, serves files or passes PHP through FastCGI, PHP reads/writes MariaDB and may get cached objects from Redis, then NGINX sends the HTTPS response.

## 10. MariaDB and SQL

```text
 START
   |
   v
 Existing completed database? -- yes --> start normal server
   |
   no
   v
 Initialize system tables if needed
   |
   v
 Start private socket-only server
   |
   v
 Wait until accessible (bounded retries)
   |
   v
 Create database -> create users -> grant privileges
   |
   v
 Stop temporary server -> mark complete -> exec mariadbd
```

| Relational concept | Meaning |
|---|---|
| Database → table → row → column | Organizes records and attributes |
| Primary / foreign key | Unique row identity / enforced relationship |
| Index | Faster reads; extra storage and write cost |
| SQL | SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, DROP, GRANT |
| Transaction | Group of operations performed as a unit |
| ACID | Atomicity, consistency, isolation, durability |
| InnoDB | Transactions, redo logs and crash recovery |

MariaDB uses TCP 3306 for network clients and Unix socket for local clients. Users are identified by user@host; root@localhost is different from wp_user@%. The percent host wildcard allows connections from other hosts, not unlimited privileges. Root is administration; WordPress uses a restricted application account granted only its database. User database names should be validated and SQL string literals correctly escaped. SQL parameters are preferable in applications; bootstrap scripts must carefully handle identifiers and secrets.

Why the initialization diagram matters: Debian's image already contained system tables, but not the application database/user. A pending marker distinguishes incomplete initialization. Never rerun initialization blindly against existing data.

FLUSH PRIVILEGES reloads grant data when necessary; CREATE USER, ALTER USER and GRANT normally take effect directly. Passwords are not SQL identifiers; use correct quoting and escape rules. Underscores/percent signs can have wildcard meaning in database-level grants.

```sh
docker exec mariadb sh -c '
    export MYSQL_PWD="$(cat /run/secrets/db_password)"
    mariadb -u "$MYSQL_USER" "$MYSQL_DATABASE" \
        -e "SELECT DATABASE(), CURRENT_USER(); SHOW TABLES; SHOW GRANTS;"
'
docker exec wordpress wp db check --allow-root
```

Do not publish the full SHOW GRANTS output if it includes password hashes. MYSQL_PWD here is transient but still visible to privileged processes. Prefer prompted credentials for interactive use where practical.

Important WordPress tables: wp_posts, wp_postmeta, wp_users, wp_usermeta, wp_options, wp_comments, wp_terms, wp_term_taxonomy, wp_term_relationships. Prefix may be configurable. Passwords are hashed, not plain-text records.

**Q: Why not run WordPress as root database user?** Least privilege limits impact of compromised application.

**Q: Why did MariaDB show ready but WP fail originally?** Server availability alone did not prove application account, database or grants existed. Authenticating and querying the intended DB tests the actual dependency.

**Q: What if MariaDB crashes?** Docker can restart service; data volume stays; InnoDB attempts crash recovery. Brief application failures are possible. Restart is not backup.

## 11. WordPress, PHP and PHP-FPM

```text
 NGINX -- static asset? -- yes --> read file
           |
           no / PHP
           v
       FastCGI :9000
           |
       FPM master
           |
     +-----+-----+
     v     v     v
   worker worker worker    (www-data)
           |
      WordPress PHP
       /          \
   MariaDB       Redis
  source data     cache
```

PHP interprets server-side code; PHP-FPM is FastCGI Process Manager, not a web server. A master manages worker pool. NGINX delegates PHP files, FPM executes scripts, PHP uses extensions to access DB/Redis. FPM listener 9000 is internal. PHP CLI runs scripts/commands directly; WP-CLI is a PHP command-line interface for WordPress automation.

Pool settings: user and group www-data; listen 0.0.0.0:9000; pm dynamic adjusts number of workers between configured thresholds; pm.max_children caps concurrent child workers. clear_env controls passing environment to PHP workers; avoid unnecessarily exposing secrets. Increased worker count can raise memory use.

WordPress core download creates code only; wp config create defines DB connection; wp core install creates DB schema and admin/site settings; wp user create creates author. Existing installation is checked to avoid overwriting persistent data. Entrypoint checks authenticated DB readiness with bounded retries, configures Redis plugin/drop-in, fixes ownership, then exec php-fpm8.2 -F.

Roles: administrator manages site, plugins and users; editor manages content including others; author publishes own posts; contributor writes but cannot publish; subscriber has limited access. Your administrator sklaokli and author visitor satisfy the intended separation; check exact subject username prohibition (avoid admin/administrator and variants). Linux www-data is unrelated to WordPress users.

wp-config.php holds DB settings, salts and runtime constants. Do not expose it via HTTP. WP authentication cookies rely on salts; password hashes are stored in DB. PHP-FPM should only run intended existing script paths; validate location rules to avoid exposing sensitive files.

```sh
docker exec wordpress wp core version --allow-root
docker exec wordpress wp core is-installed --allow-root
docker exec wordpress wp user list --allow-root
docker exec wordpress wp post list --allow-root
docker exec wordpress wp plugin list --allow-root
docker exec wordpress wp db check --allow-root
```

**Q: Why two containers for NGINX and WordPress?** Separate concerns, independent processes and configuration; shared filesystem lets NGINX serve assets and FPM access PHP, private network carries FastCGI.

## 12. Redis

```text
 WordPress needs an object
            |
            v
       Check Redis
         /     \
       HIT     MISS
        |        |
        |        v
        |     MariaDB query
        |        |
        |     Cache result
        |        |
        +--------+
            |
            v
       Return object

 Observed: 539 hits / 645 lookups = 83.6%
 HIT  [#################---] 83.6%
 MISS [###-----------------] 16.4%
```

Redis is an in-memory key/value data store. Here it caches WordPress objects, not entire pages or authoritative SQL data. TTL expires keys; eviction removes keys under memory pressure; invalidation prevents outdated results when records change.

Redis Object Cache plugin creates object-cache.php drop-in; PHP extension PhpRedis is the client. WP_REDIS_HOST=redis, port 6379, password from scoped secret. Redis authenticates clients; private bridge and no host publishing reduce exposure. Password authentication alone does not encrypt network traffic.

Redis can persist with RDB snapshots and AOF logs, but this implementation treats it as disposable cache. A restart may make requests slower until cache warms; authoritative records remain in MariaDB. Avoid FLUSHALL on shared production Redis. The Makefile cache-flush invokes WordPress cache flush.

```sh
docker exec wordpress wp redis status --allow-root
docker exec redis sh -c '
    export REDISCLI_AUTH="$(cat /run/secrets/wp_redis_password)"
    redis-cli INFO stats | grep -E "^keyspace_(hits|misses):"
    redis-cli DBSIZE
'
```

Previously observed 539 hits, 106 misses, 79 keys: hit ratio = 539/(539+106) ≈ 83.6%. Cumulative Redis stats are not a direct website latency measurement. The Redis memory-overcommit warning concerns kernel policy/background operations, not proof of a broken cache; do not alter host-wide sysctl merely to suppress it.

## 13. FTP

```text
 ACTIVE MODE                 PASSIVE MODE
 FTP client     Server       FTP client     Server
     |-- :21 ----->|             |-- :21 ----->|
     |<-- data ----|             |-- data ---->|
     |             |             |  passive    |
 Server initiates data       Client initiates data

 FTP client -> vsftpd -> shared WordPress volume
                             ^
                             |
                      PHP-FPM / WordPress
```

Control connection uses port 21 for commands/authentication. The separate data connection carries listings and files. Passive ports must be published and reachable; otherwise login may succeed while listing/download times out.

vsftpd implements FTP. Your FTP account maps file access to an identity compatible with www-data (UID/GID 33 as observed). The shared WordPress volume is mounted RW. chroot restricts the filesystem view; it is not a complete security sandbox. A writable root must be explicitly supported by the chosen vsftpd configuration. Verify exact guest mapping, chroot and passive range in the current config.

Plain FTP transmits credentials and data without encryption. Localhost-only publication is appropriate for this controlled lab; production would require secure alternatives such as FTPS or SFTP (SFTP is a different protocol over SSH). FTP is a separate bonus endpoint, not an HTTP virtual host. FTP user with site write access could modify executable PHP, so treat it as privileged.

```sh
curl --user ftpuser --max-time 15 ftp://127.0.0.1/
printf 'Inception FTP test\n' >/tmp/inception-ftp-test.txt
curl --user ftpuser --max-time 15 -T /tmp/inception-ftp-test.txt ftp://127.0.0.1/
docker exec wordpress cat /var/www/html/inception-ftp-test.txt
curl --user ftpuser --max-time 15 ftp://127.0.0.1/inception-ftp-test.txt
curl --user ftpuser --max-time 15 -Q 'DELE inception-ftp-test.txt' ftp://127.0.0.1/
rm -f /tmp/inception-ftp-test.txt
```

These commands prompt for FTP password. Confirm no unrelated file with that name exists before upload/delete. Your previous listing, upload, cross-container read, download and delete succeeded. Negative tests still useful: wrong password, anonymous login, chroot traversal, host exposure. Verify no private data is accessible outside the intended volume.

**Q: How prove FTP points at WordPress volume?** Compare docker inspect mounts and upload a uniquely named harmless file through FTP, then read it in WordPress. Delete afterward.

## 14. Adminer, static website and GoAccess

```text
 Adminer:  Browser -> NGINX -> Adminer -> MariaDB
 Popcat:   Browser -> NGINX -> Python HTTP -> HTML/JS

 GoAccess:
  NGINX -- writes --> access.log -- reads --> GoAccess
     ^                                          |
     |                generated HTML            |
     +------------------------------------------+
     |
  Browser <--- HTTPS HTML + WSS live updates
```

Adminer is a lightweight PHP database web UI. Browser talks HTTPS to NGINX, which proxies HTTP to Adminer port 8080. Adminer connects to mariadb:3306 with DB credentials. It is not a database and needs no separate DB volume. Login uses MariaDB server name, application username, password and DB name. Do not use root for routine operations.

Static service contains HTML/CSS/JS and uses Python http.server on 8082. No PHP/database required; browser JS handles interaction. NGINX HTTPS proxies to it. Static files are copied into image at build time; changes require rebuild. PHP/Python development servers are acceptable for an isolated learning stack but not production-grade servers.

GoAccess parses NGINX access logs in COMBINED format to produce metrics, writes HTML to goaccess_html, and serves real-time updates via WebSocket on 8081. NGINX serves generated HTML and proxies WebSocket upgrade. WebSocket starts as HTTP request with Upgrade and Connection headers; successful handshake responds 101 Switching Protocols and keeps a bidirectional connection. WSS means TLS-protected WebSocket.

Log format includes client address, time, request, status, bytes, referer, user agent. Valid parsed requests do not mean all HTTP responses succeeded. A 404 or 502 can still be valid log lines. Distinguish unique visitor estimates from actual individuals. Your dashboard showed valid parsing and requests; verify WebSocket receives incremental updates after making requests.

```sh
make logs-goaccess
docker exec nginx tail -n 10 /var/log/nginx/access.log
for host in sklaokli.42.fr adminer.sklaokli.42.fr goaccess.sklaokli.42.fr popcat.sklaokli.42.fr; do
    printf '%-30s ' "$host"
    curl -ksS --max-time 10 -o /dev/null -w 'HTTP %{http_code}\n' "https://$host"
done
```

Expected once initialized: all four return HTTP 200. Browser DevTools Network → WS can verify WebSocket handshake and messages; HTTP 200 alone does not prove live updates.

## 15. POSIX shell and entrypoints

Your entrypoints use #!/bin/sh, POSIX syntax and set -eu. Know the difference between POSIX sh and Bash: arrays, [[ ]], process substitution and pipefail are not portable POSIX sh features.

| Construct | Explanation |
|---|---|
| set -e | exit on certain unhandled nonzero statuses; exceptions include tests, conditions and some lists |
| set -u | error on expansion of an unset variable |
| ${VAR:?message} | fail if missing or empty |
| ${VAR:-default} | use default if missing or empty |
| "$(command)" | command substitution, strips trailing newlines |
| "$variable" | prevent field splitting and glob expansion |
| [ -f "$file" ] | test regular file |
| [ -d "$dir" ] | test directory |
| case | pattern matching, useful for whitelist validation |
| until | execute until condition succeeds |
| $((n + 1)) | arithmetic expansion |
| > /dev/null 2>&1 | hide stdout and stderr |
| >&2 | write diagnostic to stderr |
| trap | handle signals/cleanup |
| wait "$pid" | wait for a background child |
| exec command | replace current shell with command |

set -e cannot detect every failure in pipelines; POSIX returns status of the final pipeline command. Avoid hiding important errors behind || true. tr -d '\r\n' strips CR/LF from the generated secret files; appropriate for single-line secrets but not arbitrary multi-line passwords. Quoted heredoc delimiters disable expansion; unquoted delimiters expand variables and command substitutions. Shell escaping and SQL escaping are distinct.

Idempotence means repeating initialization does not create duplicate users, overwrite installed site data or reset passwords. Check meaningful success state, not just whether a directory exists. Use bounded retries for external readiness, not an endless busy loop. Temporary initialization daemon should be shut down even on failure. Avoid logging secrets.

```sh
find srcs/requirements -type f -name '*.sh' -exec sh -n {} \;
find srcs/requirements -type f -name '*.sh' -exec shellcheck -s sh {} +
# Formatting only, optional:
find srcs/requirements -type f -name '*.sh' -exec shfmt -ln posix -i 4 -ci -w {} +
```

sh -n checks parse syntax; ShellCheck statically detects many mistakes; shfmt changes layout. None proves application behavior.

## 16. GNU Make

Make maps targets to prerequisites and recipes; recipes usually start with a literal tab. Targets represent files unless declared .PHONY. Make variables use $(VAR); shell variables in recipes often need $$ to pass a literal dollar through Make. := expands immediately, = recursively expands, ?= sets when undefined, += appends. @ suppresses recipe echo, not command output. Order-only prerequisites after | must exist but do not trigger rebuild solely due to timestamps.

Your Makefile is the operational interface, not an application build compiler:

| Target | Behavior |
|---|---|
| make / all | setup, build images, then start |
| setup | verify .env, generate missing secrets when safe, create data dirs |
| build | build images |
| up | start/recreate containers in detached mode |
| down | remove containers/network, preserve volumes |
| stop/start | stop/start existing containers, not pause/unpause |
| clean | down and remove project images |
| fclean | destructive full project reset including host data and generated secrets |
| re | fclean then all; destructive |
| info | URLs only |
| credentials | print credentials explicitly in private terminal |
| status/logs | inspect state and recent logs |
| sh-<service> / logs-<service> | shell/logs for specific service |
| cache-flush | flush WordPress object cache |
| sandbox | disposable Debian shell |
| help | list documented targets |

The Makefile exports DATA_PATH under /home/<login>/data; inspect final environment handling if asked about override behavior. Do not run make down/fclean against a different project inadvertently. Running make up after editing Dockerfiles may not rebuild existing images; use make or make build first. Compose recreates services when applicable configuration/images change.

**Q: Why .PHONY?** A file named build or clean must not accidentally prevent the recipe.
**Q: Why recursive make after build?** Sequential execution prevents parallel make from starting containers before the intended build completes.

## 17. Security and threat model

This is a local educational infrastructure, not an internet-ready production deployment. Explain what you did and what you intentionally did not implement.

| Threat | Existing mitigation | Remaining consideration |
|---|---|---|
| Plain web traffic | HTTPS only, TLS 1.2/1.3 | self-signed trust needs verification |
| Direct database access | no published SQL port, scoped account | all services share bridge; not micro-segmented |
| Credential exposure | scoped file secrets, ignored .env/secrets, quiet logging | host/root can read; wp-config contains DB password |
| Accidental source changes | NGINX read-only file mount | FTP/WP writers can still alter PHP |
| Lost container | persistent volumes, restart policy | no off-host backup or HA |
| Malicious images | dedicated Dockerfiles, fixed Debian release | pin digests/packages and audit supply chain |
| Unauthorized FTP | password auth, intended local-only publishing, chroot | plain FTP; trusted user has web tree write access |
| Adminer/GoAccess exposure | routed through TLS | TLS alone does not authorize users; restrict production access |

Other production considerations: non-root defaults where compatible, least privileges, no Docker socket, drop unnecessary capabilities, resource limits, backups, monitoring, rate limiting, access restrictions for admin dashboards, secure FTP alternative, dependency updates and log rotation. Do not claim these are implemented unless verified.

## 18. Troubleshooting by layers

```text
 Site unavailable
       |
       v
 Does hostname resolve? --- no ---> hosts / DNS
       | yes
       v
 TCP port reachable? ------ no ---> Docker ports / WSL
       | yes
       v
 TLS handshake succeeds? -- no ---> certificate / protocols
       | yes
       v
 HTTP status is 200? ------ no ---> NGINX / upstream / files
       | yes
       v
 Features work? ----------- no ---> DB / Redis / FTP / WS
       | yes
       v
    Verified
```

Always diagnose the first failing layer instead of resetting everything.

1. Compose syntax: config --quiet.
2. Container state: make status; inspect restart count and logs.
3. DNS and ports: getent hosts, docker ps, docker network inspect.
4. TLS: curl -kv, openssl certificate, nginx -t.
5. Backend readiness: wp db check, php-fpm process, redis status.
6. Application: WordPress users/plugins and database grants.
7. Filesystem: mount paths, ownership, read-only flags and directory traversal.

| Symptom | Likely explanation / next diagnostic |
|---|---|
| YAML line 7 expected key | malformed depends_on mixing list/map; config --quiet |
| Initial 403 | WordPress core still downloading, missing index or permissions |
| Persistent 403 | inspect files, permissions, index and NGINX error log |
| 502 connection refused to FastCGI | PHP-FPM not listening; inspect WordPress startup |
| MariaDB ready but WP waits | verify app DB/account/password/grants, not just server ping |
| Adminer timeout | verify container/upstream DNS and HTTP listener |
| Windows curl stuck after ALPN | compare WSL curl; host forwarding/loopback issue |
| Redis disconnected | inspect password, plugin/drop-in, PHP extension and hostname |
| FTP connects but listing hangs | passive port mapping/NAT/firewall/advertised address |
| FTP upload denied | ownership, directory mode, vsftpd write setting, mount RW |
| GoAccess empty/stale | log path/format/permissions, shared output, WebSocket |
| Data lost | inspect volume mappings, distinguish down from fclean |

Previous WSL incident: all sites worked inside Debian but Windows TLS stalled. Your host-specific wsl-docker-fix workaround restored connectivity; it adjusts an iptables NAT rule for loopback TCP 443 and may need reapplication after Docker/WSL restarts. It is environment-specific, not a required project service. Do not apply unrelated firewall changes blindly on the evaluation VM.

## 19. Evaluation runbook

### Before launching

```sh
git status --short
git diff --check
git ls-files -- secrets/ srcs/.env
git ls-files srcs/.env.example README.md DEV_DOC.md USER_DOC.md
find srcs -name '*.bak'
find srcs/requirements -name '*.sh' -exec sh -n {} \;
find srcs/requirements -name '*.sh' -exec shellcheck -s sh {} +
docker compose --env-file srcs/.env -f srcs/docker-compose.yml config --quiet
```

Expected: only secrets/.gitkeep tracked under secrets and no real .env; no backup files; syntax clean. Confirm all required files in Git and evaluator can access the correct branch/commit.

### Demonstrate startup and all services

```sh
make
make status
make info
docker ps --format 'table {{.Names}}\t{{.Ports}}'
for s in nginx wordpress mariadb redis adminer goaccess static ftp; do
    printf '%-12s ' "$s"
    docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' "$s"
done
```

Wait for WordPress initialization; container Up is not necessarily application-ready. Run the four-host HTTPS test in section 14, TLS test in section 9, WordPress user and DB checks, Redis connection/stats, and FTP upload/read/delete test. Open Adminer, run a read-only query, demonstrate Popcat interaction, and show GoAccess live update.

### Verify persistence

Create a uniquely named harmless post through WordPress UI or WP-CLI and record its ID, and optionally upload a harmless asset to the WordPress volume. Run make down and make up, wait for readiness, verify both still exist and user accounts remain. Remove test content afterward. This is stronger than checking only the initial default post. Verify database and WordPress volumes with docker volume inspect.

### Verify recovery

In the lab and with no active work, terminate a service through Docker or send TERM to a daemon as in your previous WordPress test. Check restart count, logs and HTTPS status. A manually issued docker stop is not a crash test with unless-stopped. If NGINX holds a stale upstream IP after recreation, inspect DNS and reload it.

### Clean initialization

Only after backing up anything needed and receiving permission to destroy data, test make fclean then make. Verify all eight services, fresh users, new secrets, HTTPS, DB/cache, FTP and correct volumes. Your earlier complete clean reset was before FTP was added; repeat the final eight-service version if needed. A genuine fresh clone on the intended Linux VM is the strongest reproducibility test; do not rely on your WSL tweaks.

## 20. Mock defense — rapid-fire questions

Use these as flashcards: hide the answer, speak for 30–60 seconds, then prove it with a command.

| Question | Answer |
|---|---|
| What is Inception? | Multi-container self-hosted web stack, built from custom Dockerfiles and orchestrated with Compose. |
| Docker vs VM? | Shared kernel isolated processes vs independent guest kernel on virtual hardware. |
| Namespace vs cgroup? | Visibility/isolation vs resource accounting/control. |
| Image vs container? | Immutable template vs running/stopped instance with writable layer. |
| What is a registry? | Image distribution storage; tag reference can change, digest identifies content. |
| Why slim Debian? | Smaller stable user space with package ecosystem and native PHP version. |
| Why no latest tag? | Explicit release avoids accidental major-version changes; still mutable. |
| RUN vs ENTRYPOINT? | Build-time execution vs container startup executable. |
| EXPOSE vs ports? | Metadata/internal declaration vs host publication. |
| CMD vs ENTRYPOINT? | Defaults/arguments vs primary invocation. |
| Why exec? | Replace shell so daemon controls container lifecycle. |
| What is PID 1? | Main process in namespace, special signals/orphan handling. |
| SIGTERM vs SIGKILL? | Graceful signal that can be handled vs uncatchable termination. |
| Does restart policy ensure uptime? | No; restarts exits but cannot fix misconfiguration or guarantee availability. |
| Why one service per container? | Clear ownership/lifecycle and independent configuration, networking and updates. |
| Why depends_on not enough? | Started is not ready. |
| Why remove healthchecks? | Simplified configuration, retain bounded startup checks; accept brief cold-start unavailability. |
| What is Docker DNS? | Service-name resolution on user-defined network. |
| Why not localhost for DB? | Loopback is local to each container namespace. |
| Bridge vs host network? | Separate networking namespace and virtual bridge vs shared host network. |
| Can Redis be reached without expose? | Yes, by peers on same network if listening and permitted. |
| What is NAT? | Address/port translation; Docker uses it for published ports. |
| Why edit hosts? | Local names need to resolve to reachable web host IP; does not configure NGINX. |
| Named volume vs bind mount? | Docker volume object vs direct host path; project uses named volumes with bind-backed local driver. |
| What is nocopy? | Prevent automatic propagation of target's image files into empty volume. |
| Why two main volumes? | Separate DB files and application files. |
| Where is a post stored? | MariaDB, typically wp_posts and associated tables. |
| Where is uploaded image stored? | WordPress file volume, typically wp-content/uploads; metadata in DB. |
| Why NGINX RO? | Serve files without writing to site volume. |
| Does deleting container lose data? | Writable layer yes; named volume no unless removed. |
| What is a secret? | Sensitive file scoped to authorized services, not automatically encrypted in local Compose. |
| Why .env? | Non-secret configuration outside code; Compose interpolation/injection. |
| Is .gitignore encryption? | No, merely ignore rules. |
| Why not regenerate missing passwords? | Existing DB/site may use old password; mismatch breaks auth. |
| Why self-signed TLS? | Local evaluation without public CA; encryption but explicit trust needed. |
| TLS vs HTTPS? | TLS protects transport; HTTPS is HTTP over TLS. |
| What is SAN? | Names/IPs certificate is valid for. |
| What is SNI? | TLS client hostname indication for selecting virtual host/certificate. |
| Why 443, not 80? | HTTPS endpoint only; no plain HTTP published. |
| What is a reverse proxy? | Server-side intermediary forwarding client requests to backend. |
| Is PHP-FPM an HTTP server? | No; speaks FastCGI. |
| Why wp config and WP install separate? | Configuration connects DB; installation creates schema/site records. |
| Why database root not WP? | Least privilege. |
| What does user@% mean? | Account accepts connections matching wildcard hosts, still constrained by grants. |
| ACID? | Atomicity, consistency, isolation, durability. |
| Why private MariaDB init socket? | Configure DB before exposing regular network listener. |
| What is Redis? | In-memory data store, used as object cache. |
| Is Redis persistent here? | Cache treated as disposable; authoritative data remains in DB. |
| Cache hit/miss? | Found cached data vs need to retrieve/recompute. |
| Adminer vs MariaDB? | Management client UI vs actual database engine. |
| What makes Popcat static? | HTML/CSS/JS served as files; interaction executes in browser. |
| GoAccess role? | Parses access logs, produces dashboard and WebSocket updates. |
| What is WebSocket? | Persistent bidirectional protocol established via HTTP upgrade. |
| FTP vs SFTP? | FTP separate control/data channels; SFTP file transfer over SSH. |
| Why passive FTP? | Client initiates data connection, often easier behind NAT. |
| Why map to www-data? | Shared files must have compatible numeric ownership. |
| What is chroot? | Restricts apparent filesystem root, not equivalent to full isolation. |
| Why ftp is risky? | Plain credentials and ability to modify executable website files. |
| make stop vs down? | Stop existing containers vs remove them and network. |
| make clean vs fclean? | Remove containers/images vs additionally remove volumes, host data, secrets. |
| What does shellcheck prove? | Static shell quality checks, not end-to-end functionality. |
| Why no infinite sleep? | Main service should be real foreground process, not artificial keepalive. |
| How prove persistence? | Create data, recreate containers, read same data, inspect mounts. |
| How prove bonus functionality? | Redis stats; FTP cross-container upload/download/delete; Adminer query; static UI; live logs. |

## 21. Final checklist and study plan

### Evidence already observed in earlier testing

- [x] Four web hosts returned 200 after initialization.
- [x] TLS 1.2/1.3 accepted; 1.0/1.1 rejected in curl tests.
- [x] Port 80 connection refused.
- [x] WordPress installed; administrator and author listed.
- [x] MariaDB application user and database grants verified; WordPress table checks OK.
- [x] Redis plugin active, drop-in valid, connected; hits and misses observed.
- [x] Adminer query returned WordPress data.
- [x] GoAccess dashboard rendered and parsed logs.
- [x] Static Popcat rendered and interacted.
- [x] FTP listing, upload, shared file read, download and deletion tested.
- [x] WordPress data/users persisted after down/up before FTP addition.
- [x] WordPress TERM recovery verified.
- [x] Git checks clean, no .bak files, shell syntax and ShellCheck without diagnostics.

### Remaining high-value checks

- [ ] Compare exact final subject/evaluation sheet, including base release, VM, required documentation and bonus rules.
- [ ] Verify final eight-service cold start from clean clone/empty data in evaluation-like VM; only destructive reset with consent.
- [ ] Verify final mount modes, FTP passive bindings and anonymous/wrong-password rejection.
- [ ] Demonstrate GoAccess live WebSocket messages, not merely dashboard HTTP 200.
- [ ] Verify persistence with newly created data, not just initial default content.
- [ ] Verify final PID 1, restart behavior and requested service connectivity.
- [ ] Review current README.md, DEV_DOC.md, USER_DOC.md against actual files, including FTP, no healthchecks and credentials target.

### Study order

1. Draw architecture from memory, including both main volumes and protocols.
2. Explain containers/images, networking, startup, PID 1 and storage.
3. Explain HTTPS, NGINX and PHP-FPM request flow.
4. Explain MariaDB initialization, accounts and WordPress persistence.
5. Explain each bonus service and demonstrate its functionality.
6. Explain shell and Makefile choices and tradeoffs.
7. Practice an intentional failure and identify the failing layer without resetting.
8. Run a mock evaluation from the checklist with no notes, then fill knowledge gaps.

## 22. Authoritative reference material

- Docker overview: https://docs.docker.com/get-started/docker-overview/
- Dockerfile reference: https://docs.docker.com/reference/dockerfile/
- Docker networking: https://docs.docker.com/engine/network/
- Docker volumes: https://docs.docker.com/engine/storage/volumes/
- Compose startup order: https://docs.docker.com/compose/how-tos/startup-order/
- Compose secrets: https://docs.docker.com/compose/how-tos/use-secrets/
- Restart policies: https://docs.docker.com/engine/containers/start-containers-automatically/
- NGINX documentation: https://nginx.org/en/docs/
- NGINX HTTPS: https://nginx.org/en/docs/http/configuring_https_servers.html
- PHP-FPM: https://www.php.net/manual/en/install.fpm.php
- MariaDB documentation: https://mariadb.com/docs/
- WP-CLI commands: https://developer.wordpress.org/cli/commands/
- Redis commands: https://redis.io/docs/latest/commands/
- vsftpd Debian manual: https://manpages.debian.org/bookworm/vsftpd/vsftpd.conf.5.en.html
- GoAccess: https://goaccess.io/man
- GNU Make manual: https://www.gnu.org/software/make/manual/
- POSIX shell: https://pubs.opengroup.org/onlinepubs/9799919799/utilities/V3_chap02.html

**Final advice:** The strongest defense answer explains what happens, why you selected it, the limitation, and how you can prove it. Do not memorize a claim that your current code does not actually implement.
