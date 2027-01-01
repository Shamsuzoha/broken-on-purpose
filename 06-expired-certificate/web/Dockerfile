FROM nginx:1.29-alpine

RUN apk add --no-cache openssl

# renew-cert stands in for certbot, lab-ca-issue for the certificate authority.
COPY lab-ca-issue /usr/local/lib/lab-ca-issue
COPY renew-cert /usr/local/bin/renew-cert
COPY daily-renew-cert /etc/periodic/daily/renew-cert
COPY 04-cron.sh 05-stage.sh /docker-entrypoint.d/
RUN chmod 755 /usr/local/lib/lab-ca-issue /usr/local/bin/renew-cert \
        /etc/periodic/daily/renew-cert \
        /docker-entrypoint.d/04-cron.sh /docker-entrypoint.d/05-stage.sh
