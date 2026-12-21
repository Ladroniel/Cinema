\set ON_ERROR_STOP on
BEGIN;
DO $$
DECLARE
    uid bigint;
    tid bigint;
    cid bigint;
    before_audit bigint;
    after_audit bigint;
    old_time timestamptz;
    new_time timestamptz;
BEGIN
    INSERT INTO users(email) VALUES ('verify-' || txid_current() || '@example.invalid') RETURNING id INTO uid;
    INSERT INTO titles(name, kind, release_year) VALUES ('Verification title', 'movie', 2025) RETURNING id INTO tid;
    BEGIN
        INSERT INTO ratings(user_id,title_id,score) VALUES (uid,tid,6);
        RAISE EXCEPTION 'CHECK score failed';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO ratings(user_id,title_id,score) VALUES (uid,-1,5);
        RAISE EXCEPTION 'Foreign key failed';
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO collections(user_id,name) VALUES (uid,'invalid') RETURNING id INTO cid;
        INSERT INTO collection_items(collection_id,title_id) VALUES (cid,-1);
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;
    IF EXISTS (SELECT 1 FROM collections WHERE user_id=uid AND name='invalid') THEN
        RAISE EXCEPTION 'Collection rollback failed';
    END IF;
    INSERT INTO ratings(user_id,title_id,score) VALUES (uid,tid,4);
    SELECT updated_at INTO old_time FROM ratings WHERE user_id=uid AND title_id=tid;
    BEGIN
        INSERT INTO ratings(user_id,title_id,score) VALUES (uid,tid,5);
        RAISE EXCEPTION 'Duplicate primary key accepted';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;
    PERFORM pg_sleep(0.01);
    UPDATE ratings SET score=5 WHERE user_id=uid AND title_id=tid;
    SELECT updated_at INTO new_time FROM ratings WHERE user_id=uid AND title_id=tid;
    IF new_time <= old_time THEN RAISE EXCEPTION 'Timestamp trigger failed'; END IF;
    SELECT count(*) INTO before_audit FROM rating_audit WHERE user_id=uid AND title_id=tid;
    BEGIN
        UPDATE ratings SET score=2 WHERE user_id=uid AND title_id=tid;
        RAISE EXCEPTION 'rollback probe' USING ERRCODE='P0002';
    EXCEPTION WHEN no_data_found THEN NULL;
    END;
    SELECT count(*) INTO after_audit FROM rating_audit WHERE user_id=uid AND title_id=tid;
    IF before_audit <> after_audit OR (SELECT score FROM ratings WHERE user_id=uid AND title_id=tid) <> 5 THEN
        RAISE EXCEPTION 'Rating or audit rollback failed';
    END IF;
    IF (SELECT rating_count FROM title_statistics WHERE title_id=tid) <> 1 THEN RAISE EXCEPTION 'Statistics view failed'; END IF;
    IF (SELECT rating_count FROM user_activity WHERE user_id=uid) <> 1 THEN RAISE EXCEPTION 'Activity view failed'; END IF;
    DELETE FROM ratings WHERE user_id=uid AND title_id=tid;
    IF (SELECT count(*) FROM rating_audit WHERE user_id=uid AND title_id=tid) <> 3 THEN RAISE EXCEPTION 'Audit trigger failed'; END IF;
    IF NOT EXISTS (SELECT 1 FROM rating_audit WHERE user_id=uid AND title_id=tid AND operation='UPDATE' AND old_score=4 AND new_score=5) THEN
        RAISE EXCEPTION 'Audit values incorrect';
    END IF;
    IF has_table_privilege('recommender_app', 'rating_audit', 'INSERT') OR has_table_privilege('recommender_app', 'rating_audit', 'DELETE')
       OR has_column_privilege('recommender_app', 'users', 'email', 'UPDATE')
       OR has_schema_privilege('recommender_app', 'public', 'CREATE') THEN
        RAISE EXCEPTION 'Application role has excessive privileges';
    END IF;
    IF NOT has_column_privilege('recommender_app','ratings','score','UPDATE') THEN RAISE EXCEPTION 'Application cannot update score'; END IF;
    RAISE NOTICE 'Constraints, views, triggers, rollback and permissions: OK';
END;
$$;
ROLLBACK;
