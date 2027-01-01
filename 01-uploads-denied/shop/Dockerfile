FROM python:3.12-slim

RUN useradd --uid 1000 --user-group --no-create-home shop \
 && mkdir -p /srv/shop /var/backups /opt/shop

# Last night's backup from the old server: the contents of its data directory,
# owned by the shop user as they were there.
COPY --chown=1000:1000 backup/ /tmp/backup/
RUN chmod 755 /tmp/backup/uploads \
 && chmod 644 /tmp/backup/uploads/* \
 && tar -C /tmp/backup -cpf /var/backups/shop-data.tar uploads \
 && rm -r /tmp/backup

COPY restore.sh /usr/local/bin/restore.sh
COPY app.py /opt/shop/app.py
RUN chmod 755 /usr/local/bin/restore.sh \
 && chmod 644 /opt/shop/app.py

ENV PYTHONUNBUFFERED=1
