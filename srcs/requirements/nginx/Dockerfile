FROM debian:bookworm-slim

ARG DEBIAN_FRONTEND=noninteractive

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        nginx \
        openssl && \
    rm -rf /var/lib/apt/lists/* && \
    rm -f /etc/nginx/sites-enabled/default \
        /etc/nginx/conf.d/default.conf \
        /var/www/html/index.nginx-debian.html

COPY conf/wordpress.conf \
    conf/adminer.conf \
    conf/goaccess.conf \
    conf/static.conf \
    /etc/nginx/templates/

COPY conf/snippets/ /etc/nginx/snippets/
COPY --chmod=755 tools/entrypoint.sh /usr/local/bin/entrypoint.sh

EXPOSE 443

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
