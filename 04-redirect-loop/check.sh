#!/usr/bin/env bash
# Exit 0 when the shop page loads over HTTPS and the app still insists on HTTPS.
cd "$(dirname "$0")" || exit 2
if [ -t 1 ]; then G=$'\033[32m' R=$'\033[31m' Z=$'\033[0m'; else G='' R='' Z=''; fi
fail=0
pass() { echo "  ${G}PASS${Z}  $1"; }
miss() { echo "  ${R}FAIL${Z}  $1"; fail=1; }

url=https://127.0.0.1:8404
if ! curl -ks -o /dev/null -m 5 "$url/"; then
    echo "Nothing answers on $url. Start the lab first: docker compose up -d"
    exit 2
fi

# -k because the lab certificate is self-signed; -L follows redirects like a browser.
status() { curl -ks -o /dev/null -m 15 -L --max-redirs 5 -w '%{http_code}' "$url/"; }
code=$(status)
if [ "$code" != 200 ]; then
    # An nginx reload takes a moment to reach its workers: look once more.
    sleep 1
    code=$(status)
fi
if [ "$code" = 200 ]; then
    pass "the shop page loads over HTTPS"
else
    miss "following the redirects from $url/ never reaches the page (last answer: HTTP $code)"
fi

code=$(docker compose exec -T proxy curl -s -o /dev/null -m 10 -w '%{http_code}' http://app:8000/)
if [ "$code" = 301 ]; then
    pass "the app still sends plain-HTTP visitors to HTTPS"
else
    miss "the app answers plain HTTP with $code, expected a 301 to HTTPS (Force HTTPS must stay on)"
fi

if [ "$fail" = 0 ]; then
    echo "Fixed."
else
    echo "Not fixed yet."
    exit 1
fi
