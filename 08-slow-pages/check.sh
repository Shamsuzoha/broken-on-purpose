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

# Fast pages can hide a cause that is still there. Is a server that never
# answers still in the list, on the running server or in the file it boots
# from? Only once the pages are fast, so that the check gives nothing away
# while you are still investigating.
if [ "$fail" = 0 ]; then
    silent() {      # the DNS servers listed in FILE on the shop server that do not answer
        docker compose exec -T shop sh -c '
            for ns in $(awk "\$1 == \"nameserver\" { print \$2 }" "$1"); do
                dig +time=2 +tries=1 "@$ns" stock.internal > /dev/null 2>&1 || printf "%s " "$ns"
            done' sh "$1" 2> /dev/null
    }
    dead=$(silent /etc/resolv.conf)
    dead=${dead% }
    if [ -z "$dead" ]; then
        pass "every DNS server in the shop server's list answers"
    else
        miss "the shop server's list still has a DNS server that never answers: $dead"
    fi
    dead=$(silent /etc/shop-net/resolv.conf)
    dead=${dead% }
    if [ -z "$dead" ]; then
        pass "the settings the server boots from are fixed too"
    else
        miss "shop/etc/resolv.conf, which the server boots from, still lists $dead, so the next restart brings the fault back"
    fi
else
    echo "  ....  two more tests (is the cause gone, and does it stay gone?) run once the pages are fast"
fi

if [ "$fail" = 0 ]; then
    echo "Fixed."
else
    echo "Not fixed yet."
    exit 1
fi
