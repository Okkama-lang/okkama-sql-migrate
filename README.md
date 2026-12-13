# sqlmigrate

Ordered SQL migrations for Okkama: a library and a small command line to see the state of a database, plan and apply
numbered `.sql` files, on PostgreSQL through the standard library's driver (`db/postgres`) and on MySQL 8.4 through
the [okkama-mysql](https://github.com/Okkama-lang/okkama-mysql) package (`SqlDialect.mysql`).

```text
$ migrate status
0001 notes  applied
0002 note_search  applied
0003 touch  pending
$ migrate apply
applied 1 migration(s)
```

## Installation

```toml
[dependencies]
sqlmigrate = { path = "../okkama-sql-migrate", version = "0.2.0" }
```

with this repository checked out beside your project; `blade sync` installs it into `pkg/sqlmigrate`. It is pure Okkama (0.7.5 or later): nothing to build.

## Migration files

One directory of files named `NNNN_name.sql`. The leading number is the version (leading zeros do not count); the
rest is the name. Files run in version order. Two files with one version, or a `.sql` file without a number and an
underscore, are refused before anything runs. Other files in the directory are ignored.

A file is split into statements the way the database's own lexer reads it, never at every semicolon: semicolons inside
quotes, quoted identifiers, comments and PostgreSQL `$tag$ ... $tag$` bodies stay where they are, so a function body
needs nothing special:

```sql
CREATE FUNCTION note_length(note bigint) RETURNS int LANGUAGE plpgsql AS $$
BEGIN
    RETURN (SELECT length(body) FROM notes WHERE id = note);
END;
$$;
```

Client commands (`\i`, `DELIMITER`) are not SQL and are not understood. A directive in a comment line changes how a
file runs:

| Directive | Effect |
|---|---|
| none | the statements run in one transaction together with the ledger's step to `applied` |
| `-- migrate: no-transaction` | statement by statement, outside a transaction (`CREATE INDEX CONCURRENTLY`, `ALTER TYPE ... ADD VALUE`) |
| `-- migrate: whole` | the whole file as one statement, outside a transaction (a `BEGIN ATOMIC` body) |

## The command line

`examples/migrate.ok` is a complete program: `DATABASE_URL` names the database (`postgres://user:secret@host/db`) and
`MIGRATIONS` the directory (`migrations` by default).

```typescript
async main() is int {
    let environment = Environment();
    let db = await PostgresDatabase(environment.text("DATABASE_URL")).connection();
    defer db.close();
    let migrator = Migrator(
        connection: db,
        directory: Path(environment.maybe("MIGRATIONS").text() else "migrations"),
        dialect: SqlDialect.postgres
    );
    await MigrateCommand(migrator).status_code(ProcessArguments().strings());
}
```

| Command | What it does |
|---|---|
| `status` | every version of the files and the ledger, and its state |
| `plan` | the files `apply` would run, or why it refuses |
| `apply` | runs the pending files in order under the lock |
| `resolve --retry VERSION` | forgets a failed or unfinished version, so `apply` runs it again |
| `resolve --applied VERSION` | records a failed or unfinished version, checked by hand, as done |
| `resolve --accept VERSION` | takes the new checksum of an applied file that was edited |

The exit status is 0 on success, 1 when the migrator refuses or a migration fails, and 2 for a wrong command line.
The same operations are `Migrator.status()`, `plan()`, `apply()` and `resolve(version, resolution)` in code.

## The ledger

`apply` creates the table `okkama_migrations` (version, name, SHA-256 checksum, state, message, time of the last
change). A version's state is one of:

| State | Meaning |
|---|---|
| `applied` | done, and the file still has the checksum it was applied with |
| `pending` | a file the ledger does not know |
| `edited` | applied, but the file changed since |
| `failed` | its last run failed; the message holds the database's code and text |
| `applying` | started and not finished: running now, or its outcome unknown |
| `missing` | in the ledger, with no file |

`apply` refuses to start, and runs nothing, while any version is `edited`, `failed`, `applying` or `missing`, or while
a pending file is older than the newest applied version. Each of these needs a person's decision.

## Locking

`apply` and `resolve` take a database lock first: `pg_try_advisory_lock` on PostgreSQL, `GET_LOCK` on MySQL, held by
the migrator's connection. A second migrator at the same time gets `MigrationFailure.locked` ("another migrator holds
the lock") and does nothing; run it again later. The lock goes with the connection, so a migrator that dies releases
it.

## Failures and recovery

Each pending file first gets a ledger row in state `applying`, committed on its own. Then:

- **In a transaction (the default).** The statements and the step to `applied` commit together. A failing statement
  rolls the transaction back and the version becomes `failed`. On PostgreSQL DDL is transactional, so nothing of the
  file remains. On MySQL each DDL statement commits implicitly: a failed file may leave its earlier statements
  applied.
- **Outside a transaction** (`no-transaction`, `whole`). Statements run one at a time; a failure marks the version
  `failed` and says which statement failed. The earlier ones stay applied.
- **Unknown commit.** If the connection fails while the commit is in flight, nobody knows whether the file took
  effect. The version stays `applying`, `apply` stops with `MigrationFailure.ambiguous`, and nothing is ever replayed
  on its own.

To recover, look at the database, then record what you found:

1. The change is not there (or was rolled back): fix the file if needed and run `resolve --retry VERSION`, then
   `apply`.
2. The change is there, complete: `resolve --applied VERSION`.
3. A partial change (MySQL DDL, `no-transaction`): finish or undo it by hand first, then 1 or 2.

An applied file that was edited shows as `edited`. Either restore the file, or, when the edit does not change what the
database holds (a comment, formatting), `resolve --accept VERSION`.

There is no rollback of applied migrations, no reset and no schema-diff generator: write a new migration instead.

## MySQL

```typescript
let db = await MysqlDatabase(host: "127.0.0.1", port: 3306, credentials: credentials, tls: MysqlTls(),
    options: MysqlOptions("app")).connection();
await Migrator(connection: db, directory: Path("migrations"), dialect: SqlDialect.mysql).apply();
```

Depend on `okkama-mysql` (a native package: `[native] allow = ["mysql"]`, built by `blade build`). What differs from
PostgreSQL:

- **Splitting**: `'…'` and `"…"` strings with backslash escapes, `` `…` `` identifiers, `#` and `-- ` comments. There are
  no dollar quotes: a stored procedure or trigger body with semicolons is a `-- migrate: whole` file.
- **Locking**: `GET_LOCK('okkama_migrations', 0)` on the migrator's connection.
- **Transactions**: every DDL statement commits on its own, so a failing file may leave its earlier statements in
  place. The version is `failed`, its message names the database's error, and you clean up by hand before
  `resolve --retry`.

## Tests

```sh
scripts/pg-up.sh            # a throwaway PostgreSQL 17.6 in Docker on 127.0.0.1:15432
scripts/okkama-tests.sh     # clean Blade project, the example command against a fresh database, the live suite
scripts/pg-down.sh
```

The live suite (`tests/live.ok`) covers a fresh database, a repeated apply that does nothing, an edited file, a
failing file and its retry, an unfinished run that is never replayed, missing and out-of-order files, a held lock,
two migrators at the same time and files outside a transaction. CI runs it on every push against PostgreSQL 17.6.

`scripts/mysql-tests.sh` (with `OKKAMA_MYSQL_DIR`, a checkout of okkama-mysql) runs `tests/mysql/live.ok` against
MySQL 8.4 through the native extension: a fresh database and a repeat, a failing file whose DDL stays and its retry,
drift, `GET_LOCK`, two migrators at the same time and a procedure body. CI runs it on MySQL 8.4.13.

## License

Licensed under either of

- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE) or <https://www.apache.org/licenses/LICENSE-2.0>)
- MIT license ([LICENSE-MIT](LICENSE-MIT) or <https://opensource.org/licenses/MIT>)

at your option.

Unless you explicitly state otherwise, any contribution intentionally submitted for inclusion in this package by you,
as defined in the Apache-2.0 license, shall be dual licensed as above, without any additional terms or conditions.
