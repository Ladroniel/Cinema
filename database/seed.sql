\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE batch(n int CHECK(n BETWEEN 1 AND 9999),t int CHECK(t BETWEEN 100 AND 9999),r int CHECK(r BETWEEN 1 AND 910),CHECK(r<=10 OR t>=1000)) ON COMMIT DROP;
INSERT INTO batch VALUES(:user_count,:title_count,:ratings_per_user);
SELECT pg_advisory_xact_lock(827342);
\if :{?base_seed}
    SELECT NOT EXISTS (SELECT 1 FROM dataset_loads WHERE name = 'base') AS load_base \gset
    \if :load_base
    \else
        ROLLBACK;
        \quit
    \endif
\endif

INSERT INTO users(email)
SELECT 'demo-' || lpad(i::text, 4, '0') || '@example.invalid'
FROM generate_series(1, :user_count) AS s(i)
ON CONFLICT (email) DO NOTHING;

INSERT INTO titles(name, kind, release_year, description, source_key)
SELECT 'Demo title ' || lpad(i::text, 4, '0'),
       CASE WHEN i % 4 = 0 THEN 'series' ELSE 'movie' END,
       1990 + i % 35, 'Synthetic catalog entry for database experiments', 'demo-' || i
FROM generate_series(1, :title_count) AS s(i)
ON CONFLICT (source_key) DO NOTHING;

INSERT INTO title_genres(title_id, genre_id)
SELECT t.id, g.id
FROM generate_series(1, :title_count) AS s(i)
JOIN titles t ON t.source_key = 'demo-' || i
JOIN genres g ON g.name = (ARRAY['Drama', 'Science fiction', 'Comedy', 'Thriller', 'Adventure'])[1 + (i - 1) % 5]
ON CONFLICT DO NOTHING;

INSERT INTO title_genres(title_id, genre_id)
SELECT t.id, g.id
FROM generate_series(1, :title_count) AS s(i)
JOIN titles t ON t.source_key = 'demo-' || i
JOIN genres g ON g.name = (ARRAY['Drama', 'Science fiction', 'Comedy', 'Thriller', 'Adventure'])[1 + (i + 1) % 5]
WHERE i % 3 = 0
ON CONFLICT DO NOTHING;

CREATE TEMP TABLE seed_ratings ON COMMIT DROP AS
WITH pairs AS (
    SELECT u, j, CASE WHEN j <= 10 THEN 1 + ((u - 1) * 7 + j - 1) % 100
                      ELSE 101 + ((u - 1) * 13 + j - 11) % 900 END AS t
    FROM generate_series(1, :user_count) AS users(u)
    CROSS JOIN generate_series(1, :ratings_per_user) AS positions(j)
)
SELECT a.id AS user_id, b.id AS title_id,
       CASE WHEN (p.u - 1) % 5 = (p.t - 1) % 5 THEN 5
            WHEN (p.u + 1) % 5 = (p.t - 1) % 5 THEN 4
            ELSE 1 + (p.u * 11 + p.t * 3) % 3 END AS score,
       now() - make_interval(days => (p.u + p.j * 3) % 365) AS watched_at
FROM pairs p
JOIN users a ON a.email = 'demo-' || lpad(p.u::text, 4, '0') || '@example.invalid'
JOIN titles b ON b.source_key = 'demo-' || p.t;

DO $$ BEGIN IF (SELECT count(*) FROM seed_ratings) <> (SELECT n*r FROM batch) THEN RAISE EXCEPTION 'Incomplete batch'; END IF; END $$;
INSERT INTO ratings(user_id, title_id, score, created_at, updated_at)
SELECT user_id, title_id, score, watched_at, watched_at FROM seed_ratings
ON CONFLICT DO NOTHING;

INSERT INTO history(user_id, title_id, watched_at)
SELECT user_id, title_id, watched_at FROM seed_ratings ON CONFLICT DO NOTHING;

INSERT INTO favorites(user_id, title_id)
SELECT user_id, title_id FROM seed_ratings WHERE score = 5 ON CONFLICT DO NOTHING;

INSERT INTO collections(user_id, name)
SELECT DISTINCT user_id, 'Demo favorites' FROM seed_ratings ON CONFLICT DO NOTHING;

INSERT INTO collection_items(collection_id, title_id)
SELECT c.id, r.title_id FROM seed_ratings r
JOIN collections c ON c.user_id = r.user_id AND c.name = 'Demo favorites'
WHERE r.score = 5 ON CONFLICT DO NOTHING;

REFRESH MATERIALIZED VIEW title_popularity_snapshot;
\if :{?base_seed}
    INSERT INTO dataset_loads(name) VALUES ('base');
\endif
COMMIT;
ANALYZE;

SELECT count(*) AS synthetic_ratings
FROM ratings r JOIN users u ON u.id = r.user_id JOIN titles t ON t.id = r.title_id
WHERE u.email LIKE 'demo-%@example.invalid' AND t.source_key LIKE 'demo-%';
