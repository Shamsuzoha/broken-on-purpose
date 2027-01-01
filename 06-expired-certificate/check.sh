#!/usr/bin/env bash
# Exit 0 when visitors get a valid certificate, now and after the next renewal.
cd "$(dirname "$0")" || exit 2
if [ -t 1 ]; then G=$'\033[32m' R=$'\033[31m' Z=$'\033[0m'; else G='' R='' Z=''; fi
fail=0
pass() { echo "  ${G}PASS${Z}  $1"; }
miss() { echo "  ${R}FAIL${Z}  $1"; fail=1; }

if [ -z "$(docker compose ps -q web 2> /dev/null)" ]; then
    echo "The lab is not running. Start it first: docker compose up -d"
    exit 2
fi

# 1. A visitor who trusts the lab's certificate authority gets the page.
ca=$(mktemp)
trap 'rm -f "$ca"' EXIT
docker compose exec -T web cat /etc/ssl/lab/ca/ca.pem > "$ca" 2> /dev/null
status() {
    curl -s -o /dev/null -m 10 -w '%{http_code}' --cacert "$ca" \
        --resolve shop.lab.test:8406:127.0.0.1 https://shop.lab.test:8406/
}
code=$(status)
if [ "$code" != 200 ]; then
    # An nginx reload takes a moment to reach its workers: look once more.
    sleep 1
    code=$(status)
fi
if [ "$code" = 200 ]; then
    pass "visitors get a valid certificate"
else
    miss "visitors get a certificate error"
fi

# 2. Does it stay fixed? Let the nightly jobs run as if the certificate were
#    due again, then compare what nginx serves with what is on disk. The jobs
#    run twice, for tonight and tomorrow night: a reload that comes a night
#    after the renewal is early enough. Only once visitors are served again,
#    so that the check leaves the evidence alone while you are investigating.
if [ "$fail" = 0 ]; then
    result=$(docker compose exec -T web sh -c '
        pem=/etc/ssl/lab/live/shop.lab.test/fullchain.pem
        on_disk() { openssl x509 -noout -fingerprint -sha256 -in "$pem" 2> /dev/null; }
        before=$(on_disk)
        RENEW_CERT_FORCE=1 run-parts /etc/periodic/daily > /dev/null 2>&1
        run-parts /etc/periodic/daily > /dev/null 2>&1
        disk=$(on_disk)
        if [ "$disk" = "$before" ]; then
            echo not-renewed
            exit 0
        fi
        tries=0
        while [ "$tries" -lt 10 ]; do
            served=$(echo | openssl s_client -connect 127.0.0.1:443 -servername shop.lab.test 2> /dev/null \
                | openssl x509 -noout -fingerprint -sha256 2> /dev/null)
            if [ "$served" = "$disk" ]; then
                echo same
                exit 0
            fi
            tries=$(( tries + 1 ))
            sleep 0.5
        done
        echo different' 2> /dev/null)
    case $result in
        same)
            pass "after the next renewal, nginx serves the new certificate" ;;
        not-renewed)
            miss "the nightly job in /etc/periodic/daily did not renew a certificate that was due" ;;
        *)
            miss "after the next renewal, nginx still serves the previous certificate, so this will happen again" ;;
    esac
else
    echo "  ....  the second test (does it stay fixed after the next renewal?) runs once the first one passes"
fi

if [ "$fail" = 0 ]; then
    echo "Fixed."
else
    echo "Not fixed yet."
    exit 1
fi
