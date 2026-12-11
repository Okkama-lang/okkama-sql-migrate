-- migrate: no-transaction
-- An index built without locking writes; PostgreSQL refuses this inside a transaction.
CREATE INDEX CONCURRENTLY notes_body ON notes (body);
