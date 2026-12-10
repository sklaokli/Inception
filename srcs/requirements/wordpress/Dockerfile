FROM debian:bookworm-slim

ARG DEBIAN_FRONTEND=noninteractive
ARG WP_CLI_VERSION=2.12.0

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        mariadb-client \
        php8.2-cli \
        php8.2-curl \
        php8.2-fpm \
        php8.2-mbstring \
        php8.2-mysql \
        php8.2-redis \
        php8.2-xml \
        php8.2-zip && \
    rm -rf /var/lib/apt/lists/*

RUN set -eu; \
    url="https://github.com/wp-cli/wp-cli/releases/download/v${WP_CLI_VERSION}/wp-cli-${WP_CLI_VERSION}.phar"; \
    curl -fsSL "${url}" -o /usr/local/bin/wp; \
    curl -fsSL "${url}.sha512" -o /tmp/wp-cli.sha512; \
    checksum="$(awk '{print $1}' /tmp/wp-cli.sha512)"; \
    printf '%s  %s\n' "${checksum}" /usr/local/bin/wp | sha512sum -c -; \
    rm -f /tmp/wp-cli.sha512; \
    chmod 755 /usr/local/bin/wp

COPY conf/www.conf /etc/php/8.2/fpm/pool.d/www.conf
COPY --chmod=755 tools/entrypoint.sh /usr/local/bin/entrypoint.sh

WORKDIR /var/www/html

EXPOSE 9000

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]

