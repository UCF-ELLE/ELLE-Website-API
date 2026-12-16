#!/bin/sh
# Loads a dump (or any .sql file, such as a migration from db/migrations) into
# the running elle-db container, replacing the tables it contains. Accepts
# plain .sql or .sql.gz. Back up first (deploy/backup.sh).
#
# DEFINER clauses are kept: the triggers run as 'elle'@'%', which the container
# creates from MYSQL_USER in db.env. CREATE DATABASE and USE lines are dropped,
# so everything goes into MYSQL_DATABASE whatever the source was called.
#
# Usage: deploy/restore-db.sh /path/to/dump.sql[.gz]

set -eu

dump=$1
[ -r "$dump" ] || { echo "Can't read $dump" >&2; exit 1; }

status=0
out=$(case "$dump" in
  *.gz) gzip -dc "$dump" ;;
  *) cat "$dump" ;;
esac | sed -E '/^(CREATE DATABASE|USE `)/d' | podman exec -i elle-db sh -c \
  'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD" --default-character-set=utf8mb4 "$MYSQL_DATABASE"' 2>&1) || status=$?
printf '%s\n' "$out" | grep -v -e 'Using a password on the command line' -e '^$' >&2 || :
[ "$status" -eq 0 ] || { echo "Restore failed (mysql exit $status)." >&2; exit "$status"; }

echo "Restored $dump"
