#!/bin/sh
set -eu

readonly WP_DIR="/var/www/html"
readonly RUN_DIR="/run/php"

# Load Docker secrets.
if [ -f "/run/secrets/db_password" ]; then
    MYSQL_PASSWORD=$(tr -d '\r\n' </run/secrets/db_password)
fi

if [ -f "/run/secrets/wp_admin_password" ]; then
    WP_ADMIN_PASSWORD=$(tr -d '\r\n' </run/secrets/wp_admin_password)
fi

if [ -f "/run/secrets/wp_user_password" ]; then
    WP_USER_PASSWORD=$(tr -d '\r\n' </run/secrets/wp_user_password)
fi

if [ -f "/run/secrets/wp_redis_password" ]; then
    WP_REDIS_PASSWORD=$(tr -d '\r\n' </run/secrets/wp_redis_password)
fi

# Validate required variables.
: "${DOMAIN_NAME:?DOMAIN_NAME is required}"
: "${MYSQL_DATABASE:?MYSQL_DATABASE is required}"
: "${MYSQL_USER:?MYSQL_USER is required}"
: "${MYSQL_PASSWORD:?MYSQL_PASSWORD is required}"
: "${WP_TITLE:?WP_TITLE is required}"
: "${WP_ADMIN_USER:?WP_ADMIN_USER is required}"
: "${WP_ADMIN_PASSWORD:?WP_ADMIN_PASSWORD is required}"
: "${WP_ADMIN_EMAIL:?WP_ADMIN_EMAIL is required}"
: "${WP_USER:?WP_USER is required}"
: "${WP_USER_PASSWORD:?WP_USER_PASSWORD is required}"
: "${WP_USER_EMAIL:?WP_USER_EMAIL is required}"
: "${WP_REDIS_PASSWORD:?WP_REDIS_PASSWORD is required}"

if [ "${WP_ADMIN_USER}" = "${WP_USER}" ]; then
    echo "[WordPress] Error: Usernames must be different." >&2
    exit 1
fi

# Run WP-CLI with common arguments.
wp_cli() {
    wp --path="${WP_DIR}" --allow-root "$@"
}

# Prepare required directories.
mkdir -p "${WP_DIR}" "${RUN_DIR}"

# Download WordPress.
if [ ! -f "${WP_DIR}/wp-includes/version.php" ]; then
    echo "[WordPress] Downloading WordPress..."

    wp_cli core download
fi

# Configure WordPress.
if [ ! -f "${WP_DIR}/wp-config.php" ]; then
    echo "[WordPress] Creating configuration..."

    wp_cli config create \
        --dbname="${MYSQL_DATABASE}" \
        --dbuser="${MYSQL_USER}" \
        --dbpass="${MYSQL_PASSWORD}" \
        --dbhost="mariadb:3306" \
        --skip-check
fi

# Wait for MariaDB.
echo "[WordPress] Waiting for MariaDB..."

attempts=0

until wp_cli db query "SELECT 1;" \
    --connect-timeout=5 >/dev/null 2>&1; do

    attempts=$((attempts + 1))

    if [ "${attempts}" -ge 60 ]; then
        echo "[WordPress] Error: MariaDB is unavailable." >&2
        exit 1
    fi

    sleep 2
done

# Install WordPress.
if ! wp_cli core is-installed >/dev/null 2>&1; then
    echo "[WordPress] Installing WordPress..."

    wp_cli core install \
        --url="https://${DOMAIN_NAME}" \
        --title="${WP_TITLE}" \
        --admin_user="${WP_ADMIN_USER}" \
        --admin_password="${WP_ADMIN_PASSWORD}" \
        --admin_email="${WP_ADMIN_EMAIL}" \
        --skip-email
fi

# Create secondary user.
if ! wp_cli user get "${WP_USER}" >/dev/null 2>&1; then
    echo "[WordPress] Creating secondary user..."

    wp_cli user create \
        "${WP_USER}" "${WP_USER_EMAIL}" \
        --role=author \
        --user_pass="${WP_USER_PASSWORD}"
fi

# Configure Redis.
echo "[WordPress] Configuring Redis..."

wp_cli config set WP_REDIS_HOST "redis"
wp_cli config set WP_REDIS_PORT 6379 --raw
wp_cli config set WP_REDIS_PASSWORD "${WP_REDIS_PASSWORD}" --quiet

if ! wp_cli plugin is-installed redis-cache >/dev/null 2>&1; then
    wp_cli plugin install redis-cache
fi

if ! wp_cli plugin is-active redis-cache >/dev/null 2>&1; then
    wp_cli plugin activate redis-cache
fi

if [ ! -f "${WP_DIR}/wp-content/object-cache.php" ]; then
    if ! wp_cli redis enable; then
        echo "[WordPress] Warning: Redis cache could not be enabled." >&2
    fi
fi

# Set permissions.
chown -R www-data:www-data "${WP_DIR}" "${RUN_DIR}"
chmod 640 "${WP_DIR}/wp-config.php"

# Start PHP-FPM.
echo "[WordPress] Starting service..."

exec php-fpm8.2 -F
