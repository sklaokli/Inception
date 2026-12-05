FROM debian:bookworm-slim

RUN apt-get update && \
    apt-get install -y nginx openssl && \
	rm -rf /var/lib/apt/lists/*

RUN mkdir -p /etc/nginx/ssl && \
    openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout /etc/nginx/ssl/inception.key \
    -out /etc/nginx/ssl/inception.crt \
    -subj "/C=TH/ST=Bangkok/L=Bangkok/O=42Bangkok/OU=Student/CN=sklaokli.42.fr"

RUN echo "<h1>Hello from Inception NGINX!</h1>" > /var/www/html/index.html

COPY conf/default.conf /etc/nginx/conf.d/default.conf

EXPOSE 443

CMD ["nginx", "-g", "daemon off;"]