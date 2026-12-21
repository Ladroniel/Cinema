set -eu
export PGHOST=db PGUSER=recommender PGDATABASE=recommender PGPASSWORD="$POSTGRES_PASSWORD"
for path in /migrations/*.sql; do
    name=$(basename "$path")
    checksum=$(sha256sum "$path" | cut -d ' ' -f 1)
    psql -X -v ON_ERROR_STOP=1 -v name="$name" -v checksum="$checksum" <<SQL
BEGIN;
SELECT pg_advisory_xact_lock(827341);
CREATE TABLE IF NOT EXISTS schema_migrations (
    version text PRIMARY KEY,
    checksum text NOT NULL,
    applied_at timestamptz NOT NULL DEFAULT now()
);
SELECT EXISTS(SELECT 1 FROM schema_migrations WHERE version = :'name' AND checksum <> :'checksum') AS changed,
       NOT EXISTS(SELECT 1 FROM schema_migrations WHERE version = :'name') AS pending \\gset
\\if :changed
    DO \$\$ BEGIN RAISE EXCEPTION 'Applied migration checksum mismatch'; END \$\$;
\\endif
\\if :pending
    \\i $path
    INSERT INTO schema_migrations(version, checksum) VALUES (:'name', :'checksum');
\\endif
COMMIT;
SQL
done
psql -X -v ON_ERROR_STOP=1 -v app_password="$APP_PASSWORD" <<'SQL'
BEGIN;
SELECT pg_advisory_xact_lock(827341);
SELECT 'CREATE ROLE recommender_app LOGIN' WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'recommender_app') \gexec
SELECT format('ALTER ROLE recommender_app LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS PASSWORD %L', :'app_password') \gexec
\i /database/permissions.sql
COMMIT;
SQL
psql -X -v ON_ERROR_STOP=1 -v base_seed=true -v user_count=100 -v title_count=100 -v ratings_per_user=10 -f /database/seed.sql
