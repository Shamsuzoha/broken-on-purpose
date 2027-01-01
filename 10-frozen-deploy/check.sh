#!/usr/bin/env bash
# Exit 0 when the shop answers again and today's migration is applied.
cd "$(dirname "$0")" || exit 2
if [ -t 1 ]; then G=$'\033[32m' R=$'\033[31m' Z=$'\033[0m'; else G='' R='' Z=''; fi
fail=0
pass() { echo "  ${G}PASS${Z}  $1"; }
miss() { echo "  ${R}FAIL${Z}  $1"; fail=1; }

if [ -z "$(docker compose ps -q db 2> /dev/null)" ]; then
    echo "The lab is not running. Start it first: docker compose up -d"
    exit 2
fi

code=$(curl -s -o /dev/null -m 5 -w '%{http_code}' http://127.0.0.1:8110/)
if [ "$code" = 200 ]; then
    pass "the shop's front page answers"
else
    miss "the shop's front page does not answer within 5 seconds"
fi

column=$(docker compose exec -T -e PGOPTIONS="-c statement_timeout=5s" db \
    psql -U postgres -d shop -At -c "
        SELECT count(*) FROM information_schema.columns
         WHERE table_name = 'orders' AND column_name = 'gift_note'" 2> /dev/null)
if [ "$column" = 1 ]; then
    pass "today's migration is applied: orders has its gift_note column"
else
    miss "today's migration is not applied: orders has no gift_note column"
fi

if [ "$fail" = 0 ]; then
    echo "Fixed."
else
    echo "Not fixed yet."
    exit 1
fi
