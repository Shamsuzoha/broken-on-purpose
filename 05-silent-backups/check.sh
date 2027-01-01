#!/usr/bin/env bash
# Exit 0 when cron, on its own, writes a fresh and readable backup.
cd "$(dirname "$0")" || exit 2
if [ -t 1 ]; then G=$'\033[32m' R=$'\033[31m' Z=$'\033[0m'; else G='' R='' Z=''; fi
fail=0
pass() { echo "  ${G}PASS${Z}  $1"; }
miss() { echo "  ${R}FAIL${Z}  $1"; fail=1; }

if [ -z "$(docker compose ps -q shop 2> /dev/null)" ]; then
    echo "The lab is not running. Start it first: docker compose up -d"
    exit 2
fi

# A backup made by hand before the check does not count: the file has to
# appear after this check started. The job runs every minute, so cron writes
# one within that time if the job works.
start=$(date +%s)
echo "  Waiting up to 80 seconds for cron to write a backup..."
found=""
while [ $(( $(date +%s) - start )) -lt 80 ]; do
    found=$(docker compose exec -T shop sh -c '
        for f in /backups/shop-*.sql.gz; do
            [ -s "$f" ] || continue
            [ "$(stat -c %Y "$f")" -ge "$1" ] || continue
            if gzip -t "$f" 2> /dev/null && zcat "$f" | grep -q "CREATE TABLE"; then
                echo "$f"
                break
            fi
        done' sh "$start" 2> /dev/null)
    [ -n "$found" ] && break
    sleep 3
done

if [ -n "$found" ]; then
    pass "cron wrote $found, and it is a readable dump of the database"
else
    miss "cron wrote no new /backups/shop-YYYY-MM-DD.sql.gz"
fi

if [ "$fail" = 0 ]; then
    echo "Fixed."
else
    echo "Not fixed yet."
    exit 1
fi
