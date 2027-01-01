#!/usr/bin/env bash
# Applies the fix from SOLUTION.md. Spoiler: read it only when you are done.
set -eu
cd "$(dirname "$0")"

# The proxy never tells the app that the visitor came in over HTTPS, so the
# app keeps redirecting. Pass the scheme along.
conf=proxy/conf.d/shop.conf
if ! grep -q 'X-Forwarded-Proto' "$conf"; then
    awk '{ print }
         /proxy_set_header Host/ { print "        proxy_set_header X-Forwarded-Proto $scheme;" }' "$conf" > "$conf.new"
    cat "$conf.new" > "$conf"
    rm "$conf.new"
fi

docker compose exec -T proxy nginx -t
docker compose exec -T proxy nginx -s reload
