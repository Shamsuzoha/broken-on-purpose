#!/usr/bin/env bash
# Exit 0 when orders can be placed and the nightly cleanup no longer leaks space.
cd "$(dirname "$0")" || exit 2
if [ -t 1 ]; then G=$'\033[32m' R=$'\033[31m' Z=$'\033[0m'; else G='' R='' Z=''; fi
fail=0
pass() { echo "  ${G}PASS${Z}  $1"; }
miss() { echo "  ${R}FAIL${Z}  $1"; fail=1; }

url=http://127.0.0.1:8107
if ! curl -s -o /dev/null -m 5 "$url/"; then
    echo "Nothing answers on $url. Start the lab first: docker compose up -d"
    exit 2
fi

# 1. A customer can place an order.
code=$(curl -s -o /dev/null -m 10 -w '%{http_code}' -X POST \
    -H 'Content-Type: application/json' -d '{"product": "Oolong 50 g", "qty": 1}' "$url/orders")
if [ "$code" = 201 ]; then
    pass "an order can be placed"
else
    miss "placing an order returns HTTP $code, expected 201"
fi

# 2. Run tonight's cleanup job, then look for deleted files that a process
#    still holds open on the data disk. Only once orders work again, so that
#    the check leaves the evidence alone while you are still investigating.
if [ "$fail" = 0 ]; then
    held=$(docker compose exec -T shop sh -c '
        /etc/cron.daily/shop-clean-logs > /dev/null 2>&1
        sleep 2
        find /proc/[0-9]*/fd -lname "/srv/*(deleted)" 2> /dev/null | wc -l' 2> /dev/null)
    if [ "$held" = 0 ]; then
        pass "after tonight's cleanup, no deleted file is held open on the data disk"
    else
        miss "after tonight's cleanup, a deleted log file is still held open, so the disk will fill up again"
    fi
else
    echo "  ....  the second test (does it stay fixed after tonight's cleanup?) runs once the first one passes"
fi

if [ "$fail" = 0 ]; then
    echo "Fixed."
else
    echo "Not fixed yet."
    exit 1
fi
