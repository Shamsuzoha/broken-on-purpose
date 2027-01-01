#!/usr/bin/env bash
# Proves the labs. For each one: start it, confirm the check fails (the fault
# is really there), run solution.sh, confirm the check passes, tear it down.
#
#   ./test.sh            every lab
#   ./test.sh 03 07      only these
#
# Each lab is copied to a temporary folder first, so the edits solution.sh
# makes never touch this checkout. Stop your own copy of a lab before testing
# it: both would use the same ports and the same Compose project name.
set -u

root=$(cd "$(dirname "$0")" && pwd)
cd "$root" || exit 2

if [ $# -eq 0 ]; then
    set -- [0-9][0-9]-*/
fi

wait_for() {    # wait_for SECONDS COMMAND...   retry until COMMAND succeeds
    local end=$(( $(date +%s) + $1 ))
    shift
    until "$@" > /dev/null 2>&1; do
        [ "$(date +%s)" -lt "$end" ] || return 1
        sleep 1
    done
}

answers() {     # any HTTP answer at all, even an error page
    curl -ks -o /dev/null -m 30 "$1"
}

in_lab() {      # in_lab SERVICE COMMAND...   run a command inside a container
    local service=$1
    shift
    docker compose exec -T "$service" "$@"
}

migration_is_waiting() {
    docker compose exec -T db psql -U postgres -d shop -Atc \
        "select count(*) from pg_stat_activity
          where application_name = 'deploy-migration' and wait_event_type = 'Lock'" | grep -qx 1
}

staged() {      # wait until the lab has reached its broken state
    case $1 in
        01) wait_for 60 answers http://127.0.0.1:8101/ ;;
        02) wait_for 60 answers http://127.0.0.1:8102/ ;;
        03) sleep 5 ;;
        04) wait_for 60 answers https://127.0.0.1:8404/ ;;
        05) wait_for 60 in_lab shop test -e /var/lib/lab-staged ;;
        06) wait_for 60 in_lab web test -e /etc/ssl/lab/.staged ;;
        07) wait_for 60 in_lab shop test -e /run/lab-staged ;;
        08) wait_for 90 answers http://127.0.0.1:8108/ ;;
        09) wait_for 180 curl -fs -o /dev/null -m 10 http://127.0.0.1:8109/ ;;
        10) wait_for 180 migration_is_waiting ;;
    esac
}

failed=()
for arg in "$@"; do
    num=${arg:0:2}
    dir=$(find "$root" -maxdepth 1 -type d -name "$num-*" | head -n 1)
    if [ -z "$dir" ]; then
        echo "no lab matches '$arg'"
        failed+=("$arg")
        continue
    fi
    lab=$(basename "$dir")
    printf '%-26s ' "$lab"

    work=$(mktemp -d)
    cp -a "$dir" "$work/"
    cd "$work/$lab" || exit 2
    log=$work/test.log

    result=ok
    if ! docker compose up -d --build > "$log" 2>&1; then
        result="could not start"
    elif ! staged "$num" >> "$log" 2>&1; then
        result="never reached its broken state"
    else
        ./check.sh >> "$log" 2>&1
        case $? in
            1) ;;   # "Not fixed yet.": the fault is there
            0) result="the check passes before the fix, so the lab is not broken" ;;
            *) result="the check could not run before the fix" ;;
        esac
    fi
    if [ "$result" = ok ]; then
        if ! ./solution.sh >> "$log" 2>&1; then
            result="solution.sh failed"
        elif ! wait_for 150 ./check.sh; then
            result="the check still fails after the fix"
        fi
    fi

    if [ "$result" = ok ]; then
        echo "broken, then fixed"
    else
        echo "FAILED: $result"
        failed+=("$lab")
        {
            tail -n 40 "$log"
            docker compose ps -a
            docker compose logs --tail 40
        } 2>&1 | sed 's/^/    /'
    fi

    docker compose down -v --remove-orphans > /dev/null 2>&1
    cd "$root" || exit 2
    rm -rf "$work"
done

if [ ${#failed[@]} -gt 0 ]; then
    echo
    echo "Failed: ${failed[*]}"
    exit 1
fi
