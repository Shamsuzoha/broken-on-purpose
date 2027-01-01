#!/usr/bin/env bash
# Applies the fix from SOLUTION.md. Spoiler: read it only when you are done.
set -eu
cd "$(dirname "$0")"

# The first DNS server in the list no longer answers. Every lookup waits five
# seconds for it before the resolver asks the second one. Take it out of the
# host's settings...
conf=shop/etc/resolv.conf
grep -v '10\.210\.8\.53' "$conf" > "$conf.new"
cat "$conf.new" > "$conf"
rm "$conf.new"

# ...and apply them to the running server. No restart is needed: the resolver
# notices that the file changed.
docker compose exec -T shop sh -c 'cat /etc/shop-net/resolv.conf > /etc/resolv.conf'
