ALTER TABLE users ADD CONSTRAINT users_email_check CHECK (email = lower(btrim(email)) AND length(email) BETWEEN 3 AND 254 AND position('@' IN email) > 1);
ALTER TABLE titles ALTER COLUMN release_year SET NOT NULL;
ALTER TABLE titles ADD COLUMN source_key text UNIQUE;
ALTER TABLE titles ADD CONSTRAINT titles_name_check CHECK (length(btrim(name)) BETWEEN 1 AND 200);
ALTER TABLE titles ADD CONSTRAINT titles_description_check CHECK (length(description) <= 5000);
ALTER TABLE genres ADD CONSTRAINT genres_name_check CHECK (length(btrim(name)) BETWEEN 1 AND 100);
ALTER TABLE collections ADD CONSTRAINT collections_name_check CHECK (length(btrim(name)) BETWEEN 1 AND 200);
ALTER TABLE ratings ADD COLUMN created_at timestamptz NOT NULL DEFAULT now();
ALTER TABLE ratings ADD COLUMN updated_at timestamptz NOT NULL DEFAULT now();

CREATE INDEX favorites_title_idx ON favorites(title_id);
CREATE INDEX history_title_idx ON history(title_id);
CREATE INDEX history_user_watched_idx ON history(user_id, watched_at DESC);
CREATE INDEX collection_items_title_idx ON collection_items(title_id);
CREATE INDEX titles_year_idx ON titles(release_year, id);
CREATE INDEX titles_kind_year_idx ON titles(kind, release_year, id);
CREATE INDEX ratings_title_user_idx ON ratings(title_id, user_id) INCLUDE (score);

CREATE TABLE rating_audit (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id bigint NOT NULL,
    title_id bigint NOT NULL,
    operation text NOT NULL CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE')),
    old_score integer,
    new_score integer,
    changed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    db_actor text NOT NULL DEFAULT session_user,
    CHECK (old_score BETWEEN 1 AND 5),
    CHECK (new_score BETWEEN 1 AND 5),
    CHECK ((operation = 'INSERT' AND old_score IS NULL AND new_score IS NOT NULL)
        OR (operation = 'UPDATE' AND old_score IS NOT NULL AND new_score IS NOT NULL)
        OR (operation = 'DELETE' AND old_score IS NOT NULL AND new_score IS NULL))
);
CREATE INDEX rating_audit_user_time_idx ON rating_audit(user_id, changed_at DESC);

CREATE FUNCTION touch_rating() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    NEW.updated_at := clock_timestamp();
    RETURN NEW;
END;
$$;

CREATE FUNCTION audit_rating() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO public.rating_audit(user_id, title_id, operation, new_score)
        VALUES (NEW.user_id, NEW.title_id, TG_OP, NEW.score);
    ELSIF TG_OP = 'UPDATE' THEN
        IF OLD.score IS DISTINCT FROM NEW.score THEN
            INSERT INTO public.rating_audit(user_id, title_id, operation, old_score, new_score)
            VALUES (NEW.user_id, NEW.title_id, TG_OP, OLD.score, NEW.score);
        END IF;
    ELSE
        INSERT INTO public.rating_audit(user_id, title_id, operation, old_score)
        VALUES (OLD.user_id, OLD.title_id, TG_OP, OLD.score);
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER ratings_touch BEFORE UPDATE OF score ON ratings
FOR EACH ROW WHEN (OLD.score IS DISTINCT FROM NEW.score) EXECUTE FUNCTION touch_rating();

CREATE TRIGGER ratings_audit AFTER INSERT OR UPDATE OF score OR DELETE ON ratings
FOR EACH ROW EXECUTE FUNCTION audit_rating();
