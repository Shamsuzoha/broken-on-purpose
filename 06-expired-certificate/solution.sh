#!/usr/bin/env bash
# Applies the fix from SOLUTION.md. Spoiler: read it only when you are done.
set -eu
cd "$(dirname "$0")"

# The renewed certificate has been on disk for weeks; nginx still holds the
# old one in memory. Make it load the new one...
docker compose exec -T web nginx -s reload

# ...and make every future renewal do the same.
conf=web/renewal/shop.lab.test.conf
if ! grep -q '^deploy_hook' "$conf"; then
    printf '\n# Make nginx load the new certificate after every renewal.\ndeploy_hook       = nginx -s reload\n' >> "$conf"
fi
