FROM debian:bookworm-slim

ARG DEBIAN_FRONTEND=noninteractive

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        python3 && \
    rm -rf /var/lib/apt/lists/*

COPY tools/ /var/www/static/

EXPOSE 8082

ENTRYPOINT ["python3", "-m", "http.server", "8082", "--directory", "/var/www/static"]
