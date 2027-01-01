#!/bin/sh
# Boot script of the shop server: runs cron in the foreground.
set -eu

# On the very first boot the lab is staged (stage-lab.sh, a spoiler).
if [ ! -e /var/lib/lab-staged ]; then
    /usr/local/lib/stage-lab.sh
    touch /var/lib/lab-staged
fi

exec cron -f
