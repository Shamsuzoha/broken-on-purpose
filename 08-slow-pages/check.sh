#!/usr/bin/env bash
# Exit 0 when the shop's pages load in under a second again.
cd "$(dirname "$0")" || exit 2
if [ -t 1 ]; then G=$'\033[32m' R=$'\033[31m' Z=$'\033[0m'; else G='' R='' Z=''; fi
fail=0
pass() { echo "  ${G}PASS${Z}  $1"; }
miss() { echo "  ${R}FAIL${Z}  $1"; fail=1; }

url=http://127.0.0.1:8108
if ! curl -s -o /dev/null -m 30 "$url/"; then
    echo "Nothing answers on $url. Start the lab first: docker compose up -d"
    exit 2
fi

times=""
slow=0
for _ in 1 2 3; do
    read -r code took <<< "$(curl -s -o /dev/null -m 30 -w '%{http_code} %{time_total}' "$url/")"
    if [ "$code" != 200 ]; then
        miss "the page answers with HTTP $code, expected 200"
        slow=-1
        break
    fi
    times="$times $(printf '%.2f' "$took")s"
    if awk -v t="$took" 'BEGIN { exit !(t >= 1.0) }'; then
        slow=$(( slow + 1 ))
    fi
done

if [ "$slow" = 0 ]; then
    pass "three page loads, each under a second:$times"
elif [ "$slow" -gt 0 ]; then
    miss "pages are too slow:$times (each must load in under 1 second)"
fi

if [ "$fail" = 0 ]; then
    echo "Fixed."
else
    echo "Not fixed yet."
    exit 1
fi
