#!/usr/bin/env bash
# Exit 0 when the shop answers through the proxy again.
cd "$(dirname "$0")" || exit 2
if [ -t 1 ]; then G=$'\033[32m' R=$'\033[31m' Z=$'\033[0m'; else G='' R='' Z=''; fi
fail=0
pass() { echo "  ${G}PASS${Z}  $1"; }
miss() { echo "  ${R}FAIL${Z}  $1"; fail=1; }

url=http://127.0.0.1:8102
if ! curl -s -o /dev/null -m 5 "$url/"; then
    echo "Nothing answers on $url. Start the lab first: docker compose up -d"
    exit 2
fi

status() { curl -s -o /dev/null -m 10 -w '%{http_code}' "$url/"; }
code=$(status)
if [ "$code" != 200 ]; then
    # An nginx reload takes a moment to reach its workers: look once more.
    sleep 1
    code=$(status)
fi
if [ "$code" = 200 ]; then
    pass "the site answers with HTTP 200"
else
    miss "the site answers with HTTP $code, expected 200"
fi

if curl -s -m 10 "$url/" | grep -q '"status": "ok"'; then
    pass "the answer comes from the shop app"
else
    miss "the answer does not come from the shop app"
fi

if [ "$fail" = 0 ]; then
    echo "Fixed."
else
    echo "Not fixed yet."
    exit 1
fi
