FROM debian:13-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends cron sqlite3 \
 && rm -rf /var/lib/apt/lists/*

COPY cron.d/shop-backup /etc/cron.d/shop-backup
COPY sendmail /usr/sbin/sendmail
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
COPY stage-lab.sh /usr/local/lib/stage-lab.sh
COPY seed.sql recent.sql /usr/local/share/shop/
RUN chmod 644 /etc/cron.d/shop-backup \
 && chmod 755 /usr/sbin/sendmail /usr/local/bin/entrypoint.sh /usr/local/lib/stage-lab.sh \
 && mkdir -p /backups /srv/shop

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
