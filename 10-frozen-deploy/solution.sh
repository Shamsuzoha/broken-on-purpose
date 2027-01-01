#!/usr/bin/env bash
# Applies the fix from SOLUTION.md, and the first of its prevention steps.
# Spoiler: read it only when you are done.
set -eu
cd "$(dirname "$0")"

sql() { docker compose exec -T db psql -U postgres -d shop -At -c "$1"; }

# 1. The fix. The weekly report sits in an open transaction, waiting for an
#    upload that will never finish. The migration waits for the report, and
#    every page of the shop waits for the migration. End the report's session:
#    the migration then runs, and the queue behind it drains.
sql "SELECT pg_terminate_backend(pid)
       FROM pg_stat_activity
      WHERE application_name = 'weekly-report' AND state = 'idle in transaction'"

# 2. The report's process is still stuck in its upload. Stop it: the next run
#    belongs to a repaired script.
docker compose stop report

# 3. The first point of "Keeping it from happening again": from now on the
#    database itself ends any session that sits in an open transaction for
#    more than five minutes.
sql "ALTER DATABASE shop SET idle_in_transaction_session_timeout = '5min'"
