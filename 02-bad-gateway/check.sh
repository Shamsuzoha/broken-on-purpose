#!/usr/bin/env bash
# Exit 0 when the shop answers through the proxy again.
cd "$(dirname "$0")" || exit 2
if [ -t 1 ]; then G=$'\033[32m' R=$'\033[31m' Z=$'\033[0m'; else G='' R='' Z=''; fi
fail=0
pass() { echo "  ${G}PASS${Z}  $1"; }
miss() { echo "  ${R}FAIL${Z}  $1"; fail=1; }

url=http://127.0.0.1:8102
probe=0
curl -s -o /dev/null -m 5 "$url/" || probe=$?
# 28 is curl's timeout: something listens and does not answer. That is a fault
# to look into, not a lab that is switched off.
if [ "$probe" != 0 ] && [ "$probe" != 28 ]; then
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
elif [ "$code" = 000 ]; then
    miss "the site does not answer within 10 seconds"
else
    miss "the site answers with HTTP $code, expected 200"
fi

if curl -s -m 10 "$url/" | grep -q '"status": "ok"'; then
    pass "the answer comes from the shop app"
else
    miss "the answer does not come from the shop app"
fi

# Does it stay fixed? A container keeps its address only until the containers
# next start in another order, which is how this fault came about. So nginx
# must not forward to a bare address, unless docker-compose.yml pins the app
# to that address.
if [ "$fail" = 0 ]; then
    target=$(docker compose exec -T proxy nginx -T 2> /dev/null | sed 's/#.*//' \
        | grep -Eo '(proxy_pass|server)[[:space:]]+(https?://)?[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' \
        | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | head -n 1)
    pinned=$(docker inspect "$(docker compose ps -q app)" \
        --format '{{range .NetworkSettings.Networks}}{{with .IPAMConfig}}{{.IPv4Address}}{{end}}{{end}}' 2> /dev/null)
    if [ -z "$target" ]; then
        pass "nginx finds the app by name, not by an address that can change"
    elif [ "$target" = "$pinned" ]; then
        pass "nginx uses the address $target, and docker-compose.yml pins the app to it"
    else
        miss "nginx forwards to the address $target, which is the app's only until the containers start in another order"
    fi
else
    echo "  ....  the last test (does it stay fixed?) runs once the site answers"
fi

if [ "$fail" = 0 ]; then
    echo "Fixed."
else
    echo "Not fixed yet."
    exit 1
fi
