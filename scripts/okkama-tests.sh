#!/usr/bin/env bash
# Builds a clean Blade project that depends on a copy of this repository (as
# pkg/sqlmigrate), runs the example migration command with `blade run` against
# a fresh database and compares its output, then runs the live suite.
#
# Needs `okkama` and `blade` (0.7.5) on PATH and scripts/pg-up.sh's server:
#
#     scripts/pg-up.sh && scripts/okkama-tests.sh
#
# OKKAMA_MIGRATE_CHECK_ONLY=1 stops after `blade sync` and type-checks and
# lints the example and the suite against the installed package (no server).
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
. "$here/scripts/test-env.sh"
work="$OKKAMA_MIGRATE_TEST_DIR/blade"
rm -rf "$work"
mkdir -p "$work/sqlmigrate" "$work/app/src" "$work/app/tests"

# The package exactly as git would ship it (tracked plus new, unignored files).
(cd "$here" && git ls-files -co --exclude-standard | grep -v '^\.test/' | rsync -a --files-from=- ./ "$work/sqlmigrate/")

cd "$work/app"
cat > blade.toml <<TOML
[module]
name = "suite"
version = "1.0.0"

[build]
entry = "src/main.ok"
output = "target/migrate.spb"

[dependencies]
sqlmigrate = { path = "../sqlmigrate", version = "0.1.0" }
TOML
cp "$here/examples/migrate.ok" src/main.ok
cp -R "$here/examples/migrations" migrations
cp "$here"/tests/*.ok tests/

blade sync
if [[ "${OKKAMA_MIGRATE_CHECK_ONLY:-}" == 1 ]]; then
    for f in src/main.ok tests/*.ok; do
        echo "== okkama check + lint $f"
        okkama check "$f"
        okkama lint "$f"
    done
    exit 0
fi
blade build

# The example against a fresh database: status, plan, apply, apply again, status.
docker exec "$OKKAMA_MIGRATE_PG_CONTAINER" psql -q -U postgres \
    -c "DROP DATABASE IF EXISTS okkama_migrate_example WITH (FORCE)" -c "CREATE DATABASE okkama_migrate_example"
export DATABASE_URL="${OKKAMA_MIGRATE_PG_URL%/*}/okkama_migrate_example"
{
    for command in status plan apply apply status; do
        echo "\$ migrate $command"
        blade run -- "$command" 2>&1
    done
    echo "\$ migrate resolve 2"
    blade run -- resolve 2 2>&1 || echo "exit $?"
} | tee "$work/migrate.out"
diff -u "$here/examples/migrate.out" "$work/migrate.out"

status=0
for f in tests/*.ok; do
    echo "== $(basename "$f" .ok)"
    okkama run -t "$f" || status=1
done
exit $status
