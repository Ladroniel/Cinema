\timing on
ANALYZE;
SELECT id AS user_id FROM users WHERE email='demo-0001@example.invalid' \gset
SELECT id AS title_id FROM titles WHERE source_key='demo-1' \gset
\echo Baseline 1: personal history, newest first
BEGIN;
DROP INDEX history_user_watched_idx;
EXPLAIN (ANALYZE, BUFFERS) SELECT title_id, watched_at FROM history
WHERE user_id=:user_id ORDER BY watched_at DESC LIMIT 10;
ROLLBACK;
\echo Indexed 1
EXPLAIN (ANALYZE, BUFFERS) SELECT title_id, watched_at FROM history
WHERE user_id=:user_id ORDER BY watched_at DESC LIMIT 10;

\echo Baseline 2: ratings for a title
BEGIN;
DROP INDEX ratings_title_idx;
DROP INDEX ratings_title_user_idx;
EXPLAIN (ANALYZE, BUFFERS) SELECT user_id, score FROM ratings WHERE title_id=:title_id ORDER BY user_id;
ROLLBACK;
\echo Indexed 2
EXPLAIN (ANALYZE, BUFFERS) SELECT user_id, score FROM ratings WHERE title_id=:title_id ORDER BY user_id;

\echo Baseline 3: release-year range by kind
BEGIN;
DROP INDEX titles_year_idx;
DROP INDEX titles_kind_year_idx;
EXPLAIN (ANALYZE, BUFFERS) SELECT id, release_year FROM titles WHERE kind='series' AND release_year BETWEEN 2015 AND 2022 ORDER BY release_year, id LIMIT 20;
ROLLBACK;
\echo Indexed 3
EXPLAIN (ANALYZE, BUFFERS) SELECT id, release_year FROM titles WHERE kind='series' AND release_year BETWEEN 2015 AND 2022 ORDER BY release_year, id LIMIT 20;
