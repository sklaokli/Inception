#!/bin/sh
set -eu

readonly CONF_DIR="/etc/nginx/conf.d"
readonly TEMPLATE_DIR="/etc/nginx/templates"
readonly SSL_DIR="/etc/nginx/ssl"
readonly SSL_CERT="${SSL_DIR}/inception.crt"
readonly SSL_KEY="${SSL_DIR}/inception.key"
readonly SSL_DOMAIN="${SSL_DIR}/.domain"

# Validate required variables.
: "${DOMAIN_NAME:?DOMAIN_NAME is required}"

case "${DOMAIN_NAME}" in
    *[!a-zA-Z0-9.-]*)
        echo "[Nginx] Error: Invalid domain name." >&2
        exit 1
        ;;
esac

# Prepare required directories.
mkdir -p "${CONF_DIR}" "${SSL_DIR}"

# Configure virtual hosts.
echo "[Nginx] Configuring virtual hosts..."

for template in "${TEMPLATE_DIR}"/*.conf; do
    filename=$(basename "${template}")

    sed "s|__DOMAIN_NAME__|${DOMAIN_NAME}|g" \
        "${template}" > "${CONF_DIR}/${filename}"
done

# Define certificate hostnames.
readonly TLS_NAMES="DNS:${DOMAIN_NAME},DNS:adminer.${DOMAIN_NAME},DNS:goaccess.${DOMAIN_NAME},DNS:popcat.${DOMAIN_NAME}"

# Generate TLS certificate.
if [ ! -f "${SSL_CERT}" ] ||
    [ ! -f "${SSL_KEY}" ] ||
    [ ! -f "${SSL_DOMAIN}" ] ||
    [ "$(cat "${SSL_DOMAIN}")" != "${TLS_NAMES}" ] ||
    ! openssl x509 -in "${SSL_CERT}" -checkend 0 \
        -noout >/dev/null 2>&1; then

    echo "[Nginx] Generating TLS certificate..."

    openssl req \
        -x509 \
        -nodes \
        -days 365 \
        -newkey rsa:2048 \
        -keyout "${SSL_KEY}.tmp" \
        -out "${SSL_CERT}.tmp" \
        -subj "/C=TH/ST=Bangkok/L=Bangkok/O=42Bangkok/OU=Student/CN=${DOMAIN_NAME}" \
        -addext "subjectAltName=${TLS_NAMES}"

    chmod 600 "${SSL_KEY}.tmp"

    mv "${SSL_KEY}.tmp" "${SSL_KEY}"
    mv "${SSL_CERT}.tmp" "${SSL_CERT}"

    printf '%s\n' "${TLS_NAMES}" > "${SSL_DOMAIN}"
fi

# Validate configuration.
nginx -t

# Start Nginx.
echo "[Nginx] Starting service..."

exec nginx -g "daemon off;"
