#!/usr/bin/env bash
# Applies the fix from SOLUTION.md. Spoiler: read it only when you are done.
set -eu
cd "$(dirname "$0")"

# start.sh has Windows line endings, so its first line asks for an interpreter
# called "/bin/sh\r". Strip the carriage returns and rebuild.
tr -d '\r' < api/start.sh > api/start.sh.new
cat api/start.sh.new > api/start.sh
rm api/start.sh.new

docker compose up -d --build
