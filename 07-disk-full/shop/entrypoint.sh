#!/bin/sh
# Boot script of the shop server.
set -eu

mkdir -p /srv/shop/log /srv/shop/orders

# On the very first boot the shop stages the lab (stage_lab.py, a spoiler).
if [ ! -e /var/lib/lab-staged ]; then
    touch /var/lib/lab-staged
    export LAB_STAGE=1
fi

exec python -u /opt/shop/app.py
