CREATE TABLE collection_audit (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 collection_id bigint NOT NULL,
 operation text NOT NULL CHECK(operation IN ('INSERT','UPDATE','DELETE')),
 changed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 old_data jsonb,new_data jsonb,db_actor text NOT NULL DEFAULT session_user
);
CREATE FUNCTION audit_collection() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public AS $$
BEGIN
 IF TG_OP='UPDATE' AND OLD IS NOT DISTINCT FROM NEW THEN RETURN NULL; END IF;
 INSERT INTO public.collection_audit(collection_id,operation,old_data,new_data)
 VALUES(coalesce(NEW.id,OLD.id),TG_OP,to_jsonb(OLD),to_jsonb(NEW));
 RETURN NULL;
END $$;
REVOKE ALL ON FUNCTION audit_collection() FROM PUBLIC;
CREATE TRIGGER collections_audit AFTER INSERT OR UPDATE OR DELETE ON collections
 FOR EACH ROW EXECUTE FUNCTION audit_collection();
