FROM debian:bookworm-slim

ARG DEBIAN_FRONTEND=noninteractive

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        adminer \
        php8.2-cli \
        php8.2-mysql && \
    rm -rf /var/lib/apt/lists/* && \
    ln -sfn /usr/share/adminer/adminer.php /usr/share/adminer/index.php

WORKDIR /usr/share/adminer

USER www-data

EXPOSE 8080

ENTRYPOINT ["php", "-S", "0.0.0.0:8080", "-t", "/usr/share/adminer"]

