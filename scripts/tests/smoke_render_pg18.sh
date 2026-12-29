#!/usr/bin/env bash
# Only for the isolated PostgreSQL 18/bookworm CI container.
set -euo pipefail
test "$(id -un)" = postgres
test "${PGHOST:-}" = ''
test "${DATABASE_URL:-}" = ''

cd "$(mktemp -d)"
mkdir scripts socket
cp /source/scripts/render_pg18{,_wrapper}.sh scripts/
export DRIVE_BACKUP_ENABLED=true DRIVE_BACKUP_OAUTH_ENABLED=true
source scripts/render_pg18.sh
prepare_render_pg18 build

# Simulate a fresh start: only the build artifact, not its exported PATH,
# carries over. Match the application's minimal environment for native tools.
env -i PATH=/usr/bin:/bin DRIVE_BACKUP_ENABLED=true DRIVE_BACKUP_OAUTH_ENABLED=true \
    bash -c '
        set -e
        source scripts/render_pg18.sh
        prepare_render_pg18 runtime
        for tool in pg_dump pg_restore; do
            test "$(command -v "$tool")" = "$PWD/.render-pg18-18.7-pgdg12-2/bin/$tool"
            env -i PATH="$PATH" "$tool" --version | grep -F "(PostgreSQL) 18.7"
        done
    '

native=/usr/lib/postgresql/18/bin
"$native/initdb" -D "$PWD/data" --auth=trust --encoding=UTF8 --locale=C >/dev/null
"$native/pg_ctl" -D "$PWD/data" -l "$PWD/postgres.log" \
    -o "-h '' -k $PWD/socket" -w start >/dev/null
trap '"$native/pg_ctl" -D "$PWD/data" -m fast -w stop >/dev/null' EXIT
export PGHOST="$PWD/socket" PGUSER=postgres
"$native/psql" -X -v ON_ERROR_STOP=1 -d postgres \
    -c 'CREATE TABLE synthetic_probe (value text); INSERT INTO synthetic_probe VALUES (current_database());'
pg_dump --no-password --format=custom --no-owner --no-acl --file=fixture.dump postgres
pg_restore --list fixture.dump | grep -F synthetic_probe
"$native/createdb" fixture_restore
pg_restore --no-password --single-transaction --exit-on-error --no-owner --no-acl --dbname=fixture_restore fixture.dump
test "$("$native/psql" -XAt -d fixture_restore -c 'SELECT value FROM synthetic_probe')" = postgres
echo 'PostgreSQL 18 synthetic archive round trip: PASS'
