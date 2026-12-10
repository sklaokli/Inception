#!/bin/sh
set -eu

: "${DOMAIN_NAME:?DOMAIN_NAME is required}"

mkdir -p /var/www/goaccess

exec goaccess /var/log/nginx/access.log \
    -o /var/www/goaccess/index.html \
    --log-format=COMBINED \
    --real-time-html \
    --addr=0.0.0.0 \
    --port=8081 \
    --ws-url="wss://${DOMAIN_NAME}:443/goaccess-ws"