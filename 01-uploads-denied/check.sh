#!/usr/bin/env bash
# Exit 0 when the shop accepts uploads and serves its photos again.
cd "$(dirname "$0")" || exit 2
if [ -t 1 ]; then G=$'\033[32m' R=$'\033[31m' Z=$'\033[0m'; else G='' R='' Z=''; fi
fail=0
pass() { echo "  ${G}PASS${Z}  $1"; }
miss() { echo "  ${R}FAIL${Z}  $1"; fail=1; }

url=http://127.0.0.1:8101
if ! curl -s -o /dev/null -m 5 "$url/"; then
    echo "Nothing answers on $url. Start the lab first: docker compose up -d"
    exit 2
fi

body="lab check $(date +%s)"
code=$(curl -s -o /dev/null -m 10 -w '%{http_code}' -X PUT --data-binary "$body" "$url/uploads/lab-check.txt")
if [ "$code" = 201 ]; then
    pass "a new photo can be uploaded"
else
    miss "uploading a photo returns HTTP $code, expected 201"
fi

if [ "$(curl -s -m 10 "$url/uploads/lab-check.txt")" = "$body" ]; then
    pass "the uploaded photo can be downloaded again"
else
    miss "the uploaded photo does not come back"
fi

code=$(curl -s -o /dev/null -m 10 -w '%{http_code}' "$url/uploads/teapot.svg")
if [ "$code" = 200 ]; then
    pass "a photo restored from the backup is served"
else
    miss "a photo restored from the backup returns HTTP $code, expected 200"
fi

# The two shortcuts that make the errors go away and leave the server worse:
# running the shop as root, and opening the folders to every user.
uid=$(docker compose exec -T -u root web awk '/^Uid:/ { print $2 }' /proc/1/status 2> /dev/null)
if [ -n "$uid" ] && [ "$uid" != 0 ]; then
    pass "the shop still runs as its own user, not as root"
else
    miss "the shop now runs as root, which hides the fault and hands a web app the whole server"
fi

open=$(docker compose exec -T -u root web find /srv/shop/data ! -type l -perm -o+w 2> /dev/null | wc -l)
if [ "$open" = 0 ]; then
    pass "nothing in the data folder is writable by every user"
else
    miss "$open files or folders in /srv/shop/data are now writable by every user"
fi

if [ "$fail" = 0 ]; then
    echo "Fixed."
else
    echo "Not fixed yet."
    exit 1
fi
