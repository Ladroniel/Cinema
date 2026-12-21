BEGIN;
DO $$
DECLARE tid bigint; cid bigint; item bigint;
BEGIN
 INSERT INTO titles(name,kind,release_year) VALUES ('Future','movie',2100) RETURNING id INTO tid;
 BEGIN
   INSERT INTO ratings(user_id,title_id,score) VALUES (1,tid,5);
   RAISE EXCEPTION 'Future rating accepted';
 EXCEPTION WHEN check_violation THEN NULL; END;
 BEGIN
   INSERT INTO history(user_id,title_id,watched_at) VALUES (1,tid,now()+interval '1 day');
   RAISE EXCEPTION 'Future history accepted';
 EXCEPTION WHEN check_violation THEN NULL; END;
 INSERT INTO collections(user_id,name) VALUES (1,'check-'||txid_current()) RETURNING id INTO cid;
 INSERT INTO collection_items SELECT cid,id FROM titles WHERE id<>tid ORDER BY id LIMIT 100;
 IF (SELECT count(*) FROM collection_items WHERE collection_id=cid)<>100 THEN RAISE EXCEPTION 'Need 100 titles'; END IF;
 BEGIN
   INSERT INTO collection_items VALUES (cid,tid);
   RAISE EXCEPTION '101 titles accepted';
 EXCEPTION WHEN check_violation THEN NULL; END;
END $$;
ROLLBACK;
SELECT 'Rules OK';
