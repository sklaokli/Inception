#!/bin/sh
set -eu

readonly LOG_FILE="/var/log/nginx/access.log"
readonly REPORT_DIR="/var/www/goaccess"

# Validate required variables.
: "${DOMAIN_NAME:?DOMAIN_NAME is required}"

# Prepare required directories.
mkdir -p "${REPORT_DIR}"

# Wait for the Nginx access log.
echo "[GoAccess] Waiting for Nginx access log..."

attempts=0

until [ -f "${LOG_FILE}" ] && [ -r "${LOG_FILE}" ]; do
    attempts=$((attempts + 1))

    if [ "${attempts}" -ge 60 ]; then
        echo "[GoAccess] Error: Access log is unavailable." >&2
        exit 1
    fi

    sleep 2
done

# Start GoAccess.
echo "[GoAccess] Starting service..."

exec goaccess "${LOG_FILE}" \
    -o "${REPORT_DIR}/index.html" \
    --log-format=COMBINED \
    --real-time-html \
    --addr=0.0.0.0 \
    --port=8081 \
    --ws-url="wss://goaccess.${DOMAIN_NAME}:443/goaccess-ws"
