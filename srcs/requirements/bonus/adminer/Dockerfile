FROM debian:bookworm-slim

ARG DEBIAN_FRONTEND=noninteractive

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        php8.2-cli \
        php8.2-fpm \
        php8.2-mysql \
        adminer && \
    rm -rf /var/lib/apt/lists/* && \
    ln -s /usr/share/adminer/adminer.php /usr/share/adminer/index.php

EXPOSE 8080

ENTRYPOINT ["php", "-S", "0.0.0.0:8080", "-t", "/usr/share/adminer"]