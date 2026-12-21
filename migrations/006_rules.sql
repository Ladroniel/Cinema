-- No rating before the release year, including when editing the title.
CREATE FUNCTION check_release() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE y integer;
BEGIN
 IF TG_TABLE_NAME='titles' THEN
   IF NEW.release_year>extract(year from current_date) AND EXISTS
       (SELECT FROM ratings WHERE title_id=NEW.id) THEN
     RAISE EXCEPTION 'Rated title cannot be moved into future' USING ERRCODE='23514', CONSTRAINT='release_year_rating';
   END IF;
 ELSE
   SELECT release_year INTO y FROM titles WHERE id=NEW.title_id FOR SHARE;
   IF y>extract(year from current_date) THEN
     RAISE EXCEPTION 'Title not released' USING ERRCODE='23514', CONSTRAINT='release_year_rating';
   END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER check_rating_release BEFORE INSERT OR UPDATE ON ratings FOR EACH ROW EXECUTE FUNCTION check_release();
CREATE TRIGGER check_title_release BEFORE UPDATE OF release_year ON titles FOR EACH ROW EXECUTE FUNCTION check_release();

CREATE FUNCTION check_watch_time() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NEW.watched_at>clock_timestamp() THEN
   RAISE EXCEPTION 'Future watch time' USING ERRCODE='23514', CONSTRAINT='future_watch';
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER check_history_time BEFORE INSERT OR UPDATE ON history FOR EACH ROW EXECUTE FUNCTION check_watch_time();

CREATE FUNCTION limit_collection() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_OP='UPDATE' AND NEW.collection_id=OLD.collection_id THEN RETURN NEW; END IF;
 PERFORM id FROM collections WHERE id=NEW.collection_id FOR UPDATE;
 IF (SELECT count(*) FROM collection_items WHERE collection_id=NEW.collection_id)>=100
    AND NOT EXISTS (SELECT FROM collection_items WHERE collection_id=NEW.collection_id AND title_id=NEW.title_id) THEN
   RAISE EXCEPTION 'Collection full' USING ERRCODE='23514', CONSTRAINT='collection_limit';
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER check_collection_size BEFORE INSERT OR UPDATE ON collection_items FOR EACH ROW EXECUTE FUNCTION limit_collection();
