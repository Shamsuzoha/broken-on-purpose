#!/usr/bin/env bash
# Applies the fix from SOLUTION.md. Spoiler: read it only when you are done.
set -eu
cd "$(dirname "$0")"

# work_mem is the memory ONE sort or hash step of ONE query may use before it
# moves to disk. At 2GB the report never moves to disk; it grows until the
# kernel kills it at the server's 256 MB limit. Give it a value the server has.
conf=db/conf/postgresql.conf
sed 's/^work_mem = .*/work_mem = 16MB/' "$conf" > "$conf.new"
cat "$conf.new" > "$conf"
rm "$conf.new"

# work_mem can change without a restart: reload the configuration.
docker compose exec -T db psql -U postgres -d shop -qAt -c "SELECT pg_reload_conf()" > /dev/null
