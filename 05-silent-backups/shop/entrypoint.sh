#!/bin/sh
# Boot script of the shop server: on first boot it stages the lab, then it
# runs cron in the foreground.
set -eu

if [ ! -e /var/lib/lab-staged ]; then
    # ---- LAB STAGING: puts the server into the state the ticket describes ----
    rm -f /srv/shop/shop.db
    sqlite3 /srv/shop/shop.db < /usr/local/share/shop/seed.sql

    # The last backup the old job wrote, in the night three weeks ago.
    if [ -z "$(ls -A /backups)" ]; then
        sqlite3 /srv/shop/shop.db .dump | gzip > /backups/shop.sql.gz
        touch -d '21 days ago 02:00' /backups/shop.sql.gz
    fi

    # That afternoon the job file was edited. The shop went on taking orders.
    touch -d '21 days ago 16:42' /etc/cron.d/shop-backup
    sqlite3 /srv/shop/shop.db < /usr/local/share/shop/recent.sql

    # Every night since then, cron has mailed the job's output to root.
    # (Last night counts only if 02:00 has already passed today.)
    last=0
    if [ "$(date +%H%M%S)" -lt 020002 ]; then
        last=1
    fi
    for days in $(seq 20 -1 "$last"); do
        {
            printf 'From cron@shop %s\n' "$(date -d "$days days ago 02:00:01")"
            cat << 'EOF'
From: root (Cron Daemon)
To: root
Subject: Cron <root@shop> sqlite3 /srv/shop/shop.db .dump | gzip > /backups/shop-$(date +
MIME-Version: 1.0
Content-Type: text/plain; charset=US-ASCII
Content-Transfer-Encoding: quoted-printable
X-Cron-Env: <SHELL=/bin/sh>
X-Cron-Env: <PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin>
X-Cron-Env: <HOME=/root>
X-Cron-Env: <LOGNAME=root>

/bin/sh: 1: Syntax error: end of file unexpected (expecting ")")

EOF
        } >> /var/mail/root
    done

    touch /var/lib/lab-staged
fi

exec cron -f
