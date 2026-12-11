#!/usr/bin/env bash
# Removes the live suite's PostgreSQL.
set -euo pipefail
. "$(dirname "$0")/test-env.sh"
docker rm -f "$OKKAMA_MIGRATE_PG_CONTAINER" >/dev/null 2>&1 || true
