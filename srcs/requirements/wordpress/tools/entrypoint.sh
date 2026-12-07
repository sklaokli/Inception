#!/bin/sh
set -eu

if [ -f "/run/secrets/db_password" ]; then
    MYSQL_PASSWORD=$(tr -d '\r\n' < /run/secrets/db_password)
fi

if [ -f "/run/secrets/wp_admin_password" ]; then
    WP_ADMIN_PASSWORD=$(tr -d '\r\n' < /run/secrets/wp_admin_password)
fi

if [ -f "/run/secrets/wp_user_password" ]; then
    WP_USER_PASSWORD=$(tr -d '\r\n' < /run/secrets/wp_user_password)
fi

if [ -f "/run/secrets/wp_redis_password" ]; then
	WP_REDIS_PASSWORD=$(tr -d '\r\n' < /run/secrets/wp_redis_password)
fi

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

mkdir -p /var/www/html /run/php

if [ ! -f "/var/www/html/wp-config.php" ] || ! wp core is-installed --path=/var/www/html --allow-root 2>/dev/null; then
    if [ ! -f "/var/www/html/wp-includes/version.php" ]; then
        echo "Downloading WordPress..."
        wp core download --path=/var/www/html --allow-root
    fi

    if [ ! -f "/var/www/html/wp-config.php" ]; then
        echo "Configuring wp-config.php..."
        wp config create \
            --path=/var/www/html \
            --dbname="${MYSQL_DATABASE}" \
            --dbuser="${MYSQL_USER}" \
            --dbpass="${MYSQL_PASSWORD}" \
            --dbhost="mariadb:3306" \
            --allow-root
    fi

    echo "Waiting for MariaDB..."
    until wp db check --path=/var/www/html --allow-root >/dev/null 2>&1; do
        sleep 2
    done

    if ! wp core is-installed --path=/var/www/html --allow-root 2>/dev/null; then
        echo "Installing WordPress..."
        wp core install \
            --path=/var/www/html \
            --url="https://${DOMAIN_NAME}" \
            --title="${WP_TITLE}" \
            --admin_user="${WP_ADMIN_USER}" \
            --admin_password="${WP_ADMIN_PASSWORD}" \
            --admin_email="${WP_ADMIN_EMAIL}" \
            --skip-email \
            --allow-root
    fi

    if ! wp user get "${WP_USER}" --path=/var/www/html --allow-root >/dev/null 2>&1; then
        echo "Creating secondary WordPress user..."
        wp user create \
            "${WP_USER}" "${WP_USER_EMAIL}" \
            --path=/var/www/html \
            --role=author \
            --user_pass="${WP_USER_PASSWORD}" \
            --allow-root
    fi

    chown -R www-data:www-data /var/www/html
    echo "WordPress initialized successfully."
fi

if wp core is-installed --path=/var/www/html --allow-root 2>/dev/null; then
    wp config set WP_REDIS_HOST "redis" --path=/var/www/html --allow-root
    wp config set WP_REDIS_PORT 6379 --raw --path=/var/www/html --allow-root
    wp config set WP_REDIS_PASSWORD "${WP_REDIS_PASSWORD}" --path=/var/www/html --allow-root

    if ! wp plugin is-installed redis-cache --path=/var/www/html --allow-root >/dev/null 2>&1; then
        wp plugin install redis-cache --activate --path=/var/www/html --allow-root
    elif ! wp plugin is-active redis-cache --path=/var/www/html --allow-root >/dev/null 2>&1; then
        wp plugin activate redis-cache --path=/var/www/html --allow-root
    fi

    wp redis enable --path=/var/www/html --allow-root || true
fi

chown -R www-data:www-data /var/www/html /run/php

exec php-fpm8.2 -F
