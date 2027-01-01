#!/usr/bin/env bash
# Applies the fix from SOLUTION.md. Spoiler: read it only when you are done.
set -eu
cd "$(dirname "$0")"

# In a crontab an unescaped % ends the command. Escape it in the job file on
# the running server...
docker compose exec -T shop sed -i 's/date +%F/date +\\%F/' /etc/cron.d/shop-backup

# ...and in the copy the image is built from, or the next rebuild brings the
# fault back.
job=shop/cron.d/shop-backup
sed 's/date +%F/date +\\%F/' "$job" > "$job.new"
cat "$job.new" > "$job"
rm "$job.new"
