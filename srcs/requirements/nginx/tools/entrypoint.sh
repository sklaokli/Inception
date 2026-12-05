#!/bin/sh
set -eu

: "${DOMAIN_NAME:?DOMAIN_NAME is required}"

sed -i "s|__DOMAIN_NAME__|${DOMAIN_NAME}|g" /etc/nginx/conf.d/default.conf

mkdir -p /etc/nginx/ssl

if [ ! -f "/etc/nginx/ssl/inception.crt" ] || [ ! -f "/etc/nginx/ssl/inception.key" ]; then
    openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
        -keyout /etc/nginx/ssl/inception.key \
        -out /etc/nginx/ssl/inception.crt \
        -subj "/C=TH/ST=Bangkok/L=Bangkok/O=42Bangkok/OU=Student/CN=${DOMAIN_NAME}" \
        2>/dev/null
    chmod 600 /etc/nginx/ssl/inception.key
fi

exec nginx -g "daemon off;"
