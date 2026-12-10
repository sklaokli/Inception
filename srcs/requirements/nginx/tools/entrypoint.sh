#!/bin/sh
set -eu

readonly CONF_FILE="/etc/nginx/conf.d/default.conf"
readonly CONF_TEMPLATE="${CONF_FILE}.template"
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
mkdir -p "${SSL_DIR}"

# Preserve the configuration template.
if [ ! -f "${CONF_TEMPLATE}" ]; then
    cp "${CONF_FILE}" "${CONF_TEMPLATE}"
fi

# Configure Nginx.
echo "[Nginx] Configuring virtual host..."

sed "s|__DOMAIN_NAME__|${DOMAIN_NAME}|g" \
    "${CONF_TEMPLATE}" >"${CONF_FILE}"

# Generate the TLS certificate.
if [ ! -f "${SSL_CERT}" ] ||
    [ ! -f "${SSL_KEY}" ] ||
    [ ! -f "${SSL_DOMAIN}" ] ||
    [ "$(cat "${SSL_DOMAIN}")" != "${DOMAIN_NAME}" ] ||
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
        -addext "subjectAltName=DNS:${DOMAIN_NAME}"

    chmod 600 "${SSL_KEY}.tmp"

    mv "${SSL_KEY}.tmp" "${SSL_KEY}"
    mv "${SSL_CERT}.tmp" "${SSL_CERT}"

    printf '%s\n' "${DOMAIN_NAME}" >"${SSL_DOMAIN}"
fi

# Validate Nginx configuration.
nginx -t

# Start Nginx.
echo "[Nginx] Starting service..."

exec nginx -g "daemon off;"
