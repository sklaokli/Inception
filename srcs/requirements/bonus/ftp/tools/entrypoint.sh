#!/bin/sh
set -eu

if [ -f "/run/secrets/ftp_password" ]; then
    FTP_PASSWORD=$(tr -d '\r\n' </run/secrets/ftp_password)
fi

: "${FTP_USER:?FTP_USER is required}"
: "${FTP_PASSWORD:?FTP_PASSWORD is required}"

case "${FTP_USER}" in
    ftpuser) ;;
    *)
        echo "[FTP] Invalid FTP username." >&2
        exit 1
        ;;
esac

mkdir -p /var/www/html /var/run/vsftpd/empty

if ! id "${FTP_USER}" >/dev/null 2>&1; then
    useradd \
        --no-create-home \
        --home-dir /var/www/html \
        --shell /bin/sh \
        "${FTP_USER}"
fi

printf '%s:%s\n' "${FTP_USER}" "${FTP_PASSWORD}" | chpasswd
printf '%s\n' "${FTP_USER}" >/etc/vsftpd.userlist

echo "[FTP] Starting service..."

exec vsftpd /etc/vsftpd.conf
