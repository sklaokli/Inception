#!/bin/sh
set -eu

readonly DATA_DIR="/var/lib/mysql"
readonly RUN_DIR="/run/mysqld"
readonly INIT_MARKER="${DATA_DIR}/.initializing"

# Load Docker secrets.
if [ -f "/run/secrets/db_root_password" ]; then
    MYSQL_ROOT_PASSWORD=$(tr -d '\r\n' </run/secrets/db_root_password)
fi

if [ -f "/run/secrets/db_password" ]; then
    MYSQL_PASSWORD=$(tr -d '\r\n' </run/secrets/db_password)
fi

# Validate required variables.
: "${MYSQL_DATABASE:?MYSQL_DATABASE is required}"
: "${MYSQL_USER:?MYSQL_USER is required}"
: "${MYSQL_PASSWORD:?MYSQL_PASSWORD is required}"
: "${MYSQL_ROOT_PASSWORD:?MYSQL_ROOT_PASSWORD is required}"

case "${MYSQL_DATABASE}" in
    *[!a-zA-Z0-9_]*)
        echo "[MariaDB] Error: Invalid database name." >&2
        exit 1
        ;;
    mysql | sys | information_schema | performance_schema)
        echo "[MariaDB] Error: Cannot use a system database." >&2
        exit 1
        ;;
esac

case "${MYSQL_USER}" in
    root | *[!a-zA-Z0-9_]*)
        echo "[MariaDB] Error: Invalid database username." >&2
        exit 1
        ;;
esac

# Escape SQL string literals.
escape_sql() {
    printf '%s' "$1" | sed "s/'/''/g"
}

# Prepare required directories.
mkdir -p "${DATA_DIR}" "${RUN_DIR}"
chown mysql:mysql "${DATA_DIR}" "${RUN_DIR}"

# Initialize system tables.
if [ ! -d "${DATA_DIR}/mysql" ]; then
    echo "[MariaDB] Initializing system tables..."

    printf '%s\n' "installing" >"${INIT_MARKER}"

    mariadb-install-db \
        --user=mysql \
        --datadir="${DATA_DIR}" \
        --skip-test-db \
        >/dev/null

    printf '%s\n' "configuring" >"${INIT_MARKER}"
fi

# Configure the database.
if [ -f "${INIT_MARKER}" ]; then
    if [ "$(cat "${INIT_MARKER}")" = "installing" ]; then
        echo "[MariaDB] Error: Interrupted system-table installation." >&2
        exit 1
    fi

    SQL_ROOT_PASSWORD=$(escape_sql "${MYSQL_ROOT_PASSWORD}")
    SQL_USER_PASSWORD=$(escape_sql "${MYSQL_PASSWORD}")
    SQL_DATABASE_GRANT=$(printf '%s' "${MYSQL_DATABASE}" | sed 's/_/\\_/g')

    init_dir=$(mktemp -d "${RUN_DIR}/init.XXXXXX")
    init_socket="${init_dir}/mysql.sock"

    chown mysql:mysql "${init_dir}"

    echo "[MariaDB] Starting temporary database server..."

    mariadbd \
        --user=mysql \
        --datadir="${DATA_DIR}" \
        --socket="${init_socket}" \
        --pid-file="${init_dir}/mysql.pid" \
        --skip-networking \
        --skip-grant-tables &

    server_pid=$!

    # Stop the temporary server if initialization fails.
    cleanup() {
        kill -TERM "${server_pid}" 2>/dev/null || true
        wait "${server_pid}" 2>/dev/null || true
    }

    trap cleanup 0
    trap 'exit 1' HUP INT TERM

    attempts=0

    until mariadb-admin --no-defaults \
        --socket="${init_socket}" --user=root \
        ping >/dev/null 2>&1; do

        attempts=$((attempts + 1))

        if ! kill -0 "${server_pid}" 2>/dev/null ||
            [ "${attempts}" -ge 60 ]; then
            echo "[MariaDB] Error: Temporary server failed to start." >&2
            exit 1
        fi

        sleep 1
    done

    echo "[MariaDB] Configuring database and users..."

    mariadb \
        --no-defaults \
        --protocol=socket \
        --socket="${init_socket}" \
        --user=root \
        --binary-mode \
        --default-character-set=utf8mb4 <<EOF
FLUSH PRIVILEGES;

SET SESSION sql_mode = 'NO_BACKSLASH_ESCAPES';

CREATE DATABASE IF NOT EXISTS \`${MYSQL_DATABASE}\`;

CREATE USER IF NOT EXISTS '${MYSQL_USER}'@'%'
    IDENTIFIED BY '${SQL_USER_PASSWORD}';

ALTER USER '${MYSQL_USER}'@'%'
    IDENTIFIED BY '${SQL_USER_PASSWORD}';

GRANT ALL PRIVILEGES ON \`${SQL_DATABASE_GRANT}\`.*
    TO '${MYSQL_USER}'@'%';

ALTER USER 'root'@'localhost'
    IDENTIFIED BY '${SQL_ROOT_PASSWORD}';
EOF

    kill -TERM "${server_pid}"
    wait "${server_pid}"

    trap - 0 HUP INT TERM

    rm -f "${INIT_MARKER}"

    rmdir "${init_dir}"

    echo "[MariaDB] Initialization completed."
fi

# Start MariaDB.
echo "[MariaDB] Starting service..."

exec mariadbd \
    --user=mysql \
    --datadir="${DATA_DIR}"
