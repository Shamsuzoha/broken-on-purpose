#!/usr/bin/env bash
# Applies the fix from SOLUTION.md. Spoiler: read it only when you are done.
set -eu
cd "$(dirname "$0")"

# nginx pointed at a fixed container address. Point it at the service name,
# which Docker resolves to wherever the app is running now.
conf=proxy/conf.d/shop.conf
sed 's#http://10\.210\.2\.2:8000#http://app:8000#' "$conf" > "$conf.new"
cat "$conf.new" > "$conf"
rm "$conf.new"

docker compose exec -T proxy nginx -t
docker compose exec -T proxy nginx -s reload
