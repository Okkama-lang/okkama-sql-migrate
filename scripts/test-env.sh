# Settings of the live suite and of scripts/pg-up.sh; source it.
export OKKAMA_MIGRATE_PG_CONTAINER="${OKKAMA_MIGRATE_PG_CONTAINER:-okkama-sql-migrate-pg}"
export OKKAMA_MIGRATE_PG_IMAGE="${OKKAMA_MIGRATE_PG_IMAGE:-postgres:17.6}"
export OKKAMA_MIGRATE_PG_PORT="${OKKAMA_MIGRATE_PG_PORT:-15432}"
export OKKAMA_MIGRATE_PG_PASSWORD="${OKKAMA_MIGRATE_PG_PASSWORD:-okkama-test}"
export OKKAMA_MIGRATE_PG_URL="${OKKAMA_MIGRATE_PG_URL:-postgres://postgres:$OKKAMA_MIGRATE_PG_PASSWORD@127.0.0.1:$OKKAMA_MIGRATE_PG_PORT/postgres}"
export OKKAMA_MIGRATE_TEST_DIR="${OKKAMA_MIGRATE_TEST_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/.test}"
