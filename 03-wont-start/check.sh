#!/usr/bin/env bash
# Exit 0 when the quote API is running and answering.
cd "$(dirname "$0")" || exit 2
if [ -t 1 ]; then G=$'\033[32m' R=$'\033[31m' Z=$'\033[0m'; else G='' R='' Z=''; fi
fail=0
pass() { echo "  ${G}PASS${Z}  $1"; }
miss() { echo "  ${R}FAIL${Z}  $1"; fail=1; }

if [ -z "$(docker compose ps -a -q 2> /dev/null)" ]; then
    echo "The lab is not running. Start it first: docker compose up -d"
    exit 2
fi

url=http://127.0.0.1:8103
code=$(curl -s -o /dev/null -m 10 -w '%{http_code}' "$url/")
if [ "$code" = 200 ]; then
    pass "the API answers with HTTP 200"
else
    miss "the API does not answer (HTTP $code), expected 200"
fi

if curl -s -m 10 "$url/" | grep -q '"greeting": "Welcome to the quote API"'; then
    pass "the greeting from start.sh is in the answer"
else
    miss "the greeting from start.sh is not in the answer"
fi

if [ "$fail" = 0 ]; then
    echo "Fixed."
else
    echo "Not fixed yet."
    exit 1
fi
