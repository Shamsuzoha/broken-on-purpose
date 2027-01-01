#!/usr/bin/env bash
# Applies the fix from SOLUTION.md. Spoiler: read it only when you are done.
set -eu
cd "$(dirname "$0")"

# The data directory was created by root with a private mode, so the shop
# user cannot pass through it. Hand it back to the shop user, as on the old server.
docker compose exec -T -u root web sh -c 'chown shop:shop /srv/shop/data && chmod 755 /srv/shop/data'
