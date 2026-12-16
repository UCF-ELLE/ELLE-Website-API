#!/bin/sh
# Readiness check for elle-db, run inside the container by the unit's
# ExecStartPost. Exits 0 once MySQL answers a query over TCP. TCP, because the
# entrypoint's temporary init server (first start only) listens on the socket
# only, so success here means the real server is up.
exec mysql --host=127.0.0.1 --user=root --password="$MYSQL_ROOT_PASSWORD" \
  --batch --skip-column-names --execute='SELECT 1' >/dev/null 2>&1
