FROM nginx:1.29-alpine

RUN apk add --no-cache openssl

COPY 05-self-signed-cert.sh /docker-entrypoint.d/05-self-signed-cert.sh
RUN chmod 755 /docker-entrypoint.d/05-self-signed-cert.sh
