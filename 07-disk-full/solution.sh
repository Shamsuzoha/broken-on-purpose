#!/usr/bin/env bash
# Applies the fix from SOLUTION.md. Spoiler: read it only when you are done.
set -eu
cd "$(dirname "$0")"

# 1. Free the space now, without a restart: empty the deleted log through the
#    file descriptor the shop still holds open.
docker compose exec -T shop sh -c '
    for fd in /proc/1/fd/*; do
        if [ "$(readlink "$fd")" = "/srv/shop/log/access.log (deleted)" ]; then
            : > "$fd"
        fi
    done'

# 2. Make the cleanup job empty the log instead of deleting it.
job=shop/cron.daily/shop-clean-logs
cat > "$job.new" << 'EOF'
#!/bin/sh
# Nightly cleanup: stops the access log from filling the data disk.
#
# The log is emptied in place, never deleted. The shop keeps the file open,
# and a deleted file that is still open goes on using its space.
for log in /srv/shop/log/*.log; do
    if [ -e "$log" ]; then
        : > "$log"
    fi
done
EOF
cat "$job.new" > "$job"
rm "$job.new"

# 3. The shop is still writing to the deleted file. Tell it to reopen its log.
docker compose exec -T shop kill -HUP 1
