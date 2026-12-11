#!/usr/bin/env bash
# The MySQL live suite: a clean Blade project that depends on a copy of this
# repository (pkg/sqlmigrate) and on okkama-mysql (pkg/mysql, native, built by
# `blade build` with cargo --locked), then tests/mysql/live.ok through the
# extension Blade built.
#
#     OKKAMA_MYSQL_DIR=../okkama-mysql OKKAMA_MIGRATE_MYSQL_PASSWORD=… scripts/mysql-tests.sh
#
# Needs `okkama` and `blade` (0.7.5), Rust 1.97, a checkout of okkama-mysql
# (OKKAMA_MYSQL_DIR) and a MySQL 8.4 server whose user may create databases
# (OKKAMA_MIGRATE_MYSQL_HOST, _PORT, _USER, _PASSWORD; okkama-mysql's
# scripts/mysql-up.sh starts one on 127.0.0.1:33061).
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
mysql_dir="$(cd "${OKKAMA_MYSQL_DIR:?a checkout of okkama-mysql}" && pwd)"
work="${OKKAMA_MIGRATE_TEST_DIR:-$here/.test}/mysql"
rm -rf "$work"
mkdir -p "$work/sqlmigrate" "$work/mysql" "$work/app/src" "$work/app/tests"
(cd "$here" && git ls-files -co --exclude-standard | grep -v '^\.test/' | rsync -a --files-from=- ./ "$work/sqlmigrate/")
(cd "$mysql_dir" && git ls-files | rsync -a --files-from=- ./ "$work/mysql/")
cd "$work/app"
cat > blade.toml <<TOML
[module]
name = "suite"
version = "1.0.0"

[build]
entry = "src/main.ok"
output = "target/suite.spb"

[dependencies]
sqlmigrate = { path = "../sqlmigrate", version = "0.2.0" }
mysql = { path = "../mysql", version = "0.1.0" }

[native]
allow = ["mysql"]
TOML
printf 'module main;\n\nmain() is int {\n    0;\n}\n' > src/main.ok
cp "$here/tests/mysql/live.ok" tests/live.ok
blade sync
blade build
extension="$(find target/native/mysql -maxdepth 1 -name 'extension.*' | head -1)"
okkama lint tests/live.ok
okkama run -t --ext "$extension" tests/live.ok
