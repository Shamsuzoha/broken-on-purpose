#!/bin/sh
# Restores last night's backup onto the new server. Run once, as root.
set -eu

if [ -e /srv/shop/.restored ]; then
    echo "restore: already done, nothing to do"
    exit 0
fi

# The backup holds customer files: keep everything we create private.
umask 077

mkdir -p /srv/shop/data
tar -xpf /var/backups/shop-data.tar -C /srv/shop/data

touch /srv/shop/.restored
echo "restore: done, $(find /srv/shop/data -type f | wc -l) files restored"
