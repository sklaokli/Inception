#!/bin/sh
set -eu

if [ -f "/run/secrets/wp_redis_password" ]; then
	WP_REDIS_PASSWORD=$(tr -d '\r\n' < /run/secrets/wp_redis_password)
fi

: "${WP_REDIS_PASSWORD:?WP_REDIS_PASSWORD is required}"

exec redis-server \
    --daemonize no \
    --protected-mode yes \
    --bind 0.0.0.0 \
    --save "" \
    --requirepass "$WP_REDIS_PASSWORD"