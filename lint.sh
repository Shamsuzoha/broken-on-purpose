#!/usr/bin/env bash
# Static checks: shellcheck on every shell script, plus the repository's own
# rules. Uses shellcheck if it is installed, and its Docker image otherwise.
set -eu
cd "$(dirname "$0")"

# The script of lab 03 is broken on purpose (Windows line endings).
crlf=03-wont-start/api/start.sh

scripts=()
while IFS= read -r -d '' file; do
    [ -f "$file" ] || continue
    [ "$file" != "$crlf" ] || continue
    if head -n 1 "$file" | grep -qE '^#!.*[/ ](ba)?sh( |$)'; then
        scripts+=("$file")
    fi
done < <(git ls-files -z --cached --others --exclude-standard)

if command -v shellcheck > /dev/null; then
    shellcheck -S style "${scripts[@]}"
else
    docker run --rm -v "$PWD:/mnt:ro" -w /mnt koalaman/shellcheck:stable -S style "${scripts[@]}"
fi
echo "ok  shellcheck finds nothing in ${#scripts[@]} shell scripts"

fail=0
miss() { echo "FAIL  $1"; fail=1; }

# Lab 03 only works while its script keeps its Windows line endings.
if [ "$(grep -c $'\r$' "$crlf")" -eq "$(wc -l < "$crlf")" ]; then
    echo "ok  $crlf still has its Windows line endings"
else
    miss "$crlf has lost its Windows line endings, so lab 03 is no longer broken"
fi

# No other file may have them.
stray=$(git ls-files --cached --others --exclude-standard -z \
    | xargs -0 grep -lI $'\r$' 2> /dev/null | grep -vx "$crlf" || true)
if [ -z "$stray" ]; then
    echo "ok  no other file has Windows line endings"
else
    miss "Windows line endings in: $(echo "$stray" | tr '\n' ' ')"
fi

# Every lab has its parts, and its scripts can be run.
labs=0
for lab in [0-9][0-9]-*/; do
    labs=$(( labs + 1 ))
    for part in README.md SOLUTION.md docker-compose.yml check.sh solution.sh; do
        [ -f "$lab$part" ] || miss "$lab$part is missing"
    done
    for script in check.sh solution.sh; do
        [ -x "$lab$script" ] || miss "$lab$script is not executable"
    done
done
echo "ok  $labs labs, each with README.md, SOLUTION.md, docker-compose.yml, check.sh and solution.sh"

# Every script that is run directly is executable.
for file in "${scripts[@]}"; do
    [ -x "$file" ] || miss "$file has a shebang line but is not executable"
done

if [ "$fail" -ne 0 ]; then
    exit 1
fi
echo "All checks passed."
