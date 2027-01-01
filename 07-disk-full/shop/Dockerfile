FROM python:3.12-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends procps lsof \
 && rm -rf /var/lib/apt/lists/*

COPY app.py stage_lab.py /opt/shop/
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod 755 /usr/local/bin/entrypoint.sh

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
