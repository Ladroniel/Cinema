\set ON_ERROR_STOP on
BEGIN;
SELECT id AS user_id FROM users WHERE email='demo-0001@example.invalid' \gset
INSERT INTO collections(user_id, name) VALUES (:user_id, 'rollback-demo-' || txid_current()) RETURNING id AS collection_id \gset
SAVEPOINT before_item;
\set ON_ERROR_STOP off
INSERT INTO collection_items(collection_id, title_id) VALUES (:collection_id, -1);
\set ON_ERROR_STOP on
ROLLBACK TO SAVEPOINT before_item;
SELECT id, name FROM collections WHERE id=:collection_id;
ROLLBACK;
SELECT count(*) AS remaining_rows_expected_zero FROM collections WHERE id=:collection_id;
