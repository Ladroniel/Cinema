BEGIN;
SET LOCAL ROLE recommender_app;
INSERT INTO collections(user_id,name) VALUES(1,'audit-'||txid_current()) RETURNING id AS cid \gset
UPDATE collections SET name='new-'||txid_current() WHERE id=:cid;
DELETE FROM collections WHERE id=:cid;
RESET ROLE;
SELECT set_config('test.cid', :'cid', true);
DO $$
DECLARE cid bigint:=current_setting('test.cid')::bigint;
BEGIN
 IF (SELECT string_agg(operation,',' ORDER BY id) FROM collection_audit WHERE collection_id=cid) IS DISTINCT FROM 'INSERT,UPDATE,DELETE'
 OR NOT EXISTS (SELECT FROM collection_audit WHERE collection_id=cid AND operation='UPDATE' AND old_data->>'name'<>new_data->>'name')
 OR has_table_privilege('recommender_app','collection_audit','INSERT') THEN RAISE EXCEPTION 'audit failed'; END IF;
 BEGIN
   INSERT INTO collections(user_id,name) VALUES(1,'bad-'||txid_current()) RETURNING id INTO cid;
   INSERT INTO collection_items VALUES(cid,-1);
 EXCEPTION WHEN foreign_key_violation THEN NULL; END;
 IF EXISTS(SELECT FROM collection_audit WHERE collection_id=cid) OR EXISTS(SELECT FROM collections WHERE id=cid) THEN RAISE EXCEPTION 'rollback failed'; END IF;
END $$;
ROLLBACK;
SELECT 'collection audit OK';
