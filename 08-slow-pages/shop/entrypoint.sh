#!/bin/sh
# Boot script of the shop server: applies the host's DNS settings, then
# starts the shop.
#
# The settings come from shop/etc/resolv.conf in the lab folder, which is
# mounted at /etc/shop-net. A change made only in /etc/resolv.conf is gone
# after the next boot.
set -eu

cat /etc/shop-net/resolv.conf > /etc/resolv.conf

exec python -u /opt/shop/app.py
