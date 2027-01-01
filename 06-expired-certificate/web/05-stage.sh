#!/bin/sh
# LAB STAGING. A spoiler: read this file after you have solved the lab.
#
# Runs on first boot only and puts the server into the state the ticket
# describes. None of this exists on a real server; SOLUTION.md says what it
# stands for.
set -eu

lab=/etc/ssl/lab
domain=shop.lab.test
live=$lab/live/$domain
[ -e "$lab/ca/ca.pem" ] && exit 0

now=$(date +%s)
day() { date -u -d "@$(( now - $1 * 86400 ))" "+${2:-%Y-%m-%d}"; }   # the date N days ago

mkdir -p "$lab/ca"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes \
    -keyout "$lab/ca/ca.key" -out "$lab/ca/ca.pem" -days 3650 \
    -subj "/O=Broken on Purpose/CN=Lab CA" 2> /dev/null

# 100 days ago: nginx is started with a 90-day certificate.
/usr/local/lib/lab-ca-issue "$domain" "$live" "$(day 100 %Y%m%d)091200Z" "$(day 10 %Y%m%d)091200Z"
touch -d "$(day 100) 09:12:00" "$live/fullchain.pem" "$live/privkey.pem"

(
    # Wait until nginx is up and holds that certificate in memory.
    while [ ! -s /run/nginx.pid ]; do sleep 0.2; done
    sleep 1

    # 39 days ago, the first night with fewer than 30 days left: the nightly
    # job renews the certificate, as it should.
    /usr/local/lib/lab-ca-issue "$domain" "$live" "$(day 39 %Y%m%d)020003Z" "$(day -51 %Y%m%d)020003Z"
    touch -d "$(day 39) 02:00:03" "$live/fullchain.pem" "$live/privkey.pem"
    until=$(openssl x509 -enddate -noout -in "$live/fullchain.pem" | cut -d= -f2)

    # What the job logged in the nights since. (Last night's run is today's
    # date at 02:00: it counts only if that time has already passed.)
    last=1
    if [ "$(date -u +%H%M%S)" -ge 020001 ]; then
        last=0
    fi
    d=99
    while [ "$d" -ge "$last" ]; do
        if [ "$d" -eq 39 ]; then
            echo "$(day "$d") 02:00:03 $domain: renewed, valid until $until"
        else
            echo "$(day "$d") 02:00:01 $domain: not due for renewal"
        fi
        d=$(( d - 1 ))
    done > /var/log/renew-cert.log

    touch "$lab/.staged"
) &
