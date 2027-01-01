#!/bin/sh
# Applies the migrations in /opt/migrate that the database has not seen yet.
# The deploy runs this before it starts the new version of the app.
set -eu

for file in /opt/migrate/*.sql; do
    version=$(basename "$file" .sql)
    seen=$(psql -At -c "SELECT count(*) FROM schema_migrations WHERE version = '$version'")
    if [ "$seen" = 1 ]; then
        echo "migrate: $version is already applied"
        continue
    fi
    echo "migrate: applying $version ..."
    psql -q -v ON_ERROR_STOP=1 --single-transaction \
        -f "$file" \
        -c "INSERT INTO schema_migrations (version) VALUES ('$version')"
    echo "migrate: $version done"
done
