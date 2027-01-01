#!/usr/bin/env bash
# Exit 0 when the sales report runs without the database being killed.
cd "$(dirname "$0")" || exit 2
if [ -t 1 ]; then G=$'\033[32m' R=$'\033[31m' Z=$'\033[0m'; else G='' R='' Z=''; fi
fail=0
pass() { echo "  ${G}PASS${Z}  $1"; }
miss() { echo "  ${R}FAIL${Z}  $1"; fail=1; }

url=http://127.0.0.1:8109
db=$(docker compose ps -q db 2> /dev/null)
if [ -z "$db" ]; then
    echo "The lab is not running. Start it first: docker compose up -d"
    exit 2
fi
if [ "$(curl -s -o /dev/null -m 10 -w '%{http_code}' "$url/")" != 200 ]; then
    echo "The shop's front page does not answer yet. On first start the database"
    echo "needs about 20 seconds to load its 800,000 orders: try again in a moment."
    exit 2
fi

oom_kills() {
    docker compose exec -T db awk '$1 == "oom_kill" { print $2 }' /sys/fs/cgroup/memory.events 2> /dev/null
}

before=$(oom_kills)
if [ -z "$before" ]; then
    echo "Cannot read /sys/fs/cgroup/memory.events in the database container."
    echo "This lab needs a Docker host with cgroup v2, where the kernel counts its kills there."
    exit 2
fi
report=$(mktemp)
trap 'rm -f "$report"' EXIT
code=$(curl -s -o "$report" -m 180 -w '%{http_code}' "$url/report")
if [ "$code" = 200 ] && [ "$(grep -o '"customer"' "$report" | wc -l)" -eq 10 ]; then
    pass "the sales report runs and lists the ten best customers"
else
    miss "the sales report returns HTTP $code instead of the ten best customers"
fi

if [ "$(oom_kills)" = "$before" ]; then
    pass "no database process was killed for memory while it ran"
else
    miss "the kernel killed a database process for memory while the report ran"
fi

code=000
for _ in 1 2 3 4 5 6 7 8 9 10; do
    code=$(curl -s -o /dev/null -m 10 -w '%{http_code}' "$url/")
    [ "$code" = 200 ] && break
    sleep 1
done
if [ "$code" = 200 ]; then
    pass "the front page still answers"
else
    miss "the front page answers with HTTP $code afterwards"
fi

# The server is part of the ticket. A bigger one makes the report run and
# leaves the setting that caused this in place.
memory=$(docker inspect --format '{{.HostConfig.Memory}} {{.HostConfig.MemorySwap}}' "$db" 2> /dev/null)
if [ "$memory" = "268435456 268435456" ]; then
    pass "the database server still has its 256 MB of memory"
else
    miss "the database server's memory was changed (mem_limit or memswap_limit is no longer 256m): the fix has to work on the server as it is"
fi

if [ "$fail" = 0 ]; then
    echo "Fixed."
else
    echo "Not fixed yet."
    exit 1
fi
