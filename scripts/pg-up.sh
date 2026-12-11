#!/usr/bin/env bash
# Starts a throwaway PostgreSQL for the live suite (scripts/test-env.sh names
# it) and waits until it accepts connections.
set -euo pipefail
. "$(dirname "$0")/test-env.sh"
docker rm -f "$OKKAMA_MIGRATE_PG_CONTAINER" >/dev/null 2>&1 || true
docker run -d --name "$OKKAMA_MIGRATE_PG_CONTAINER" -p "127.0.0.1:$OKKAMA_MIGRATE_PG_PORT:5432" \
    -e POSTGRES_PASSWORD="$OKKAMA_MIGRATE_PG_PASSWORD" "$OKKAMA_MIGRATE_PG_IMAGE" >/dev/null
for _ in $(seq 1 60); do
    if docker exec "$OKKAMA_MIGRATE_PG_CONTAINER" pg_isready -U postgres -h 127.0.0.1 >/dev/null 2>&1; then
        echo "PostgreSQL ready on 127.0.0.1:$OKKAMA_MIGRATE_PG_PORT"
        exit 0
    fi
    sleep 1
done
docker logs --tail 50 "$OKKAMA_MIGRATE_PG_CONTAINER" >&2
exit 1
